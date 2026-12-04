//
//  NodeSeekNotificationClient.swift
//  nodeseek
//
//  Created by Codex on 2026/6/8.
//

import Foundation

nonisolated protocol NodeSeekNotificationClientProtocol {
    func loadUnreadCount() async throws -> NodeSeekNotificationUnreadCount
    func loadAtMe() async throws -> [NodeSeekNotificationRecord]
    func loadReplies() async throws -> [NodeSeekNotificationRecord]
    func loadMessageConversations() async throws -> [NodeSeekMessageConversationRecord]
    func markViewed(ids: [Int], tab: NodeSeekNotificationTab) async throws
    func markAllViewed(tab: NodeSeekNotificationTab) async throws
}

@MainActor
final class NodeSeekNotificationClient: NodeSeekNotificationClientProtocol {
    private let session: URLSession
    private let baseURL: URL
    private let decoder = JSONDecoder()
    private let cookiePreparer: @Sendable () async -> Void
    private let markViewedSubmitter: NodeSeekNotificationMarkViewedSubmitting
    private let webFallback: (@MainActor (URLRequest) async throws -> (Int, Data))?

    init(
        session: URLSession = .shared,
        baseURL: URL = NodeSeekSite.baseURL,
        cookiePreparer: @escaping @Sendable () async -> Void = {
            await NodeSeekNotificationClient.prepareDefaultHTTPLoad()
        },
        markViewedSubmitter: NodeSeekNotificationMarkViewedSubmitting? = nil,
        webFallback: (@MainActor (URLRequest) async throws -> (Int, Data))? = { request in
            try await WebViewAPIRequestExecutor.execute(request)
        }
    ) {
        self.session = session
        self.baseURL = baseURL
        self.cookiePreparer = cookiePreparer
        self.markViewedSubmitter = markViewedSubmitter ?? WebViewNodeSeekNotificationMarkViewedSubmitter()
        self.webFallback = webFallback
    }

    @MainActor
    func loadUnreadCount() async throws -> NodeSeekNotificationUnreadCount {
        let request = makeRequest(
            path: "/api/notification/unread-count",
            referer: NodeSeekNotificationTab.atMe.webURL
        )
        let response = try await decode(UnreadCountResponse.self, from: request)
        guard response.success else {
            logBusinessFailure(for: request, message: nil)
            throw NodeSeekNotificationClientError.unsuccessfulResponse(nil)
        }
        let unreadCount = response.unreadCount
        AppLog.info(.service, "通知未读数 \(unreadCount.debugSummary)")
        return unreadCount
    }

    @MainActor
    func loadAtMe() async throws -> [NodeSeekNotificationRecord] {
        let request = makeRequest(
            path: "/api/notification/at-me/list",
            referer: NodeSeekNotificationTab.atMe.webURL
        )
        let response = try await decode(NotificationListResponse.self, from: request)
        guard response.success else {
            logBusinessFailure(for: request, message: response.message)
            throw NodeSeekNotificationClientError.unsuccessfulResponse(response.message)
        }
        return response.data
    }

    @MainActor
    func loadReplies() async throws -> [NodeSeekNotificationRecord] {
        let request = makeRequest(
            path: "/api/notification/reply-to-me/list",
            referer: NodeSeekNotificationTab.reply.webURL
        )
        let response = try await decode(NotificationListResponse.self, from: request)
        guard response.success else {
            logBusinessFailure(for: request, message: response.message)
            throw NodeSeekNotificationClientError.unsuccessfulResponse(response.message)
        }
        return response.data
    }

    @MainActor
    func loadMessageConversations() async throws -> [NodeSeekMessageConversationRecord] {
        let request = makeRequest(
            path: "/api/notification/message/list",
            referer: NodeSeekNotificationTab.message.webURL
        )
        let response = try await decode(MessageListResponse.self, from: request)
        guard response.success else {
            logBusinessFailure(for: request, message: response.message)
            throw NodeSeekNotificationClientError.unsuccessfulResponse(response.message)
        }
        return response.msgArray
    }

    @MainActor
    func markViewed(ids: [Int], tab: NodeSeekNotificationTab) async throws {
        let normalizedIDs = ids.filter { $0 > 0 }
        guard normalizedIDs.isEmpty == false else { return }

        let request = try NodeSeekNotificationMarkViewedRequest.single(ids: normalizedIDs, tab: tab)
        try await submitMarkViewed(request, referer: tab.webURL)
    }

    @MainActor
    func markAllViewed(tab: NodeSeekNotificationTab) async throws {
        let request = NodeSeekNotificationMarkViewedRequest.all(tab: tab)
        try await submitMarkViewed(request, referer: tab.webURL)
    }

