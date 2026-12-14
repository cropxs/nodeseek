//
//  NodeSeekUserContentClient.swift
//  nodeseek
//
//  Created by Codex on 2026/5/11.
//

import Foundation

final class NodeSeekUserContentClient {
    private let session: URLSession
    private let baseURL: URL
    private let blockCacheDefaults: UserDefaults
    private let decoder = JSONDecoder()
    private let followSubmitter: UserFollowSubmitting
    private let cookiePreparer: @Sendable () async -> Void
    private let webFallback: (@MainActor (URLRequest) async throws -> (Int, Data))?

    init(
        session: URLSession = .shared,
        baseURL: URL = NodeSeekSite.baseURL,
        followSubmitter: UserFollowSubmitting? = nil,
        blockCacheDefaults: UserDefaults = .standard,
        cookiePreparer: (@Sendable () async -> Void)? = nil,
        webFallback: (@MainActor (URLRequest) async throws -> (Int, Data))? = { request in
            try await WebViewAPIRequestExecutor.execute(request)
        }
    ) {
        self.blockCacheDefaults = blockCacheDefaults
        self.session = session
        self.baseURL = baseURL
        self.followSubmitter = followSubmitter ?? WebViewUserFollowSubmitter()
        self.cookiePreparer = cookiePreparer ?? {
            await Self.prepareDefaultHTTPLoad()
        }
        self.webFallback = webFallback
    }

    @MainActor
    private static func prepareDefaultHTTPLoad() async {
        await NodeSeekCookieSession().prepareHTTPLoad()
    }

    func loadCollections(page: Int, uid: Int) async throws -> [UserCollectionRecord] {
        let request = makeRequest(
            path: "/api/statistics/list-collection",
            queryItems: [
                URLQueryItem(name: "page", value: "\(max(1, page))")
            ],
            refererUID: uid
        )
        let response = try await decode(CollectionResponse.self, from: request)
        guard response.success else { throw UserContentClientError.unsuccessfulResponse }
        return response.collections.map {
            UserCollectionRecord(title: $0.title, postID: $0.postID, rank: $0.rank)
        }
    }

    func loadComments(uid: Int, page: Int) async throws -> [UserCommentRecord] {
        let request = makeRequest(
            path: "/api/content/list-comments",
            queryItems: [
                URLQueryItem(name: "uid", value: "\(uid)"),
                URLQueryItem(name: "page", value: "\(max(1, page))")
            ],
            refererUID: uid
        )
        let response = try await decode(CommentResponse.self, from: request)
        guard response.success else { throw UserContentClientError.unsuccessfulResponse }
        return response.comments.map {
            UserCommentRecord(
                postID: $0.postID,
                title: $0.title,
                rank: $0.rank,
                floorID: $0.floorID,
                text: $0.text
            )
        }
    }

    func loadDiscussions(uid: Int, page: Int) async throws -> [UserDiscussionRecord] {
        let request = makeRequest(
            path: "/api/content/list-discussions",
            queryItems: [
                URLQueryItem(name: "uid", value: "\(uid)"),
                URLQueryItem(name: "page", value: "\(max(1, page))")
            ],
            refererUID: uid
        )
        let response = try await decode(DiscussionResponse.self, from: request)
        guard response.success else { throw UserContentClientError.unsuccessfulResponse }
        return response.discussions.map {
            UserDiscussionRecord(rank: $0.rank, title: $0.title, postID: $0.postID)
        }
    }

    private func blockedMembersKey(for accountID: Int) -> String {
        "com.nodeseek.blocked-member-ids.\(accountID)"
    }

    private func cachedBlockedIDs(for accountID: Int) -> [Int]? {
        blockCacheDefaults.array(forKey: blockedMembersKey(for: accountID)) as? [Int]
    }

    func cachedBlockStatus(_ memberID: Int, for accountID: Int) -> Bool? {
        cachedBlockedIDs(for: accountID)?.contains(memberID)
    }

    func isBlocked(_ memberID: Int, for accountID: Int) async throws -> Bool {
        if let blocked = cachedBlockStatus(memberID, for: accountID) { return blocked }
        _ = try await loadBlockedMembers(for: accountID)
        return cachedBlockStatus(memberID, for: accountID) == true
    }

