//
//  NetworkDiagnosticRecorder.swift
//  nodeseek
//
//  Created by Codex on 2026/12/4.
//

import Foundation

nonisolated struct NetworkDiagnosticRecord: Sendable {
    let id: UUID
    let timestamp: Date
    let module: String
    let method: String
    let urlString: String
    let steps: [String]
    let outcome: String
    let isFailure: Bool

    var formattedText: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        var lines: [String] = [
            "[\(formatter.string(from: timestamp))] [\(module)] \(method) \(urlString)",
            "结果: \(outcome)"
        ]
        for step in steps {
            lines.append("  • \(step)")
        }
        return lines.joined(separator: "\n")
    }
}

nonisolated final class NetworkDiagnosticRecorder: @unchecked Sendable {
    static let shared = NetworkDiagnosticRecorder()

    private let lock = NSLock()
    private let maxRecords = 40
    private var records: [NetworkDiagnosticRecord] = []
    private var activeTraces: [String: [String]] = [:]

    private init() {}

    func beginTrace(url: URL, module: String, method: String = "GET") {
        let key = traceKey(url: url, method: method)
        let summary = "[\(module)] 开始 \(method) \(url.absoluteString)"
        lock.withLock {
            activeTraces[key] = [summary]
        }
        if NodeSeekDebugConfig.enableNetworkDiagnostics {
            AppLog.info(.service, "[网络诊断] \(summary)")
        }
    }

    func appendStep(url: URL, method: String = "GET", detail: String) {
        let key = traceKey(url: url, method: method)
        let stampedDetail = "[\(Self.shortTimestamp())] \(detail)"
        lock.withLock {
            var list = activeTraces[key] ?? []
            list.append(stampedDetail)
            activeTraces[key] = list
        }
        if NodeSeekDebugConfig.enableNetworkDiagnostics {
            AppLog.info(.service, "[网络诊断] \(url.path): \(detail)")
        }
    }

    func finishSuccess(url: URL, module: String, method: String = "GET", summary: String) {
        let key = traceKey(url: url, method: method)
        let steps = lock.withLock { () -> [String] in
            let current = activeTraces.removeValue(forKey: key) ?? []
            let record = NetworkDiagnosticRecord(
                id: UUID(),
                timestamp: Date(),
                module: module,
                method: method,
                urlString: url.absoluteString,
                steps: current,
                outcome: "成功 (\(summary))",
                isFailure: false
            )
            appendRecordLocked(record)
            return current
        }
        if NodeSeekDebugConfig.enableNetworkDiagnostics {
            AppLog.info(.service, "[网络诊断] 成功 [\(module)] \(url.path): \(summary), steps=\(steps.count)")
        }
    }

    func finishFailure(url: URL, module: String, method: String = "GET", summary: String) {
        let key = traceKey(url: url, method: method)
        let record = lock.withLock { () -> NetworkDiagnosticRecord in
            let current = activeTraces.removeValue(forKey: key) ?? []
            let entry = NetworkDiagnosticRecord(
                id: UUID(),
                timestamp: Date(),
                module: module,
                method: method,
                urlString: url.absoluteString,
                steps: current,
                outcome: "失败 (\(summary))",
                isFailure: true
            )
            appendRecordLocked(entry)
            return entry
        }
        AppLog.error(.service, "[网络诊断] \(record.formattedText)")
    }

    func latestFailureReport(matchingPathContains pathFragment: String? = nil) -> NetworkDiagnosticRecord? {
        lock.withLock {
            records.last { record in
                guard record.isFailure else { return false }
                guard let pathFragment, !pathFragment.isEmpty else { return true }
                return record.urlString.localizedCaseInsensitiveContains(pathFragment)
            }
        }
    }

    func latestReport(matchingPathContains pathFragment: String? = nil) -> NetworkDiagnosticRecord? {
        lock.withLock {
            records.last { record in
                guard let pathFragment, !pathFragment.isEmpty else { return true }
                return record.urlString.localizedCaseInsensitiveContains(pathFragment)
            }
        }
    }

    func recentRecords() -> [NetworkDiagnosticRecord] {
        lock.withLock {
            Array(records.reversed())
        }
    }

    func clear() {
        lock.withLock {
            records.removeAll()
            activeTraces.removeAll()
        }
    }

    func environmentSummary() -> String {
        let bundle = Bundle.main
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let cookieSummary = Self.cookieDetailedSummary(for: NodeSeekSite.baseURL)
        return [
            "生成时间: \(Self.fullTimestamp())",
            "App版本: \(version) (\(build)) | 系统: \(osVersion)",
            "网络诊断开关: \(NodeSeekDebugConfig.enableNetworkDiagnostics ? "开启" : "关闭") | 文件日志: \(NodeSeekDebugConfig.enableFileLogging ? "开启" : "关闭")",
            "User-Agent: \(WebRequestFingerprint.userAgent)",
            "站点 Cookie: \(cookieSummary)"
        ].joined(separator: "\n")
    }

    func formattedHistoryText(
        includeEnvironment: Bool = true,
        includeRecentLogs: Bool = true
    ) -> String {
        var sections: [String] = []
        if includeEnvironment {
            sections.append("【运行环境与 Cookie 状态】\n\(environmentSummary())")
        }

        let snapshot = recentRecords()
        if snapshot.isEmpty {
            sections.append("【网络请求轨迹 (0 条)】\n暂无网络诊断记录。\n触发加载或发生网络异常后，此处会记录每一次请求路径（HTTP / WebView 回退 / Cookie / 响应头 / Cloudflare 状态）及耗时。")
        } else {
            let formatted = snapshot.enumerated().map { index, record in
                "#\(index + 1)\n\(record.formattedText)"
            }.joined(separator: "\n\n---\n\n")
            sections.append("【网络请求轨迹 (最近 \(snapshot.count) 条)】\n\(formatted)")
        }

        if includeRecentLogs {
            let recentLogs = AppLog.recentEntriesText(limit: 150)
            if recentLogs.isEmpty == false {
                sections.append("【最近运行日志 (内存环形缓冲)】\n\(recentLogs)")
            }
        }

        return sections.joined(separator: "\n\n====================================\n\n")
    }

    func exportReportText() -> String {
        formattedHistoryText(includeEnvironment: true, includeRecentLogs: true)
    }

    func exportDiagnosticsFileURL() -> URL? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let filename = "nodeseek-network-diagnostics-\(formatter.string(from: Date())).txt"
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        let content = exportReportText()
        do {
            try Data(content.utf8).write(to: fileURL, options: .atomic)
            return fileURL
        } catch {
            AppLog.error(.service, "导出网络诊断文件失败: \(error.localizedDescription)")
            return nil
        }
    }

    func appendDiagnosticIfEnabled(
        to userMessage: String,
        matchingPathContains pathFragment: String? = nil
    ) -> String {
        guard NodeSeekDebugConfig.enableNetworkDiagnostics else {
            return userMessage
        }
        let selectedRecord = latestFailureReport(matchingPathContains: pathFragment)
            ?? latestFailureReport(matchingPathContains: nil)
            ?? latestReport(matchingPathContains: pathFragment)
            ?? latestReport(matchingPathContains: nil)
        let cookieLine = "Cookie环境: \(Self.cookieDetailedSummary(for: NodeSeekSite.baseURL))"
        guard let record = selectedRecord else {
            let recentLogs = AppLog.recentEntriesText(limit: 15)
            let logPart = recentLogs.isEmpty ? "" : "\n\n【最近日志】\n\(recentLogs)"
            return "\(userMessage)\n\n【网络调试诊断】\n\(cookieLine)\n暂无匹配的请求轨迹记录（可前往「设置 → 调试 → 查看最近网络诊断」查看并导出完整报告）。\(logPart)"
        }
        return "\(userMessage)\n\n【网络调试诊断】\n\(cookieLine)\n\(record.formattedText)\n\n提示: 可在「设置 → 调试 → 查看最近网络诊断」导出完整日志。"
    }

    static func cookieDiagnosticSummary(for url: URL) -> String {
        cookieDetailedSummary(for: url)
    }

    static func cookieDetailedSummary(for url: URL) -> String {
        var combined: [HTTPCookie] = HTTPCookieStorage.shared.cookies(for: url) ?? []
        if url.host != NodeSeekSite.baseURL.host {
            combined.append(contentsOf: HTTPCookieStorage.shared.cookies(for: NodeSeekSite.baseURL) ?? [])
        }
        var seenKeys = Set<String>()
        let uniqueCookies = combined.filter { cookie in
            let key = "\(cookie.name)@\(cookie.domain)\(cookie.path)"
            return seenKeys.insert(key).inserted
        }
        let sortedNames = uniqueCookies.map(\.name).sorted()
        let now = Date()
        let cfCookie = uniqueCookies.first { $0.name == "cf_clearance" }
        let cfStatus: String
        if let cfCookie {
            if let expiresDate = cfCookie.expiresDate {
                let remaining = Int(expiresDate.timeIntervalSince(now))
                cfStatus = remaining > 0
                    ? "valid(\(remaining)s, dom=\(cfCookie.domain))"
                    : "expired(\(remaining)s, dom=\(cfCookie.domain))"
            } else {
                cfStatus = "session(dom=\(cfCookie.domain))"
            }
        } else {
            cfStatus = "missing"
        }
        let hasSession = uniqueCookies.contains { ["session", "smac", "token"].contains($0.name) }
        return "count=\(uniqueCookies.count), cf_clearance=\(cfStatus), hasSession=\(hasSession), names=[\(sortedNames.joined(separator: ","))]"
    }

    static func httpResponseSummary(
        _ response: HTTPURLResponse,
        bodyData: Data? = nil,
        elapsedMs: Int? = nil
    ) -> String {
        var parts: [String] = [
            "status=\(response.statusCode)",
            "mime=\(response.mimeType ?? "nil")"
        ]
        if let urlString = response.url?.absoluteString {
            parts.append("final=\(urlString)")
        }
        if let bodyData {
            parts.append("bytes=\(bodyData.count)")
        }
        if let elapsedMs {
            parts.append("\(elapsedMs)ms")
        }
        let interestingHeaderNames = ["cf-ray", "cf-mitigated", "cf-cache-status", "server", "location", "content-type"]
        for name in interestingHeaderNames {
            if let value = headerValue(named: name, in: response.allHeaderFields) {
                parts.append("\(name)=\(value)")
            }
        }
        if let bodyData, bodyData.isEmpty == false {
            let preview = bodyPreview(from: bodyData, maxLength: 180)
            if preview.isEmpty == false {
                parts.append("body=[\(preview)]")
            }
        }
        return parts.joined(separator: ", ")
    }

    static func htmlDiagnosticSummary(_ html: String) -> String {
        let title = extractHTMLTitle(in: html) ?? "nil"
        let cfSignals = [
            ("cfChallenge", html.contains("cf-challenge") || html.contains("Just a moment")),
            ("turnstile", html.contains("turnstile") || html.contains("cf-turnstile")),
            ("signIn", html.contains("signIn")),
            ("userCard", html.contains("usercard-me")),
            ("postList", html.contains("post-list"))
        ]
            .filter(\.1)
            .map(\.0)
            .joined(separator: "+")
        let snippet = sanitizedSnippet(from: html, maxLength: 180)
        return "len=\(html.utf8.count), title=\"\(title)\", signals=[\(cfSignals.isEmpty ? "none" : cfSignals)], snippet=[\(snippet)]"
    }

    static func bodyPreview(from data: Data, maxLength: Int = 180) -> String {
        guard let text = String(data: data, encoding: .utf8) else {
            return "<binary \(data.count)B>"
        }
        return sanitizedSnippet(from: text, maxLength: maxLength)
    }

    static func errorDescription(_ error: Error) -> String {
        let nsError = error as NSError
        var parts = ["\(nsError.domain)(\(nsError.code)): \(error.localizedDescription)"]
        if let failingURL = nsError.userInfo[NSURLErrorFailingURLStringErrorKey] as? String,
           failingURL.isEmpty == false {
            parts.append("url=\(failingURL)")
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
            parts.append("underlying=\(underlying.domain)(\(underlying.code)): \(underlying.localizedDescription)")
        }
        return parts.joined(separator: " | ")
    }

    private static func headerValue(named target: String, in headers: [AnyHashable: Any]) -> String? {
        for (key, value) in headers {
            if let keyString = key as? String,
               keyString.caseInsensitiveCompare(target) == .orderedSame {
                let text = String(describing: value).trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : text
            }
        }
        return nil
    }

    private static func extractHTMLTitle(in html: String) -> String? {
        guard let startRange = html.range(of: "<title>", options: .caseInsensitive),
              let endRange = html.range(of: "</title>", options: .caseInsensitive, range: startRange.upperBound..<html.endIndex) else {
            return nil
        }
        return String(html[startRange.upperBound..<endRange.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func sanitizedSnippet(from raw: String, maxLength: Int) -> String {
        let withoutTags = raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let collapsed = withoutTags
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard collapsed.count > maxLength else { return collapsed }
        return String(collapsed.prefix(maxLength)) + "..."
    }

    private static func shortTimestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter.string(from: Date())
    }

    private static func fullTimestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS ZZZZZ"
        return formatter.string(from: Date())
    }

    private func traceKey(url: URL, method: String) -> String {
        "\(method.uppercased()) \(url.absoluteString)"
    }

    private func appendRecordLocked(_ record: NetworkDiagnosticRecord) {
        records.append(record)
        if records.count > maxRecords {
            records.removeFirst(records.count - maxRecords)
        }
    }
}
