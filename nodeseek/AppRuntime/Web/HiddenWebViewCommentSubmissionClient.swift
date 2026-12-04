//
//  HiddenWebViewCommentSubmissionClient.swift
//  nodeseek
//

import Foundation

private protocol PostActionAutomationResult: Sendable {
    var ok: Bool { get }
    var statusCode: Int? { get }
    var reason: String { get }
    var body: String? { get }
}

extension CommentAutomationResponse: PostActionAutomationResult {}
extension PostCollectionAutomationResponse: PostActionAutomationResult {}
extension CommentUpvoteAutomationResponse: PostActionAutomationResult {}

struct WebViewPostActionPagePreparer: PostDetailActionPagePreparing {
    private let timeoutInterval: TimeInterval

    init(timeoutInterval: TimeInterval = 20) {
        self.timeoutInterval = timeoutInterval
    }

    func prepareActionPage(pageURL: URL) {
        HiddenWebViewPostActionPageScheduler.prepare(
            pageURL: pageURL,
            timeoutInterval: timeoutInterval,
            reason: "详情页打开预热"
        )
    }
}

enum HiddenWebViewPostActionPageScheduler {
    private static let requestLock = HiddenWebViewRequestLock()
    private static let channel = HiddenWebViewChannel.isolated(UUID())

    @MainActor
    static func invalidatePreparedPage() {
        HiddenWebViewLoader.releaseLoader(for: channel)
    }

    static func prepare(pageURL: URL, timeoutInterval: TimeInterval, reason: String) {
        Task {
            do {
                try await withPostActionHiddenWebViewLoader(
                    logMessage: "准备预热帖子动作隐藏 WebView: reason=\(reason), url=\(pageURL.absoluteString)"
                ) { loader in
                    try await loader.prepareAutomationPage(
                        pageURL: pageURL,
                        timeoutInterval: timeoutInterval,
                        reason: reason
                    )
                }
            } catch {
                AppLog.warning(.webView, "帖子动作隐藏 WebView 预热失败: reason=\(reason), url=\(pageURL.absoluteString), error=\(error.localizedDescription)")
            }
        }
    }

    static func prepareIfNeeded(pageURL: URL, timeoutInterval: TimeInterval, reason: String) {
        Task {
            do {
                try await withPostActionHiddenWebViewLoader(
                    logMessage: "按需预热帖子动作隐藏 WebView: reason=\(reason), url=\(pageURL.absoluteString)"
                ) { loader in
                    try await loader.prepareAutomationPageIfNeeded(
                        pageURL: pageURL,
                        timeoutInterval: timeoutInterval,
                        reason: reason
                    )
                }
            } catch {
                AppLog.warning(.webView, "帖子动作隐藏 WebView 按需预热失败: reason=\(reason), url=\(pageURL.absoluteString), error=\(error.localizedDescription)")
            }
        }
    }

    static func refreshAfterSuccessfulAction(
        pageURL: URL,
        timeoutInterval: TimeInterval,
        actionName: String,
        succeeded: Bool
    ) {
        // 操作成功后不再额外并发重抓帖子页，避免与详情刷新请求重叠触发风控。
        _ = (pageURL, timeoutInterval, actionName, succeeded)
    }

    fileprivate static var lockAndChannel: (HiddenWebViewRequestLock, HiddenWebViewChannel) {
        (requestLock, channel)
    }
}

enum HiddenWebViewPageActionScheduler {
    private static let requestLock = HiddenWebViewRequestLock()
    private static let channel = HiddenWebViewChannel.isolated(UUID())

    @MainActor
    static func invalidatePreparedPage() {
        HiddenWebViewLoader.releaseLoader(for: channel)
    }

    static func isChallengeRejection(statusCode: Int?, reason: String, body: String?) -> Bool {
        if reason == "challenge" {
            return true
        }
        if statusCode == 403 || statusCode == 503 {
            return true
        }
        if statusCode == 500,
           let body,
           !ChallengeDetector.containsUsableNodeSeekHTML(body),
           ChallengeDetector.containsCloudflareChallengeHTML(body)
            || HTMLPayloadInspector.looksLikeHTMLPayload(Data(body.utf8)) {
            return true
        }
        return false
    }

    @MainActor
    static func runWithRecovery<Result>(
        actionName: String,
        referer: URL,
        shouldRecover: @MainActor (Result) -> Bool,
        attempt: @MainActor () async throws -> Result
    ) async throws -> Result {
        let initial = try await attempt()
        guard shouldRecover(initial) else {
            return initial
        }

        AppLog.warning(.webView, "\(actionName)命中安全检查，清理临时状态后静默重试")
        await resetChallengeStateBeforeRetry()
        let cleanRetry = try await attempt()
        guard shouldRecover(cleanRetry) else {
            return cleanRetry
        }

        AppLog.warning(.webView, "\(actionName)静默重试仍命中安全检查，触发交互式 Cloudflare 验证")
        let solved = await CloudflareChallengeCoordinator.shared.solveIfNeeded(for: referer)
        guard solved else {
            return cleanRetry
        }
        await resetChallengeStateBeforeRetry()
        return try await attempt()
    }

