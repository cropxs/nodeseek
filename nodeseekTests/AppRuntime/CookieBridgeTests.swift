//
//  CookieBridgeTests.swift
//  nodeseekTests
//
//  Created by Codex on 2026/4/27.
//

import Foundation
import Testing
import UIKit
@testable import nodeseek

@MainActor
struct CookieBridgeTests {
    @Test func syncsNodeSeekCookiesFromWebViewToURLSession() async throws {
        let webStore = InMemoryWebCookieStore(cookies: [
            try makeCookie(name: "cf_clearance", value: "token", domain: ".nodeseek.com"),
            try makeCookie(name: "other", value: "ignored", domain: ".example.com")
        ])
        let urlStorage = HTTPCookieStorage.shared
        deleteTestCookies(from: urlStorage)
        let bridge = CookieBridge(webCookieStore: webStore, urlCookieStorage: urlStorage)

        await bridge.syncWebViewCookiesToURLSession()

        let cookies = urlStorage.cookies(for: URL(string: "https://www.nodeseek.com/")!) ?? []
        #expect(cookies.contains { $0.name == "cf_clearance" && $0.value == "token" })
        #expect(!cookies.contains { $0.name == "other" })
        deleteTestCookies(from: urlStorage)
    }

    @Test func syncsNodeSeekCookiesFromURLSessionToWebView() async throws {
        let webStore = InMemoryWebCookieStore()
        let urlStorage = HTTPCookieStorage.shared
        deleteTestCookies(from: urlStorage)
        let cookie = try makeCookie(name: "session", value: "abc", domain: ".nodeseek.com")
        urlStorage.setCookie(cookie)
        let bridge = CookieBridge(webCookieStore: webStore, urlCookieStorage: urlStorage)

        await bridge.syncURLSessionCookiesToWebView()

        #expect(webStore.cookies.contains { $0.name == "session" && $0.value == "abc" })
        deleteTestCookies(from: urlStorage)
    }

    @Test func clearsNodeSeekCookiesFromBothStores() async throws {
        let cookie = try makeCookie(name: "cf_clearance", value: "token", domain: ".nodeseek.com")
        let webStore = InMemoryWebCookieStore(cookies: [cookie])
        let urlStorage = HTTPCookieStorage.shared
        deleteTestCookies(from: urlStorage)
        urlStorage.setCookie(cookie)
        let bridge = CookieBridge(webCookieStore: webStore, urlCookieStorage: urlStorage)

        await bridge.clearSession()

        let cookies = urlStorage.cookies(for: URL(string: "https://www.nodeseek.com/")!) ?? []
        #expect(!cookies.contains { $0.name == "cf_clearance" })
        #expect(webStore.cookies.isEmpty)
    }

    @Test func defersDefaultWebCookieStoreCreationUntilSync() async throws {
        let webStore = InMemoryWebCookieStore(cookies: [
            try makeCookie(name: "cf_clearance", value: "token", domain: ".nodeseek.com")
        ])
        let urlStorage = HTTPCookieStorage.shared
        deleteTestCookies(from: urlStorage)
        var factoryCallCount = 0

        let bridge = CookieBridge(
            urlCookieStorage: urlStorage,
            makeDefaultWebCookieStore: {
                factoryCallCount += 1
                return webStore
            }
        )

        #expect(factoryCallCount == 0)

        await bridge.syncWebViewCookiesToURLSession()

        #expect(factoryCallCount == 1)
        let cookies = urlStorage.cookies(for: URL(string: "https://www.nodeseek.com/")!) ?? []
        #expect(cookies.contains { $0.name == "cf_clearance" && $0.value == "token" })
        deleteTestCookies(from: urlStorage)
    }

    @Test func cookieSessionPreparesHTTPLoadFromWebViewCookies() async throws {
        let webStore = InMemoryWebCookieStore(cookies: [
            try makeCookie(name: "cf_clearance", value: "token", domain: ".nodeseek.com")
        ])
        let urlStorage = try #require(URLSessionConfiguration.ephemeral.httpCookieStorage)
        let bridge = CookieBridge(webCookieStore: webStore, urlCookieStorage: urlStorage)
        let session = NodeSeekCookieSession(bridge: bridge, webCookieStore: webStore)

        await session.prepareHTTPLoad()

        let cookies = urlStorage.cookies(for: URL(string: "https://www.nodeseek.com/")!) ?? []
        #expect(cookies.contains { $0.name == "cf_clearance" && $0.value == "token" })
    }

    @Test func cookieSessionPreparesWebViewLoadFromURLSessionCookiesAndTheme() async throws {
        let webStore = InMemoryWebCookieStore()
        let urlStorage = try #require(URLSessionConfiguration.ephemeral.httpCookieStorage)
        let cookie = try makeCookie(name: "session", value: "abc", domain: ".nodeseek.com")
        urlStorage.setCookie(cookie)
        let bridge = CookieBridge(webCookieStore: webStore, urlCookieStorage: urlStorage)
        let session = NodeSeekCookieSession(bridge: bridge, webCookieStore: webStore)

        await session.prepareWebViewLoad(userInterfaceStyle: .dark)

        #expect(webStore.cookies.contains { $0.name == "session" && $0.value == "abc" })
        #expect(webStore.cookies.contains { $0.name == "colorscheme" && $0.value == "dark" })
    }

