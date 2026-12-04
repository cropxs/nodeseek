//
//  AppAppearanceSettings.swift
//  nodeseek
//

import UIKit

nonisolated enum ManualAppearanceMode: String, CaseIterable, Equatable, Sendable {
    case light
    case dark

    var title: String {
        switch self {
        case .light:
            return "浅色"
        case .dark:
            return "深色"
        }
    }

    var userInterfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }
}

/// 10 档中性灰度，以原「浅灰 #32343A」为最深色，平滑过渡到纯白微灰 `#F5F6F8`。
nonisolated enum DarkBackgroundShade: Int, CaseIterable, Equatable, Sendable {
    case ash = 0
    case smoke = 1
    case steel = 2
    case pewter = 3
    case medium = 4
    case silver = 5
    case fog = 6
    case cloud = 7
    case pale = 8
    case mistWhite = 9

    var title: String {
        switch self {
        case .ash:
            return "浅灰"
        case .smoke:
            return "烟灰"
        case .steel:
            return "钢灰"
        case .pewter:
            return "铅灰"
        case .medium:
            return "中灰"
        case .silver:
            return "银灰"
        case .fog:
            return "雾灰"
        case .cloud:
            return "云灰"
        case .pale:
            return "淡灰"
        case .mistWhite:
            return "微灰"
        }
    }

    /// 仅供色板内部对勾图标自对比使用，不再自动改变全局文字颜色。
    var usesLightSwatchCheckmark: Bool {
        rawValue <= DarkBackgroundShade.steel.rawValue
    }

    /// 主背景与分组底层背景。
    var baseColor: UIColor {
        switch self {
        case .ash:
            return Self.rgb(50, 52, 58)
        case .smoke:
            return Self.rgb(70, 72, 78)
        case .steel:
            return Self.rgb(90, 92, 98)
        case .pewter:
            return Self.rgb(124, 126, 132)
        case .medium:
            return Self.rgb(144, 146, 151)
        case .silver:
            return Self.rgb(164, 166, 170)
        case .fog:
            return Self.rgb(184, 186, 190)
        case .cloud:
            return Self.rgb(204, 206, 210)
        case .pale:
            return Self.rgb(224, 226, 229)
        case .mistWhite:
            return Self.rgb(245, 246, 248)
        }
    }

    /// 次级卡片 / 分组 cell / 输入框等抬升层级背景。
    var elevatedColor: UIColor {
        switch self {
        case .ash:
            return Self.rgb(61, 64, 71)
        case .smoke:
            return Self.rgb(81, 83, 90)
        case .steel:
            return Self.rgb(101, 104, 111)
        case .pewter:
            return Self.rgb(135, 137, 143)
        case .medium:
            return Self.rgb(155, 157, 162)
        case .silver:
            return Self.rgb(176, 178, 182)
        case .fog:
            return Self.rgb(196, 198, 202)
        case .cloud:
            return Self.rgb(216, 218, 222)
        case .pale:
            return Self.rgb(236, 238, 241)
        case .mistWhite:
            return Self.rgb(255, 255, 255)
        }
    }

    /// 第三层级背景（嵌套控件/次级面板）。
    var tertiaryColor: UIColor {
        switch self {
        case .ash:
            return Self.rgb(72, 75, 83)
        case .smoke:
            return Self.rgb(92, 95, 103)
        case .steel:
            return Self.rgb(112, 115, 122)
        case .pewter:
            return Self.rgb(146, 148, 154)
        case .medium:
            return Self.rgb(166, 168, 173)
        case .silver:
            return Self.rgb(188, 190, 194)
        case .fog:
            return Self.rgb(208, 210, 214)
        case .cloud:
            return Self.rgb(228, 230, 234)
        case .pale:
            return Self.rgb(246, 247, 249)
        case .mistWhite:
            return Self.rgb(235, 237, 240)
        }
    }

    private static func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> UIColor {
        UIColor(red: red / 255, green: green / 255, blue: blue / 255, alpha: 1)
    }
}

final class AppAppearanceSettings {
    static let didChangeNotification = Notification.Name("AppAppearanceSettings.didChange")
    nonisolated static let shared = AppAppearanceSettings()

    private nonisolated static let lock = NSLock()
    private nonisolated(unsafe) static var cachedSharedDarkShade: DarkBackgroundShade = {
        let raw = UserDefaults.standard.object(forKey: DefaultKey.darkShade) as? Int
        return raw.flatMap(DarkBackgroundShade.init(rawValue:)) ?? .ash
    }()
    private nonisolated(unsafe) static var cachedSharedTextBrightness: Double = {
        guard let stored = UserDefaults.standard.object(forKey: DefaultKey.textBrightness) as? Double else {
            return 0.0
        }
        return clampBrightness(stored)
    }()
    private nonisolated(unsafe) static var cachedSharedCustomShadeActive = false
    private nonisolated(unsafe) static var cachedIsWindowManaged = false

