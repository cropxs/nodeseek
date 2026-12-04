//
//  HTMLPayloadInspector.swift
//  nodeseek
//
//  Created by Codex on 2026/5/10.
//

import Foundation

nonisolated enum HTMLPayloadInspector {
    private static let prefixByteLimit = 2048

    static func looksLikeHTMLPayload(_ data: Data) -> Bool {
        looksLikeHTMLDocument(data) || containsCloudflareChallenge(data)
    }

    static func looksLikeHTMLDocument(_ data: Data) -> Bool {
        guard let prefix = normalizedPrefix(from: data) else { return false }
        return containsHTMLDocumentMarker(prefix)
    }

    static func containsCloudflareChallenge(_ data: Data) -> Bool {
        guard let prefix = normalizedPrefix(from: data) else { return false }
        return containsCloudflareChallenge(prefix)
    }

    static func containsCloudflareChallenge(_ html: String) -> Bool {
        let normalized = normalizedHTML(html)
        return normalized.contains("just a moment")
            || normalized.contains("window._cf_chl_opt")
            || normalized.contains("window.__cf$cv$params")
            || normalized.contains("/cdn-cgi/challenge-platform/")
            || normalized.contains("challenge-platform")
            || normalized.contains("cf-turnstile")
            || normalized.contains("cf_chl")
            || normalized.contains("checking your browser")
            || normalized.contains("verify you are human")
            || normalized.contains("enable javascript and cookies to continue")
            || normalized.contains("attention required! | cloudflare")
            || normalized.contains("<title>安全检查中")
            || normalized.contains("<title>nodeseek | security check")
            || normalized.contains("warning.nodeseek.com/secure-check")
            || normalized.contains("不支持ios的应用内嵌浏览器")
    }

    private static func normalizedPrefix(from data: Data) -> String? {
        guard data.isEmpty == false else { return nil }
        return String(data: data.prefix(prefixByteLimit), encoding: .utf8).map(normalizedHTML)
    }

    private static func normalizedHTML(_ html: String) -> String {
        html.lowercased()
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
    }

    private static func containsHTMLDocumentMarker(_ html: String) -> Bool {
        html.contains("<html")
            || html.contains("<!doctype html")
            || html.contains("<body")
    }
}