    func loadBlockedMembers(for accountID: Int) async throws -> [BlockedMember] {
        let previous = cachedBlockedIDs(for: accountID)
        let response = try await blockListRequest(action: "list")
        try Task.checkCancellation()
        guard let members = response.data else { throw UserContentClientError.unsuccessfulResponse }
        // 在途的读取不能覆盖刚完成的拉黑或解除操作。
        if cachedBlockedIDs(for: accountID) == previous {
            blockCacheDefaults.set(members.map(\.id), forKey: blockedMembersKey(for: accountID))
        }
        return members
    }

    func setBlocked(_ blocked: Bool, member: BlockedMember, for accountID: Int) async throws {
        let trimmedName = member.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = blocked
            ? try JSONEncoder().encode(["block_member_name": trimmedName])
            : try JSONEncoder().encode(["block_member_id": member.id])
        _ = try await blockListRequest(action: blocked ? "add" : "del", body: body)
        var ids = Set(cachedBlockedIDs(for: accountID) ?? [])
        if blocked { ids.insert(member.id) } else { ids.remove(member.id) }
        blockCacheDefaults.set(ids.sorted(), forKey: blockedMembersKey(for: accountID))
        NotificationCenter.default.post(name: .nodeSeekBlockListChanged, object: accountID)
    }

