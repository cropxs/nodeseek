//
//  DetailLotteryCardCell.swift
//  nodeseek
//

import UIKit

@MainActor
final class DetailLotteryCardCell: UICollectionViewCell {
    static let reuseIdentifier = "DetailLotteryCardCell"

    private let listStack = UIStackView()
    private let cardPadding: CGFloat = 12

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = ReadingColors.background
        listStack.axis = .vertical
        listStack.spacing = 10
        listStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(listStack)
        NSLayoutConstraint.activate([
            listStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            listStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: PostDetailContentLayout.horizontalInset),
            listStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -PostDetailContentLayout.horizontalInset),
            listStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        draws: [LuckyDrawParams],
        entriesByKey: [String: LotteryEntry],
        nowMillis: Int64,
        onToggleWatch: @escaping (LuckyDrawParams, Bool) -> Void,
        onCheckNow: @escaping (LuckyDrawParams) -> Void,
        onOpenOfficial: @escaping (LuckyDrawParams) -> Void,
        onOpenHub: @escaping () -> Void
    ) {
        contentView.backgroundColor = ReadingColors.background
        for subview in listStack.arrangedSubviews {
            listStack.removeArrangedSubview(subview)
            subview.removeFromSuperview()
        }

        for draw in draws {
            let entry = entriesByKey[draw.key]
            let card = UIView()
            card.backgroundColor = ReadingColors.secondaryBackground
            card.layer.cornerRadius = 12
            card.layer.cornerCurve = .continuous

            let badge = UILabel()
            badge.font = .preferredFont(forTextStyle: .caption1)
            badge.textColor = NodeSeekLinkStyle.color
            badge.text = "官方抽奖"

            let statusLabel = UILabel()
            statusLabel.font = .preferredFont(forTextStyle: .caption1)
            statusLabel.setContentHuggingPriority(.required, for: .horizontal)

            let hubButton = UIButton(type: .system)
            hubButton.setTitle("抽奖助手 ›", for: .normal)
            hubButton.titleLabel?.font = .preferredFont(forTextStyle: .caption1)
            hubButton.tintColor = .secondaryLabel
            hubButton.addAction(UIAction { _ in onOpenHub() }, for: .touchUpInside)

            let headerRow = UIStackView(arrangedSubviews: [badge, statusLabel, UIView(), hubButton])
            headerRow.spacing = 8
            headerRow.alignment = .center

            let detailLabel = UILabel()
            detailLabel.font = .preferredFont(forTextStyle: .subheadline)
            detailLabel.textColor = ReadingColors.text
            detailLabel.numberOfLines = 0
            let timeText = LuckyDraw.formatDrawTime(millis: draw.drawAtMillis)
            let dedupeText = draw.dedupeFloors ? "每人限中一次" : "允许重复"
            detailLabel.text = "开奖时间 \(timeText) · 奖品 \(draw.prizeCount) 份 · 第 \(draw.startFloor) 楼起（\(dedupeText)）"

            let primaryButton = UIButton(type: .system)
            var primaryConfig = UIButton.Configuration.filled()
            primaryConfig.cornerStyle = .capsule
            primaryConfig.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
            primaryConfig.baseBackgroundColor = ReadingColors.text
            primaryConfig.baseForegroundColor = ReadingColors.background

            let officialButton = UIButton(type: .system)
            var officialConfig = UIButton.Configuration.bordered()
            officialConfig.title = "官网公证页"
            officialConfig.cornerStyle = .capsule
            officialConfig.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
            officialConfig.baseForegroundColor = ReadingColors.text
            officialButton.configuration = officialConfig
            officialButton.titleLabel?.font = .preferredFont(forTextStyle: .caption1)
            officialButton.addAction(UIAction { _ in onOpenOfficial(draw) }, for: .touchUpInside)

            let isDue = nowMillis > draw.drawAtMillis
            if let entry {
                if let outcome = entry.outcome {
                    switch outcome {
                    case .won:
                        let floors = entry.winningFloors.map { "#\($0)" }.joined(separator: "、")
                        statusLabel.text = floors.isEmpty ? "已中奖" : "已中奖 \(floors)"
                        statusLabel.textColor = .systemGreen
                    case .lost:
                        statusLabel.text = "未中奖"
                        statusLabel.textColor = .secondaryLabel
                    case .notEntered:
                        statusLabel.text = "未参与"
                        statusLabel.textColor = .tertiaryLabel
                    }
                    primaryConfig.title = "查看结果"
                    primaryButton.addAction(UIAction { _ in onOpenHub() }, for: .touchUpInside)
                } else {
                    statusLabel.text = isDue ? "已到开奖时间" : "已开启提醒"
                    statusLabel.textColor = isDue ? .systemOrange : NodeSeekLinkStyle.color
                    if isDue {
                        primaryConfig.title = entry.failure != nil ? "重试查奖" : "立即查奖"
                        primaryButton.addAction(UIAction { _ in onCheckNow(draw) }, for: .touchUpInside)
                    } else {
                        primaryConfig.title = "取消提醒"
                        primaryConfig.baseBackgroundColor = .tertiarySystemFill
                        primaryConfig.baseForegroundColor = ReadingColors.text
                        primaryButton.addAction(UIAction { _ in onToggleWatch(draw, false) }, for: .touchUpInside)
                    }
                }
            } else {
                statusLabel.text = isDue ? "已到期" : "未订阅提醒"
                statusLabel.textColor = .secondaryLabel
                primaryConfig.title = isDue ? "查询中奖结果" : "开启开奖提醒"
                primaryButton.addAction(UIAction { _ in onToggleWatch(draw, true) }, for: .touchUpInside)
            }
            primaryButton.configuration = primaryConfig
            primaryButton.titleLabel?.font = .preferredFont(forTextStyle: .caption1)

            let buttonRow = UIStackView(arrangedSubviews: [primaryButton, officialButton, UIView()])
            buttonRow.spacing = 8
            buttonRow.alignment = .center

            let innerStack = UIStackView(arrangedSubviews: [headerRow, detailLabel, buttonRow])
            innerStack.axis = .vertical
            innerStack.spacing = 8
            innerStack.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(innerStack)
            NSLayoutConstraint.activate([
                innerStack.topAnchor.constraint(equalTo: card.topAnchor, constant: cardPadding),
                innerStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: cardPadding),
                innerStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -cardPadding),
                innerStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -cardPadding)
            ])
            listStack.addArrangedSubview(card)
        }
    }

    func measuredHeight(width: CGFloat) -> CGFloat {
        let target = CGSize(width: max(1, width), height: UIView.layoutFittingCompressedSize.height)
        return ceil(contentView.systemLayoutSizeFitting(
            target,
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height)
    }
}
