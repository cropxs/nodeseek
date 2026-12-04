//
//  WebRequestFingerprint.swift
//  nodeseek
//
//  Created by Codex on 2026/4/27.
//

import Foundation
import Darwin

enum WebRequestFingerprint {
    private nonisolated static let lock = NSLock()
    private nonisolated(unsafe) static var capturedNativeUserAgent: String?

    /// 优先使用从真实 WKWebView 捕获到的原生 User-Agent，确保 URLSession 与 WebKit 指纹完全一致；
    /// 尚未捕获前（或纯单测环境）回退到按当前系统版本拼装的兜底 UA。
    nonisolated static var userAgent: String {
        lock.withLock {
            if let capturedNativeUserAgent, !capturedNativeUserAgent.isEmpty {
                return capturedNativeUserAgent
            }
            return fallbackUserAgent
        }
    }

    nonisolated static func updateNativeUserAgent(_ rawValue: String?) {
        guard let trimmed = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              trimmed.contains("Version/"),
              trimmed.contains("Safari/") else {
            return
        }
        lock.withLock {
            capturedNativeUserAgent = trimmed
        }
    }

    nonisolated static let safariApplicationName: String = {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return "Version/\(os.majorVersion).\(os.minorVersion) Mobile/15E148 Safari/604.1"
    }()

    /// 系统版本和设备型号运行期不变，只算一次；每个兜底请求都会读取它。
    private nonisolated static let fallbackUserAgent: String = {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osToken = os.patchVersion > 0
            ? "\(os.majorVersion)_\(os.minorVersion)_\(os.patchVersion)"
            : "\(os.majorVersion)_\(os.minorVersion)"
        let isPad = isPadDevice
        let platformToken = isPad ? "iPad" : "iPhone"
        let cpuToken = isPad ? "CPU OS" : "CPU iPhone OS"
        return "Mozilla/5.0 (\(platformToken); \(cpuToken) \(osToken) like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) \(safariApplicationName)"
    }()

    nonisolated static var acceptLanguage: String {
        let preferred = Locale.preferredLanguages
            .map { $0.replacingOccurrences(of: "_", with: "-") }
            .filter { $0.isEmpty == false }

        guard preferred.isEmpty == false else { return "en-US,en;q=0.9" }

        return preferred.prefix(3).enumerated().map { index, language in
            guard index > 0 else { return language }
            let quality = max(0.1, 1.0 - Double(index) * 0.1)
            return "\(language);q=\(String(format: "%.1f", quality))"
        }.joined(separator: ",")
    }

    nonisolated static let referer = NodeSeekSite.referer
    nonisolated static let htmlAccept = "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"
    nonisolated static let jsonAccept = "application/json, text/plain, */*"
    nonisolated static let imageAccept = "image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8"

    nonisolated private static let isPadDevice: Bool = modelIdentifier.lowercased().hasPrefix("ipad")

    nonisolated private static var modelIdentifier: String {
        if let simulatorModel = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"],
           simulatorModel.isEmpty == false {
            return simulatorModel
        }

        var systemInfo = utsname()
        uname(&systemInfo)
        let machine = withUnsafePointer(to: &systemInfo.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { ptr in
                String(cString: ptr)
            }
        }
        return machine
    }

    nonisolated static func applyHTMLHeaders(to request: inout URLRequest, includeReferer: Bool = false) {
        applyCommonHeaders(to: &request, includeReferer: includeReferer)
        request.setValue(htmlAccept, forHTTPHeaderField: "Accept")
        request.setValue("1", forHTTPHeaderField: "Upgrade-Insecure-Requests")
        request.setValue("document", forHTTPHeaderField: "Sec-Fetch-Dest")
        request.setValue("navigate", forHTTPHeaderField: "Sec-Fetch-Mode")
        request.setValue(includeReferer ? "same-origin" : "none", forHTTPHeaderField: "Sec-Fetch-Site")
    }

    nonisolated static func applyJSONHeaders(to request: inout URLRequest, referer: URL? = nil) {
        applyCommonHeaders(to: &request, includeReferer: true)
        request.setValue(jsonAccept, forHTTPHeaderField: "Accept")
        request.setValue("empty", forHTTPHeaderField: "Sec-Fetch-Dest")
        request.setValue("cors", forHTTPHeaderField: "Sec-Fetch-Mode")
        request.setValue("same-origin", forHTTPHeaderField: "Sec-Fetch-Site")
        let method = (request.httpMethod ?? "GET").uppercased()
        if method != "GET" || request.httpBody != nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(NodeSeekSite.baseURL.absoluteString, forHTTPHeaderField: "Origin")
        }
        if let referer {
            request.setValue(referer.absoluteString, forHTTPHeaderField: "Referer")
        }
    }

    nonisolated static func applyImageHeaders(to request: inout URLRequest) {
        applyCommonHeaders(to: &request, includeReferer: true)
        request.setValue(imageAccept, forHTTPHeaderField: "Accept")
        request.setValue("image", forHTTPHeaderField: "Sec-Fetch-Dest")
        request.setValue("no-cors", forHTTPHeaderField: "Sec-Fetch-Mode")
        let isSameOrigin = request.url.map(NodeSeekSite.isNodeSeekHost) ?? false
        request.setValue(isSameOrigin ? "same-origin" : "cross-site", forHTTPHeaderField: "Sec-Fetch-Site")
    }

    nonisolated private static func applyCommonHeaders(to request: inout URLRequest, includeReferer: Bool) {
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(acceptLanguage, forHTTPHeaderField: "Accept-Language")
        if includeReferer {
            request.setValue(referer, forHTTPHeaderField: "Referer")
        }
    }
}
