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

    convenience init() {
        self.init(session: .shared, cookieSession: NodeSeekCookieSession(), rankCache: .shared)
    }

    init(
        session: URLSession,
        baseURL: URL = NodeSeekSite.baseURL,
        cookieSession: NodeSeekCookieSessionManaging? = nil,
        rankCache: AuthorRankMemoryCache? = nil
    ) {
        self.session = session
        self.baseURL = baseURL
        self.cookieSession = cookieSession
        self.rankCache = rankCache ?? .shared
    }

    nonisolated static func extractAuthorID(from profileURL: URL?) -> Int? {
        guard let profileURL else { return nil }
        let components = profileURL.path.split(separator: "/", omittingEmptySubsequences: true)
        guard components.count >= 2,
              components[0] == "space",
              let authorID = Int(components[1]),
              authorID > 0 else {
            return nil
        }
        return authorID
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
        if cookieSession != nil, CloudflareRoutingState.shared.shouldPreferWebView() {
            if let fallback = try? await WebViewAPIRequestExecutor.execute(request, allowInteractiveChallenge: false) {
                statusCode = fallback.0
                data = fallback.1
            }
        } else {
            let (httpData, response) = try await session.data(for: request)
            data = httpData
            statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            if cookieSession != nil,
               let httpResponse = response as? HTTPURLResponse,
               WebViewAPIRequestExecutor.needsWebViewFallback(data: data, response: httpResponse) {
                if let fallback = try? await WebViewAPIRequestExecutor.execute(request, allowInteractiveChallenge: false) {
                    statusCode = fallback.0
                    data = fallback.1
                }
            }
        }
        guard (200..<300).contains(statusCode) else {
            throw URLError(.badServerResponse)
        }
        let result = try JSONDecoder().decode(RankResponse.self, from: data)
        guard result.success else {
            throw NodeSeekAuthorRankClientError.unsuccessfulResponse
        }
        return result.detail?.rank
    }

    func loadRanks(authorIDs: [Int], referer: URL) async -> [Int: Int] {
        var uniqueIDs: [Int] = []
        var seen = Set<Int>()
        for uid in authorIDs where uid > 0 {
            if seen.insert(uid).inserted {
                uniqueIDs.append(uid)
            }
        }
        guard uniqueIDs.isEmpty == false else { return [:] }

        var resolved = rankCache.cachedRanks(for: uniqueIDs)
        let missing = uniqueIDs.filter { resolved[$0] == nil }
        guard missing.isEmpty == false else { return resolved }

        var nextIndex = 0
        await withTaskGroup(of: (Int, Int?).self) { group in
            let initialCount = min(maxConcurrentRequests, missing.count)
            for _ in 0..<initialCount {
                let uid = missing[nextIndex]
                nextIndex += 1
                group.addTask { @MainActor [weak self] in
                    guard let self, Task.isCancelled == false else { return (uid, nil) }
                    let rank = try? await self.loadRank(authorID: uid, referer: referer)
                    return (uid, rank)
                }
            }

            while let (uid, rank) = await group.next() {
                if let rank {
                    resolved[uid] = rank
                    rankCache.store(rank: rank, for: uid)
                }
                if nextIndex < missing.count, Task.isCancelled == false {
                    let nextUID = missing[nextIndex]
                    nextIndex += 1
                    group.addTask { @MainActor [weak self] in
                        guard let self, Task.isCancelled == false else { return (nextUID, nil) }
                        let nextRank = try? await self.loadRank(authorID: nextUID, referer: referer)
                        return (nextUID, nextRank)
                    }
                }
            }
        }
        return resolved
    }
}

private enum NodeSeekAuthorRankClientError: Error {
    case unsuccessfulResponse
}

private struct RankResponse: Decodable {
    let success: Bool
    let detail: RankDetail?
}

private struct RankDetail: Decodable {
    let rank: Int?
}