    @MainActor
    private static func resetChallengeStateBeforeRetry() async {
        CloudflareRoutingState.shared.markPrimaryHitCloudflare()
        await NodeSeekCookieSession().clearTransientChallengeCookies()
        HiddenWebViewPostActionPageScheduler.invalidatePreparedPage()
        HiddenWebViewPageActionScheduler.invalidatePreparedPage()
    }

    fileprivate static var lockAndChannel: (HiddenWebViewRequestLock, HiddenWebViewChannel) {
        (requestLock, channel)
    }
}

private struct HiddenWebViewPostActionSubmitter: Sendable {
    let timeoutInterval: TimeInterval

    func submit<Response: PostActionAutomationResult>(
        referer: URL,
        actionName: String,
        logMessage: String,
        operation: @MainActor @Sendable @escaping (HiddenWebViewLoader) async throws -> Response
    ) async throws -> Response {
        try await HiddenWebViewPageActionScheduler.runWithRecovery(
            actionName: actionName,
            referer: referer,
            shouldRecover: { response in
                HiddenWebViewPageActionScheduler.isChallengeRejection(
                    statusCode: response.statusCode,
                    reason: response.reason,
                    body: response.body
                )
            }
        ) {
            try await withPostActionHiddenWebViewLoader(logMessage: logMessage, operation: operation)
        }
    }
}

struct HiddenWebViewCommentSubmissionClient: Sendable {
    private let timeoutInterval: TimeInterval

    init(timeoutInterval: TimeInterval = 20) {
        self.timeoutInterval = timeoutInterval
    }

    func submitComment(postID: Int, content: String, referer: URL) async throws -> CommentAutomationResponse {
        let startedAt = Date()
        AppLog.info(.webView, "HiddenWebViewCommentSubmissionClient 收到评论提交: postID=\(postID), contentLength=\(content.count), timeout=\(Int(timeoutInterval))s")
        return try await HiddenWebViewPageActionScheduler.runWithRecovery(
            actionName: "评论提交(postID=\(postID))",
            referer: referer,
            shouldRecover: Self.shouldRecoverFromChallenge
        ) {
            try await submitCommentAttempt(postID: postID, content: content, referer: referer, startedAt: startedAt)
        }
    }

    private func submitCommentAttempt(
        postID: Int,
        content: String,
        referer: URL,
        startedAt: Date
    ) async throws -> CommentAutomationResponse {
        try await withPostActionHiddenWebViewLoader(
            logMessage: "准备通过隐藏 WebView 模拟评论提交: postID=\(postID), referer=\(referer.absoluteString)"
        ) { loader in
            AppLog.info(.webView, "HiddenWebViewCommentSubmissionClient 已拿到 loader，开始提交: postID=\(postID), elapsedMs=\(AppLog.elapsedMilliseconds(since: startedAt))")
            let response = try await loader.submitComment(
                pageURL: referer,
                content: content,
                timeoutInterval: timeoutInterval
            )
            AppLog.info(.webView, "HiddenWebViewCommentSubmissionClient 提交结束: postID=\(postID), ok=\(response.ok), reason=\(response.reason), elapsedMs=\(AppLog.elapsedMilliseconds(since: startedAt))")
            return response
        }
    }

    static func shouldRecoverFromChallenge(_ response: CommentAutomationResponse) -> Bool {
        HiddenWebViewPageActionScheduler.isChallengeRejection(
            statusCode: response.statusCode,
            reason: response.reason,
            body: response.body
        )
    }
}

struct HiddenWebViewPostCollectionClient: Sendable {
    private let timeoutInterval: TimeInterval
    private let actionSubmitter: HiddenWebViewPostActionSubmitter

    init(timeoutInterval: TimeInterval = 20) {
        self.timeoutInterval = timeoutInterval
        self.actionSubmitter = HiddenWebViewPostActionSubmitter(timeoutInterval: timeoutInterval)
    }

    func submitCollection(postID: Int, action: String, referer: URL) async throws -> PostCollectionAutomationResponse {
        try await actionSubmitter.submit(
            referer: referer,
            actionName: "收藏动作",
            logMessage: "准备通过隐藏 WebView 提交收藏动作: postID=\(postID), action=\(action), referer=\(referer.absoluteString)"
        ) { loader in
            try await loader.submitCollection(
                pageURL: referer,
                postID: postID,
                action: action,
                timeoutInterval: timeoutInterval
            )
        }
    }
}

