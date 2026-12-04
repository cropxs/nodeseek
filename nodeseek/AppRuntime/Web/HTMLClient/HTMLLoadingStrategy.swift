//
//  HTMLLoadingStrategy.swift
//  nodeseek
//

import Foundation

enum HTMLLoadingStrategy: Sendable {
    case legacyWebView
    case httpWithWebViewFallback
}

@MainActor
enum HTMLLoadingStrategyConfig {
    static var listAndDetailStrategy: HTMLLoadingStrategy = .httpWithWebViewFallback
}

@MainActor
final class CloudflareRoutingState {
    static let shared = CloudflareRoutingState()

    private var preferWebViewUntil: Date?
    private let webViewPreferenceDuration: TimeInterval

    init(webViewPreferenceDuration: TimeInterval = 180) {
        self.webViewPreferenceDuration = webViewPreferenceDuration
    }

    func shouldPreferWebView(now: Date = Date()) -> Bool {
        guard let preferWebViewUntil else { return false }
        if now < preferWebViewUntil {
            return true
        }
        self.preferWebViewUntil = nil
        return false
    }

    func markPrimaryHitCloudflare(now: Date = Date()) {
        preferWebViewUntil = now.addingTimeInterval(webViewPreferenceDuration)
    }

    func reset() {
        preferWebViewUntil = nil
    }
}

@MainActor
enum HTMLLoadingStrategyFactory {
    static func makeDefaultClient() -> any HTMLClient {
        makeClient(strategy: HTMLLoadingStrategyConfig.listAndDetailStrategy)
    }

    static func makeClient(strategy: HTMLLoadingStrategy) -> any HTMLClient {
        switch strategy {
        case .legacyWebView:
            AppLog.info(.service, "HTML加载策略=legacyWebView")
            return HiddenWebViewHTMLClient()
        case .httpWithWebViewFallback:
            AppLog.info(.service, "HTML加载策略=httpWithWebViewFallback")
            return WebViewFallbackHTMLClient(
                primaryClient: HTTPHTMLClient(),
                fallbackClient: HiddenWebViewHTMLClient(defaultGetCachePolicy: .reloadIgnoringLocalCacheData),
                cookieSession: NodeSeekCookieSession(),
                routingState: .shared
            )
        }
    }
}

@MainActor
struct WebViewFallbackHTMLClient: HTMLClient {
    private let primaryClient: any HTMLClient
    private let fallbackClient: any HTMLClient
    private let cookieSession: NodeSeekCookieSessionManaging?
    private let challengeDetector: ChallengeDetector
    private let routingState: CloudflareRoutingState
    private let challengeSolver: @MainActor (URL) async -> Bool

    init(
        primaryClient: any HTMLClient,
        fallbackClient: any HTMLClient,
        cookieSession: NodeSeekCookieSessionManaging?,
        challengeDetector: ChallengeDetector? = nil,
        routingState: CloudflareRoutingState? = nil,
        challengeSolver: (@MainActor (URL) async -> Bool)? = nil
    ) {
        self.primaryClient = primaryClient
        self.fallbackClient = fallbackClient
        self.cookieSession = cookieSession
        self.challengeDetector = challengeDetector ?? ChallengeDetector()
        self.routingState = routingState ?? CloudflareRoutingState()
        self.challengeSolver = challengeSolver ?? { url in
            await CloudflareChallengeCoordinator.shared.solveIfNeeded(for: url)
        }
    }

