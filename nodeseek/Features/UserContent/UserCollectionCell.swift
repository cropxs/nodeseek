import UIKit

final class UserCollectionCell: UITableViewCell {
    private let card = UIView()
    private let title = UILabel()
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.forward"))
    private var appliedOffset: CGFloat?
    private var appliedCategory: UIContentSizeCategory?
    private var appliedStyle: HomePostLayoutStyle?
    private var titleTopConstraint: NSLayoutConstraint?
    private var titleBottomConstraint: NSLayoutConstraint?
    private var cardTopConstraint: NSLayoutConstraint?
    private var cardBottomConstraint: NSLayoutConstraint?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear
        card.backgroundColor = ReadingColors.secondaryGroupedBackground
        card.layer.cornerRadius = 14
        card.layer.cornerCurve = .continuous
        card.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(card)
        title.textColor = ReadingColors.text
        title.numberOfLines = 3
        chevron.tintColor = .tertiaryLabel
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)
        title.translatesAutoresizingMaskIntoConstraints = false
        chevron.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(title)
        card.addSubview(chevron)
        let cardTop = card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 5)
        let cardBottom = card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -5)
        let titleTop = title.topAnchor.constraint(equalTo: card.topAnchor, constant: 14)
        let titleBottom = title.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14)
        cardTopConstraint = cardTop
        cardBottomConstraint = cardBottom
        titleTopConstraint = titleTop
        titleBottomConstraint = titleBottom

        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            cardTop,
            cardBottom,
            title.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            title.trailingAnchor.constraint(equalTo: chevron.leadingAnchor, constant: -10),
            titleTop,
            titleBottom,
            chevron.centerYAnchor.constraint(equalTo: title.centerYAnchor),
            chevron.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14)
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ record: UserCollectionRecord) {
        title.text = record.title
        applyTypography()
        accessibilityIdentifier = "user-collection-post-\(record.postID)"
        accessibilityLabel = record.title
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory { applyTypography() }
    }

    private func applyTypography() {
        let offset = AppTextSizeSettings.shared.pointOffset
        let category = traitCollection.preferredContentSizeCategory
        let style = HomePostLayoutSettings.shared.currentStyle
        guard appliedOffset != offset || appliedCategory != category || appliedStyle != style else { return }
        appliedOffset = offset
        appliedCategory = category
        appliedStyle = style
        title.numberOfLines = style.titleMaxLines
        title.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: style.titleFont(pointOffset: offset), compatibleWith: traitCollection)
        let font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: style.metadataFont(pointOffset: offset), compatibleWith: traitCollection)
        chevron.preferredSymbolConfiguration = UIImage.SymbolConfiguration(font: font, scale: .small)

        let cardInset = max(3, style.density.verticalInset - 2)
        let titleInset = style.density.verticalInset + 4
        cardTopConstraint?.constant = cardInset
        cardBottomConstraint?.constant = -cardInset
        titleTopConstraint?.constant = titleInset
        titleBottomConstraint?.constant = -titleInset
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)
        card.backgroundColor = highlighted ? ReadingColors.tertiaryGroupedBackground : ReadingColors.secondaryGroupedBackground
    }
}

final class UserCollectionSkeletonCell: UserContentSkeletonCell {
    override var showsCard: Bool { true }
}

class UserContentSkeletonCell: UITableViewCell {
    var showsCard: Bool { false }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear
        accessibilityElementsHidden = true
        let skeleton = UserListSkeletonView(style: .collection, rowCount: 1)
        skeleton.backgroundColor = showsCard ? ReadingColors.secondaryGroupedBackground : .clear
        skeleton.layer.cornerRadius = 14
        skeleton.layer.cornerCurve = .continuous
        skeleton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(skeleton)
        NSLayoutConstraint.activate([
            skeleton.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: showsCard ? 16 : 0),
            skeleton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: showsCard ? -16 : 0),
            skeleton.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 5),
            skeleton.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -5)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
