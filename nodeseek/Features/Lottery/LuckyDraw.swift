//
//  LuckyDraw.swift
//  nodeseek
//

import Foundation

nonisolated struct LuckyDrawParams: Codable, Equatable, Hashable, Sendable {
    let postID: Int
    let drawAtMillis: Int64
    let prizeCount: Int
    let startFloor: Int
    let dedupeFloors: Bool

    var key: String {
        "\(postID)-\(drawAtMillis)-\(prizeCount)-\(startFloor)-\(dedupeFloors)"
    }
}

nonisolated enum LuckyDraw {
    static let maxPrizeCount = 999
    private static let minDrawMillis: Int64 = 1_595_431_050_000
    private static let maxDrawMillis: Int64 = 8_640_000_000_000_000

    static func link(for params: LuckyDrawParams, origin: String = NodeSeekSite.baseURL.absoluteString) -> String {
        let trimmedOrigin = origin.hasSuffix("/") ? String(origin.dropLast()) : origin
        let items: [(String, String)] = [
            ("post", String(params.postID)),
            ("time", String(params.drawAtMillis)),
            ("count", String(max(1, params.prizeCount))),
            ("start", String(max(0, params.startFloor))),
            ("duplicate", params.dedupeFloors ? "false" : "true"),
            ("mode", "view")
        ]
        let query = items.map { "\($0.0)=\($0.1)" }.joined(separator: "&")
        return "\(trimmedOrigin)/lucky?\(query)"
    }

    static func parse(
        _ rawURL: String,
        allowedHosts: Set<String> = ["www.nodeseek.com", "nodeseek.com"]
    ) -> LuckyDrawParams? {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let normalizedString: String
        if trimmed.hasPrefix("/"), !trimmed.hasPrefix("//") {
            normalizedString = NodeSeekSite.baseURL.absoluteString + trimmed
        } else {
            normalizedString = trimmed
        }

        guard let components = URLComponents(string: normalizedString),
              let scheme = components.scheme?.lowercased(),
              scheme == "https",
              components.user == nil,
              components.password == nil,
              components.port == nil || components.port == 443,
              let host = components.host?.lowercased(),
              allowedHosts.contains(host),
              components.path == "/lucky" else {
            return nil
        }

        let queryMap = Dictionary(
            (components.queryItems ?? []).map { ($0.name, $0.value ?? "") },
            uniquingKeysWith: { _, last in last }
        )
        guard queryMap["mode"] == "view",
              let postText = queryMap["post"], let postID = Int(postText), postID > 0,
              let timeText = queryMap["time"], let drawAtMillis = Int64(timeText),
              (minDrawMillis...maxDrawMillis).contains(drawAtMillis),
              let countText = queryMap["count"], let prizeCount = Int(countText),
              (1...maxPrizeCount).contains(prizeCount),
              let startText = queryMap["start"], let startFloor = Int(startText), startFloor >= 0,
              let duplicate = queryMap["duplicate"],
              duplicate == "true" || duplicate == "false" else {
            return nil
        }

        return LuckyDrawParams(
            postID: postID,
            drawAtMillis: drawAtMillis,
            prizeCount: prizeCount,
            startFloor: startFloor,
            dedupeFloors: duplicate == "false"
        )
    }

    static func find(
        inMarkdown markdown: String?,
        contentHTML: String? = nil,
        postID: String
    ) -> [LuckyDrawParams] {
        guard let targetPostID = Int(postID), targetPostID > 0 else { return [] }
        var candidates: [String] = []
        if let markdown, !markdown.isEmpty {
            candidates.append(contentsOf: extractLuckyURLCandidates(from: markdown))
        }
        if let contentHTML, !contentHTML.isEmpty {
            let unescapedHTML = contentHTML.replacingOccurrences(of: "&amp;", with: "&")
            candidates.append(contentsOf: extractLuckyURLCandidates(from: unescapedHTML))
        }

        var result: [LuckyDrawParams] = []
        var seenKeys = Set<String>()
        for candidate in candidates {
            guard let params = parse(candidate),
                  params.postID == targetPostID,
                  seenKeys.insert(params.key).inserted else { continue }
            result.append(params)
        }
        return result
    }

    private static func extractLuckyURLCandidates(from text: String) -> [String] {
        let pattern = #"(?:https://(?:www\.)?nodeseek\.com)?/lucky\?[^\s"'<>)\]]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let nsText = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: nsText.length)).map {
            nsText.substring(with: $0.range)
        }
    }

    static func formatDrawTime(millis: Int64, timeZone: TimeZone = .current) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(millis) / 1000.0)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let year = comps.year ?? 1970
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        let hour = comps.hour ?? 0
        let minute = comps.minute ?? 0
        return String(format: "%d/%d/%d %02d:%02d", year, month, day, hour, minute)
    }

    static func defaultTomorrowHourlyMillis(now: Date = Date(), calendar: Calendar = .current) -> Int64 {
        let startOfHour = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        let nextDay = calendar.date(byAdding: .day, value: 1, to: startOfHour) ?? now.addingTimeInterval(86_400)
        return Int64((nextDay.timeIntervalSince1970 * 1000.0).rounded())
    }
}
