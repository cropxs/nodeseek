//
//  HotListService.swift
//  nodeseek
//

import Foundation

/// App 内共用一份热榜缓存，从不同入口进入时不重复请求。
enum HotListService {
    static let shared = HotListRepository(settings: .shared, loader: load)

    /// 超时与原插件一致；第三方地址不带 NodeSeek Cookie，直接用独立会话。
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 8
        configuration.httpShouldSetCookies = false
        // 也不接收第三方的 Set-Cookie，避免写进 App 共享的 Cookie 存储
        configuration.httpCookieStorage = nil
        return URLSession(configuration: configuration)
    }()

    @Sendable
    private static func load(_ url: URL) async throws -> Data {
        let startedAt = Date()
        let diagnostics = NetworkDiagnosticRecorder.shared
        diagnostics.beginTrace(url: url, module: "热榜API", method: "GET")
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            if UserFacingError.isCancellation(error) == false {
                diagnostics.finishFailure(url: url, module: "热榜API", summary: NetworkDiagnosticRecorder.errorDescription(error))
            }
            throw error
        }
        guard let http = response as? HTTPURLResponse else {
            diagnostics.finishFailure(url: url, module: "热榜API", summary: "非 HTTP 响应")
            throw URLError(.badServerResponse)
        }
        let elapsedMs = AppLog.elapsedMilliseconds(since: startedAt)
        if (200..<300).contains(http.statusCode) == false {
            let summary = NetworkDiagnosticRecorder.httpResponseSummary(http, bodyData: data, elapsedMs: elapsedMs)
            diagnostics.finishFailure(url: url, module: "热榜API", summary: summary)
            throw URLError(.badServerResponse)
        }
        diagnostics.finishSuccess(url: url, module: "热榜API", summary: "status=\(http.statusCode), bytes=\(data.count), \(elapsedMs)ms")
        return data
    }
}