    private func blockListRequest(action: String, body: Data? = nil) async throws -> BlockListResponse {
        let url = baseURL.appendingPathComponent("api/block-list/\(action)")
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        if let body {
            request.httpMethod = "POST"
            request.httpBody = body
        }
        WebRequestFingerprint.applyJSONHeaders(to: &request, referer: baseURL.appendingPathComponent("setting"))
        if body != nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(baseURL.absoluteString, forHTTPHeaderField: "Origin")
        }
        let response = try await decode(BlockListResponse.self, from: request)
        guard response.success else {
            throw response.message.map(UserContentClientError.rejected) ?? UserContentClientError.unsuccessfulResponse
        }
        return response
    }

    /// 关注与被关注均只返回当前登录账号的完整名单。
    func loadConnections(kind: UserConnectionKind) async throws -> [UserConnectionRecord] {
        let url = baseURL.appendingPathComponent("api/fans/\(kind.rawValue)")
        var request = URLRequest(url: url)
        var referer = URLComponents(url: baseURL.appendingPathComponent("fans"), resolvingAgainstBaseURL: false)
        referer?.queryItems = [URLQueryItem(name: "type", value: kind.rawValue)]
        WebRequestFingerprint.applyJSONHeaders(to: &request, referer: referer?.url ?? baseURL)
        let response = try await decode(ConnectionsResponse.self, from: request)
        guard response.success, let members = response.memberList else {
            throw UserContentClientError.unsuccessfulResponse
        }
        return members
    }

    /// 关注 / 取消关注，接口和请求体与网页 fans 页的 changeFollow 一致。
    func setFollowing(_ follow: Bool, uid: Int) async throws {
        let body = try JSONEncoder().encode(["followed_member_id": uid])
        // 隐藏 WebView 打开 /fans 会被站点 403 拦截，改在首页里发同源请求，登录态一致
        try await followSubmitter.submit(
            apiPath: follow ? "/api/fans/add" : "/api/fans/del",
            bodyJSON: String(decoding: body, as: UTF8.self),
            referer: baseURL
        )
    }

    /// 只读取当前登录账号；接口不支持指定他人的 uid。
    func loadCredits(page: Int) async throws -> UserCreditPage {
        let url = baseURL.appendingPathComponent("api/account/credit/page-\(min(100, max(1, page)))")
        var request = URLRequest(url: url)
        WebRequestFingerprint.applyJSONHeaders(to: &request, referer: baseURL.appendingPathComponent("credit"))
        let response = try await decode(CreditResponse.self, from: request)
        guard response.success, let records = response.data, let total = response.total, total >= 0 else {
            throw UserContentClientError.unsuccessfulResponse
        }
        return UserCreditPage(records: records, total: total)
    }

    func loadStardust(uid: Int, beforeID: Int? = nil) async throws -> UserStardustPage {
        var query = [URLQueryItem(name: "count", value: "10"), URLQueryItem(name: "member_id", value: "\(uid)")]
        if let beforeID { query.append(URLQueryItem(name: "before_id", value: "\(beforeID)")) }
        let response = try await decode(
            StardustResponse.self,
            from: makeRequest(path: "/api/stardust/list", queryItems: query, refererUID: uid)
        )
        guard response.success, let records = response.records, let hasMore = response.hasMore else {
            throw UserContentClientError.unsuccessfulResponse
        }
        return UserStardustPage(records: records, hasMore: hasMore, cursor: response.cursor)
    }

    func loadProfile(uid: Int) async throws -> UserProfileRecord {
        let request = makeRequest(
            path: "/api/account/getInfo/\(uid)",
            queryItems: [
                URLQueryItem(name: "readme", value: "1")
            ],
            refererUID: uid
        )
        let response = try await decode(ProfileResponse.self, from: request)
        guard response.success, let detail = response.detail else { throw UserContentClientError.unsuccessfulResponse }
        return UserProfileRecord(
            uid: detail.memberID,
            name: detail.memberName,
            rank: detail.rank ?? 0,
            coin: detail.coin ?? 0,
            stardust: detail.stardust ?? 0,
            bio: detail.bio ?? "",
            readme: detail.readme ?? "",
            createdAt: detail.createdAt.flatMap(Self.parseDate),
            postCount: detail.postCount ?? 0,
            commentCount: detail.commentCount ?? 0,
            follows: detail.follows ?? 0,
            fans: detail.fans ?? 0,
            collectionCount: detail.collectionCount,
            roleNames: (detail.roles ?? []).compactMap(\.displayText).filter { !$0.isEmpty },
            followed: detail.followed ?? false
        )
    }

    /// 按用户名模糊搜索，接口与网页 /member?q= 页一致；站点限流（每 2 秒一次）时抛出接口原文提示
    func findMembers(keyword: String) async throws -> [UserConnectionRecord] {
        // 关键字作为路径的一段，斜杠也要转义，否则会被当成多级路径
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        let encoded = keyword.addingPercentEncoding(withAllowedCharacters: allowed) ?? keyword
        let url = URL(string: baseURL.absoluteString + "/api/account/find/" + encoded) ?? baseURL
        var request = URLRequest(url: url)
        var referer = URLComponents(url: baseURL.appendingPathComponent("member"), resolvingAgainstBaseURL: false)
        referer?.queryItems = [URLQueryItem(name: "q", value: keyword)]
        WebRequestFingerprint.applyJSONHeaders(to: &request, referer: referer?.url ?? baseURL)
        let response = try await decode(ConnectionsResponse.self, from: request)
        guard response.success else {
            throw response.message.map(UserContentClientError.rejected) ?? UserContentClientError.unsuccessfulResponse
        }
        return response.memberList ?? []
    }

    /// 今日进度只对当前登录用户有效，两个接口与网页进度页一致
    func loadTodayProgress(uid: Int) async throws -> UserTodayProgressRecord {
        async let progressResponse = decode(
            TodayProgressResponse.self,
            from: makeRequest(path: "/api/progress/today", queryItems: [], refererUID: uid)
        )
        async let attendanceResponse = decode(
            AttendanceBoardResponse.self,
            from: makeRequest(
                path: "/api/attendance/board",
                queryItems: [URLQueryItem(name: "page", value: "1")],
                refererUID: uid
            )
        )
        let progress = try await progressResponse
        guard progress.success else { throw UserContentClientError.unsuccessfulResponse }
        let attendance = try await attendanceResponse
        return UserTodayProgressRecord(
            postBonusCount: progress.postBonusCount,
            maxPostBonusCount: progress.maxPostBonusCount,
            commentBonusCount: progress.commentBonusCount,
            maxCommentBonusCount: progress.maxCommentBonusCount,
            freeLikeUsed: progress.freeLikeUsed,
            maxFreeLike: progress.maxFreeLike,
            checkInGain: attendance.record?.gain
        )
    }

    private static func parseDate(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }

    private func makeRequest(path: String, queryItems: [URLQueryItem], refererUID: Int) -> URLRequest {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        components?.path = path
        components?.queryItems = queryItems
        let url = components?.url ?? baseURL.appendingPathComponent(path)
        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 12
        )
        let referer = baseURL
            .appendingPathComponent("space")
            .appendingPathComponent("\(refererUID)")
        WebRequestFingerprint.applyJSONHeaders(to: &request, referer: referer)
        return request
    }

    private func decode<Response: Decodable>(_ type: Response.Type, from request: URLRequest) async throws -> Response {
        let startedAt = Date()
        let traceURL = request.url ?? baseURL
        let method = request.httpMethod ?? "GET"
        let diagnostics = NetworkDiagnosticRecorder.shared
        diagnostics.beginTrace(url: traceURL, module: "用户内容API", method: method)

        await cookiePreparer()
        diagnostics.appendStep(
            url: traceURL,
            method: method,
            detail: "HTTP 开始 \(NetworkDiagnosticRecorder.cookieDetailedSummary(for: traceURL))"
        )

        var data = Data()
        var statusCode = 0
        let preferWebView = await MainActor.run {
            CloudflareRoutingState.shared.shouldPreferWebView()
        }
        var shouldFallback = webFallback != nil && preferWebView

        if shouldFallback {
            diagnostics.appendStep(
                url: traceURL,
                method: method,
                detail: "routingState=preferWebView, 跳过HTTP直连"
            )
        } else {
            do {
                let (httpData, urlResponse) = try await session.data(for: request)
                data = httpData
                if let httpResponse = urlResponse as? HTTPURLResponse {
                    statusCode = httpResponse.statusCode
                    shouldFallback = WebViewAPIRequestExecutor.needsWebViewFallback(data: data, response: httpResponse)
                    let summary = NetworkDiagnosticRecorder.httpResponseSummary(
                        httpResponse,
                        bodyData: shouldFallback || !(200..<300).contains(statusCode) ? data : nil,
                        elapsedMs: AppLog.elapsedMilliseconds(since: startedAt)
                    )
                    diagnostics.appendStep(url: traceURL, method: method, detail: "HTTP \(summary), needFallback=\(shouldFallback)")
                }
            } catch {
                if UserFacingError.isCancellation(error) { throw error }
                let errorDetail = NetworkDiagnosticRecorder.errorDescription(error)
                diagnostics.appendStep(url: traceURL, method: method, detail: "HTTP 异常(\(AppLog.elapsedMilliseconds(since: startedAt))ms): \(errorDetail)")
                guard webFallback != nil else {
                    diagnostics.finishFailure(url: traceURL, module: "用户内容API", method: method, summary: errorDetail)
                    throw error
                }
                shouldFallback = true
            }
        }

        if shouldFallback, let webFallback {
            diagnostics.appendStep(url: traceURL, method: method, detail: "触发 WebView fetch 回退 (httpStatus=\(statusCode))")
            do {
                let fallbackResult = try await webFallback(request)
                statusCode = fallbackResult.0
                data = fallbackResult.1
                diagnostics.appendStep(
                    url: traceURL,
                    method: method,
                    detail: "WebView fetch 返回 status=\(statusCode), bytes=\(data.count), body=[\(NetworkDiagnosticRecorder.bodyPreview(from: data, maxLength: 160))]"
                )
            } catch {
                if UserFacingError.isCancellation(error) { throw error }
                let fallbackDetail = NetworkDiagnosticRecorder.errorDescription(error)
                diagnostics.finishFailure(url: traceURL, module: "用户内容API", method: method, summary: "WebView回退失败: \(fallbackDetail)")
                throw error
            }
        }

        if statusCode > 0, (200..<300).contains(statusCode) == false {
            let preview = NetworkDiagnosticRecorder.bodyPreview(from: data, maxLength: 180)
            diagnostics.finishFailure(url: traceURL, module: "用户内容API", method: method, summary: "HTTP status=\(statusCode), body=[\(preview)]")
            throw UserContentClientError.httpStatus(statusCode)
        }

        do {
            let decoded = try decoder.decode(Response.self, from: data)
            diagnostics.finishSuccess(url: traceURL, module: "用户内容API", method: method, summary: "status=\(statusCode), bytes=\(data.count)")
            return decoded
        } catch {
            let preview = NetworkDiagnosticRecorder.bodyPreview(from: data, maxLength: 180)
            diagnostics.finishFailure(url: traceURL, module: "用户内容API", method: method, summary: "JSON解析失败(status=\(statusCode), body=[\(preview)]): \(error.localizedDescription)")
            throw error
        }
    }
}

