//
//  UserContentListChrome.swift
//  nodeseek
//
//  Created by Codex on 2026/5/11.
//

import UIKit

nonisolated enum UserContentL10n {
    static func text(_ key: String, bundle: Bundle = .main) -> String {
        bundle.localizedString(forKey: key, value: key, table: "UserContent")
    }
}

/// 列表为空时的说明：图标 + 标题 + 一句引导。
final class UserContentEmptyView: UIStackView {
    init(symbolName: String, title: String, message: String, accessibilityIdentifier: String) {
        super.init(frame: .zero)
        axis = .vertical
        alignment = .center
        spacing = 8
        isHidden = true
        self.accessibilityIdentifier = accessibilityIdentifier
        translatesAutoresizingMaskIntoConstraints = false

        let imageView = UIImageView(image: UIImage(
            systemName: symbolName,
            withConfiguration: UIImage.SymbolConfiguration(textStyle: .largeTitle, scale: .large)
        ))
        imageView.tintColor = .tertiaryLabel
        imageView.adjustsImageSizeForAccessibilityContentSizeCategory = true
        imageView.isAccessibilityElement = false

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .headline)
        titleLabel.textColor = ReadingColors.text
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        titleLabel.adjustsFontForContentSizeCategory = true

        let messageLabel = UILabel()
        messageLabel.text = message
        messageLabel.font = .preferredFont(forTextStyle: .subheadline)
        messageLabel.textColor = .secondaryLabel
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.adjustsFontForContentSizeCategory = true

        addArrangedSubview(imageView)
        setCustomSpacing(14, after: imageView)
        addArrangedSubview(titleLabel)
        addArrangedSubview(messageLabel)
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

enum UserContentDisplayMode {
    case content
    case skeleton
    case firstPageError
}

final class UserContentErrorView: UIStackView {
    let messageLabel = UILabel()
    private let retryButton = UIButton(type: .system)
    private let copyDiagnosticButton = UIButton(type: .system)
    private let exportDiagnosticButton = UIButton(type: .system)
    private let diagnosticButtonRow = UIStackView()
    private var diagnosticText: String?
    var onRetry: (() -> Void)?

    init(accessibilityIdentifier: String) {
        super.init(frame: .zero)
        axis = .vertical
        alignment = .center
        spacing = 10
        isHidden = true
        self.accessibilityIdentifier = accessibilityIdentifier
        translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = UILabel()
        titleLabel.text = UserContentL10n.text("加载失败")
        titleLabel.font = .preferredFont(forTextStyle: .headline)
        titleLabel.textColor = ReadingColors.text
        titleLabel.adjustsFontForContentSizeCategory = true

        messageLabel.font = .preferredFont(forTextStyle: .subheadline)
        messageLabel.textColor = .secondaryLabel
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.adjustsFontForContentSizeCategory = true

        var configuration = UIButton.Configuration.filled()
        configuration.title = UserContentL10n.text("重试")
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 18, bottom: 8, trailing: 18)
        retryButton.configuration = configuration
        retryButton.addTarget(self, action: #selector(retryTapped), for: .touchUpInside)

        var copyConfiguration = UIButton.Configuration.tinted()
        copyConfiguration.title = "复制诊断信息"
        copyConfiguration.cornerStyle = .capsule
        copyConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14)
        copyDiagnosticButton.configuration = copyConfiguration
        copyDiagnosticButton.addTarget(self, action: #selector(copyDiagnosticTapped), for: .touchUpInside)

        var exportConfiguration = UIButton.Configuration.tinted()
        exportConfiguration.title = "导出诊断报告"
        exportConfiguration.cornerStyle = .capsule
        exportConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14)
        exportDiagnosticButton.configuration = exportConfiguration
        exportDiagnosticButton.addTarget(self, action: #selector(exportDiagnosticTapped), for: .touchUpInside)

        diagnosticButtonRow.axis = .horizontal
        diagnosticButtonRow.spacing = 8
        diagnosticButtonRow.alignment = .center
        diagnosticButtonRow.isHidden = true
        diagnosticButtonRow.addArrangedSubview(copyDiagnosticButton)
        diagnosticButtonRow.addArrangedSubview(exportDiagnosticButton)

        addArrangedSubview(titleLabel)
        addArrangedSubview(messageLabel)
        addArrangedSubview(retryButton)
        addArrangedSubview(diagnosticButtonRow)
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setCopyDiagnosticText(_ text: String?) {
        diagnosticText = text
        let hidden = (text?.isEmpty ?? true)
        copyDiagnosticButton.isHidden = hidden
        exportDiagnosticButton.isHidden = hidden
        diagnosticButtonRow.isHidden = hidden
    }

    @objc private func retryTapped() {
        onRetry?()
    }

    @objc private func copyDiagnosticTapped() {
        guard let diagnosticText else { return }
        UIPasteboard.general.string = diagnosticText
    }

    @objc private func exportDiagnosticTapped() {
        hostViewController()?.presentNetworkDiagnosticExport(sourceView: exportDiagnosticButton)
    }

    private func hostViewController() -> UIViewController? {
        var responder: UIResponder? = next
        while let current = responder {
            if let viewController = current as? UIViewController {
                return viewController
            }
            responder = current.next
        }
        return nil
    }
}

final class UserContentFooterView: UIView {
    private let indicator = UIActivityIndicatorView(style: .medium)

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 1, height: 56))
        indicator.hidesWhenStopped = true
        indicator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(indicator)
        NSLayoutConstraint.activate([
            indicator.centerXAnchor.constraint(equalTo: centerXAnchor),
            indicator.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func startAnimating() {
        indicator.startAnimating()
    }

    func stopAnimating() {
        indicator.stopAnimating()
    }
}