    private func submitMarkViewed(
        _ request: NodeSeekNotificationMarkViewedRequest,
        referer: URL
    ) async throws {
        let operationID = UUID().uuidString
        let startedAt = Date()
        AppLog.info(.service, "通知已读操作开始 id=\(operationID), path=\(request.apiPath)")
        defer {
            AppLog.info(.service, "通知已读操作结束 id=\(operationID), elapsedMs=\(AppLog.elapsedMilliseconds(since: startedAt))")
        }
        do {
            try await markViewedSubmitter.submit(request, referer: referer)
            AppLog.info(.service, "通知已读 WebView 成功 id=\(operationID)")
        } catch {
            if UserFacingError.isCancellation(error) { throw error }
            let failure = error as NSError
            AppLog.error(.service, "通知已读 WebView 失败 id=\(operationID), domain=\(failure.domain), code=\(failure.code), error=\(error.localizedDescription)")
            if case HiddenWebViewHTMLClientError.timeout = error {
                throw NodeSeekNotificationClientError.unsuccessfulResponse("请求超时，请重试")
            }
            if let failure = error as? URLError, failure.code == .timedOut {
                throw NodeSeekNotificationClientError.unsuccessfulResponse("请求超时，请重试")
            }
            if let failure = error as? NodeSeekNotificationClientError { throw failure }
            throw NodeSeekNotificationClientError.unsuccessfulResponse(UserFacingError.message(for: error, fallback: "标记已读失败，请稍后重试。"))
        }
    }

