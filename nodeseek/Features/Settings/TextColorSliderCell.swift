//
//  TextColorSliderCell.swift
//  nodeseek
//

import UIKit

final class TextColorSliderCell: UITableViewCell {
    static let reuseIdentifier = "TextColorSliderCell"

    private let iconView: UIImageView = {
        let imageView = UIImageView(image: UIImage(systemName: "textformat"))
        imageView.tintColor = .label
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        return imageView
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "文字颜色"
        label.font = .preferredFont(forTextStyle: .body)
        label.textColor = ReadingColors.text
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let previewDot: UIView = {
        let view = UIView()
        view.layer.cornerRadius = 7
        view.layer.borderWidth = 1
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let valueLabel: UILabel = {
        let label = UILabel()
        label.font = .monospacedDigitSystemFont(ofSize: 14, weight: .regular)
        label.textColor = .secondaryLabel
        label.textAlignment = .right
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let minDot: UIView = {
        let view = UIView()
        view.backgroundColor = .black
        view.layer.cornerRadius = 6
        view.layer.borderWidth = 1
        view.layer.borderColor = UIColor.separator.cgColor
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let maxDot: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 6
        view.layer.borderWidth = 1
        view.layer.borderColor = UIColor.separator.cgColor
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let slider: UISlider = {
        let slider = UISlider()
        slider.minimumValue = 0
        slider.maximumValue = 1
        slider.isContinuous = true
        slider.minimumTrackTintColor = .secondaryLabel
        slider.maximumTrackTintColor = .quaternaryLabel
        slider.translatesAutoresizingMaskIntoConstraints = false
        return slider
    }()

    private var onValueChanged: ((Double) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(brightness: Double, onValueChanged: @escaping (Double) -> Void) {
        let clamped = min(max(brightness, 0), 1)
        slider.value = Float(clamped)
        self.onValueChanged = onValueChanged
        updateReadout(for: clamped)
        refreshTheme()
    }

    func refreshTheme() {
        titleLabel.textColor = ReadingColors.text
        iconView.tintColor = .label
        let border = UIColor.separator.resolvedColor(with: traitCollection).cgColor
        previewDot.layer.borderColor = border
        minDot.layer.borderColor = border
        maxDot.layer.borderColor = border
    }

    private func setupUI() {
        selectionStyle = .none
        accessibilityIdentifier = "settings-text-color-cell"
        slider.accessibilityIdentifier = "settings-text-color-slider"
        slider.accessibilityLabel = "文字颜色"

        contentView.addSubview(iconView)
        contentView.addSubview(titleLabel)
        contentView.addSubview(previewDot)
        contentView.addSubview(valueLabel)
        contentView.addSubview(minDot)
        contentView.addSubview(slider)
        contentView.addSubview(maxDot)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            iconView.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 24),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 15),
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),

            valueLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            valueLabel.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),

            previewDot.trailingAnchor.constraint(equalTo: valueLabel.leadingAnchor, constant: -6),
            previewDot.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            previewDot.widthAnchor.constraint(equalToConstant: 14),
            previewDot.heightAnchor.constraint(equalToConstant: 14),
            previewDot.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 12),

            minDot.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            minDot.centerYAnchor.constraint(equalTo: slider.centerYAnchor),
            minDot.widthAnchor.constraint(equalToConstant: 12),
            minDot.heightAnchor.constraint(equalToConstant: 12),

            maxDot.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            maxDot.centerYAnchor.constraint(equalTo: slider.centerYAnchor),
            maxDot.widthAnchor.constraint(equalToConstant: 12),
            maxDot.heightAnchor.constraint(equalToConstant: 12),

            slider.leadingAnchor.constraint(equalTo: minDot.trailingAnchor, constant: 10),
            slider.trailingAnchor.constraint(equalTo: maxDot.leadingAnchor, constant: -10),
            slider.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 10),
            slider.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12)
        ])

        slider.addTarget(self, action: #selector(sliderChanged), for: .valueChanged)
    }

    @objc private func sliderChanged() {
        let value = min(max(Double(slider.value), 0), 1)
        updateReadout(for: value)
        onValueChanged?(value)
    }

    private func updateReadout(for value: Double) {
        previewDot.backgroundColor = UIColor(white: value, alpha: 1)
        if value <= 0.015 {
            valueLabel.text = "纯黑"
        } else if value >= 0.985 {
            valueLabel.text = "纯白"
        } else {
            valueLabel.text = "灰度 \(Int((value * 100).rounded()))%"
        }
    }
}
