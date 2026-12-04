//
//  PostSummaryLayout.swift
//  nodeseek
//
//  Created by Codex on 2026/10/31.
//

import UIKit

/// 帖子行的排版结果：拼好的文字、各元素位置和行高。
/// 只做纯计算，可以在后台线程提前生成，主线程滚动时直接取用。
struct PostSummaryLayout: @unchecked Sendable {
    /// 影响排版结果的外部条件，任一变化都要重新计算。
    struct Context: Equatable, @unchecked Sendable {
        let width: CGFloat
        let pointOffset: CGFloat
        let userInterfaceStyle: UIUserInterfaceStyle
        let displayScale: CGFloat
        let specialFollowRules: [SpecialFollowKeywordRule]
        /// 搜索结果里要高亮的关键词；首页等普通列表为空。
        var searchHighlightTerms: [String] = []
        var homeStyle: HomePostLayoutStyle = .default

        @MainActor
        static func current(
            width: CGFloat,
            traitCollection: UITraitCollection,
            searchHighlightTerms: [String] = [],
            homeStyle: HomePostLayoutStyle = .default
        ) -> Context {
            Context(
                width: width,
                pointOffset: AppTextSizeSettings.shared.pointOffset,
                userInterfaceStyle: traitCollection.userInterfaceStyle,
                displayScale: traitCollection.displayScale > 0 ? traitCollection.displayScale : UIScreen.main.scale,
                specialFollowRules: SpecialFollowKeywordStore.shared.rules,
                searchHighlightTerms: searchHighlightTerms,
                homeStyle: homeStyle
            )
        }
    }

    enum Metrics {
        static let verticalSpacing: CGFloat = 5
        static let contentInset = UIEdgeInsets(
            top: PostListCellStyle.Layout.verticalContentInset,
            left: 16,
            bottom: PostListCellStyle.Layout.verticalContentInset,
            right: 12
        )
    }

    let item: PostListItem
    let context: Context
    let boardText: String?
    let boardFont: UIFont
    let title: NSAttributedString
    let metadata: NSAttributedString
    let stats: NSAttributedString
    let boardFrame: CGRect?
    let avatarFrame: CGRect?
    let titleFrame: CGRect
    let metadataFrame: CGRect
    let statsFrame: CGRect
    /// 行内容高度，不含分割线。
    let height: CGFloat

    func matches(_ item: PostListItem, context: Context) -> Bool {
        self.item == item && self.context == context
    }

