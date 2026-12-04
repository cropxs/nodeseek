//
//  HomePostLayoutSettings.swift
//  nodeseek
//
//  Created by Codex on 2026/12/4.
//

import Foundation
import UIKit

nonisolated enum HomePostLayoutDensity: String, CaseIterable, Codable, Sendable {
    case ultraCompact
    case compact
    case standard
    case relaxed

    var title: String {
        switch self {
        case .ultraCompact: return "极紧"
        case .compact: return "紧凑"
        case .standard: return "标准"
        case .relaxed: return "宽松"
        }
    }

    var verticalInset: CGFloat {
        switch self {
        case .ultraCompact: return 4
        case .compact: return 6
        case .standard: return 8
        case .relaxed: return 12
        }
    }

    var verticalSpacing: CGFloat {
        switch self {
        case .ultraCompact: return 2
        case .compact: return 3
        case .standard: return 5
        case .relaxed: return 7
        }
    }

    var avatarSize: CGFloat {
        switch self {
        case .ultraCompact: return 32
        case .compact: return 40
        case .standard: return 48
        case .relaxed: return 52
        }
    }

    var avatarCornerRadius: CGFloat {
        switch self {
        case .ultraCompact: return 6
        case .compact: return 8
        case .standard: return 9
        case .relaxed: return 10
        }
    }

    var horizontalSpacing: CGFloat {
        switch self {
        case .ultraCompact: return 8
        case .compact: return 9
        case .standard: return 10
        case .relaxed: return 12
        }
    }

    var miniAvatarSize: CGFloat {
        16
    }

    var miniAvatarCornerRadius: CGFloat {
        4
    }

    var boardColumnWidth: CGFloat {
        34
    }

    var boardTrailingSpacing: CGFloat {
        switch self {
        case .ultraCompact: return 6
        case .compact: return 7
        case .standard: return 8
        case .relaxed: return 10
        }
    }
}

nonisolated enum HomePostMetadataSize: String, CaseIterable, Codable, Sendable {
    case small
    case standard
    case large

    var title: String {
        switch self {
        case .small: return "小"
        case .standard: return "标准"
        case .large: return "大"
        }
    }

    var basePointSize: CGFloat {
        switch self {
        case .small: return 11
        case .standard: return 13
        case .large: return 14.5
        }
    }
}

nonisolated struct HomePostLayoutStyle: Equatable, Sendable {
    static let minimumTitlePointSize: CGFloat = 12
    static let maximumTitlePointSize: CGFloat = 22
    static let defaultTitlePointSize: CGFloat = 17
    static let lineLimitOptions: [Int] = [1, 2, 3, 0]
    static let minimumAlpha: CGFloat = 0.15
    static let maximumAlpha: CGFloat = 1.0
    static let defaultAlpha: CGFloat = 1.0

    static let `default` = HomePostLayoutStyle(
        density: .standard,
        titlePointSize: defaultTitlePointSize,
        isTitleBold: false,
        titleMaxLines: 0,
        showsAvatar: true,
        showsAuthorName: true,
        showsViewCount: true,
        metadataSize: .standard,
        showsSeparator: true,
        topBarAlpha: defaultAlpha,
        bottomBarAlpha: defaultAlpha,
        composeButtonAlpha: defaultAlpha
    )

    var density: HomePostLayoutDensity
    var titlePointSize: CGFloat
    var isTitleBold: Bool
    var titleMaxLines: Int
    var showsAvatar: Bool
    var showsAuthorName: Bool
    var showsViewCount: Bool
    var metadataSize: HomePostMetadataSize
    var showsSeparator: Bool
    var topBarAlpha: CGFloat
    var bottomBarAlpha: CGFloat
    var composeButtonAlpha: CGFloat

    init(
        density: HomePostLayoutDensity,
        titlePointSize: CGFloat,
        isTitleBold: Bool,
        titleMaxLines: Int,
        showsAvatar: Bool,
        showsAuthorName: Bool,
        showsViewCount: Bool,
        metadataSize: HomePostMetadataSize,
        showsSeparator: Bool,
        topBarAlpha: CGFloat = defaultAlpha,
        bottomBarAlpha: CGFloat = defaultAlpha,
        composeButtonAlpha: CGFloat = defaultAlpha
    ) {
        self.density = density
        self.titlePointSize = titlePointSize
        self.isTitleBold = isTitleBold
        self.titleMaxLines = titleMaxLines
        self.showsAvatar = showsAvatar
        self.showsAuthorName = showsAuthorName
        self.showsViewCount = showsViewCount
        self.metadataSize = metadataSize
        self.showsSeparator = showsSeparator
        self.topBarAlpha = topBarAlpha
        self.bottomBarAlpha = bottomBarAlpha
        self.composeButtonAlpha = composeButtonAlpha
    }

    var titleWeight: UIFont.Weight {
        isTitleBold ? .bold : .regular
    }

    func titleFont(pointOffset: CGFloat = AppTextSizeSettings.shared.pointOffset) -> UIFont {
        AppTypography.font(
            basePointSize: titlePointSize,
            weight: titleWeight,
            pointOffset: pointOffset
        )
    }

    func metadataFont(pointOffset: CGFloat = AppTextSizeSettings.shared.pointOffset) -> UIFont {
        AppTypography.font(
            basePointSize: metadataSize.basePointSize,
            weight: .regular,
            pointOffset: pointOffset
        )
    }
}

