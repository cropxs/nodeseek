//
//  LuckyDrawGeneratorViewController.swift
//  nodeseek
//

import UIKit

@MainActor
final class LuckyDrawGeneratorViewController: UITableViewController {
    private enum Section: Int, CaseIterable {
        case intro
        case parameters
        case submit
        case result
    }

    private let service: LotteryService
    private let postIDField = UITextField()
    private let prizeCountField = UITextField()
    private let startFloorField = UITextField()
    private let drawDatePicker = UIDatePicker()
    private let dedupeSwitch = UISwitch()
    private var generatedLink: String?
    private var generatedParams: LuckyDrawParams?
    private var appearanceObserver: NSObjectProtocol?

    init(
        service: LotteryService = .shared,
        initialPostID: Int? = nil
    ) {
        self.service = service
        super.init(style: .insetGrouped)
        title = "发起抽奖"
        if let initialPostID, initialPostID > 0 {
            postIDField.text = String(initialPostID)
        }
        prizeCountField.text = "1"
        startFloorField.text = "1"
        let defaultMillis = LuckyDraw.defaultTomorrowHourlyMillis()
        drawDatePicker.date = Date(timeIntervalSince1970: TimeInterval(defaultMillis) / 1000.0)
        dedupeSwitch.isOn = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let appearanceObserver {
            NotificationCenter.default.removeObserver(appearanceObserver)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = ReadingColors.groupedBackground
        tableView.backgroundColor = ReadingColors.groupedBackground
        view.accessibilityIdentifier = "lucky-draw-generator-view"
        configureInputs()

        let dismissTap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        dismissTap.cancelsTouchesInView = false
        view.addGestureRecognizer(dismissTap)

        appearanceObserver = NotificationCenter.default.addObserver(
            forName: AppAppearanceSettings.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.applyTheme()
            }
        }
    }

    private func configureInputs() {
        for field in [postIDField, prizeCountField, startFloorField] {
            field.keyboardType = .numberPad
            field.textAlignment = .right
            field.clearButtonMode = .whileEditing
            field.textColor = ReadingColors.text
        }
        postIDField.placeholder = "必填，例如 1024765"
        postIDField.accessibilityIdentifier = "lucky-generator-post-id-field"
        prizeCountField.placeholder = "1-999"
        prizeCountField.accessibilityIdentifier = "lucky-generator-prize-count-field"
        startFloorField.placeholder = "例如 1"
        startFloorField.accessibilityIdentifier = "lucky-generator-start-floor-field"

        drawDatePicker.datePickerMode = .dateAndTime
        drawDatePicker.preferredDatePickerStyle = .compact
        drawDatePicker.minimumDate = Date(timeIntervalSince1970: 1_595_431_050)
        drawDatePicker.accessibilityIdentifier = "lucky-generator-date-picker"

        dedupeSwitch.accessibilityIdentifier = "lucky-generator-dedupe-switch"
    }

    private func applyTheme() {
        view.backgroundColor = ReadingColors.groupedBackground
        for field in [postIDField, prizeCountField, startFloorField] {
            field.textColor = ReadingColors.text
        }
        AppAppearanceCoordinator.refreshTableViewAppearance(
            tableView,
            backgroundColor: ReadingColors.groupedBackground,
            cellBackgroundColor: ReadingColors.secondaryGroupedBackground
        )
        tableView.reloadData()
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    private func generateTapped() {
        view.endEditing(true)
        guard let postID = Int(postIDField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""),
              postID > 0 else {
            showAlert(title: "请输入帖子 ID", message: "请先填写需要绑定抽奖的帖子纯数字 ID。")
            return
        }
        let prizeCount = min(
            LuckyDraw.maxPrizeCount,
            max(1, Int(prizeCountField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 1)
        )
        let startFloor = max(
            0,
            Int(startFloorField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 1
        )
        let drawAtMillis = Int64((drawDatePicker.date.timeIntervalSince1970 * 1000.0).rounded())
        let params = LuckyDrawParams(
            postID: postID,
            drawAtMillis: drawAtMillis,
            prizeCount: prizeCount,
            startFloor: startFloor,
            dedupeFloors: dedupeSwitch.isOn
        )
        generatedParams = params
        generatedLink = LuckyDraw.link(for: params)
        tableView.reloadData()
    }

    private func watchGeneratedDraw() {
        guard let params = generatedParams else { return }
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.service.watch(draw: params, title: "帖子 #\(params.postID)")
                self.showAlert(title: "已加入抽奖提醒", message: "可在「抽奖助手」查看开奖倒计时与中奖结果。")
            } catch {
                self.showAlert(title: "开启失败", message: error.localizedDescription)
            }
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "确定", style: .default))
        present(alert, animated: true)
    }

