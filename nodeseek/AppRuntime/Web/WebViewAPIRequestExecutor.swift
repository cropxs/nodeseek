//
//  WebViewAPIRequestExecutor.swift
//  nodeseek
//
//  Created by Codex on 2026/12/4.
//

import Foundation

/// 为原生 JSON API 客户端提供透明的 WebView 同源 `fetch` 回退：
/// 当 `URLSession` 因 TLS 指纹或 `cf_clearance` 过期命中 Cloudflare 时，
/// 复用隐藏 WebView（或触发一次前台安全验证）完成同源请求。
@MainActor
enum WebViewAPIRequestExecutor {
    struct RequestError: LocalizedError {
        let reason: String
        let detail: String
        let path: String

        var errorDescription: String? {
            if detail.isEmpty {
                return "WebView 接口请求失败 (\(reason))"
            }
            return "WebView 接口请求失败 (\(reason): \(detail))"
        }
    }

    static func needsWebViewFallback(data: Data, response: HTTPURLResponse) -> Bool {
        if response.statusCode == 403 || response.statusCode == 429 || response.statusCode == 503 || (520...530).contains(response.statusCode) {
            return true
        }
        let headers = response.allHeaderFields.reduce(into: [String: String]()) { result, item in
            result[String(describing: item.key)] = String(describing: item.value)
        }
        let html = String(data: data, encoding: .utf8) ?? ""
        let payload = HTMLResponse(
            statusCode: response.statusCode,
            headers: headers,
            finalURL: response.url ?? NodeSeekSite.baseURL,
            html: html
        )
        switch ChallengeDetector().detect(response: payload) {
        case .cloudflare, .blocked:
            return true
        default:
            return HTMLPayloadInspector.looksLikeHTMLPayload(data)
        }
    }

    static func execute(
        _ request: URLRequest,
        timeoutInterval: TimeInterval = 20,
        allowInteractiveChallenge: Bool = true
    ) async throws -> (Int, Data) {
        guard let url = request.url else {
            throw URLError(.badURL)
        }

        let initial = try await runFetchInWebView(request: request, url: url, timeoutInterval: timeoutInterval)
        if shouldAttemptInteractiveChallenge(statusCode: initial.statusCode, data: initial.data) {
            let method = request.httpMethod ?? "GET"
            NetworkDiagnosticRecorder.shared.appendStep(
                url: url,
                method: method,
                detail: "WebView fetch 命中安全检查 status=\(initial.statusCode), 先清理临时风控状态(fog/动作页)后静默重试"
            )
            await resetTransientChallengeState()
            let cleanRetry = try await runFetchInWebView(request: request, url: url, timeoutInterval: timeoutInterval)
            if !shouldAttemptInteractiveChallenge(statusCode: cleanRetry.statusCode, data: cleanRetry.data) {
                NetworkDiagnosticRecorder.shared.appendStep(
                    url: url,
                    method: method,
                    detail: "清理风控状态后静默重试成功 status=\(cleanRetry.statusCode)"
                )
                await NodeSeekCookieSession().captureWebViewSession()
                return (cleanRetry.statusCode, cleanRetry.data)
            }

            guard allowInteractiveChallenge else {
                return (cleanRetry.statusCode, cleanRetry.data)
            }

            NetworkDiagnosticRecorder.shared.appendStep(
                url: url,
                method: method,
                detail: "静默重试仍命中验证 status=\(cleanRetry.statusCode), 触发交互式 CF"
            )
            let solved = await CloudflareChallengeCoordinator.shared.solveIfNeeded(for: NodeSeekSite.baseURL)
            NetworkDiagnosticRecorder.shared.appendStep(
                url: url,
                method: method,
                detail: "交互式 CF 验证结果 solved=\(solved)"
            )
            if solved {
                await NodeSeekCookieSession().clearTransientChallengeCookies()
                HiddenWebViewPageActionScheduler.invalidatePreparedPage()
                HiddenWebViewPostActionPageScheduler.invalidatePreparedPage()
                CloudflareRoutingState.shared.markPrimaryHitCloudflare()
                let retried = try await runFetchInWebView(request: request, url: url, timeoutInterval: timeoutInterval)
                await NodeSeekCookieSession().captureWebViewSession()
                return (retried.statusCode, retried.data)
            }
            return (cleanRetry.statusCode, cleanRetry.data)
        }
        await NodeSeekCookieSession().captureWebViewSession()
        return (initial.statusCode, initial.data)
    }

