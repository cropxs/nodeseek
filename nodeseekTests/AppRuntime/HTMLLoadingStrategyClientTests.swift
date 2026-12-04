//
//  HTMLLoadingStrategyClientTests.swift
//  nodeseekTests
//

import Foundation
import Testing
import UIKit
@testable import nodeseek

@MainActor
struct HTMLLoadingStrategyClientTests {
    @Test func factoryUsesConfiguredLegacyWebViewStrategy() {
        HTMLLoadingStrategyConfig.listAndDetailStrategy = .legacyWebView
        defer {
            HTMLLoadingStrategyConfig.listAndDetailStrategy = .httpWithWebViewFallback
        }

        let client = HTMLLoadingStrategyFactory.makeDefaultClient()

        #expect(client is HiddenWebViewHTMLClient)
    }

    @Test func httpWithFallbackReturnsPrimaryResponseWhenHTTPIsUsable() async throws {
        let url = URL(string: "https://www.nodeseek.com/page-1")!
        let events = StrategyEventRecorder()
        let primary = QueueHTMLClient(
            responses: [
                HTMLResponse(
                    statusCode: 200,
                    headers: [:],
                    finalURL: url,
                    html: try FixtureLoader.html(named: "post-list-basic")
                )
            ],
            label: "primary",
            events: events
        )
        let fallback = QueueHTMLClient(
            responses: [
                HTMLResponse(statusCode: 200, headers: [:], finalURL: url, html: "")
            ],
            label: "fallback",
            events: events
        )
        let client = WebViewFallbackHTMLClient(
            primaryClient: primary,
            fallbackClient: fallback,
            cookieSession: StrategySpyCookieSession(events: events)
        )

        let response = try await client.get(url)

        #expect(response.statusCode == 200)
        #expect(response.html.contains("测试帖子"))
        #expect(await events.recordedEvents() == ["prepare-http", "primary.get"])
    }

