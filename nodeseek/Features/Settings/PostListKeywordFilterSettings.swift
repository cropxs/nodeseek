//
//  PostListKeywordFilterSettings.swift
//  nodeseek
//

import Foundation

final class PostListKeywordFilterSettings {
    static let didChangeNotification = Notification.Name("PostListKeywordFilterSettings.didChange")
    static let shared = PostListKeywordFilterSettings()

    private let userDefaults: UserDefaults
    private let storageKey: String

    init(
        userDefaults: UserDefaults = .standard,
        storageKey: String = "postList.titleFilterKeywords"
    ) {
        self.userDefaults = userDefaults
        self.storageKey = storageKey
    }

    var keywords: [String] {
        guard let stored = userDefaults.stringArray(forKey: storageKey) else { return [] }
        return stored.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    var count: Int {
        keywords.count
    }

    var summaryText: String {
        let currentCount = count
        return currentCount == 0 ? "未添加" : "已添加 \(currentCount) 个"
    }

    @discardableResult
    func addKeyword(_ rawKeyword: String) -> Bool {
        let trimmed = rawKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        var current = keywords
        let normalized = Self.normalized(trimmed)
        guard !current.contains(where: { Self.normalized($0) == normalized }) else {
            return false
        }
        current.append(trimmed)
        save(current)
        return true
    }

    @discardableResult
    func removeKeyword(at index: Int) -> Bool {
        var current = keywords
        guard current.indices.contains(index) else { return false }
        current.remove(at: index)
        save(current)
        return true
    }

    func removeAllKeywords() {
        guard !keywords.isEmpty else { return }
        save([])
    }

    func shouldHidePost(title: String, category: PostListCategoryItem) -> Bool {
        guard category == .all else { return false }
        let current = keywords
        guard !current.isEmpty else { return false }
        return current.contains { title.localizedCaseInsensitiveContains($0) }
    }

    private func save(_ keywords: [String]) {
        userDefaults.set(keywords, forKey: storageKey)
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    private static func normalized(_ keyword: String) -> String {
        keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