    @MainActor
    func get(_ url: URL) async throws -> HTMLResponse {
        let diagnostics = NetworkDiagnosticRecorder.shared
        diagnostics.beginTrace(url: url, module: "HTML页面", method: "GET")

        if routingState.shouldPreferWebView() {
            AppLog.info(.service, "近期 HTTP 命中过 Cloudflare，直接走 WebView 加载 url=\(url.absoluteString)")
            diagnostics.appendStep(url: url, detail: "routingState=preferWebView, 跳过HTTP直连")
            return try await loadViaWebViewWithInteractiveFallback(url: url, primaryResponse: nil, primaryError: nil)
        }

        await prepareCookiesForHTTPLoad(reason: "primary-before-get", url: url)
        let cookieSummary = NetworkDiagnosticRecorder.cookieDiagnosticSummary(for: url)
        diagnostics.appendStep(url: url, detail: "HTTP GET 开始 \(cookieSummary)")
        AppLog.info(.service, "HTTP优先加载开始 method=GET url=\(url.absoluteString)")

        let startedAt = Date()
        do {
            let primaryResponse = try await primaryClient.get(url)
            let primaryChallenge = await detectChallenge(in: primaryResponse)
            log(response: primaryResponse, phase: "primary", challenge: primaryChallenge)
            diagnostics.appendStep(
                url: url,
                detail: Self.httpStepSummary(response: primaryResponse, challenge: primaryChallenge, elapsedMs: AppLog.elapsedMilliseconds(since: startedAt))
            )

            guard shouldFallback(challenge: primaryChallenge) else {
                if (200..<300).contains(primaryResponse.statusCode) {
                    diagnostics.finishSuccess(url: url, module: "HTML页面", summary: "HTTP status=\(primaryResponse.statusCode)")
                } else {
                    diagnostics.finishFailure(url: url, module: "HTML页面", summary: "HTTP status=\(primaryResponse.statusCode), challenge=\(primaryChallenge?.logDescription ?? "none")")
                }
                return primaryResponse
            }

            return try await fallbackAndRetryGet(url: url, primaryResponse: primaryResponse, primaryChallenge: primaryChallenge)
        } catch {
            if UserFacingError.isCancellation(error) {
                throw error
            }
            let errorDetail = NetworkDiagnosticRecorder.errorDescription(error)
            AppLog.warning(.service, "HTTP请求异常，准备回退 WebView url=\(url.absoluteString), error=\(errorDetail)")
            diagnostics.appendStep(
                url: url,
                detail: "HTTP 异常 (\(AppLog.elapsedMilliseconds(since: startedAt))ms): \(errorDetail) -> 回退WebView"
            )
            return try await loadViaWebViewWithInteractiveFallback(url: url, primaryResponse: nil, primaryError: error)
        }
    }

    @MainActor
    func post(_ url: URL, formFields: [String: String]) async throws -> HTMLResponse {
        await prepareCookiesForHTTPLoad(reason: "primary-before-post", url: url)
        AppLog.info(.service, "HTTP优先加载开始 method=POST url=\(url.absoluteString)")
        let response = try await primaryClient.post(url, formFields: formFields)
        log(response: response, phase: "primary-post", challenge: await detectChallenge(in: response))
        return response
    }

    private func fallbackAndRetryGet(
        url: URL,
        primaryResponse: HTMLResponse,
        primaryChallenge: ChallengeKind?
    ) async throws -> HTMLResponse {
        if let challenge = primaryChallenge {
            AppLog.warning(.service, "HTTP命中验证，准备 WebView fallback: \(challenge.logDescription)")
        }
        return try await loadViaWebViewWithInteractiveFallback(url: url, primaryResponse: primaryResponse, primaryError: nil)
    }

    private func loadViaWebViewWithInteractiveFallback(
        url: URL,
        primaryResponse: HTMLResponse?,
        primaryError: Error?
    ) async throws -> HTMLResponse {
        let diagnostics = NetworkDiagnosticRecorder.shared
        let webStartedAt = Date()
        let fallbackResponse: HTMLResponse
        do {
            fallbackResponse = try await fallbackClient.get(url)
        } catch {
            if UserFacingError.isCancellation(error) {
                throw error
            }
            let webError = NetworkDiagnosticRecorder.errorDescription(error)
            diagnostics.appendStep(
                url: url,
                detail: "WebView fallback 失败 (\(AppLog.elapsedMilliseconds(since: webStartedAt))ms): \(webError)"
            )
            if let primaryResponse {
                AppLog.error(.service, "WebView fallback 失败，返回 HTTP 原始结果: \(error.localizedDescription)")
                diagnostics.finishFailure(url: url, module: "HTML页面", summary: "WebView失败(\(webError)), 保留HTTP status=\(primaryResponse.statusCode)")
                return primaryResponse
            }
            diagnostics.finishFailure(
                url: url,
                module: "HTML页面",
                summary: primaryError.map { "HTTP异常(\(NetworkDiagnosticRecorder.errorDescription($0))) + WebView失败(\(webError))" }
                    ?? "WebView失败(\(webError))"
            )
            throw error
        }
        let fallbackChallenge = await detectChallenge(in: fallbackResponse)
        log(response: fallbackResponse, phase: "webview-fallback", challenge: fallbackChallenge)
        diagnostics.appendStep(
            url: url,
            detail: "WebView 返回 status=\(fallbackResponse.statusCode), challenge=\(fallbackChallenge?.logDescription ?? "none"), \(NetworkDiagnosticRecorder.htmlDiagnosticSummary(fallbackResponse.html)), \(AppLog.elapsedMilliseconds(since: webStartedAt))ms"
        )
        await prepareCookiesForHTTPLoad(reason: "after-webview-fallback", url: url)

        if fallbackChallenge == nil {
            routingState.markPrimaryHitCloudflare()
            diagnostics.finishSuccess(url: url, module: "HTML页面", summary: "WebView status=\(fallbackResponse.statusCode)")
            return fallbackResponse
        }

        if shouldFallback(challenge: fallbackChallenge) {
            await cookieSession?.clearTransientChallengeCookies()
            diagnostics.appendStep(url: url, detail: "触发前台安全验证页 solveIfNeeded")
            let solved = await challengeSolver(url)
            diagnostics.appendStep(url: url, detail: "前台安全验证结果 solved=\(solved)")
            if solved {
                await prepareCookiesForHTTPLoad(reason: "after-interactive-cf", url: url)
                do {
                    let retried = try await fallbackClient.get(url)
                    let retriedChallenge = await detectChallenge(in: retried)
                    log(response: retried, phase: "webview-after-interactive-cf", challenge: retriedChallenge)
                    await prepareCookiesForHTTPLoad(reason: "after-interactive-cf-retry", url: url)
                    if let retriedChallenge {
                        routingState.reset()
                        diagnostics.finishFailure(url: url, module: "HTML页面", summary: "交互验证后仍命中 \(retriedChallenge.logDescription)")
                    } else {
                        routingState.markPrimaryHitCloudflare()
                        diagnostics.finishSuccess(url: url, module: "HTML页面", summary: "交互验证后WebView成功 status=\(retried.statusCode)")
                    }
                    return retried
                } catch {
                    routingState.reset()
                    diagnostics.appendStep(url: url, detail: "交互验证后重试失败: \(NetworkDiagnosticRecorder.errorDescription(error))")
                }
            }
        }

        routingState.reset()
        await cookieSession?.clearTransientChallengeCookies()
        diagnostics.finishFailure(
            url: url,
            module: "HTML页面",
            summary: "WebView 仍受限 status=\(fallbackResponse.statusCode), challenge=\(fallbackChallenge?.logDescription ?? "none")"
        )
        return fallbackResponse
    }

