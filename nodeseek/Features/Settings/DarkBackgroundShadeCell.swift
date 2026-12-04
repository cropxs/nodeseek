//
//  DarkBackgroundShadeCell.swift
//  nodeseek
//

import UIKit

final class DarkBackgroundShadeCell: UITableViewCell {
    static let reuseIdentifier = "DarkBackgroundShadeCell"

    private let iconView: UIImageView = {
        let imageView = UIImageView(image: UIImage(systemName: "paintpalette"))
        imageView.tintColor = .label
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        return imageView
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "背景灰度"
        label.font = .preferredFont(forTextStyle: .body)
        label.textColor = ReadingColors.text
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let valueLabel: UILabel = {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .subheadline)
        label.textColor = .secondaryLabel
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let swatchStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.distribution = .fill
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }()

    private var onSelectShade: ((DarkBackgroundShade) -> Void)?
    private var selectedShade: DarkBackgroundShade = .ash
    private var optionViews: [DarkBackgroundShadeOptionView] = []

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(selectedShade: DarkBackgroundShade, onSelect: @escaping (DarkBackgroundShade) -> Void) {
        self.selectedShade = selectedShade
        self.onSelectShade = onSelect
        valueLabel.text = selectedShade.title
        for optionView in optionViews {
            optionView.setSelected(optionView.shade == selectedShade)
        }
        refreshTheme()
    }

    func refreshTheme() {
        titleLabel.textColor = ReadingColors.text
        iconView.tintColor = .label
        for optionView in optionViews {
            optionView.refreshTheme()
        }
    }

    private func setupUI() {
        selectionStyle = .none
        accessibilityIdentifier = "settings-dark-background-shade-cell"

        contentView.addSubview(iconView)
        contentView.addSubview(titleLabel)
        contentView.addSubview(valueLabel)
        contentView.addSubview(swatchStackView)

        let allShades = DarkBackgroundShade.allCases
        let splitIndex = (allShades.count + 1) / 2
        let rows = [Array(allShades.prefix(splitIndex)), Array(allShades.dropFirst(splitIndex))]
        for rowShades in rows where !rowShades.isEmpty {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.alignment = .center
            rowStack.distribution = .fillEqually
            rowStack.spacing = 8
            for shade in rowShades {
                let optionView = DarkBackgroundShadeOptionView(shade: shade)
                optionView.addTarget(self, action: #selector(optionTapped(_:)), for: .touchUpInside)
                optionViews.append(optionView)
                rowStack.addArrangedSubview(optionView)
            }
            swatchStackView.addArrangedSubview(rowStack)
        }

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            iconView.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 24),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 15),
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),

            valueLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            valueLabel.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            valueLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 12),

            swatchStackView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            swatchStackView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            swatchStackView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            swatchStackView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12)
        ])
    }

    @objc private func optionTapped(_ sender: DarkBackgroundShadeOptionView) {
        onSelectShade?(sender.shade)
    }
}

private final class DarkBackgroundShadeOptionView: UIControl {
    let shade: DarkBackgroundShade

    private let circleView: UIView = {
        let view = UIView()
        view.layer.cornerRadius = 17
        view.layer.cornerCurve = .continuous
        view.layer.borderWidth = 1
        view.isUserInteractionEnabled = false
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let checkmarkView: UIImageView = {
        let config = UIImage.SymbolConfiguration(pointSize: 13, weight: .bold)
        let view = UIImageView(image: UIImage(systemName: "checkmark", withConfiguration: config))
        view.isUserInteractionEnabled = false
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let nameLabel: UILabel = {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .caption2)
        label.textAlignment = .center
        label.isUserInteractionEnabled = false
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    init(shade: DarkBackgroundShade) {
        self.shade = shade
        super.init(frame: .zero)
        accessibilityIdentifier = "settings-dark-shade-\(shade.rawValue)"
        accessibilityLabel = "背景灰度 \(shade.title)"
        circleView.backgroundColor = shade.baseColor
        checkmarkView.tintColor = shade.usesLightSwatchCheckmark ? .white : .black
        nameLabel.text = shade.title

        addSubview(circleView)
        circleView.addSubview(checkmarkView)
        addSubview(nameLabel)

        NSLayoutConstraint.activate([
            circleView.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            circleView.centerXAnchor.constraint(equalTo: centerXAnchor),
            circleView.widthAnchor.constraint(equalToConstant: 34),
            circleView.heightAnchor.constraint(equalToConstant: 34),

            checkmarkView.centerXAnchor.constraint(equalTo: circleView.centerXAnchor),
            checkmarkView.centerYAnchor.constraint(equalTo: circleView.centerYAnchor),

            nameLabel.topAnchor.constraint(equalTo: circleView.bottomAnchor, constant: 5),
            nameLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            nameLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            nameLabel.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        setSelected(false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setSelected(_ selected: Bool) {
        isSelected = selected
        checkmarkView.isHidden = !selected
        updateSelectionBorder()
        nameLabel.textColor = selected ? ReadingColors.text : .secondaryLabel
        nameLabel.font = selected
            ? .systemFont(ofSize: 11, weight: .semibold)
            : .preferredFont(forTextStyle: .caption2)
    }

    func refreshTheme() {
        updateSelectionBorder()
        nameLabel.textColor = isSelected ? ReadingColors.text : .secondaryLabel
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateSelectionBorder()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) else { return }
        updateSelectionBorder()
        nameLabel.textColor = isSelected ? ReadingColors.text : .secondaryLabel
    }

    private func updateSelectionBorder() {
        let color = isSelected ? ReadingColors.text : UIColor.separator
        circleView.layer.borderColor = color.resolvedColor(with: traitCollection).cgColor
        circleView.layer.borderWidth = isSelected ? 2.5 : 1
    }
}
