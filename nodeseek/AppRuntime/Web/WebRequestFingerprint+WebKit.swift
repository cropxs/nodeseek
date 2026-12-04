//
//  WebRequestFingerprint+WebKit.swift
//  nodeseek
//
//  Created by Codex on 2026/12/4.
//

import WebKit

@MainActor
extension WebRequestFingerprint {
    private static var hasCapturedNativeUserAgent = false

    /// 注入 Safari UA 后缀，避免 WKWebView 默认缺少 `Version/... Safari/...` 被识别为“iOS 应用内嵌浏览器”。
    static func configureSafariUserAgent(on configuration: WKWebViewConfiguration) {
        configuration.applicationNameForUserAgent = safariApplicationName
    }

    /// 从真实 WKWebView 读取原生 Safari/WebKit User-Agent 并同步给 URLSession 使用，
    /// 避免手写伪造 UA 与 WebKit 实际 JS 环境（navigator.userAgent）不一致触发 Cloudflare 验证。
    static func captureNativeUserAgentIfNeeded(from webView: WKWebView) {
        guard !hasCapturedNativeUserAgent else { return }
        hasCapturedNativeUserAgent = true
        webView.evaluateJavaScript("navigator.userAgent") { result, _ in
            guard let userAgent = result as? String, !userAgent.isEmpty else {
                Task { @MainActor in
                    hasCapturedNativeUserAgent = false
                }
                return
            }
            WebRequestFingerprint.updateNativeUserAgent(userAgent)
        }
    }
}