struct HiddenWebViewCommentUpvoteClient: Sendable {
    private let timeoutInterval: TimeInterval
    private let actionSubmitter: HiddenWebViewPostActionSubmitter

    init(timeoutInterval: TimeInterval = 20) {
        self.timeoutInterval = timeoutInterval
        self.actionSubmitter = HiddenWebViewPostActionSubmitter(timeoutInterval: timeoutInterval)
    }

    func submitUpvote(commentID: Int, action: String, referer: URL) async throws -> CommentUpvoteAutomationResponse {
        try await actionSubmitter.submit(
            referer: referer,
            actionName: "评论点赞",
            logMessage: "准备通过隐藏 WebView 提交评论点赞: commentID=\(commentID), action=\(action), referer=\(referer.absoluteString)"
        ) { loader in
            try await loader.submitCommentUpvote(
                pageURL: referer,
                commentID: commentID,
                action: action,
                timeoutInterval: timeoutInterval
            )
        }
    }
}

struct HiddenWebViewPostUpvoteClient: Sendable {
    private let timeoutInterval: TimeInterval
    private let actionSubmitter: HiddenWebViewPostActionSubmitter

    init(timeoutInterval: TimeInterval = 20) {
        self.timeoutInterval = timeoutInterval
        self.actionSubmitter = HiddenWebViewPostActionSubmitter(timeoutInterval: timeoutInterval)
    }

    func submitUpvote(postID: Int, action: String, referer: URL) async throws -> PostUpvoteAutomationResponse {
        try await actionSubmitter.submit(
            referer: referer,
            actionName: "帖子点赞",
            logMessage: "准备通过隐藏 WebView 提交帖子点赞: postID=\(postID), action=\(action), referer=\(referer.absoluteString)"
        ) { loader in
            try await loader.submitPostUpvote(
                pageURL: referer,
                postID: postID,
                action: action,
                timeoutInterval: timeoutInterval
            )
        }
    }
}

struct HiddenWebViewCommentChickenLegClient: Sendable {
    private let timeoutInterval: TimeInterval
    private let actionSubmitter: HiddenWebViewPostActionSubmitter

    init(timeoutInterval: TimeInterval = 20) {
        self.timeoutInterval = timeoutInterval
        self.actionSubmitter = HiddenWebViewPostActionSubmitter(timeoutInterval: timeoutInterval)
    }

    func submitChickenLeg(commentID: Int, action: String, referer: URL) async throws -> CommentChickenLegAutomationResponse {
        try await actionSubmitter.submit(
            referer: referer,
            actionName: "评论鸡腿",
            logMessage: "准备通过隐藏 WebView 提交评论鸡腿: commentID=\(commentID), action=\(action), referer=\(referer.absoluteString)"
        ) { loader in
            try await loader.submitCommentChickenLeg(
                pageURL: referer,
                commentID: commentID,
                action: action,
                timeoutInterval: timeoutInterval
            )
        }
    }
}

struct HiddenWebViewPostChickenLegClient: Sendable {
    private let timeoutInterval: TimeInterval
    private let actionSubmitter: HiddenWebViewPostActionSubmitter

    init(timeoutInterval: TimeInterval = 20) {
        self.timeoutInterval = timeoutInterval
        self.actionSubmitter = HiddenWebViewPostActionSubmitter(timeoutInterval: timeoutInterval)
    }

    func submitChickenLeg(postID: Int, action: String, referer: URL) async throws -> PostChickenLegAutomationResponse {
        try await actionSubmitter.submit(
            referer: referer,
            actionName: "帖子鸡腿",
            logMessage: "准备通过隐藏 WebView 提交帖子鸡腿: postID=\(postID), action=\(action), referer=\(referer.absoluteString)"
        ) { loader in
            try await loader.submitPostChickenLeg(
                pageURL: referer,
                postID: postID,
                action: action,
                timeoutInterval: timeoutInterval
            )
        }
    }
}

struct HiddenWebViewCommentDislikeClient: Sendable {
    private let timeoutInterval: TimeInterval
    private let actionSubmitter: HiddenWebViewPostActionSubmitter

    init(timeoutInterval: TimeInterval = 20) {
        self.timeoutInterval = timeoutInterval
        self.actionSubmitter = HiddenWebViewPostActionSubmitter(timeoutInterval: timeoutInterval)
    }

