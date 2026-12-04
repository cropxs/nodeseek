import UIKit

/// 背景颜色跟随系统或自定义 10 档灰度，文字颜色由设置中的「文字颜色」滑条手动控制（默认纯黑）。
nonisolated enum ReadingColors {
    static let unreadTitle = UIColor { _ in
        AppAppearanceSettings.activeTextColor
    }

    static let text = UIColor { _ in
        AppAppearanceSettings.activeTextColor
    }

    static let background = UIColor { traits in
        if AppAppearanceSettings.isCustomShadeActive || traits.userInterfaceStyle == .dark {
            return AppAppearanceSettings.activeDarkShade.baseColor
        }
        return UIColor.systemBackground.resolvedColor(with: traits)
    }

    static let secondaryBackground = UIColor { traits in
        if AppAppearanceSettings.isCustomShadeActive || traits.userInterfaceStyle == .dark {
            return AppAppearanceSettings.activeDarkShade.elevatedColor
        }
        return UIColor.secondarySystemBackground.resolvedColor(with: traits)
    }

    static let tertiaryBackground = UIColor { traits in
        if AppAppearanceSettings.isCustomShadeActive || traits.userInterfaceStyle == .dark {
            return AppAppearanceSettings.activeDarkShade.tertiaryColor
        }
        return UIColor.tertiarySystemBackground.resolvedColor(with: traits)
    }

    static let groupedBackground = UIColor { traits in
        if AppAppearanceSettings.isCustomShadeActive || traits.userInterfaceStyle == .dark {
            return AppAppearanceSettings.activeDarkShade.baseColor
        }
        return UIColor.systemGroupedBackground.resolvedColor(with: traits)
    }

    static let secondaryGroupedBackground = UIColor { traits in
        if AppAppearanceSettings.isCustomShadeActive || traits.userInterfaceStyle == .dark {
            return AppAppearanceSettings.activeDarkShade.elevatedColor
        }
        return UIColor.secondarySystemGroupedBackground.resolvedColor(with: traits)
    }

    static let tertiaryGroupedBackground = UIColor { traits in
        if AppAppearanceSettings.isCustomShadeActive || traits.userInterfaceStyle == .dark {
            return AppAppearanceSettings.activeDarkShade.tertiaryColor
        }
        return UIColor.tertiarySystemGroupedBackground.resolvedColor(with: traits)
    }
}
