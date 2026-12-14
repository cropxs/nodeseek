//
//  NodeSeekAuthorRankClient.swift
//  nodeseek
//
//  Created by Codex on 2026/6/12.
//

import Foundation

@MainActor
protocol PostAuthorRankLoading {
    func loadRank(authorID: Int, referer: URL) async throws -> Int?
}

@MainActor
protocol PostFloorAuthorRankLoading {
    func cachedRanks(for authorIDs: [Int]) -> [Int: Int]
    func loadRanks(authorIDs: [Int], referer: URL) async -> [Int: Int]
    func loadRanks(
        authorIDs: [Int],
        referer: URL,
        onRankResolved: @escaping @MainActor (Int, Int) -> Void
    ) async -> [Int: Int]
}

extension PostFloorAuthorRankLoading {
    func loadRanks(
        authorIDs: [Int],
        referer: URL,
        onRankResolved: @escaping @MainActor (Int, Int) -> Void
    ) async -> [Int: Int] {
        let loaded = await loadRanks(authorIDs: authorIDs, referer: referer)
        for (uid, rank) in loaded {
            onRankResolved(uid, rank)
        }
        return loaded
    }
}

@MainActor
final class AuthorRankMemoryCache {
    static let shared = AuthorRankMemoryCache()

    private let maxEntries = 600
    private var ranksByUID: [Int: Int] = [:]
    private var insertionOrder: [Int] = []

    init() {}

    func rank(for authorID: Int) -> Int? {
        ranksByUID[authorID]
    }

    func cachedRanks(for authorIDs: [Int]) -> [Int: Int] {
        var result: [Int: Int] = [:]
        for uid in authorIDs where uid > 0 {
            if let rank = ranksByUID[uid] {
                result[uid] = rank
            }
        }
        return result
    }

    func store(rank: Int, for authorID: Int) {
        guard authorID > 0 else { return }
        if ranksByUID[authorID] == nil {
            insertionOrder.append(authorID)
        }
        ranksByUID[authorID] = rank
        if insertionOrder.count > maxEntries {
            let overflow = insertionOrder.count - maxEntries
            let removed = insertionOrder.prefix(overflow)
            insertionOrder.removeFirst(overflow)
            for uid in removed {
                ranksByUID.removeValue(forKey: uid)
            }
        }
    }

    func clear() {
        ranksByUID.removeAll()
        insertionOrder.removeAll()
    }
}

@MainActor
final class NodeSeekAuthorRankClient: PostAuthorRankLoading, PostFloorAuthorRankLoading {
    private let session: URLSession
    private let baseURL: URL
    private let cookieSession: NodeSeekCookieSessionManaging?
    private let rankCache: AuthorRankMemoryCache
    private let maxConcurrentRequests = 2
    private let maxRetryAttempts = 3
    private let retryBaseDelayNanoseconds: UInt64

    convenience init() {
        self.init(session: .shared, cookieSession: NodeSeekCookieSession(), rankCache: .shared)
    }

    init(
        session: URLSession,
        baseURL: URL = NodeSeekSite.baseURL,
        cookieSession: NodeSeekCookieSessionManaging? = nil,
        rankCache: AuthorRankMemoryCache? = nil,
        retryBaseDelayNanoseconds: UInt64 = 500_000_000
    ) {
        self.session = session
        self.baseURL = baseURL
        self.cookieSession = cookieSession
        self.rankCache = rankCache ?? .shared
        self.retryBaseDelayNanoseconds = retryBaseDelayNanoseconds
    }

    nonisolated static func extractAuthorID(from profileURL: URL?) -> Int? {
        extractAuthorID(fromProfileURL: profileURL, avatarURL: nil)
    }

    nonisolated static func extractAuthorID(fromProfileURL profileURL: URL?, avatarURL: URL?) -> Int? {
        if let profileURL {
            let components = profileURL.path.split(separator: "/", omittingEmptySubsequences: true)
            if components.count >= 2,
               components[0] == "space",
               let authorID = Int(components[1]),
               authorID > 0 {
                return authorID
            }
        }
        if let avatarURL {
            let components = avatarURL.path.split(separator: "/", omittingEmptySubsequences: true)
            if components.count >= 2, components[0] == "avatar" {
                let filename = String(components[1])
                let stem = filename.split(separator: ".", maxSplits: 1).first.map(String.init) ?? filename
                if let authorID = Int(stem), authorID > 0 {
                    return authorID
                }
            }
        }
        return nil
    }

    func cachedRanks(for authorIDs: [Int]) -> [Int: Int] {
        rankCache.cachedRanks(for: authorIDs)
    }

