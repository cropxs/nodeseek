//
//  RecentVisitedPostCell.swift
//  nodeseek
//
//  Created by Codex on 2026/5/2.
//

import UIKit

final class RecentVisitedPostCell: UITableViewCell {
    private enum Layout {
        static let avatarSize: CGFloat = 44
        static let horizontalInset: CGFloat = 16
        static let verticalInset: CGFloat = 10
    }

    private let avatarLoader = AvatarImageLoader.shared
    private var representedPostID: String?
    private var avatarWidthConstraint: NSLayoutConstraint?
    private var avatarHeightConstraint: NSLayoutConstraint?
    private var avatarLeadingConstraint: NSLayoutConstraint?
    private var avatarTopConstraint: NSLayoutConstraint?
    private var avatarBottomConstraint: NSLayoutConstraint?
    private var titleLeadingConstraint: NSLayoutConstraint?
    private var titleTopConstraint: NSLayoutConstraint?
    private var visitedTopConstraint: NSLayoutConstraint?
    private var visitedBottomConstraint: NSLayoutConstraint?

    private let avatarImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.backgroundColor = ReadingColors.secondaryBackground
        imageView.tintColor = .tertiaryLabel
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 10
        imageView.image = UIImage(systemName: "person.crop.square.fill")
        imageView.translatesAutoresizingMaskIntoConstraints = false
        return imageView
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = AppTypography.font(basePointSize: 17)
        label.textColor = ReadingColors.text
        label.numberOfLines = 2
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let visitedLabel: UILabel = {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .footnote)
        label.textColor = .secondaryLabel
        label.numberOfLines = 1
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = ReadingColors.background
        accessoryType = .disclosureIndicator
        selectionStyle = .default
        contentView.addSubview(avatarImageView)
        contentView.addSubview(titleLabel)
        contentView.addSubview(visitedLabel)

        let avatarLeading = avatarImageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: Layout.horizontalInset)
        let avatarTop = avatarImageView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: Layout.verticalInset)
        let avatarWidth = avatarImageView.widthAnchor.constraint(equalToConstant: Layout.avatarSize)
        let avatarHeight = avatarImageView.heightAnchor.constraint(equalToConstant: Layout.avatarSize)
        let avatarBottom = avatarImageView.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -Layout.verticalInset)

        let titleLeading = titleLabel.leadingAnchor.constraint(equalTo: avatarImageView.trailingAnchor, constant: 12)
        let titleTop = titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: Layout.verticalInset)
        let visitedTop = visitedLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4)
        let visitedBottom = visitedLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -Layout.verticalInset)

        self.avatarLeadingConstraint = avatarLeading
        self.avatarTopConstraint = avatarTop
        self.avatarWidthConstraint = avatarWidth
        self.avatarHeightConstraint = avatarHeight
        self.avatarBottomConstraint = avatarBottom
        self.titleLeadingConstraint = titleLeading
        self.titleTopConstraint = titleTop
        self.visitedTopConstraint = visitedTop
        self.visitedBottomConstraint = visitedBottom

        NSLayoutConstraint.activate([
            avatarLeading,
            avatarTop,
            avatarWidth,
            avatarHeight,
            avatarBottom,

            titleLeading,
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            titleTop,

            visitedLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            visitedLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            visitedTop,
            visitedBottom
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        if representedPostID != nil {
            avatarLoader.cancel(on: avatarImageView)
            self.representedPostID = nil
        }
        avatarImageView.image = UIImage(systemName: "person.crop.square.fill")
        titleLabel.text = nil
        visitedLabel.text = nil
    }

    func configure(record: VisitedPostRecord, visitedText: String) {
        let style = HomePostLayoutSettings.shared.currentStyle
        titleLabel.font = style.titleFont()
        titleLabel.numberOfLines = style.titleMaxLines
        visitedLabel.font = style.metadataFont()

        let verticalInset = style.density.verticalInset
        let showsAvatar = style.showsAvatar
        avatarImageView.isHidden = !showsAvatar
        avatarImageView.layer.cornerRadius = style.density.avatarCornerRadius
        avatarWidthConstraint?.constant = showsAvatar ? style.density.avatarSize : 0
        avatarHeightConstraint?.constant = showsAvatar ? style.density.avatarSize : 0
        avatarTopConstraint?.constant = verticalInset
        avatarBottomConstraint?.constant = -verticalInset
        titleLeadingConstraint?.constant = showsAvatar ? style.density.horizontalSpacing : 0
        titleTopConstraint?.constant = verticalInset
        visitedTopConstraint?.constant = style.density.verticalSpacing
        visitedBottomConstraint?.constant = -verticalInset

        representedPostID = record.postID
        titleLabel.text = record.title
        visitedLabel.text = visitedText
        if showsAvatar {
            ImageLoad.url(record.avatarURL)
                .toAvatar(requestID: record.postID)
                .into(avatarImageView)
        }
    }
}