    @Test func httpWithFallbackReturnsWebViewResponseDirectlyWhenHTTPHitsCloudflare() async throws {
        let url = URL(string: "https://www.nodeseek.com/page-1")!
        let events = StrategyEventRecorder()
        let primary = QueueHTMLClient(
            responses: [
                HTMLResponse(
                    statusCode: 403,
                    headers: ["cf-mitigated": "challenge"],
                    finalURL: url,
                    html: try FixtureLoader.html(named: "cloudflare-challenge")
                )
            ],
            label: "primary",
            events: events
        )
        let fallback = QueueHTMLClient(
            responses: [
                HTMLResponse(
                    statusCode: 200,
                    headers: [:],
                    finalURL: url,
                    html: try FixtureLoader.html(named: "post-list-basic")
                )
            ],
            label: "fallback",
            events: events
        )
        let routingState = CloudflareRoutingState()
        let client = WebViewFallbackHTMLClient(
            primaryClient: primary,
            fallbackClient: fallback,
            cookieSession: StrategySpyCookieSession(events: events),
            routingState: routingState,
            challengeSolver: { _ in false }
        )

        let response = try await client.get(url)

        #expect(response.statusCode == 200)
        #expect(response.html.contains("测试帖子"))
        #expect(routingState.shouldPreferWebView() == true)
        #expect(await events.recordedEvents() == [
            "prepare-http",
            "primary.get",
            "fallback.get",
            "prepare-http"
        ])
    }

    @Test func httpWithFallbackDoesNotUseWebViewForLoginRequired() async throws {
        let url = URL(string: "https://www.nodeseek.com/post-704286-1")!
        let events = StrategyEventRecorder()
        let primary = QueueHTMLClient(
            responses: [
                HTMLResponse(
                    statusCode: 404,
                    headers: [:],
                    finalURL: url,
                    html: try FixtureLoader.html(named: "post-login-required")
                )
            ],
            label: "primary",
            events: events
        )
        let fallback = QueueHTMLClient(
            responses: [
                HTMLResponse(statusCode: 200, headers: [:], finalURL: url, html: "")
            ],
            label: "fallback",
            events: events
        )
        let client = WebViewFallbackHTMLClient(
            primaryClient: primary,
            fallbackClient: fallback,
            cookieSession: StrategySpyCookieSession(events: events)
        )

        let response = try await client.get(url)

        #expect(ChallengeDetector().detect(response: response) == .loginRequired(url))
        #expect(await events.recordedEvents() == ["prepare-http", "primary.get"])
    }

    @Test func httpWithFallbackReturnsOriginalChallengeWhenWebViewFallbackThrows() async throws {
        let url = URL(string: "https://www.nodeseek.com/page-1")!
        let events = StrategyEventRecorder()
        let originalChallenge = HTMLResponse(
            statusCode: 403,
            headers: ["cf-mitigated": "challenge"],
            finalURL: url,
            html: try FixtureLoader.html(named: "cloudflare-challenge")
        )
        let primary = QueueHTMLClient(
            responses: [originalChallenge],
            label: "primary",
            events: events
        )
        let fallback = ThrowingHTMLClient(label: "fallback", events: events)
        let client = WebViewFallbackHTMLClient(
            primaryClient: primary,
            fallbackClient: fallback,
            cookieSession: StrategySpyCookieSession(events: events),
            challengeSolver: { _ in false }
        )

        let response = try await client.get(url)

        #expect(response.statusCode == 403)
        #expect(ChallengeDetector().detect(response: response) == .cloudflare(url))
        #expect(await events.recordedEvents() == ["prepare-http", "primary.get", "fallback.get"])
    }

    @Test func httpWithFallbackSolvesInteractiveChallengeAndRetriesWebViewWhenFallbackStillBlocked() async throws {
        let url = URL(string: "https://www.nodeseek.com/page-1")!
        let events = StrategyEventRecorder()
        let primary = QueueHTMLClient(
            responses: [
                HTMLResponse(
                    statusCode: 403,
                    headers: ["cf-mitigated": "challenge"],
                    finalURL: url,
                    html: try FixtureLoader.html(named: "cloudflare-challenge")
                )
            ],
            label: "primary",
            events: events
        )
        let fallback = QueueHTMLClient(
            responses: [
                HTMLResponse(
                    statusCode: 403,
                    headers: ["cf-mitigated": "challenge"],
                    finalURL: url,
                    html: try FixtureLoader.html(named: "cloudflare-challenge")
                ),
                HTMLResponse(
                    statusCode: 200,
                    headers: [:],
                    finalURL: url,
                    html: try FixtureLoader.html(named: "page-1")
                )
            ],
            label: "fallback",
            events: events
        )
        var solverCalls = 0
        let client = WebViewFallbackHTMLClient(
            primaryClient: primary,
            fallbackClient: fallback,
            cookieSession: StrategySpyCookieSession(events: events),
            challengeSolver: { _ in
                solverCalls += 1
                return true
            }
        )

        let response = try await client.get(url)

        #expect(solverCalls == 1)
        #expect(response.statusCode == 200)
        #expect(ChallengeDetector().detect(response: response) == nil)
        #expect(await events.recordedEvents() == [
            "prepare-http",
            "primary.get",
            "fallback.get",
            "prepare-http",
            "prepare-http",
            "fallback.get",
            "prepare-http"
        ])
    }

    @Test func httpWithFallbackFallsBackToWebViewWhenPrimaryHTTPThrowsError() async throws {
        let url = URL(string: "https://www.nodeseek.com/post-999-1")!
        let events = StrategyEventRecorder()
        let primary = ThrowingHTMLClient(label: "primary", events: events)
        let fallback = QueueHTMLClient(
            responses: [
                HTMLResponse(
                    statusCode: 200,
                    headers: [:],
                    finalURL: url,
                    html: try FixtureLoader.html(named: "post-list-basic")
                )
            ],
            label: "fallback",
            events: events
        )
        let client = WebViewFallbackHTMLClient(
            primaryClient: primary,
            fallbackClient: fallback,
            cookieSession: StrategySpyCookieSession(events: events),
            routingState: CloudflareRoutingState()
        )

        let response = try await client.get(url)

        #expect(response.statusCode == 200)
        #expect(response.html.contains("测试帖子"))
        #expect(await events.recordedEvents() == [
            "prepare-http",
            "primary.get",
            "fallback.get",
            "prepare-http"
        ])
    }

    @Test func hiddenWebViewLoaderIdentifiesWarningLoopsAndChallengePagesForCleanup() {
        let warningURL = URL(string: "https://warning.nodeseek.com/secure-check")!
        let postURL = URL(string: "https://www.nodeseek.com/post-1105943-1")!

        #expect(HiddenWebViewLoader.shouldResolveChallengeImmediately(
            statusCode: 500,
            url: postURL,
            html: "<html><title>安全检查中...</title></html>"
        ))
        #expect(HiddenWebViewLoader.shouldResolveChallengeImmediately(
            statusCode: 200,
            url: warningURL,
            html: "<html><title>安全检查中...</title></html>"
        ))
        #expect(HiddenWebViewLoader.shouldResolveChallengeImmediately(
            statusCode: 403,
            url: postURL,
            html: "<html><title>NodeSeek | security check</title></html>"
        ))
        #expect(HiddenWebViewLoader.shouldResolveChallengeImmediately(
            statusCode: 403,
            url: postURL,
            html: "<html><title>Just a moment...</title></html>"
        ) == false)

        #expect(HiddenWebViewLoader.shouldClearPageAfterResolve(HTMLResponse(
            statusCode: 200,
            headers: [:],
            finalURL: warningURL,
            html: "<html><body>ok</body></html>"
        )))
        #expect(HiddenWebViewLoader.shouldClearPageAfterResolve(HTMLResponse(
            statusCode: 403,
            headers: [:],
            finalURL: postURL,
            html: "<html><body>forbidden</body></html>"
        )))
        #expect(HiddenWebViewLoader.shouldClearPageAfterResolve(HTMLResponse(
            statusCode: 200,
            headers: [:],
            finalURL: postURL,
            html: "<html><body><div id='nsk-head'>ok</div></body></html>"
        )) == false)
        // 真实帖子/通知页面内嵌 Turnstile/cf_chl 脚本时，只要已有站内正文 DOM，绝不能误判成验证页并清空成 about:blank。
        #expect(HiddenWebViewLoader.shouldClearPageAfterResolve(HTMLResponse(
            statusCode: 200,
            headers: [:],
            finalURL: postURL,
            html: "<html><body><div id=\"nsk-body\"><div class=\"cf-turnstile\"></div><script>window.cf_chl=1;</script></div></body></html>"
        )) == false)
        #expect(HiddenWebViewLoader.shouldResolveChallengeImmediately(
            statusCode: 200,
            url: postURL,
            html: "<html><body><div id=\"nsk-body\">NodeSeek | security check</div></body></html>"
        ) == false)
    }

    @Test func commentSubmissionChallengeRecoveryTargetsDefinitiveBlocksOnly() {
        #expect(HiddenWebViewCommentSubmissionClient.shouldRecoverFromChallenge(
            CommentAutomationResponse(ok: false, statusCode: 403, reason: "server_error", body: "<title>NodeSeek | security check</title>")
        ))
        #expect(HiddenWebViewCommentSubmissionClient.shouldRecoverFromChallenge(
            CommentAutomationResponse(ok: false, statusCode: 503, reason: "challenge")
        ))
        #expect(HiddenWebViewCommentSubmissionClient.shouldRecoverFromChallenge(
            CommentAutomationResponse(ok: false, statusCode: 500, reason: "server_error", body: "<html><title>安全检查中...</title></html>")
        ))
        #expect(HiddenWebViewCommentSubmissionClient.shouldRecoverFromChallenge(
            CommentAutomationResponse(ok: false, statusCode: 200, reason: "submit_timeout")
        ) == false)
        #expect(HiddenWebViewCommentSubmissionClient.shouldRecoverFromChallenge(
            CommentAutomationResponse(ok: false, statusCode: nil, reason: "network_error")
        ) == false)
    }

    @Test func webRequestFingerprintAppliesConsistentSafariFetchHeaders() {
        let postURL = URL(string: "https://www.nodeseek.com/post-1-1")!
        var htmlRequest = URLRequest(url: postURL)
        WebRequestFingerprint.applyHTMLHeaders(to: &htmlRequest, includeReferer: true)
        #expect(htmlRequest.value(forHTTPHeaderField: "Upgrade-Insecure-Requests") == "1")
        #expect(htmlRequest.value(forHTTPHeaderField: "Sec-Fetch-Dest") == "document")
        #expect(htmlRequest.value(forHTTPHeaderField: "Sec-Fetch-Mode") == "navigate")
        #expect(htmlRequest.value(forHTTPHeaderField: "Sec-Fetch-Site") == "same-origin")

        var apiGet = URLRequest(url: URL(string: "https://www.nodeseek.com/api/notification/unread-count")!)
        apiGet.httpMethod = "GET"
        WebRequestFingerprint.applyJSONHeaders(to: &apiGet, referer: postURL)
        #expect(apiGet.value(forHTTPHeaderField: "Sec-Fetch-Dest") == "empty")
        #expect(apiGet.value(forHTTPHeaderField: "Sec-Fetch-Mode") == "cors")
        #expect(apiGet.value(forHTTPHeaderField: "Sec-Fetch-Site") == "same-origin")
        #expect(apiGet.value(forHTTPHeaderField: "Origin") == nil)

        var apiPost = URLRequest(url: URL(string: "https://www.nodeseek.com/api/notification/mark-viewed")!)
        apiPost.httpMethod = "POST"
        WebRequestFingerprint.applyJSONHeaders(to: &apiPost, referer: postURL)
        #expect(apiPost.value(forHTTPHeaderField: "Origin") == NodeSeekSite.baseURL.absoluteString)
    }
}

