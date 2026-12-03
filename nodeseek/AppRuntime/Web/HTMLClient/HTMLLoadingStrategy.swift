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
                fallbackClient: HiddenWebViewHTMLClient(),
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
        if routingState.shouldPreferWebView() {
            AppLog.info(.service, "近期 HTTP 命中过 Cloudflare，直接走 WebView 加载 url=\(url.absoluteString)")
            return try await loadViaWebViewWithInteractiveFallback(url: url, primaryResponse: nil)
        }

        await prepareCookiesForHTTPLoad(reason: "primary-before-get", url: url)
        AppLog.info(.service, "HTTP优先加载开始 method=GET url=\(url.absoluteString)")
        let primaryResponse = try await primaryClient.get(url)
        let primaryChallenge = await detectChallenge(in: primaryResponse)
        log(response: primaryResponse, phase: "primary", challenge: primaryChallenge)

        guard shouldFallback(challenge: primaryChallenge) else {
            return primaryResponse
        }

        return try await fallbackAndRetryGet(url: url, primaryResponse: primaryResponse, primaryChallenge: primaryChallenge)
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
        return try await loadViaWebViewWithInteractiveFallback(url: url, primaryResponse: primaryResponse)
    }

    private func loadViaWebViewWithInteractiveFallback(
        url: URL,
        primaryResponse: HTMLResponse?
    ) async throws -> HTMLResponse {
        let fallbackResponse: HTMLResponse
        do {
            fallbackResponse = try await fallbackClient.get(url)
        } catch {
            if let primaryResponse {
                AppLog.error(.service, "WebView fallback 失败，返回 HTTP 原始结果: \(error.localizedDescription)")
                return primaryResponse
            }
            throw error
        }
        let fallbackChallenge = await detectChallenge(in: fallbackResponse)
        log(response: fallbackResponse, phase: "webview-fallback", challenge: fallbackChallenge)
        await prepareCookiesForHTTPLoad(reason: "after-webview-fallback", url: url)

        if fallbackChallenge == nil {
            routingState.markPrimaryHitCloudflare()
            return fallbackResponse
        }

        if shouldFallback(challenge: fallbackChallenge) {
            let solved = await challengeSolver(url)
            if solved {
                await prepareCookiesForHTTPLoad(reason: "after-interactive-cf", url: url)
                if let retried = try? await fallbackClient.get(url) {
                    let retriedChallenge = await detectChallenge(in: retried)
                    log(response: retried, phase: "webview-after-interactive-cf", challenge: retriedChallenge)
                    await prepareCookiesForHTTPLoad(reason: "after-interactive-cf-retry", url: url)
                    if retriedChallenge == nil {
                        routingState.markPrimaryHitCloudflare()
                    }
                    return retried
                }
            }
        }

        return fallbackResponse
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
