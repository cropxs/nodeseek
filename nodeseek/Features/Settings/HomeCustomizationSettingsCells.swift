//
//  HomeCustomizationSettingsCells.swift
//  nodeseek
//
//  Created by Codex on 2026/12/4.
//

import UIKit

final class HomeCustomizationPreviewCell: UITableViewCell {
    static let reuseIdentifier = "HomeCustomizationPreviewCell"

    private let previewCardView: UIView = {
        let view = UIView()
        view.backgroundColor = ReadingColors.secondaryGroupedBackground
        view.layer.cornerRadius = 10
        view.layer.cornerCurve = .continuous
        view.layer.borderWidth = 0.5
        view.layer.borderColor = UIColor.separator.cgColor
        view.clipsToBounds = true
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let badgeLabel: UILabel = {
        let label = UILabel()
        label.text = "实时预览（双行对比效果）"
        label.font = .preferredFont(forTextStyle: .caption2)
        label.textColor = .secondaryLabel
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let firstBoardLabel: UILabel = {
        let label = UILabel()
        label.textColor = .secondaryLabel
        label.textAlignment = .center
        label.baselineAdjustment = .alignCenters
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.75
        label.backgroundColor = .clear
        label.layer.cornerRadius = 4
        label.layer.cornerCurve = .continuous
        label.layer.masksToBounds = true
        label.layer.borderWidth = 0.75
        label.numberOfLines = 1
        return label
    }()

    private let firstAvatarView: UIView = {
        let view = UIView()
        view.backgroundColor = .systemGray4
        return view
    }()

    private let firstTitleLabel: UILabel = {
        let label = UILabel()
        label.lineBreakMode = .byTruncatingTail
        return label
    }()

    private let firstMetadataLabel: UILabel = {
        let label = UILabel()
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        return label
    }()

    private let firstStatsLabel: UILabel = {
        let label = UILabel()
        label.numberOfLines = 1
        return label
    }()

    private let separatorView: UIView = {
        let view = UIView()
        view.backgroundColor = .separator
        return view
    }()

    private let secondBoardLabel: UILabel = {
        let label = UILabel()
        label.textColor = .secondaryLabel
        label.textAlignment = .center
        label.baselineAdjustment = .alignCenters
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.75
        label.backgroundColor = .clear
        label.layer.cornerRadius = 4
        label.layer.cornerCurve = .continuous
        label.layer.masksToBounds = true
        label.layer.borderWidth = 0.75
        label.numberOfLines = 1
        return label
    }()

    private let secondAvatarView: UIView = {
        let view = UIView()
        view.backgroundColor = .systemGray4
        return view
    }()

    private let secondTitleLabel: UILabel = {
        let label = UILabel()
        label.lineBreakMode = .byTruncatingTail
        return label
    }()

    private let secondMetadataLabel: UILabel = {
        let label = UILabel()
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        return label
    }()

    private let secondStatsLabel: UILabel = {
        let label = UILabel()
        label.numberOfLines = 1
        return label
    }()

    private var currentStyle: HomePostLayoutStyle = .default
    private var heightConstraint: NSLayoutConstraint?
    private var lastLayoutWidth: CGFloat = 0
    private var lastLayoutStyle: HomePostLayoutStyle?
    private var lastInterfaceStyle: UIUserInterfaceStyle = .unspecified

    private static let samplePosts: [PostSummary] = [
        PostSummary(
            id: "preview-1",
            title: "[分享] 刚调整完首页帖子排版，一屏能多看不少帖子，长标题也能直观对比换行与紧凑度",
            url: NodeSeekSite.baseURL,
            authorName: "NodeSeeker",
            nodeName: "日常",
            replyCount: 42,
            viewCount: 1280,
            lastActivityText: "3分钟前",
            isPinned: true
        ),
        PostSummary(
            id: "preview-2",
            title: "Cloudflare 会话稳定性优化与自签打包说明",
            url: NodeSeekSite.baseURL,
            authorName: "Mist",
            nodeName: "技术",
            replyCount: 18,
            viewCount: 530,
            lastActivityText: "12分钟前"
        )
    ]

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with style: HomePostLayoutStyle) {
        currentStyle = style
        lastLayoutStyle = nil
        updatePreviewLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updatePreviewLayout()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle else { return }
        previewCardView.layer.borderColor = UIColor.separator.cgColor
        lastLayoutStyle = nil
        updatePreviewLayout()
    }

    private func setupUI() {
        selectionStyle = .none
        accessibilityIdentifier = "settings-home-customization-preview-cell"

        contentView.addSubview(badgeLabel)
        contentView.addSubview(previewCardView)

        [
            firstBoardLabel, firstAvatarView, firstTitleLabel, firstMetadataLabel, firstStatsLabel,
            separatorView,
            secondBoardLabel, secondAvatarView, secondTitleLabel, secondMetadataLabel, secondStatsLabel
        ].forEach { previewCardView.addSubview($0) }

        let cardHeight = previewCardView.heightAnchor.constraint(equalToConstant: 120)
        cardHeight.priority = .defaultHigh
        heightConstraint = cardHeight

        NSLayoutConstraint.activate([
            badgeLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            badgeLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            badgeLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            previewCardView.topAnchor.constraint(equalTo: badgeLabel.bottomAnchor, constant: 6),
            previewCardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            previewCardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            previewCardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
            cardHeight
        ])
    }

    private func updatePreviewLayout() {
        let availableWidth = max(240, contentView.bounds.width - 32)
        guard availableWidth != lastLayoutWidth
            || currentStyle != lastLayoutStyle
            || traitCollection.userInterfaceStyle != lastInterfaceStyle else {
            return
        }
        lastLayoutWidth = availableWidth
        lastLayoutStyle = currentStyle
        lastInterfaceStyle = traitCollection.userInterfaceStyle

        let context = PostSummaryLayout.Context.current(
            width: availableWidth,
            traitCollection: traitCollection,
            homeStyle: currentStyle
        )
        let firstLayout = PostSummaryLayout.make(item: PostListItem(post: Self.samplePosts[0], isVisited: false), context: context)
        let secondLayout = PostSummaryLayout.make(item: PostListItem(post: Self.samplePosts[1], isVisited: true), context: context)

        apply(
            layout: firstLayout,
            boardLabel: firstBoardLabel,
            avatarView: firstAvatarView,
            titleLabel: firstTitleLabel,
            metadataLabel: firstMetadataLabel,
            statsLabel: firstStatsLabel,
            yOffset: 0
        )
        let scale = max(1, context.displayScale)
        let separatorHeight = currentStyle.showsSeparator ? (1 / scale) : 0
        separatorView.isHidden = !currentStyle.showsSeparator
        separatorView.frame = CGRect(
            x: firstLayout.titleFrame.minX,
            y: firstLayout.height,
            width: availableWidth - firstLayout.titleFrame.minX,
            height: separatorHeight
        )

        let secondOffset = firstLayout.height + separatorHeight
        apply(
            layout: secondLayout,
            boardLabel: secondBoardLabel,
            avatarView: secondAvatarView,
            titleLabel: secondTitleLabel,
            metadataLabel: secondMetadataLabel,
            statsLabel: secondStatsLabel,
            yOffset: secondOffset
        )

        let totalHeight = secondOffset + secondLayout.height
        if abs((heightConstraint?.constant ?? 0) - totalHeight) > 0.5 {
            heightConstraint?.constant = totalHeight
        }
    }

    private func apply(
        layout: PostSummaryLayout,
        boardLabel: UILabel,
        avatarView: UIView,
        titleLabel: UILabel,
        metadataLabel: UILabel,
        statsLabel: UILabel,
        yOffset: CGFloat
    ) {
        if let boardText = layout.boardText, let boardFrame = layout.boardFrame {
            boardLabel.isHidden = false
            boardLabel.font = layout.boardFont
            boardLabel.text = boardText
            boardLabel.layer.borderColor = UIColor.separator.resolvedColor(with: traitCollection).cgColor
            boardLabel.frame = boardFrame.offsetBy(dx: 0, dy: yOffset)
        } else {
            boardLabel.isHidden = true
            boardLabel.text = nil
        }
        if let avatarFrame = layout.avatarFrame {
            avatarView.isHidden = false
            avatarView.frame = avatarFrame.offsetBy(dx: 0, dy: yOffset)
            avatarView.layer.cornerRadius = currentStyle.density.miniAvatarCornerRadius
            avatarView.layer.masksToBounds = true
        } else {
            avatarView.isHidden = true
        }
        titleLabel.numberOfLines = currentStyle.titleMaxLines
        titleLabel.attributedText = layout.title
        titleLabel.frame = layout.titleFrame.offsetBy(dx: 0, dy: yOffset)

        metadataLabel.attributedText = layout.metadata
        metadataLabel.frame = layout.metadataFrame.offsetBy(dx: 0, dy: yOffset)

        statsLabel.attributedText = layout.stats
        statsLabel.frame = layout.statsFrame.offsetBy(dx: 0, dy: yOffset)
    }
}

final class HomeCustomizationSegmentedCell: UITableViewCell {
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .body)
        label.textColor = ReadingColors.text
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let segmentedControl: UISegmentedControl = {
        let control = UISegmentedControl()
        control.translatesAutoresizingMaskIntoConstraints = false
        return control
    }()

