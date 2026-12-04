//
//  PostSummarySkeletonCell.swift
//  nodeseek
//
//  Created by Codex on 2026/10/31.
//

import UIKit

final class PostSummarySkeletonCell: UITableViewCell {
    static let reuseIdentifier = "PostSummarySkeletonCell"

    private enum Layout {
        static let verticalSpacing: CGFloat = 8
        static let titleHeight: CGFloat = 18
        static let metaHeight: CGFloat = 14
        static let boardWidth: CGFloat = 30
        static let boardHeight: CGFloat = 15
        static let miniAvatarSize: CGFloat = 16
        static let contentInset = UIEdgeInsets(
            top: 12,
            left: 16,
            bottom: 12,
            right: 16
        )
    }

    private let boardPlaceholder = UIView()
    private let avatarPlaceholder = UIView()
    private let titlePlaceholder = UIView()
    private let metaPlaceholder1 = UIView()
    private let metaPlaceholder2 = UIView()

    private var placeholderViews: [UIView] {
        [boardPlaceholder, avatarPlaceholder, titlePlaceholder, metaPlaceholder1, metaPlaceholder2]
    }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            stopPulseAnimation()
        } else {
            startPulseAnimation()
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        startPulseAnimation()
    }

    private func setupUI() {
        selectionStyle = .none
        backgroundColor = .clear
        separatorInset = .zero

        let spacer = UIView()
        let metaStack = UIStackView(arrangedSubviews: [avatarPlaceholder, metaPlaceholder1, spacer, metaPlaceholder2])
        metaStack.axis = .horizontal
        metaStack.spacing = 6
        metaStack.alignment = .center

        let textStack = UIStackView(arrangedSubviews: [titlePlaceholder, metaStack])
        textStack.axis = .vertical
        textStack.spacing = Layout.verticalSpacing
        textStack.alignment = .fill
        textStack.translatesAutoresizingMaskIntoConstraints = false

        boardPlaceholder.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(boardPlaceholder)
        contentView.addSubview(textStack)

        boardPlaceholder.layer.cornerRadius = 4
        avatarPlaceholder.layer.cornerRadius = 4
        titlePlaceholder.layer.cornerRadius = 5
        metaPlaceholder1.layer.cornerRadius = 4
        metaPlaceholder2.layer.cornerRadius = 4
        for view in placeholderViews {
            view.backgroundColor = .systemGray5
            view.clipsToBounds = true
        }

        let inset = Layout.contentInset
        let minHeightConstraint = contentView.heightAnchor.constraint(
            greaterThanOrEqualToConstant: PostListCellStyle.Avatar.skeletonSize + PostListCellStyle.Layout.verticalContentInset * 2
        )
        minHeightConstraint.priority = .defaultHigh
        NSLayoutConstraint.activate([
            minHeightConstraint,
            boardPlaceholder.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: inset.left - 2),
            boardPlaceholder.centerYAnchor.constraint(equalTo: titlePlaceholder.centerYAnchor),
            boardPlaceholder.widthAnchor.constraint(equalToConstant: Layout.boardWidth),
            boardPlaceholder.heightAnchor.constraint(equalToConstant: Layout.boardHeight),

            textStack.leadingAnchor.constraint(equalTo: boardPlaceholder.trailingAnchor, constant: 8),
            textStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -inset.right),
            textStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: inset.top),
            textStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -inset.bottom),

            avatarPlaceholder.widthAnchor.constraint(equalToConstant: Layout.miniAvatarSize),
            avatarPlaceholder.heightAnchor.constraint(equalToConstant: Layout.miniAvatarSize),

            titlePlaceholder.heightAnchor.constraint(equalToConstant: Layout.titleHeight),
            metaPlaceholder1.heightAnchor.constraint(equalToConstant: Layout.metaHeight),
            metaPlaceholder1.widthAnchor.constraint(equalTo: textStack.widthAnchor, multiplier: 0.34),
            metaPlaceholder2.heightAnchor.constraint(equalToConstant: Layout.metaHeight),
            metaPlaceholder2.widthAnchor.constraint(equalTo: textStack.widthAnchor, multiplier: 0.22)
        ])
    }

    private func startPulseAnimation() {
        for view in placeholderViews {
            guard view.layer.animation(forKey: "skeleton_pulse") == nil else { continue }
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue = 1.0
            animation.toValue = 0.45
            animation.duration = 0.8
            animation.autoreverses = true
            animation.repeatCount = .infinity
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            view.layer.add(animation, forKey: "skeleton_pulse")
        }
    }

    private func stopPulseAnimation() {
        for view in placeholderViews {
            view.layer.removeAnimation(forKey: "skeleton_pulse")
        }
    }
}