    @Test func importsCloudflareCookiesToBothStoresAndDoesNotOverwriteNewerWebKitCloudflareCookie() async throws {
        let freshCF = try makeCookie(name: "cf_clearance", value: "fresh-cf", domain: ".nodeseek.com")
        let staleCF = try makeCookie(name: "cf_clearance", value: "stale-cf", domain: ".nodeseek.com")
        let webStore = InMemoryWebCookieStore()
        let urlStorage = try #require(URLSessionConfiguration.ephemeral.httpCookieStorage)
        let bridge = CookieBridge(webCookieStore: webStore, urlCookieStorage: urlStorage)

        await bridge.importCloudflareCookies([freshCF])
        #expect(webStore.cookies.first(where: { $0.name == "cf_clearance" })?.value == "fresh-cf")
        #expect((urlStorage.cookies ?? []).first(where: { $0.name == "cf_clearance" })?.value == "fresh-cf")

        urlStorage.setCookie(staleCF)
        await bridge.syncURLSessionCookiesToWebView()
        #expect(webStore.cookies.first(where: { $0.name == "cf_clearance" })?.value == "fresh-cf")
    }

    @Test func clearTransientChallengeCookiesRemovesFogWithoutDroppingSessionOrClearance() async throws {
        let sessionCookie = try makeCookie(name: "session", value: "s1", domain: ".nodeseek.com")
        let clearanceCookie = try makeCookie(name: "cf_clearance", value: "cf1", domain: ".nodeseek.com")
        let fogCookie = try makeCookie(name: "fog", value: "taint", domain: ".nodeseek.com")
        let webStore = InMemoryWebCookieStore(cookies: [sessionCookie, clearanceCookie, fogCookie])
        let urlStorage = try #require(URLSessionConfiguration.ephemeral.httpCookieStorage)
        urlStorage.setCookie(sessionCookie)
        urlStorage.setCookie(clearanceCookie)
        urlStorage.setCookie(fogCookie)

        let bridge = CookieBridge(webCookieStore: webStore, urlCookieStorage: urlStorage)
        await bridge.clearTransientChallengeCookies()

        #expect(webStore.cookies.map(\.name).sorted() == ["cf_clearance", "session"])
        let remainingURLNames = (urlStorage.cookies ?? []).map(\.name).sorted()
        #expect(remainingURLNames == ["cf_clearance", "session"])
    }

    @Test func syncWebViewCookiesDoesNotOverwriteNewerURLSessionCookie() async throws {
        let olderWebCookie = try #require(HTTPCookie(properties: [
            .domain: ".nodeseek.com",
            .path: "/",
            .name: "cf_clearance",
            .value: "older",
            .expires: Date(timeIntervalSinceNow: 100)
        ]))
        let newerURLCookie = try #require(HTTPCookie(properties: [
            .domain: ".nodeseek.com",
            .path: "/",
            .name: "cf_clearance",
            .value: "newer",
            .expires: Date(timeIntervalSinceNow: 3600)
        ]))
        let webStore = InMemoryWebCookieStore(cookies: [olderWebCookie])
        let urlStorage = try #require(URLSessionConfiguration.ephemeral.httpCookieStorage)
        urlStorage.setCookie(newerURLCookie)

        let bridge = CookieBridge(webCookieStore: webStore, urlCookieStorage: urlStorage)
        await bridge.syncWebViewCookiesToURLSession()

        #expect(urlStorage.cookies?.first(where: { $0.name == "cf_clearance" })?.value == "newer")
    }

    private func makeCookie(name: String, value: String, domain: String) throws -> HTTPCookie {
        let cookie = HTTPCookie(properties: [
            .domain: domain,
            .path: "/",
            .name: name,
            .value: value,
            .secure: "TRUE",
            .expires: Date(timeIntervalSinceNow: 3600)
        ])

        return try #require(cookie)
    }

    private func deleteTestCookies(from storage: HTTPCookieStorage) {
        let cookies = storage.cookies ?? []
        for cookie in cookies where cookie.domain.contains("nodeseek.com") || cookie.domain.contains("example.com") {
            storage.deleteCookie(cookie)
        }
    }
}

@MainActor
private final class InMemoryWebCookieStore: WebCookieStore {
    private(set) var cookies: [HTTPCookie]

    init(cookies: [HTTPCookie] = []) {
        self.cookies = cookies
    }

    func allCookies() async -> [HTTPCookie] {
        cookies
    }

    func setCookie(_ cookie: HTTPCookie) async {
        cookies.removeAll { $0.name == cookie.name && $0.domain == cookie.domain && $0.path == cookie.path }
        cookies.append(cookie)
    }

    func deleteCookie(_ cookie: HTTPCookie) async {
        cookies.removeAll { $0.name == cookie.name && $0.domain == cookie.domain && $0.path == cookie.path }
    }
}