private actor StrategyEventRecorder {
    private var events: [String] = []

    func record(_ event: String) {
        events.append(event)
    }

    func recordedEvents() -> [String] {
        events
    }
}

@MainActor
private final class StrategySpyCookieSession: NodeSeekCookieSessionManaging {
    private let events: StrategyEventRecorder

    init(events: StrategyEventRecorder) {
        self.events = events
    }

    func prepareWebViewLoad(userInterfaceStyle: UIUserInterfaceStyle?) async {}

    func captureWebViewSession() async {}

    func prepareHTTPLoad() async {
        await events.record("prepare-http")
    }

    func prepareMediaRequest() async {}

    func clearLoginSession() async {}
}

private actor QueueHTMLClient: HTMLClient {
    private var responses: [HTMLResponse]
    private let label: String
    private let events: StrategyEventRecorder

    init(responses: [HTMLResponse], label: String, events: StrategyEventRecorder) {
        self.responses = responses
        self.label = label
        self.events = events
    }

    func get(_ url: URL) async throws -> HTMLResponse {
        await events.record("\(label).get")
        return responses.isEmpty
            ? HTMLResponse(statusCode: 500, headers: [:], finalURL: url, html: "")
            : responses.removeFirst()
    }

    func post(_ url: URL, formFields: [String: String]) async throws -> HTMLResponse {
        await events.record("\(label).post")
        return responses.isEmpty
            ? HTMLResponse(statusCode: 500, headers: [:], finalURL: url, html: "")
            : responses.removeFirst()
    }
}

private enum StrategyTestError: Error {
    case failed
}

private actor ThrowingHTMLClient: HTMLClient {
    private let label: String
    private let events: StrategyEventRecorder

    init(label: String, events: StrategyEventRecorder) {
        self.label = label
        self.events = events
    }

    func get(_ url: URL) async throws -> HTMLResponse {
        await events.record("\(label).get")
        throw StrategyTestError.failed
    }

    func post(_ url: URL, formFields: [String: String]) async throws -> HTMLResponse {
        await events.record("\(label).post")
        throw StrategyTestError.failed
    }
}