    private enum DefaultKey {
        static let autoSwitchBackground = "appAppearance.autoSwitchBackground"
        static let manualMode = "appAppearance.manualMode"
        static let darkShade = "appAppearance.darkShade.v2"
        static let textBrightness = "appAppearance.textBrightness"
    }

    private let userDefaults: UserDefaults
    private let autoSwitchKey: String
    private let manualModeKey: String
    private let darkShadeKey: String
    private let textBrightnessKey: String

    nonisolated init(
        userDefaults: UserDefaults = .standard,
        autoSwitchKey: String = DefaultKey.autoSwitchBackground,
        manualModeKey: String = DefaultKey.manualMode,
        darkShadeKey: String = DefaultKey.darkShade,
        textBrightnessKey: String = DefaultKey.textBrightness
    ) {
        self.userDefaults = userDefaults
        self.autoSwitchKey = autoSwitchKey
        self.manualModeKey = manualModeKey
        self.darkShadeKey = darkShadeKey
        self.textBrightnessKey = textBrightnessKey
    }

    /// 让 nonisolated 的 `ReadingColors` 动态取色闭包安全读取当前背景灰度与文字明度。
    nonisolated static var activeDarkShade: DarkBackgroundShade {
        lock.withLock { cachedSharedDarkShade }
    }

    nonisolated static var activeTextBrightness: Double {
        lock.withLock { cachedSharedTextBrightness }
    }

    nonisolated static var activeTextColor: UIColor {
        UIColor(white: activeTextBrightness, alpha: 1)
    }

    nonisolated static var isCustomShadeActive: Bool {
        lock.withLock { cachedSharedCustomShadeActive }
    }

    nonisolated static var isWindowManaged: Bool {
        lock.withLock { cachedIsWindowManaged }
    }

    nonisolated static func setCustomShadeActive(_ active: Bool) {
        lock.withLock {
            cachedSharedCustomShadeActive = active
            cachedIsWindowManaged = true
        }
    }

    nonisolated static func setWindowManaged(_ managed: Bool) {
        lock.withLock {
            cachedIsWindowManaged = managed
        }
    }

    nonisolated static func syncSharedTextBrightness(_ value: Double) {
        let clamped = clampBrightness(value)
        lock.withLock {
            cachedSharedTextBrightness = clamped
        }
    }

    private nonisolated static func clampBrightness(_ value: Double) -> Double {
        min(max(value, 0.0), 1.0)
    }

    var autoSwitchBackground: Bool {
        guard userDefaults.object(forKey: autoSwitchKey) != nil else {
            return true
        }
        return userDefaults.bool(forKey: autoSwitchKey)
    }

    var manualMode: ManualAppearanceMode {
        guard let rawValue = userDefaults.string(forKey: manualModeKey),
              let mode = ManualAppearanceMode(rawValue: rawValue) else {
            return .dark
        }
        return mode
    }

    var darkShade: DarkBackgroundShade {
        guard userDefaults.object(forKey: darkShadeKey) != nil,
              let shade = DarkBackgroundShade(rawValue: userDefaults.integer(forKey: darkShadeKey)) else {
            return .ash
        }
        return shade
    }

    /// 0.0 为纯黑（默认），1.0 为纯白，由设置中的「文字颜色」滑条手动控制。
    var textBrightness: Double {
        guard let stored = userDefaults.object(forKey: textBrightnessKey) as? Double else {
            return 0.0
        }
        return Self.clampBrightness(stored)
    }

    var textColor: UIColor {
        UIColor(white: textBrightness, alpha: 1)
    }

    var overrideUserInterfaceStyle: UIUserInterfaceStyle {
        autoSwitchBackground ? .unspecified : manualMode.userInterfaceStyle
    }

    func isDarkActive(for traitCollection: UITraitCollection) -> Bool {
        if !autoSwitchBackground {
            return manualMode == .dark
        }
        return traitCollection.userInterfaceStyle == .dark
    }

    func setAutoSwitchBackground(_ enabled: Bool) {
        guard autoSwitchBackground != enabled else { return }
        userDefaults.set(enabled, forKey: autoSwitchKey)
        notifyChange()
    }

    func setManualMode(_ mode: ManualAppearanceMode) {
        guard manualMode != mode else { return }
        userDefaults.set(mode.rawValue, forKey: manualModeKey)
        notifyChange()
    }