    // MARK: - UITableViewDataSource & Delegate

    override func numberOfSections(in tableView: UITableView) -> Int {
        generatedLink == nil ? 3 : 4
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch Section(rawValue: section) {
        case .intro: return 1
        case .parameters: return 5
        case .submit: return 1
        case .result: return 4
        case .none: return 0
        }
    }

    override func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        cell.backgroundColor = ReadingColors.secondaryGroupedBackground
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch Section(rawValue: indexPath.section) {
        case .intro:
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            cell.selectionStyle = .none
            cell.textLabel?.numberOfLines = 0
            cell.textLabel?.font = .preferredFont(forTextStyle: .footnote)
            cell.textLabel?.textColor = .secondaryLabel
            cell.textLabel?.text = "NodeSeek 官方 /lucky 公证链接会记录帖子 ID、截止时间、中奖人数、起始楼层及去重规则，可发布在帖子内供所有人核对。"
            return cell

        case .parameters:
            switch indexPath.row {
            case 0:
                return fieldCell(title: "帖子 ID", field: postIDField)
            case 1:
                let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
                cell.selectionStyle = .none
                cell.textLabel?.text = "开奖时间"
                cell.textLabel?.textColor = ReadingColors.text
                cell.accessoryView = drawDatePicker
                return cell
            case 2:
                return fieldCell(title: "中奖人数", field: prizeCountField)
            case 3:
                return fieldCell(title: "起始楼层", field: startFloorField)
            default:
                let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
                cell.selectionStyle = .none
                cell.textLabel?.text = "每人限中一次"
                cell.textLabel?.textColor = ReadingColors.text
                cell.detailTextLabel?.text = "开启后同一 UID 多次回帖仅按首次有效楼层参与"
                cell.detailTextLabel?.textColor = .secondaryLabel
                cell.detailTextLabel?.numberOfLines = 0
                cell.accessoryView = dedupeSwitch
                return cell
            }

        case .submit:
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            cell.textLabel?.text = "生成抽奖链接"
            cell.textLabel?.textAlignment = .center
            cell.textLabel?.textColor = NodeSeekLinkStyle.color
            cell.accessibilityIdentifier = "lucky-generator-submit-cell"
            return cell

        case .result:
            switch indexPath.row {
            case 0:
                let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
                cell.selectionStyle = .none
                cell.textLabel?.numberOfLines = 0
                cell.textLabel?.font = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
                cell.textLabel?.textColor = ReadingColors.text
                cell.textLabel?.text = generatedLink
                return cell
            case 1:
                let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
                cell.textLabel?.text = "复制抽奖链接"
                cell.textLabel?.textColor = NodeSeekLinkStyle.color
                cell.imageView?.image = UIImage(systemName: "doc.on.doc")
                return cell
            case 2:
                let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
                cell.textLabel?.text = "加入我的开奖提醒"
                cell.textLabel?.textColor = NodeSeekLinkStyle.color
                cell.imageView?.image = UIImage(systemName: "bell.badge")
                return cell
            default:
                let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
                cell.textLabel?.text = "在网页中预览公证页"
                cell.textLabel?.textColor = NodeSeekLinkStyle.color
                cell.imageView?.image = UIImage(systemName: "safari")
                return cell
            }

        case .none:
            return UITableViewCell()
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch Section(rawValue: indexPath.section) {
        case .submit:
            generateTapped()
        case .result:
            switch indexPath.row {
            case 1:
                guard let generatedLink else { return }
                UIPasteboard.general.string = generatedLink
                showAlert(title: "已复制链接", message: "可将抽奖链接粘贴到帖子正文里使用。")
            case 2:
                watchGeneratedDraw()
            case 3:
                guard let generatedLink, let url = URL(string: generatedLink) else { return }
                navigationController?.pushViewController(NodeSeekWebViewController(url: url), animated: true)
            default:
                break
            }
        default:
            break
        }
    }

    private func fieldCell(title: String, field: UITextField) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.selectionStyle = .none
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .body)
        titleLabel.textColor = ReadingColors.text
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)

        field.translatesAutoresizingMaskIntoConstraints = false
        let row = UIStackView(arrangedSubviews: [titleLabel, field])
        row.spacing = 12
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(row)

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 10),
            row.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -16),
            row.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -10),
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 28)
        ])
        return cell
    }
}
