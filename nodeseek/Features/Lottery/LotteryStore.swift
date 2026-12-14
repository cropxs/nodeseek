//
//  LotteryStore.swift
//  nodeseek
//

import Foundation

final class LotteryStore {
    static let maxPending = 50
    static let didChangeNotification = Notification.Name("LotteryStore.didChange")
    static let shared = LotteryStore()

    private let userDefaults: UserDefaults
    private let storageKey: String
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var cachedEntries: [LotteryEntry]

    init(
        userDefaults: UserDefaults = .standard,
        storageKey: String = "nodeseek.lottery.entries"
    ) {
        self.userDefaults = userDefaults
        self.storageKey = storageKey
        self.cachedEntries = Self.decode(userDefaults: userDefaults, storageKey: storageKey, decoder: decoder)
    }

    var entries: [LotteryEntry] {
        cachedEntries
    }

    var unreadResultsCount: Int {
        cachedEntries.reduce(0) { count, entry in
            count + ((entry.outcome != nil && !entry.resultRead) ? 1 : 0)
        }
    }

    func entry(forKey key: String) -> LotteryEntry? {
        cachedEntries.first { $0.key == key }
    }

    @discardableResult
    func add(_ entry: LotteryEntry) throws -> Bool {
        if cachedEntries.contains(where: { $0.key == entry.key }) {
            return false
        }
        let pendingCount = cachedEntries.filter { $0.outcome == nil }.count
        if pendingCount >= Self.maxPending {
            throw LotteryStoreError.pendingLimitReached(Self.maxPending)
        }
        var updated = cachedEntries
        updated.append(entry)
        save(updated)
        return true
    }

    func remove(key: String) {
        let updated = cachedEntries.filter { $0.key != key }
        guard updated.count != cachedEntries.count else { return }
        save(updated)
    }

    @discardableResult
    func update(key: String, ownerUID: Int, _ transform: (LotteryEntry) -> LotteryEntry) -> LotteryEntry? {
        var updatedEntry: LotteryEntry?
        let updated = cachedEntries.map { row -> LotteryEntry in
            if row.key == key && row.ownerUID == ownerUID {
                let next = transform(row)
                updatedEntry = next
                return next
            }
            return row
        }
        guard updatedEntry != nil, updated != cachedEntries else {
            return updatedEntry
        }
        save(updated)
        return updatedEntry
    }

    func markResultsRead(_ entries: [LotteryEntry]) {
        let viewed = Dictionary(
            entries.filter { $0.outcome != nil && !$0.resultRead }.map { ($0.key, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        guard !viewed.isEmpty else { return }
        let updated = cachedEntries.map { row -> LotteryEntry in
            guard let seen = viewed[row.key],
                  row.ownerUID == seen.ownerUID,
                  row.outcome == seen.outcome,
                  row.checkedAtMillis == seen.checkedAtMillis,
                  !row.resultRead else {
                return row
            }
            var copy = row
            copy.resultRead = true
            return copy
        }
        if updated != cachedEntries {
            save(updated)
        }
    }

    func markAllResultsRead() {
        markResultsRead(cachedEntries)
    }

    private func save(_ entries: [LotteryEntry]) {
        cachedEntries = entries
        if let data = try? encoder.encode(entries) {
            userDefaults.set(data, forKey: storageKey)
        }
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    private static func decode(
        userDefaults: UserDefaults,
        storageKey: String,
        decoder: JSONDecoder
    ) -> [LotteryEntry] {
        guard let data = userDefaults.data(forKey: storageKey),
              let decoded = try? decoder.decode([LotteryEntry].self, from: data) else {
            return []
        }
        return decoded
    }
}