    func submitDislike(commentID: Int, action: String, referer: URL) async throws -> CommentDislikeAutomationResponse {
        try await actionSubmitter.submit(
            referer: referer,
            actionName: "评论反对",
            logMessage: "准备通过隐藏 WebView 提交评论反对: commentID=\(commentID), action=\(action), referer=\(referer.absoluteString)"
        ) { loader in
            try await loader.submitCommentDislike(
                pageURL: referer,
                commentID: commentID,
                action: action,
                timeoutInterval: timeoutInterval
            )
        }
    }
}

struct HiddenWebViewPostDislikeClient: Sendable {
    private let timeoutInterval: TimeInterval
    private let actionSubmitter: HiddenWebViewPostActionSubmitter

    init(timeoutInterval: TimeInterval = 20) {
        self.timeoutInterval = timeoutInterval
        self.actionSubmitter = HiddenWebViewPostActionSubmitter(timeoutInterval: timeoutInterval)
    }

    func submitDislike(postID: Int, action: String, referer: URL) async throws -> PostDislikeAutomationResponse {
        try await actionSubmitter.submit(
            referer: referer,
            actionName: "帖子反对",
            logMessage: "准备通过隐藏 WebView 提交帖子反对: postID=\(postID), action=\(action), referer=\(referer.absoluteString)"
        ) { loader in
            try await loader.submitPostDislike(
                pageURL: referer,
                postID: postID,
                action: action,
                timeoutInterval: timeoutInterval
            )
        }
    }
}

@MainActor
func withHiddenWebViewPageActionScriptWithRecovery(
    actionName: String,
    referer: URL,
    logMessage: String,
    operation: @MainActor (HiddenWebViewLoader) async throws -> [String: Any]
) async throws -> [String: Any] {
    try await HiddenWebViewPageActionScheduler.runWithRecovery(
        actionName: actionName,
        referer: referer,
        shouldRecover: { object in
            HiddenWebViewPageActionScheduler.isChallengeRejection(
                statusCode: (object["statusCode"] as? NSNumber)?.intValue ?? object["statusCode"] as? Int,
                reason: object["reason"] as? String ?? "",
                body: object["body"] as? String
            )
        }
    ) {
        try await withHiddenWebViewPageActionLoader(logMessage: logMessage, operation: operation)
    }
}

func withHiddenWebViewPageActionLoader<T>(
    logMessage: String,
    operation: @MainActor (HiddenWebViewLoader) async throws -> T
) async throws -> T {
    let startedAt = Date()
    let (requestLock, channel) = HiddenWebViewPageActionScheduler.lockAndChannel
    AppLog.info(.webView, "隐藏 WebView 页面动作请求锁等待开始")
    try await requestLock.acquire()
    AppLog.info(.webView, "隐藏 WebView 页面动作请求锁获取成功: waitMs=\(AppLog.elapsedMilliseconds(since: startedAt))")
    do {
        try Task.checkCancellation()
        AppLog.info(.webView, logMessage)
        let loader = await MainActor.run {
            HiddenWebViewLoader.loader(for: channel)
        }
        let result = try await operation(loader)
        await requestLock.release()
        AppLog.info(.webView, "隐藏 WebView 页面动作请求锁已释放: totalMs=\(AppLog.elapsedMilliseconds(since: startedAt))")
        return result
    } catch {
        await requestLock.release()
        AppLog.error(.webView, "隐藏 WebView 页面动作请求锁异常释放: error=\(error.localizedDescription), totalMs=\(AppLog.elapsedMilliseconds(since: startedAt))")
        throw error
    }
}

private func withPostActionHiddenWebViewLoader<T>(
    logMessage: String,
    operation: @MainActor (HiddenWebViewLoader) async throws -> T
) async throws -> T {
    let startedAt = Date()
    let (requestLock, channel) = HiddenWebViewPostActionPageScheduler.lockAndChannel
    AppLog.info(.webView, "帖子动作隐藏 WebView 请求锁等待开始")
    try await requestLock.acquire()
    AppLog.info(.webView, "帖子动作隐藏 WebView 请求锁获取成功: waitMs=\(AppLog.elapsedMilliseconds(since: startedAt))")
    do {
        try Task.checkCancellation()
        AppLog.info(.webView, logMessage)
        let loader = await MainActor.run {
            HiddenWebViewLoader.loader(for: channel)
        }
        let result = try await operation(loader)
        await requestLock.release()
        AppLog.info(.webView, "帖子动作隐藏 WebView 请求锁已释放: totalMs=\(AppLog.elapsedMilliseconds(since: startedAt))")
        return result
    } catch {
        await requestLock.release()
        AppLog.error(.webView, "帖子动作隐藏 WebView 请求锁异常释放: error=\(error.localizedDescription), totalMs=\(AppLog.elapsedMilliseconds(since: startedAt))")
        throw error
    }
}