    private func makeRequest(
        path: String,
        queryItems: [URLQueryItem]? = nil,
        referer: URL
    ) -> URLRequest {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        components?.path = path
        components?.queryItems = queryItems
        let url = components?.url ?? baseURL.appendingPathComponent(path)
        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 12
        )
        WebRequestFingerprint.applyJSONHeaders(to: &request, referer: referer)
        return request
    }

    private func decode<Response: Decodable>(_ type: Response.Type, from request: URLRequest) async throws -> Response {
        let startedAt = Date()
        let method = request.notificationLogMethod
        let target = request.notificationLogURL
        let traceURL = request.url ?? baseURL
        let diagnostics = NetworkDiagnosticRecorder.shared
        diagnostics.beginTrace(url: traceURL, module: "通知API", method: method)
        AppLog.info(.service, "通知接口请求开始 method=\(method), url=\(target)")

        await cookiePreparer()
        diagnostics.appendStep(
            url: traceURL,
            method: method,
            detail: "HTTP 开始 \(NetworkDiagnosticRecorder.cookieDiagnosticSummary(for: traceURL))"
        )

        var data: Data = Data()
        var statusCode = 0
        var urlResponse: URLResponse?
        var shouldFallbackToWebView = webFallback != nil && CloudflareRoutingState.shared.shouldPreferWebView()

        if shouldFallbackToWebView {
            diagnostics.appendStep(
                url: traceURL,
                method: method,
                detail: "routingState=preferWebView, 跳过HTTP直连"
            )
        } else {
            do {
                let (httpData, httpURLResponse) = try await session.data(for: request)
                data = httpData
                urlResponse = httpURLResponse
                if let httpResponse = httpURLResponse as? HTTPURLResponse {
                    statusCode = httpResponse.statusCode
                    let elapsedMs = AppLog.elapsedMilliseconds(since: startedAt)
                    let shouldFallback = WebViewAPIRequestExecutor.needsWebViewFallback(data: data, response: httpResponse)
                    let summary = NetworkDiagnosticRecorder.httpResponseSummary(
                        httpResponse,
                        bodyData: shouldFallback ? data : nil,
                        elapsedMs: elapsedMs
                    )
                    AppLog.info(.service, "通知接口响应元信息 path=\(request.url?.path ?? "nil"), \(summary)")
                    diagnostics.appendStep(
                        url: traceURL,
                        method: method,
                        detail: "HTTP \(summary), needFallback=\(shouldFallback)"
                    )
                    shouldFallbackToWebView = shouldFallback
                }
            } catch {
                if UserFacingError.isCancellation(error) {
                    throw error
                }
                let errorDetail = NetworkDiagnosticRecorder.errorDescription(error)
                AppLog.error(
                    .service,
                    "通知接口请求失败 method=\(method), url=\(target), error=\(error.localizedDescription), elapsedMs=\(AppLog.elapsedMilliseconds(since: startedAt))"
                )
                diagnostics.appendStep(
                    url: traceURL,
                    method: method,
                    detail: "HTTP 异常(\(AppLog.elapsedMilliseconds(since: startedAt))ms): \(errorDetail)"
                )
                guard webFallback != nil else {
                    diagnostics.finishFailure(url: traceURL, module: "通知API", method: method, summary: errorDetail)
                    throw error
                }
                shouldFallbackToWebView = true
            }
        }

        if shouldFallbackToWebView, let webFallback {
            AppLog.warning(.service, "通知接口触发 WebView fetch 回退: path=\(request.url?.path ?? "nil"), httpStatus=\(statusCode)")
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
                if UserFacingError.isCancellation(error) {
                    throw error
                }
                let fallbackError = NetworkDiagnosticRecorder.errorDescription(error)
                AppLog.error(.service, "通知接口 WebView 回退失败 path=\(request.url?.path ?? "nil"), error=\(fallbackError)")
                diagnostics.finishFailure(url: traceURL, module: "通知API", method: method, summary: "WebView回退失败: \(fallbackError)")
                throw error
            }
        }

        if statusCode > 0, (200..<300).contains(statusCode) == false {
            AppLog.warning(.service, "通知接口错误详情 path=\(request.url?.path ?? "nil"), \(NotificationErrorLogSummary.describe(data))")
            AppLog.warning(
                .service,
                "通知接口响应异常 method=\(method), url=\(target), status=\(statusCode), bytes=\(data.count), elapsedMs=\(AppLog.elapsedMilliseconds(since: startedAt))"
            )
            diagnostics.finishFailure(url: traceURL, module: "通知API", method: method, summary: "HTTP status=\(statusCode), \(NotificationErrorLogSummary.describe(data))")
            throw NodeSeekNotificationClientError.httpStatus(statusCode)
        }

        do {
            let decoded = try decoder.decode(Response.self, from: data)
            let status = statusCode > 0 ? String(statusCode) : httpStatusDescription(from: urlResponse)
            AppLog.info(
                .service,
                "通知接口响应成功 method=\(method), url=\(target), status=\(status), bytes=\(data.count), responseType=\(Response.self), elapsedMs=\(AppLog.elapsedMilliseconds(since: startedAt))"
            )
            diagnostics.finishSuccess(url: traceURL, module: "通知API", method: method, summary: "status=\(status), bytes=\(data.count)")
            return decoded
        } catch {
            let status = statusCode > 0 ? String(statusCode) : httpStatusDescription(from: urlResponse)
            let preview = NetworkDiagnosticRecorder.bodyPreview(from: data, maxLength: 200)
            AppLog.error(
                .service,
                "通知接口解析失败 method=\(method), url=\(target), status=\(status), bytes=\(data.count), responseType=\(Response.self), error=\(error.localizedDescription), preview=[\(preview)], elapsedMs=\(AppLog.elapsedMilliseconds(since: startedAt))"
            )
            diagnostics.finishFailure(url: traceURL, module: "通知API", method: method, summary: "JSON解析失败(status=\(status), bytes=\(data.count), body=[\(preview)]): \(error.localizedDescription)")
            throw NodeSeekNotificationClientError.invalidData
        }
    }

    private func logBusinessFailure(for request: URLRequest, message: String?) {
        let traceURL = request.url ?? baseURL
        let method = request.notificationLogMethod
        let detail = "业务失败 success=false, message=\(message ?? "nil")"
        AppLog.warning(
            .service,
            "通知接口业务失败 method=\(method), url=\(request.notificationLogURL), message=\(message ?? "nil")"
        )
        NetworkDiagnosticRecorder.shared.finishFailure(
            url: traceURL,
            module: "通知API",
            method: method,
            summary: detail
        )
    }

    private func httpStatusDescription(from response: URLResponse?) -> String {
        guard let httpResponse = response as? HTTPURLResponse else { return "nil" }
        return String(httpResponse.statusCode)
    }

    @MainActor
    private static func prepareDefaultHTTPLoad() async {
        await NodeSeekCookieSession().prepareHTTPLoad()
    }
}

enum NotificationErrorLogSummary {
    static func describe(_ data: Data) -> String {
        // 仅提取错误字段，避免把通知正文、嵌套对象或 HTML 写入日志。
        guard data.count <= 65_536,
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return "jsonObject=false"
        }
        let fields = ["code", "errorCode", "message", "msg", "error"].compactMap { key -> String? in
            guard let value = object[key] else { return nil }
            let text: String
            if let string = value as? String {
                text = string
            } else if let number = value as? NSNumber {
                text = number.stringValue
            } else {
                return nil
            }
            return "\(key)=\(redact(text))"
        }
        return "jsonObject=true, " + (fields.isEmpty ? "errorFields=none" : fields.joined(separator: ", "))
    }

    private static func redact(_ text: String) -> String {
        var result = text
        let patterns = [
            #"(?i)(bearer\s+)[^\s,;]+"#,
            #"(?i)(cookie|authorization|password|token|secret|session|api[_-]?key)\s*[:=]\s*[^\s,;]+"#,
            #"https?://[^\s]+"#,
            #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#,
            #"[A-Za-z0-9_+/=-]{24,}"#
        ]
        for pattern in patterns {
            result = result.replacingOccurrences(of: pattern, with: "[redacted]", options: .regularExpression)
        }
        result = result.components(separatedBy: .controlCharacters).joined(separator: " ")
        return String(result.prefix(240))
    }
}