    private var onSelectionChanged: ((Int) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        title: String,
        items: [String],
        selectedIndex: Int,
        accessibilityIdentifier: String,
        onSelectionChanged: @escaping (Int) -> Void
    ) {
        titleLabel.text = title
        self.onSelectionChanged = onSelectionChanged
        self.accessibilityIdentifier = accessibilityIdentifier
        segmentedControl.removeAllSegments()
        for (index, item) in items.enumerated() {
            segmentedControl.insertSegment(withTitle: item, at: index, animated: false)
        }
        segmentedControl.selectedSegmentIndex = items.indices.contains(selectedIndex) ? selectedIndex : UISegmentedControl.noSegment
        segmentedControl.accessibilityIdentifier = "\(accessibilityIdentifier)-control"
    }

    private func setupUI() {
        selectionStyle = .none
        let stack = UIStackView(arrangedSubviews: [titleLabel, segmentedControl])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16)
        ])
        segmentedControl.addTarget(self, action: #selector(valueChanged), for: .valueChanged)
    }

    @objc private func valueChanged() {
        onSelectionChanged?(segmentedControl.selectedSegmentIndex)
    }
}

final class HomeCustomizationStepperCell: UITableViewCell {
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .body)
        label.textColor = ReadingColors.text
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let valueLabel: UILabel = {
        let label = UILabel()
        label.font = .monospacedDigitSystemFont(ofSize: 15, weight: .regular)
        label.textColor = .secondaryLabel
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let stepper: UIStepper = {
        let stepper = UIStepper()
        stepper.stepValue = 1
        stepper.translatesAutoresizingMaskIntoConstraints = false
        return stepper
    }()

    private var onValueChanged: ((Double) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        title: String,
        valueText: String,
        minimumValue: Double,
        maximumValue: Double,
        value: Double,
        accessibilityIdentifier: String,
        onValueChanged: @escaping (Double) -> Void
    ) {
        titleLabel.text = title
        valueLabel.text = valueText
        stepper.minimumValue = minimumValue
        stepper.maximumValue = maximumValue
        stepper.value = value
        self.onValueChanged = onValueChanged
        self.accessibilityIdentifier = accessibilityIdentifier
        stepper.accessibilityIdentifier = "\(accessibilityIdentifier)-stepper"
    }

    private func setupUI() {
        selectionStyle = .none
        let rightStack = UIStackView(arrangedSubviews: [valueLabel, stepper])
        rightStack.axis = .horizontal
        rightStack.alignment = .center
        rightStack.spacing = 10

        let rowStack = UIStackView(arrangedSubviews: [titleLabel, rightStack])
        rowStack.axis = .horizontal
        rowStack.alignment = .center
        rowStack.spacing = 8
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(rowStack)

        NSLayoutConstraint.activate([
            rowStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            rowStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            rowStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            rowStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16)
        ])
        stepper.addTarget(self, action: #selector(stepperChanged), for: .valueChanged)
    }

    @objc private func stepperChanged() {
        onValueChanged?(stepper.value)
    }
}

