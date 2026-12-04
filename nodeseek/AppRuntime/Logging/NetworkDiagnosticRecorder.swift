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
        formatter.dateFormat = "HH:mm:ss.SSS"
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
    private let maxRecords = 25
    private var records: [NetworkDiagnosticRecord] = []
    private var activeTraces: [String: [String]] = [:]

    private init() {}

    func beginTrace(url: URL, module: String, method: String = "GET") {
        let key = traceKey(url: url, method: method)
        let summary = "[\(module)] 开始 \(method) \(url.path.isEmpty ? "/" : url.path)"
        lock.withLock {
            activeTraces[key] = [summary]
        }
        if NodeSeekDebugConfig.enableNetworkDiagnostics {
            AppLog.info(.service, "[网络诊断] \(summary)")
        }
    }

    func appendStep(url: URL, method: String = "GET", detail: String) {
        let key = traceKey(url: url, method: method)
        lock.withLock {
            var list = activeTraces[key] ?? []
            list.append(detail)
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

    func formattedHistoryText() -> String {
        let snapshot = recentRecords()
        guard snapshot.isEmpty == false else {
            return "暂无网络诊断记录。\n\n触发加载或发生网络异常后，此处会记录每一次请求路径（HTTP / WebView 回退 / Cookie / Cloudflare 状态）及耗时。"
        }
        return snapshot.map(\.formattedText).joined(separator: "\n\n---\n\n")
    }

    func appendDiagnosticIfEnabled(
        to userMessage: String,
        matchingPathContains pathFragment: String? = nil
    ) -> String {
        guard NodeSeekDebugConfig.enableNetworkDiagnostics else {
            return userMessage
        }
        guard let record = latestFailureReport(matchingPathContains: pathFragment)
            ?? latestFailureReport(matchingPathContains: nil) else {
            return userMessage
        }
        return "\(userMessage)\n\n【网络调试诊断】\n\(record.formattedText)"
    }

    static func cookieDiagnosticSummary(for url: URL) -> String {
        let cookies = HTTPCookieStorage.shared.cookies(for: url) ?? []
        let names = Set(cookies.map(\.name))
        let hasCF = names.contains("cf_clearance") || names.contains("__cf_bm")
        let hasSession = names.contains("session") || names.contains("smac") || names.contains("token")
        return "cookies=\(cookies.count)(cf=\(hasCF),sess=\(hasSession))"
    }

    static func errorDescription(_ error: Error) -> String {
        let nsError = error as NSError
        return "\(nsError.domain)(\(nsError.code)): \(error.localizedDescription)"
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