nonisolated final class HomePostLayoutSettings: @unchecked Sendable {
    static let didChangeNotification = Notification.Name("HomePostLayoutSettings.didChange")
    static let shared = HomePostLayoutSettings()

    private enum Keys {
        static let density = "homePostLayout.density"
        static let titlePointSize = "homePostLayout.titlePointSize"
        static let isTitleBold = "homePostLayout.isTitleBold"
        static let titleMaxLines = "homePostLayout.titleMaxLines"
        static let showsAvatar = "homePostLayout.showsAvatar"
        static let showsAuthorName = "homePostLayout.showsAuthorName"
        static let showsViewCount = "homePostLayout.showsViewCount"
        static let metadataSize = "homePostLayout.metadataSize"
        static let showsSeparator = "homePostLayout.showsSeparator"
        static let topBarAlpha = "homePostLayout.topBarAlpha"
        static let bottomBarAlpha = "homePostLayout.bottomBarAlpha"
        static let composeButtonAlpha = "homePostLayout.composeButtonAlpha"
    }

    private let lock = NSLock()
    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    var currentStyle: HomePostLayoutStyle {
        lock.withLock {
            let density = userDefaults.string(forKey: Keys.density)
                .flatMap(HomePostLayoutDensity.init(rawValue:)) ?? .standard
            let rawTitleSize = userDefaults.object(forKey: Keys.titlePointSize) as? Double
            let titlePointSize = Self.normalizedTitlePointSize(
                rawTitleSize.map { CGFloat($0) } ?? HomePostLayoutStyle.defaultTitlePointSize
            )
            let isTitleBold = userDefaults.object(forKey: Keys.isTitleBold) as? Bool ?? false
            let rawMaxLines = userDefaults.object(forKey: Keys.titleMaxLines) as? Int ?? 0
            let titleMaxLines = HomePostLayoutStyle.lineLimitOptions.contains(rawMaxLines) ? rawMaxLines : 0
            let showsAvatar = userDefaults.object(forKey: Keys.showsAvatar) as? Bool ?? true
            let showsAuthorName = userDefaults.object(forKey: Keys.showsAuthorName) as? Bool ?? true
            let showsViewCount = userDefaults.object(forKey: Keys.showsViewCount) as? Bool ?? true
            let metadataSize = userDefaults.string(forKey: Keys.metadataSize)
                .flatMap(HomePostMetadataSize.init(rawValue:)) ?? .standard
            let showsSeparator = userDefaults.object(forKey: Keys.showsSeparator) as? Bool ?? true
            let topBarAlpha = Self.normalizedAlpha(
                (userDefaults.object(forKey: Keys.topBarAlpha) as? Double).map { CGFloat($0) }
                    ?? HomePostLayoutStyle.defaultAlpha
            )
            let bottomBarAlpha = Self.normalizedAlpha(
                (userDefaults.object(forKey: Keys.bottomBarAlpha) as? Double).map { CGFloat($0) }
                    ?? HomePostLayoutStyle.defaultAlpha
            )
            let composeButtonAlpha = Self.normalizedAlpha(
                (userDefaults.object(forKey: Keys.composeButtonAlpha) as? Double).map { CGFloat($0) }
                    ?? HomePostLayoutStyle.defaultAlpha
            )

            return HomePostLayoutStyle(
                density: density,
                titlePointSize: titlePointSize,
                isTitleBold: isTitleBold,
                titleMaxLines: titleMaxLines,
                showsAvatar: showsAvatar,
                showsAuthorName: showsAuthorName,
                showsViewCount: showsViewCount,
                metadataSize: metadataSize,
                showsSeparator: showsSeparator,
                topBarAlpha: topBarAlpha,
                bottomBarAlpha: bottomBarAlpha,
                composeButtonAlpha: composeButtonAlpha
            )
        }
    }

    var isDefault: Bool {
        currentStyle == .default
    }

    var summaryText: String {
        let style = currentStyle
        guard style != .default else {
            return "默认"
        }
        var parts: [String] = []
        if style.density != .standard {
            parts.append(style.density.title)
        }
        if style.titlePointSize != HomePostLayoutStyle.defaultTitlePointSize {
            parts.append("\(Int(style.titlePointSize))pt")
        }
        if style.isTitleBold {
            parts.append("加粗")
        }
        if style.titleMaxLines > 0 {
            parts.append("\(style.titleMaxLines)行")
        }
        if !style.showsAvatar {
            parts.append("无头像")
        }
        if style.topBarAlpha != HomePostLayoutStyle.defaultAlpha
            || style.bottomBarAlpha != HomePostLayoutStyle.defaultAlpha
            || style.composeButtonAlpha != HomePostLayoutStyle.defaultAlpha {
            parts.append("透明度已调")
        }
        if parts.isEmpty {
            parts.append("已自定义")
        }
        return parts.prefix(3).joined(separator: " · ")
    }

    func setDensity(_ density: HomePostLayoutDensity) {
        updateIfChanged(currentStyle.density != density) {
            userDefaults.set(density.rawValue, forKey: Keys.density)
        }
    }

    func setTitlePointSize(_ size: CGFloat) {
        let normalized = Self.normalizedTitlePointSize(size)
        updateIfChanged(currentStyle.titlePointSize != normalized) {
            userDefaults.set(Double(normalized), forKey: Keys.titlePointSize)
        }
    }

    func setTitleBold(_ isBold: Bool) {
        updateIfChanged(currentStyle.isTitleBold != isBold) {
            userDefaults.set(isBold, forKey: Keys.isTitleBold)
        }
    }

    func setTitleMaxLines(_ lines: Int) {
        let normalized = HomePostLayoutStyle.lineLimitOptions.contains(lines) ? lines : 0
        updateIfChanged(currentStyle.titleMaxLines != normalized) {
            userDefaults.set(normalized, forKey: Keys.titleMaxLines)
        }
    }

    func setShowsAvatar(_ shows: Bool) {
        updateIfChanged(currentStyle.showsAvatar != shows) {
            userDefaults.set(shows, forKey: Keys.showsAvatar)
        }
    }

    func setShowsAuthorName(_ shows: Bool) {
        updateIfChanged(currentStyle.showsAuthorName != shows) {
            userDefaults.set(shows, forKey: Keys.showsAuthorName)
        }
    }

    func setShowsViewCount(_ shows: Bool) {
        updateIfChanged(currentStyle.showsViewCount != shows) {
            userDefaults.set(shows, forKey: Keys.showsViewCount)
        }
    }

    func setMetadataSize(_ size: HomePostMetadataSize) {
        updateIfChanged(currentStyle.metadataSize != size) {
            userDefaults.set(size.rawValue, forKey: Keys.metadataSize)
        }
    }

    func setShowsSeparator(_ shows: Bool) {
        updateIfChanged(currentStyle.showsSeparator != shows) {
            userDefaults.set(shows, forKey: Keys.showsSeparator)
        }
    }

    func setTopBarAlpha(_ alpha: CGFloat) {
        let normalized = Self.normalizedAlpha(alpha)
        updateIfChanged(abs(currentStyle.topBarAlpha - normalized) >= 0.005) {
            userDefaults.set(Double(normalized), forKey: Keys.topBarAlpha)
        }
    }

    func setBottomBarAlpha(_ alpha: CGFloat) {
        let normalized = Self.normalizedAlpha(alpha)
        updateIfChanged(abs(currentStyle.bottomBarAlpha - normalized) >= 0.005) {
            userDefaults.set(Double(normalized), forKey: Keys.bottomBarAlpha)
        }
    }

    func setComposeButtonAlpha(_ alpha: CGFloat) {
        let normalized = Self.normalizedAlpha(alpha)
        updateIfChanged(abs(currentStyle.composeButtonAlpha - normalized) >= 0.005) {
            userDefaults.set(Double(normalized), forKey: Keys.composeButtonAlpha)
        }
    }

    func reset() {
        updateIfChanged(!isDefault) {
            userDefaults.removeObject(forKey: Keys.density)
            userDefaults.removeObject(forKey: Keys.titlePointSize)
            userDefaults.removeObject(forKey: Keys.isTitleBold)
            userDefaults.removeObject(forKey: Keys.titleMaxLines)
            userDefaults.removeObject(forKey: Keys.showsAvatar)
            userDefaults.removeObject(forKey: Keys.showsAuthorName)
            userDefaults.removeObject(forKey: Keys.showsViewCount)
            userDefaults.removeObject(forKey: Keys.metadataSize)
            userDefaults.removeObject(forKey: Keys.showsSeparator)
            userDefaults.removeObject(forKey: Keys.topBarAlpha)
            userDefaults.removeObject(forKey: Keys.bottomBarAlpha)
            userDefaults.removeObject(forKey: Keys.composeButtonAlpha)
        }
    }

    static func normalizedTitlePointSize(_ size: CGFloat) -> CGFloat {
        min(max(size.rounded(), HomePostLayoutStyle.minimumTitlePointSize), HomePostLayoutStyle.maximumTitlePointSize)
    }

    static func normalizedAlpha(_ alpha: CGFloat) -> CGFloat {
        let clamped = min(max(alpha, HomePostLayoutStyle.minimumAlpha), HomePostLayoutStyle.maximumAlpha)
        return (clamped * 100).rounded() / 100
    }

    private func updateIfChanged(_ changed: Bool, mutation: () -> Void) {
        guard changed else { return }
        lock.withLock {
            mutation()
        }
        if Thread.isMainThread {
            NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
        } else {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
            }
        }
    }
}