    func loadRank(authorID: Int, referer: URL) async throws -> Int? {
        await cookieSession?.prepareHTTPLoad()
        let url = baseURL.appendingPathComponent("api/account/getInfo/\(authorID)")
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        WebRequestFingerprint.applyJSONHeaders(to: &request, referer: referer)
        var data = Data()
        var statusCode = 0
        var retryAfterSeconds: TimeInterval?

        if cookieSession != nil, CloudflareRoutingState.shared.shouldPreferWebView() {
            if let fallback = try? await WebViewAPIRequestExecutor.execute(request, allowInteractiveChallenge: false),
               (200..<300).contains(fallback.0) {
                statusCode = fallback.0
                data = fallback.1
            } else {
                // getInfo 属于公开 JSON 接口，WebView 繁忙或临时失败时允许直接走 URLSession 补位。
                let (httpData, response) = try await session.data(for: request)
                data = httpData
                if let httpResponse = response as? HTTPURLResponse {
                    statusCode = httpResponse.statusCode
                    retryAfterSeconds = Self.parseRetryAfter(from: httpResponse)
                }
            }
        } else {
            let (httpData, response) = try await session.data(for: request)
            data = httpData
            if let httpResponse = response as? HTTPURLResponse {
                statusCode = httpResponse.statusCode
                retryAfterSeconds = Self.parseRetryAfter(from: httpResponse)
                if cookieSession != nil,
                   WebViewAPIRequestExecutor.needsWebViewFallback(data: data, response: httpResponse) {
                    if let fallback = try? await WebViewAPIRequestExecutor.execute(request, allowInteractiveChallenge: false) {
                        statusCode = fallback.0
                        data = fallback.1
                    }
                }
            }
        }

        if statusCode == 429 {
            throw NodeSeekAuthorRankClientError.rateLimited(retryAfter: retryAfterSeconds)
        }
        guard (200..<300).contains(statusCode) else {
            throw NodeSeekAuthorRankClientError.httpStatus(statusCode)
        }
        let result = try JSONDecoder().decode(RankResponse.self, from: data)
        guard result.success else {
            throw NodeSeekAuthorRankClientError.unsuccessfulResponse
        }
        if let rank = result.detail?.rank {
            rankCache.store(rank: rank, for: authorID)
        }
        return result.detail?.rank
    }

    func loadRanks(authorIDs: [Int], referer: URL) async -> [Int: Int] {
        await loadRanks(authorIDs: authorIDs, referer: referer) { _, _ in }
    }

    func loadRanks(
        authorIDs: [Int],
        referer: URL,
        onRankResolved: @escaping @MainActor (Int, Int) -> Void
    ) async -> [Int: Int] {
        var uniqueIDs: [Int] = []
        var seen = Set<Int>()
        for uid in authorIDs where uid > 0 {
            if seen.insert(uid).inserted {
                uniqueIDs.append(uid)
            }
        }
        guard uniqueIDs.isEmpty == false else { return [:] }

        var resolved = rankCache.cachedRanks(for: uniqueIDs)
        for (uid, rank) in resolved {
            onRankResolved(uid, rank)
        }
        let missing = uniqueIDs.filter { resolved[$0] == nil }
        guard missing.isEmpty == false else { return resolved }

        let concurrency = (cookieSession != nil && CloudflareRoutingState.shared.shouldPreferWebView())
            ? 1
            : maxConcurrentRequests
        var nextIndex = 0
        await withTaskGroup(of: (Int, Int?).self) { group in
            let initialCount = min(concurrency, missing.count)
            for _ in 0..<initialCount {
                let uid = missing[nextIndex]
                nextIndex += 1
                group.addTask { @MainActor [weak self] in
                    guard let self, Task.isCancelled == false else { return (uid, nil) }
                    let rank = await self.loadRankWithRetry(authorID: uid, referer: referer)
                    return (uid, rank)
                }
            }

            while let (uid, rank) = await group.next() {
                if let rank {
                    resolved[uid] = rank
                    rankCache.store(rank: rank, for: uid)
                    onRankResolved(uid, rank)
                }
                if nextIndex < missing.count, Task.isCancelled == false {
                    let nextUID = missing[nextIndex]
                    nextIndex += 1
                    group.addTask { @MainActor [weak self] in
                        guard let self, Task.isCancelled == false else { return (nextUID, nil) }
                        let nextRank = await self.loadRankWithRetry(authorID: nextUID, referer: referer)
                        return (nextUID, nextRank)
                    }
                }
            }
        }
        return resolved
    }

    private func loadRankWithRetry(authorID: Int, referer: URL) async -> Int? {
        if let cached = rankCache.rank(for: authorID) {
            return cached
        }
        for attempt in 0..<maxRetryAttempts {
            guard Task.isCancelled == false else { return nil }
            do {
                return try await loadRank(authorID: authorID, referer: referer)
            } catch let error as NodeSeekAuthorRankClientError {
                guard attempt + 1 < maxRetryAttempts else {
                    AppLog.debug(.postDetail, "用户等级查询重试耗尽: uid=\(authorID), error=\(error)")
                    return nil
                }
                let delayNs: UInt64
                switch error {
                case .rateLimited(let retryAfter):
                    let seconds = min(max(retryAfter ?? 1.0, 0.5), 4.0)
                    delayNs = UInt64(seconds * 1_000_000_000)
                case .httpStatus, .unsuccessfulResponse:
                    delayNs = retryBaseDelayNanoseconds * UInt64(attempt + 1)
                }
                try? await Task.sleep(nanoseconds: delayNs)
            } catch {
                guard attempt + 1 < maxRetryAttempts else {
                    AppLog.debug(.postDetail, "用户等级查询失败: uid=\(authorID), error=\(error.localizedDescription)")
                    return nil
                }
                let delayNs = retryBaseDelayNanoseconds * UInt64(attempt + 1)
                try? await Task.sleep(nanoseconds: delayNs)
            }
        }
        return nil
    }

    private static func parseRetryAfter(from response: HTTPURLResponse) -> TimeInterval? {
        guard let raw = response.value(forHTTPHeaderField: "Retry-After"),
              let seconds = TimeInterval(raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              seconds > 0 else {
            return nil
        }
        return seconds
    }
}

private enum NodeSeekAuthorRankClientError: Error {
    case unsuccessfulResponse
    case httpStatus(Int)
    case rateLimited(retryAfter: TimeInterval?)
}

private struct RankResponse: Decodable {
    let success: Bool
    let detail: RankDetail?
}

private struct RankDetail: Decodable {
    let rank: Int?
}
