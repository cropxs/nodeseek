import UIKit

/// 夜间阅读降低明暗反差，白天继续使用系统动态颜色。
nonisolated enum ReadingColors {
    // 列表未读标题比正文更亮，保留与已读标题的区分。
    static let unreadTitle = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(named: "ReadingUnreadTitle")!.resolvedColor(with: traits)
            : UIColor.label.resolvedColor(with: traits)
    }

    static let text = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(named: "ReadingText")!.resolvedColor(with: traits)
            : UIColor.label.resolvedColor(with: traits)
    }

    static let background = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? AppAppearanceSettings.activeDarkShade.baseColor
            : UIColor.systemBackground.resolvedColor(with: traits)
    }

    static let secondaryBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? AppAppearanceSettings.activeDarkShade.elevatedColor
            : UIColor.secondarySystemBackground.resolvedColor(with: traits)
    }

    static let tertiaryBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? AppAppearanceSettings.activeDarkShade.tertiaryColor
            : UIColor.tertiarySystemBackground.resolvedColor(with: traits)
    }

    static let groupedBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? AppAppearanceSettings.activeDarkShade.baseColor
            : UIColor.systemGroupedBackground.resolvedColor(with: traits)
    }

    static let secondaryGroupedBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? AppAppearanceSettings.activeDarkShade.elevatedColor
            : UIColor.secondarySystemGroupedBackground.resolvedColor(with: traits)
    }

    static let tertiaryGroupedBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? AppAppearanceSettings.activeDarkShade.tertiaryColor
            : UIColor.tertiarySystemGroupedBackground.resolvedColor(with: traits)
    }
}