    private static func httpStepSummary(response: HTMLResponse, challenge: ChallengeKind?, elapsedMs: Int) -> String {
        let cfRay = response.headers.first { $0.key.caseInsensitiveCompare("cf-ray") == .orderedSame }?.value
        let cfMitigated = response.headers.first { $0.key.caseInsensitiveCompare("cf-mitigated") == .orderedSame }?.value
        let server = response.headers.first { $0.key.caseInsensitiveCompare("server") == .orderedSame }?.value
        var parts = [
            "HTTP status=\(response.statusCode)",
            "final=\(response.finalURL.absoluteString)",
            "challenge=\(challenge?.logDescription ?? "none")",
            "\(elapsedMs)ms"
        ]
        if let cfRay { parts.append("cf-ray=\(cfRay)") }
        if let cfMitigated { parts.append("cf-mitigated=\(cfMitigated)") }
        if let server { parts.append("server=\(server)") }
        if challenge != nil || (200..<300).contains(response.statusCode) == false {
            parts.append(NetworkDiagnosticRecorder.htmlDiagnosticSummary(response.html))
        } else {
            parts.append("len=\(response.html.utf8.count)")
        }
        return parts.joined(separator: ", ")
    }

    private func shouldFallback(challenge: ChallengeKind?) -> Bool {
        guard let challenge else {
            return false
        }

        switch challenge {
        case .cloudflare, .blocked:
            return true
        case .loginRequired, .unsupported:
            AppLog.info(.service, "HTTP命中非 fallback 验证，保持原结果: \(challenge.logDescription)")
            return false
        }
    }

    private func prepareCookiesForHTTPLoad(reason: String, url: URL) async {
        guard let cookieSession else { return }
        AppLog.info(.service, "准备 HTTP Cookie reason=\(reason) url=\(url.absoluteString)")
        await cookieSession.prepareHTTPLoad()
    }

    /// 检测要在整页 HTML 上做字符串查找，耗时几十毫秒；放在主线程会让滑动中的分页掉帧。
    private func detectChallenge(in response: HTMLResponse) async -> ChallengeKind? {
        let challengeDetector = challengeDetector
        return await Task.detached(priority: .userInitiated) {
            challengeDetector.detect(response: response)
        }.value
    }

    private func log(response: HTMLResponse, phase: String, challenge: ChallengeKind?) {
        let challengeDescription = challenge?.logDescription ?? "none"
        AppLog.info(
            .service,
            "HTML加载结果 phase=\(phase) status=\(response.statusCode) htmlLength=\(response.html.utf8.count) finalURL=\(response.finalURL.absoluteString) challenge=\(challengeDescription)"
        )
    }
}