enum UserContentClientError: LocalizedError {
    case httpStatus(Int)
    case unsuccessfulResponse
    case rejected(String)

    var errorDescription: String? {
        switch self {
        case .httpStatus(let status):
            return String(format: NSLocalizedString("请求失败：HTTP %ld", tableName: "Search", comment: ""), status)
        case .unsuccessfulResponse:
            return NSLocalizedString("接口返回失败", tableName: "Search", comment: "")
        case .rejected(let message):
            return message
        }
    }
}

struct BlockedMember: Decodable, Equatable {
    let id: Int
    let name: String

    enum CodingKeys: String, CodingKey {
        case id = "block_member_id"
        case name = "block_member_name"
    }
}

private struct BlockListResponse: Decodable {
    let success: Bool
    let data: [BlockedMember]?
    let message: String?
}

extension Notification.Name {
    static let nodeSeekBlockListChanged = Notification.Name("nodeSeekBlockListChanged")
}

private struct CollectionResponse: Decodable {
    let success: Bool
    let collections: [CollectionItem]
}

private struct CollectionItem: Decodable {
    let title: String
    let postID: Int
    let rank: Int

    private enum CodingKeys: String, CodingKey {
        case title
        case postID = "post_id"
        case rank
    }
}

private struct CommentResponse: Decodable {
    let success: Bool
    let comments: [CommentItem]
}

