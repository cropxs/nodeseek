import UIKit

/// 背景颜色跟随系统或自定义 10 档灰度，文字颜色由设置中的「文字颜色」滑条手动控制（默认纯黑）。
nonisolated enum ReadingColors {
    private static let lightTraits = UITraitCollection(userInterfaceStyle: .light)

    static let unreadTitle = UIColor { _ in
        AppAppearanceSettings.activeTextColor
    }

    static let text = UIColor { _ in
        AppAppearanceSettings.activeTextColor
    }

    static let background = UIColor { traits in
        if AppAppearanceSettings.isCustomShadeActive {
            return AppAppearanceSettings.activeDarkShade.baseColor
        }
        if AppAppearanceSettings.isWindowManaged {
            return UIColor.systemBackground.resolvedColor(with: lightTraits)
        }
        return traits.userInterfaceStyle == .dark
            ? AppAppearanceSettings.activeDarkShade.baseColor
            : UIColor.systemBackground.resolvedColor(with: traits)
    }

    static let secondaryBackground = UIColor { traits in
        if AppAppearanceSettings.isCustomShadeActive {
            return AppAppearanceSettings.activeDarkShade.elevatedColor
        }
        if AppAppearanceSettings.isWindowManaged {
            return UIColor.secondarySystemBackground.resolvedColor(with: lightTraits)
        }
        return traits.userInterfaceStyle == .dark
            ? AppAppearanceSettings.activeDarkShade.elevatedColor
            : UIColor.secondarySystemBackground.resolvedColor(with: traits)
    }

    static let tertiaryBackground = UIColor { traits in
        if AppAppearanceSettings.isCustomShadeActive {
            return AppAppearanceSettings.activeDarkShade.tertiaryColor
        }
        if AppAppearanceSettings.isWindowManaged {
            return UIColor.tertiarySystemBackground.resolvedColor(with: lightTraits)
        }
        return traits.userInterfaceStyle == .dark
            ? AppAppearanceSettings.activeDarkShade.tertiaryColor
            : UIColor.tertiarySystemBackground.resolvedColor(with: traits)
    }

    static let groupedBackground = UIColor { traits in
        if AppAppearanceSettings.isCustomShadeActive {
            return AppAppearanceSettings.activeDarkShade.baseColor
        }
        if AppAppearanceSettings.isWindowManaged {
            return UIColor.systemGroupedBackground.resolvedColor(with: lightTraits)
        }
        return traits.userInterfaceStyle == .dark
            ? AppAppearanceSettings.activeDarkShade.baseColor
            : UIColor.systemGroupedBackground.resolvedColor(with: traits)
    }

    static let secondaryGroupedBackground = UIColor { traits in
        if AppAppearanceSettings.isCustomShadeActive {
            return AppAppearanceSettings.activeDarkShade.elevatedColor
        }
        if AppAppearanceSettings.isWindowManaged {
            return UIColor.secondarySystemGroupedBackground.resolvedColor(with: lightTraits)
        }
        return traits.userInterfaceStyle == .dark
            ? AppAppearanceSettings.activeDarkShade.elevatedColor
            : UIColor.secondarySystemGroupedBackground.resolvedColor(with: traits)
    }

    static let tertiaryGroupedBackground = UIColor { traits in
        if AppAppearanceSettings.isCustomShadeActive {
            return AppAppearanceSettings.activeDarkShade.tertiaryColor
        }
        if AppAppearanceSettings.isWindowManaged {
            return UIColor.tertiarySystemGroupedBackground.resolvedColor(with: lightTraits)
        }
        return traits.userInterfaceStyle == .dark
            ? AppAppearanceSettings.activeDarkShade.tertiaryColor
            : UIColor.tertiarySystemGroupedBackground.resolvedColor(with: traits)
    }
}