    static func make(item: PostListItem, context: Context) -> PostSummaryLayout {
        // 符号附件按当前外观栅格化；后台线程没有界面外观，需要显式指定。
        let traits = UITraitCollection(traitsFrom: [
            UITraitCollection(userInterfaceStyle: context.userInterfaceStyle),
            UITraitCollection(displayScale: context.displayScale)
        ])
        let style = context.homeStyle
        let titleFont = style.titleFont(pointOffset: context.pointOffset)
        let metadataFont = style.metadataFont(pointOffset: context.pointOffset)
        let boardFont = PostSummaryText.boardFont(for: titleFont)
        let boardText = PostSummaryText.boardNameText(for: item.post)

        var title = NSAttributedString()
        var metadata = NSAttributedString()
        var stats = NSAttributedString()
        traits.performAsCurrent {
            title = PostSummaryText.titleAttributedText(
                for: item.post,
                isVisited: item.isVisited,
                specialFollowRules: context.specialFollowRules,
                searchHighlightTerms: context.searchHighlightTerms,
                font: titleFont
            )
            metadata = PostSummaryText.authorTimeAttributedText(
                for: item.post,
                specialFollowRules: context.specialFollowRules,
                font: metadataFont,
                showsAuthorName: style.showsAuthorName
            )
            stats = PostSummaryText.statsAttributedText(
                for: item.post,
                font: metadataFont,
                showsViewCount: style.showsViewCount
            )
        }

        let inset = UIEdgeInsets(
            top: style.density.verticalInset,
            left: 16,
            bottom: style.density.verticalInset,
            right: 16
        )
        let textX = inset.left
        let availableWidth = max(0, context.width - textX - inset.right)

        let boardFrame: CGRect?
        let titleWidth: CGFloat
        if let boardText {
            let measured = (boardText as NSString).size(withAttributes: [.font: boardFont])
            let boardWidth = min(availableWidth * 0.4, pixelCeil(measured.width + 12, scale: context.displayScale))
            let boardHeight = pixelCeil(boardFont.lineHeight + 4, scale: context.displayScale)
            let boardX = textX + availableWidth - boardWidth
            let boardY = max(2, inset.top + pixelRound((titleFont.lineHeight - boardHeight) / 2, scale: context.displayScale))
            boardFrame = CGRect(x: boardX, y: boardY, width: boardWidth, height: boardHeight)
            titleWidth = max(0, boardX - 8 - textX)
        } else {
            boardFrame = nil
            titleWidth = availableWidth
        }

        let rawTitleHeight = pixelCeil(
            measurable(title).boundingRect(
                with: CGSize(width: titleWidth, height: CGFloat.greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            ).height,
            scale: context.displayScale
        )
        let titleHeight: CGFloat
        if style.titleMaxLines > 0 {
            let maxLinesHeight = pixelCeil(
                titleFont.lineHeight * CGFloat(style.titleMaxLines),
                scale: context.displayScale
            )
            titleHeight = min(rawTitleHeight, maxLinesHeight)
        } else {
            titleHeight = rawTitleHeight
        }

        // 右侧统计（浏览/回复，不换行）与左侧作者/时间同一行，且右边缘与上方板块框右对齐。
        let statsBounding = measurable(stats).boundingRect(
            with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        let statsWidth = min(availableWidth, pixelCeil(statsBounding.width, scale: context.displayScale))
        let statsHeight = pixelCeil(statsBounding.height, scale: context.displayScale)
        let metadataHeight = pixelCeil(
            measurable(metadata).boundingRect(
                with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            ).height,
            scale: context.displayScale
        )

        let hasAvatar = style.showsAvatar && AuthorDisplayPolicy.isDisplayable(item.post.authorName)
        let miniAvatarSize = style.density.miniAvatarSize
        let metaRowHeight = max(hasAvatar ? miniAvatarSize : 0, max(metadataHeight, statsHeight))

        let titleFrame = CGRect(x: textX, y: inset.top, width: titleWidth, height: titleHeight)
        let metaRowTop = max(titleFrame.maxY, boardFrame?.maxY ?? 0) + style.density.verticalSpacing

        let avatarFrame: CGRect?
        let authorX: CGFloat
        if hasAvatar {
            let avatarY = metaRowTop + pixelRound((metaRowHeight - miniAvatarSize) / 2, scale: context.displayScale)
            avatarFrame = CGRect(x: textX, y: avatarY, width: miniAvatarSize, height: miniAvatarSize)
            authorX = textX + miniAvatarSize + 6
        } else {
            avatarFrame = nil
            authorX = textX
        }

        let statsFrame = CGRect(
            x: textX + availableWidth - statsWidth,
            y: metaRowTop + pixelRound((metaRowHeight - statsHeight) / 2, scale: context.displayScale),
            width: statsWidth,
            height: statsHeight
        )
        let statsGap: CGFloat = statsWidth > 0 ? 10 : 0
        let metadataWidth = max(0, statsFrame.minX - statsGap - authorX)
        let metadataFrame = CGRect(
            x: authorX,
            y: metaRowTop + pixelRound((metaRowHeight - metadataHeight) / 2, scale: context.displayScale),
            width: metadataWidth,
            height: metadataHeight
        )
        let contentBottom = metaRowTop + metaRowHeight

        return PostSummaryLayout(
            item: item,
            context: context,
            boardText: boardText,
            boardFont: boardFont,
            title: title,
            metadata: metadata,
            stats: stats,
            boardFrame: boardFrame,
            avatarFrame: avatarFrame,
            titleFrame: titleFrame,
            metadataFrame: metadataFrame,
            statsFrame: statsFrame,
            height: contentBottom + inset.bottom
        )
    }

    /// 符号附件片段没有字体属性，UILabel 会用默认 17pt 字体参与行高计算；
    /// 测量时补上同样的默认字体，保证算出的高度和 UILabel 实际显示一致。
    private static func measurable(_ text: NSAttributedString) -> NSAttributedString {
        let mutable = NSMutableAttributedString(attributedString: text)
        let fullRange = NSRange(location: 0, length: mutable.length)
        mutable.enumerateAttribute(.font, in: fullRange) { value, range, _ in
            if value == nil {
                mutable.addAttribute(.font, value: labelDefaultFont, range: range)
            }
        }
        return mutable
    }

    private static let labelDefaultFont = UIFont.systemFont(ofSize: 17)

    private static func pixelCeil(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        ceil(value * scale) / scale
    }

    private static func pixelRound(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        let safeScale = max(1, scale)
        return (value * safeScale).rounded() / safeScale
    }
}