private struct CommentItem: Decodable {
    let postID: Int
    let title: String
    let rank: Int
    let floorID: Int
    let text: String

    private enum CodingKeys: String, CodingKey {
        case postID = "post_id"
        case title
        case rank
        case floorID = "floor_id"
        case text
    }
}

private struct DiscussionResponse: Decodable {
    let success: Bool
    let discussions: [DiscussionItem]
}

private struct DiscussionItem: Decodable {
    let rank: Int
    let title: String
    let postID: Int

    private enum CodingKeys: String, CodingKey {
        case rank
        case title
        case postID = "post_id"
    }
}

private struct ProfileResponse: Decodable {
    let success: Bool
    let detail: ProfileDetail?
}

private struct ProfileDetail: Decodable {
    let memberID: Int
    let memberName: String
    let rank: Int?
    let coin: Int?
    let stardust: Int?
    let bio: String?
    let readme: String?
    let createdAt: String?
    let postCount: Int?
    let commentCount: Int?
    let follows: Int?
    let fans: Int?
    let collectionCount: Int?
    let roles: [ProfileRole]?
    let followed: Bool?

    private enum CodingKeys: String, CodingKey {
        case memberID = "member_id"
        case memberName = "member_name"
        case rank
        case coin
        case stardust
        case bio
        case readme
        case createdAt = "created_at"
        case postCount = "nPost"
        case commentCount = "nComment"
        case follows
        case fans
        case collectionCount
        case roles
        case followed
    }
}

private struct ProfileRole: Decodable {
    let displayText: String?

    private enum CodingKeys: String, CodingKey {
        case displayText = "display_text"
    }
}

private struct TodayProgressResponse: Decodable {
    let success: Bool
    let postBonusCount: Int
    let maxPostBonusCount: Int
    let commentBonusCount: Int
    let maxCommentBonusCount: Int
    let freeLikeUsed: Int
    let maxFreeLike: Int
}

private struct AttendanceBoardResponse: Decodable {
    let record: AttendanceRecord?
}

private struct AttendanceRecord: Decodable {
    let gain: Int
}

private struct StardustResponse: Decodable {
    let success: Bool
    let records: [UserStardustRecord]?
    let hasMore: Bool?
    let cursor: Int?

    enum CodingKeys: String, CodingKey {
        case success, records, cursor
        case hasMore = "exist_more"
    }
}

private struct CreditResponse: Decodable {
    let success: Bool
    let data: [UserCreditRecord]?
    let total: Int?
}

private struct ConnectionsResponse: Decodable {
    let success: Bool
    let memberList: [UserConnectionRecord]?
    let message: String?
}
