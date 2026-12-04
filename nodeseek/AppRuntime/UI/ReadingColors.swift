import UIKit

/// 夜间阅读降低明暗反差并支持自定义灰度，较浅灰度自动切换高对比深色文字。
nonisolated enum ReadingColors {
    private static let lightModeTraits = UITraitCollection(userInterfaceStyle: .light)
    private static let customLightTitle = UIColor(white: 0.96, alpha: 1)
    private static let customLightBody = UIColor(white: 0.92, alpha: 1)
    private static let customDarkTitle = UIColor(red: 17 / 255, green: 18 / 255, blue: 20 / 255, alpha: 1)
    private static let customDarkBody = UIColor(red: 28 / 255, green: 30 / 255, blue: 33 / 255, alpha: 1)

    // 列表未读标题比正文更亮，保留与已读标题的区分。
    static let unreadTitle = UIColor { traits in
        if AppAppearanceSettings.isCustomShadeActive {
            return AppAppearanceSettings.activeDarkShade.prefersLightText
                ? customLightTitle
                : customDarkTitle
        }
        if traits.userInterfaceStyle == .dark {
            return AppAppearanceSettings.activeDarkShade.prefersLightText
                ? UIColor(named: "ReadingUnreadTitle")!.resolvedColor(with: traits)
                : customDarkTitle
        }
        return UIColor.label.resolvedColor(with: lightModeTraits)
    }

    static let text = UIColor { traits in
        if AppAppearanceSettings.isCustomShadeActive {
            return AppAppearanceSettings.activeDarkShade.prefersLightText
                ? customLightBody
                : customDarkBody
        }
        if traits.userInterfaceStyle == .dark {
            return AppAppearanceSettings.activeDarkShade.prefersLightText
                ? UIColor(named: "ReadingText")!.resolvedColor(with: traits)
                : customDarkBody
        }
        return UIColor.label.resolvedColor(with: lightModeTraits)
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