final class HomeCustomizationSliderCell: UITableViewCell {
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .body)
        label.textColor = ReadingColors.text
        return label
    }()

    private let valueLabel: UILabel = {
        let label = UILabel()
        label.font = .monospacedDigitSystemFont(ofSize: 15, weight: .regular)
        label.textColor = .secondaryLabel
        label.textAlignment = .right
        return label
    }()

    private let slider: UISlider = {
        let slider = UISlider()
        slider.isContinuous = true
        return slider
    }()

    private var onValueChanged: ((Float) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        title: String,
        minimumValue: Float,
        maximumValue: Float,
        value: Float,
        accessibilityIdentifier: String,
        onValueChanged: @escaping (Float) -> Void
    ) {
        titleLabel.text = title
        slider.minimumValue = minimumValue
        slider.maximumValue = maximumValue
        slider.value = value
        valueLabel.text = Self.percentText(for: value)
        self.onValueChanged = onValueChanged
        self.accessibilityIdentifier = accessibilityIdentifier
        slider.accessibilityIdentifier = "\(accessibilityIdentifier)-slider"
    }

    private func setupUI() {
        selectionStyle = .none
        let topRow = UIStackView(arrangedSubviews: [titleLabel, valueLabel])
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = 8

        let container = UIStackView(arrangedSubviews: [topRow, slider])
        container.axis = .vertical
        container.spacing = 6
        container.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(container)

        NSLayoutConstraint.activate([
            container.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            container.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
            container.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            container.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16)
        ])
        slider.addTarget(self, action: #selector(sliderChanged), for: .valueChanged)
    }

    @objc private func sliderChanged() {
        valueLabel.text = Self.percentText(for: slider.value)
        onValueChanged?(slider.value)
    }

    private static func percentText(for value: Float) -> String {
        "\(Int((value * 100).rounded()))%"
    }
}