    private static func resetTransientChallengeState() async {
        await NodeSeekCookieSession().clearTransientChallengeCookies()
        HiddenWebViewPageActionScheduler.invalidatePreparedPage()
        HiddenWebViewPostActionPageScheduler.invalidatePreparedPage()
        CloudflareRoutingState.shared.reset()
    }

    private static func runFetchInWebView(
        request: URLRequest,
        url: URL,
        timeoutInterval: TimeInterval
    ) async throws -> (statusCode: Int, data: Data) {
        let method = (request.httpMethod ?? "GET").uppercased()
        let hasBody = request.httpBody != nil
        var headers: [String: String] = [:]
        if hasBody, let contentType = request.value(forHTTPHeaderField: "Content-Type") {
            headers["Content-Type"] = contentType
        }
        if let accept = request.value(forHTTPHeaderField: "Accept") {
            headers["Accept"] = accept
        }
        let bodyString = request.httpBody.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        let arguments: [String: Any] = [
            "url": url.absoluteString,
            "method": method,
            "headers": headers,
            "body": bodyString,
            "hasBody": hasBody
        ]

        let startedAt = Date()
        let result = try await withHiddenWebViewPageActionLoader(
            logMessage: "API 请求回退 WebView fetch: \(method) \(url.path)"
        ) { loader in
            try await loader.runPageAutomationScript(
                pageURL: NodeSeekSite.baseURL,
                source: fetchScriptSource,
                arguments: arguments,
                timeoutInterval: timeoutInterval,
                actionName: "API请求(\(url.path))",
                reusesSameOriginPage: true
            )
        }
        let elapsedMs = AppLog.elapsedMilliseconds(since: startedAt)

        if result["reason"] as? String == "challenge" {
            let statusCode = (result["statusCode"] as? NSNumber)?.intValue ?? 403
            let message = (result["message"] as? String) ?? ""
            NetworkDiagnosticRecorder.shared.appendStep(
                url: url,
                method: method,
                detail: "WebView fetch 宿主页命中挑战 status=\(statusCode), \(elapsedMs)ms"
            )
            return (statusCode, Data(message.utf8))
        }

        let statusCode = (result["statusCode"] as? NSNumber)?.intValue ?? 0
        let body = result["body"] as? String ?? ""
        guard statusCode > 0 else {
            let reason = result["reason"] as? String ?? "unknown"
            let message = result["message"] as? String ?? ""
            NetworkDiagnosticRecorder.shared.appendStep(
                url: url,
                method: method,
                detail: "WebView fetch 异常 reason=\(reason), msg=\(message), \(elapsedMs)ms"
            )
            throw RequestError(reason: reason, detail: message, path: url.path)
        }
        NetworkDiagnosticRecorder.shared.appendStep(
            url: url,
            method: method,
            detail: "WebView fetch status=\(statusCode), bytes=\(body.utf8.count), \(elapsedMs)ms"
        )
        return (statusCode, Data(body.utf8))
    }

    private static func shouldAttemptInteractiveChallenge(statusCode: Int, data: Data) -> Bool {
        if statusCode == 403 || statusCode == 503 {
            return true
        }
        if statusCode == 500 && HTMLPayloadInspector.looksLikeHTMLPayload(data) {
            return true
        }
        return HTMLPayloadInspector.containsCloudflareChallenge(data)
    }

    private static let fetchScriptSource = """
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), Math.max(5000, Number(timeoutMs) || 20000));
    try {
      const options = {
        method: method || 'GET',
        credentials: 'include',
        headers: headers || {},
        signal: controller.signal
      };
      if (hasBody) {
        options.body = body || '';
      }
      const response = await fetch(url, options);
      const text = await response.text();
      return {
        ok: response.ok,
        statusCode: response.status,
        body: text
      };
    } catch (error) {
      return {
        ok: false,
        statusCode: 0,
        body: '',
        reason: error && error.name === 'AbortError' ? 'timeout' : 'fetch_error',
        message: String(error || '')
      };
    } finally {
      clearTimeout(timer);
    }
    """
}
