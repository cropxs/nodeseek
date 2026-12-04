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

/// 深色模式下的 5 档中性灰度，全部避开纯黑 `#000000`。
nonisolated enum DarkBackgroundShade: Int, CaseIterable, Equatable, Sendable {
    case deepest = 0
    case charcoal = 1
    case graphite = 2
    case slate = 3
    case mist = 4

    var title: String {
        switch self {
        case .deepest:
            return "极深"
        case .charcoal:
            return "深炭"
        case .graphite:
            return "石墨"
        case .slate:
            return "柔和"
        case .mist:
            return "浅灰"
        }
    }

    /// 主背景与分组底层背景。
    var baseColor: UIColor {
        switch self {
        case .deepest:
            return UIColor(red: 18 / 255, green: 18 / 255, blue: 20 / 255, alpha: 1)
        case .charcoal:
            return UIColor(red: 24 / 255, green: 24 / 255, blue: 27 / 255, alpha: 1)
        case .graphite:
            return UIColor(red: 32 / 255, green: 33 / 255, blue: 36 / 255, alpha: 1)
        case .slate:
            return UIColor(red: 40 / 255, green: 41 / 255, blue: 46 / 255, alpha: 1)
        case .mist:
            return UIColor(red: 50 / 255, green: 52 / 255, blue: 58 / 255, alpha: 1)
        }
    }

    /// 次级卡片 / 分组 cell / 输入框等抬升层级背景。
    var elevatedColor: UIColor {
        switch self {
        case .deepest:
            return UIColor(red: 28 / 255, green: 28 / 255, blue: 31 / 255, alpha: 1)
        case .charcoal:
            return UIColor(red: 35 / 255, green: 35 / 255, blue: 39 / 255, alpha: 1)
        case .graphite:
            return UIColor(red: 43 / 255, green: 45 / 255, blue: 49 / 255, alpha: 1)
        case .slate:
            return UIColor(red: 51 / 255, green: 53 / 255, blue: 59 / 255, alpha: 1)
        case .mist:
            return UIColor(red: 61 / 255, green: 64 / 255, blue: 71 / 255, alpha: 1)
        }
    }

    /// 第三层级背景（嵌套控件/次级面板）。
    var tertiaryColor: UIColor {
        switch self {
        case .deepest:
            return UIColor(red: 38 / 255, green: 38 / 255, blue: 42 / 255, alpha: 1)
        case .charcoal:
            return UIColor(red: 45 / 255, green: 45 / 255, blue: 50 / 255, alpha: 1)
        case .graphite:
            return UIColor(red: 54 / 255, green: 56 / 255, blue: 62 / 255, alpha: 1)
        case .slate:
            return UIColor(red: 62 / 255, green: 64 / 255, blue: 71 / 255, alpha: 1)
        case .mist:
            return UIColor(red: 72 / 255, green: 75 / 255, blue: 83 / 255, alpha: 1)
        }
    }
}

final class AppAppearanceSettings {
    static let didChangeNotification = Notification.Name("AppAppearanceSettings.didChange")
    nonisolated static let shared = AppAppearanceSettings()

    private nonisolated static let lock = NSLock()
    private nonisolated(unsafe) static var cachedSharedDarkShade: DarkBackgroundShade = {
        let raw = UserDefaults.standard.object(forKey: DefaultKey.darkShade) as? Int
        return raw.flatMap(DarkBackgroundShade.init(rawValue:)) ?? .charcoal
    }()

    private enum DefaultKey {
        static let autoSwitchBackground = "appAppearance.autoSwitchBackground"
        static let manualMode = "appAppearance.manualMode"
        static let darkShade = "appAppearance.darkShade"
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

    /// 让 nonisolated 的 `ReadingColors` 动态取色闭包安全读取当前选中的深色灰度。
    nonisolated static var activeDarkShade: DarkBackgroundShade {
        lock.withLock { cachedSharedDarkShade }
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
            return .charcoal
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
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
        Task { @MainActor in
            AppAppearanceCoordinator.applyToAllWindows()
        }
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
        window.overrideUserInterfaceStyle = settings.overrideUserInterfaceStyle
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
