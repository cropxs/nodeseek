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

    /// 较深的 3 档使用浅色文字；较浅的 7 档自动切换为深色文字以保证可读性。
    var prefersLightText: Bool {
        rawValue <= DarkBackgroundShade.steel.rawValue
    }

    var preferredUserInterfaceStyle: UIUserInterfaceStyle {
        prefersLightText ? .dark : .light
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
    private nonisolated(unsafe) static var cachedSharedCustomShadeActive = false

    private enum DefaultKey {
        static let autoSwitchBackground = "appAppearance.autoSwitchBackground"
        static let manualMode = "appAppearance.manualMode"
        static let darkShade = "appAppearance.darkShade.v2"
    }

    private let userDefaults: UserDefaults
    private let autoSwitchKey: String
    private let manualModeKey: String
    private let darkShadeKey: String

    nonisolated init(
        userDefaults: UserDefaults = .standard,
        autoSwitchKey: String = DefaultKey.autoSwitchBackground,
        manualModeKey: String = DefaultKey.manualMode,
        darkShadeKey: String = DefaultKey.darkShade
    ) {
        self.userDefaults = userDefaults
        self.autoSwitchKey = autoSwitchKey
        self.manualModeKey = manualModeKey
        self.darkShadeKey = darkShadeKey
    }

    /// 让 nonisolated 的 `ReadingColors` 动态取色闭包安全读取当前选中的灰度与生效状态。
    nonisolated static var activeDarkShade: DarkBackgroundShade {
        lock.withLock { cachedSharedDarkShade }
    }

    nonisolated static var isCustomShadeActive: Bool {
        lock.withLock { cachedSharedCustomShadeActive }
    }

    nonisolated static func setCustomShadeActive(_ active: Bool) {
        lock.withLock {
            cachedSharedCustomShadeActive = active
        }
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
        let targetWindowStyle = settings.overrideUserInterfaceStyle
        if window.overrideUserInterfaceStyle != targetWindowStyle {
            window.overrideUserInterfaceStyle = targetWindowStyle
        }

        let darkBranch = settings.isDarkActive(for: window.traitCollection)
        if settings === AppAppearanceSettings.shared {
            AppAppearanceSettings.setCustomShadeActive(darkBranch)
        }

        // 在 window 上保留系统/手动的深浅色判断，在 rootViewController 上按背景亮度切换文字明暗样式。
        let contentStyle: UIUserInterfaceStyle = darkBranch
            ? settings.darkShade.preferredUserInterfaceStyle
            : .unspecified
        applyContentStyle(contentStyle, to: window.rootViewController)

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

    private static func applyContentStyle(_ style: UIUserInterfaceStyle, to viewController: UIViewController?) {
        guard let viewController else { return }
        if !(viewController is ProfileAvatarCropViewController) {
            if viewController.overrideUserInterfaceStyle != style {
                viewController.overrideUserInterfaceStyle = style
            }
        }
        var currentPresented = viewController.presentedViewController
        while let presented = currentPresented {
            if !(presented is ProfileAvatarCropViewController),
               presented.overrideUserInterfaceStyle != style {
                presented.overrideUserInterfaceStyle = style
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