private extension URLRequest {
    var notificationLogMethod: String {
        httpMethod ?? "GET"
    }

    var notificationLogURL: String {
        url?.absoluteString ?? "nil"
    }
}

enum NodeSeekNotificationClientError: LocalizedError, Equatable {
    case invalidData
    case httpStatus(Int)
    case unsuccessfulResponse(String?)

    var errorDescription: String? {
        switch self {
        case .invalidData:
            return "通知数据读取失败，请稍后刷新。"
        case .httpStatus(let status):
            switch status {
            case 401: return "登录状态已失效，请重新登录。"
            case 403: return "暂时无法访问通知，请在网页中确认访问状态。"
            case 429: return "操作过于频繁，请稍后再试。"
            case 500...599: return "通知服务暂时不可用，请稍后再试。"
            default: return "通知请求失败，请稍后重试。"
            }
        case .unsuccessfulResponse(let message):
            return (message?.isEmpty == false ? message : nil) ?? "通知操作失败，请稍后重试。"
        }
    }
}

private extension NodeSeekNotificationTab {
    nonisolated var markViewedPath: String {
        switch self {
        case .atMe:
            return "/api/notification/at-me/markViewed"
        case .reply:
            return "/api/notification/reply-to-me/markViewed"
        case .message:
            return "/api/notification/message/markViewed"
        }
    }
}

private struct NotificationListResponse: Decodable {
    let success: Bool
    let data: [NodeSeekNotificationRecord]
    let message: String?

    private enum CodingKeys: String, CodingKey {
        case success
        case data
        case message
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        success = try container.decode(Bool.self, forKey: .success)
        data = try container.decodeIfPresent([NodeSeekNotificationRecord].self, forKey: .data) ?? []
        message = try container.decodeIfPresent(String.self, forKey: .message)
    }
}

private struct MessageListResponse: Decodable {
    let success: Bool
    let msgArray: [NodeSeekMessageConversationRecord]
    let message: String?

    private enum CodingKeys: String, CodingKey {
        case success
        case msgArray
        case message
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        success = try container.decode(Bool.self, forKey: .success)
        msgArray = try container.decodeIfPresent([NodeSeekMessageConversationRecord].self, forKey: .msgArray) ?? []
        message = try container.decodeIfPresent(String.self, forKey: .message)
    }
}

private struct UnreadCountResponse: Decodable {
    let success: Bool
    let unreadCount: NodeSeekNotificationUnreadCount
}

extension NodeSeekNotificationUnreadCount: Decodable {
    private enum CodingKeys: String, CodingKey {
        case message
        case atMe
        case reply
        case all
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        message = try container.decodeIfPresent(Int.self, forKey: .message) ?? 0
        atMe = try container.decodeIfPresent(Int.self, forKey: .atMe) ?? 0
        reply = try container.decodeIfPresent(Int.self, forKey: .reply) ?? 0
        all = try container.decodeIfPresent(Int.self, forKey: .all) ?? message + atMe + reply
    }
}

nonisolated struct NodeSeekNotificationMarkViewedRequest: Equatable {
    let apiPath: String
    let bodyJSON: String?

    static func single(
        ids: [Int],
        tab: NodeSeekNotificationTab,
        encoder: JSONEncoder = JSONEncoder()
    ) throws -> NodeSeekNotificationMarkViewedRequest {
        let body: NotificationMarkBody
        switch tab {
        case .atMe:
            body = NotificationMarkBody(atMe: ids)
        case .reply:
            body = NotificationMarkBody(replys: ids)
        case .message:
            body = NotificationMarkBody(messages: ids)
        }
        let data = try encoder.encode(body)
        return NodeSeekNotificationMarkViewedRequest(
            apiPath: tab.markViewedPath,
            bodyJSON: String(data: data, encoding: .utf8)
        )
    }

    static func all(tab: NodeSeekNotificationTab) -> NodeSeekNotificationMarkViewedRequest {
        NodeSeekNotificationMarkViewedRequest(
            apiPath: "\(tab.markViewedPath)?all=true",
            bodyJSON: nil
        )
    }
}

nonisolated private struct NotificationMarkBody: Encodable {
    let atMe: [Int]?
    let replys: [Int]?
    let messages: [Int]?

    init(atMe: [Int]? = nil, replys: [Int]? = nil, messages: [Int]? = nil) {
        self.atMe = atMe
        self.replys = replys
        self.messages = messages
    }
}