    func setDarkShade(_ shade: DarkBackgroundShade) {
        guard darkShade != shade else { return }
        userDefaults.set(shade.rawValue, forKey: darkShadeKey)
        if self === Self.shared {
            Self.lock.withLock {
                Self.cachedSharedDarkShade = shade
            }
        }
        notifyChange()
    }

    func setTextBrightness(_ brightness: Double) {
        let clamped = Self.clampBrightness(brightness)
        guard abs(textBrightness - clamped) >= 0.001 || userDefaults.object(forKey: textBrightnessKey) == nil else { return }
        userDefaults.set(clamped, forKey: textBrightnessKey)
        if self === Self.shared {
            Self.syncSharedTextBrightness(clamped)
        }
        notifyChange()
    }

    private func notifyChange() {
        if self === Self.shared {
            AppAppearanceCoordinator.applyToAllWindows(settings: self)
        }
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }
}

@MainActor
final class AppAppearanceWindow: UIWindow {
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) else { return }
        AppAppearanceCoordinator.apply(to: self)
    }
}

@MainActor
enum AppAppearanceCoordinator {
    static func applyToAllWindows(settings: AppAppearanceSettings = .shared) {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                apply(to: window, settings: settings)
            }
        }
    }

    static func apply(to window: UIWindow, settings: AppAppearanceSettings = .shared) {
        // 用 windowScene 的原始外观判断系统深浅色，避免被 window 自己的 overrideUserInterfaceStyle 遮蔽。
        let branchTraits = window.windowScene?.traitCollection ?? window.traitCollection
        let darkBranch = settings.isDarkActive(for: branchTraits)
        if settings === AppAppearanceSettings.shared {
            AppAppearanceSettings.setCustomShadeActive(darkBranch)
            AppAppearanceSettings.syncSharedTextBrightness(settings.textBrightness)
        }

        // 将前缀明暗样式直接设到整个 window，所有模态页、弹窗、导航栏、工具条与键盘统一生效。
        let windowStyle: UIUserInterfaceStyle = settings.textBrightness >= 0.5 ? .dark : .light
        if window.overrideUserInterfaceStyle != windowStyle {
            window.overrideUserInterfaceStyle = windowStyle
        }
        window.tintColor = settings === AppAppearanceSettings.shared ? ReadingColors.text : settings.textColor
        clearRootContentStyleOverride(window.rootViewController)

        reapplyColor(on: window) { ReadingColors.background }
        refreshViewControllerTree(from: window.rootViewController)
    }

    static func refreshTableViewAppearance(_ tableView: UITableView, backgroundColor: UIColor, cellBackgroundColor: UIColor? = nil) {
        reapplyColor(on: tableView) { backgroundColor }
        for cell in tableView.visibleCells {
            if let cellBackgroundColor {
                reapplyColor(on: cell) { cellBackgroundColor }
            }
            cell.setNeedsLayout()
        }
    }

    private static func clearRootContentStyleOverride(_ viewController: UIViewController?) {
        guard let viewController else { return }
        if !(viewController is ProfileAvatarCropViewController),
           viewController.overrideUserInterfaceStyle != .unspecified {
            viewController.overrideUserInterfaceStyle = .unspecified
        }
        var currentPresented = viewController.presentedViewController
        while let presented = currentPresented {
            if !(presented is ProfileAvatarCropViewController),
               presented.overrideUserInterfaceStyle != .unspecified {
                presented.overrideUserInterfaceStyle = .unspecified
            }
            currentPresented = presented.presentedViewController
        }
    }

    private static func refreshViewControllerTree(from root: UIViewController?) {
        guard let root else { return }
        if root.isViewLoaded {
            refreshDynamicLayerColors(in: root.view)
        }
        for child in root.children {
            refreshViewControllerTree(from: child)
        }
        if let presented = root.presentedViewController {
            refreshViewControllerTree(from: presented)
        }
    }

    private static func refreshDynamicLayerColors(in view: UIView) {
        let name = String(describing: type(of: view))
        if name.hasPrefix("_") || view is UISwitch || view is UISegmentedControl || view is UISlider {
            return
        }
        if let bg = view.backgroundColor, bg != .clear {
            view.backgroundColor = nil
            view.backgroundColor = bg
        }
        view.setNeedsDisplay()
        for subview in view.subviews {
            refreshDynamicLayerColors(in: subview)
        }
    }

    private static func reapplyColor(on view: UIView, color: () -> UIColor) {
        let resolved = color()
        view.backgroundColor = nil
        view.backgroundColor = resolved
    }
}
