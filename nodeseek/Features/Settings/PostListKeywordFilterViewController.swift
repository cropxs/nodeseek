//
//  PostListKeywordFilterViewController.swift
//  nodeseek
//

import UIKit

@MainActor
final class PostListKeywordFilterViewController: UITableViewController {
    private let settings: PostListKeywordFilterSettings
    private var keywords: [String] = []
    private var keywordsObserver: NSObjectProtocol?
    private var appearanceObserver: NSObjectProtocol?

    init(settings: PostListKeywordFilterSettings = .shared) {
        self.settings = settings
        super.init(style: .insetGrouped)
        title = "关键词过滤帖子"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let keywordsObserver {
            NotificationCenter.default.removeObserver(keywordsObserver)
        }
        if let appearanceObserver {
            NotificationCenter.default.removeObserver(appearanceObserver)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = ReadingColors.groupedBackground
        tableView.backgroundColor = ReadingColors.groupedBackground
        view.accessibilityIdentifier = "post-list-keyword-filter-view"
        tableView.accessibilityIdentifier = "post-list-keyword-filter-table"
        reloadData()
        updateNavigationItems()

        keywordsObserver = NotificationCenter.default.addObserver(
            forName: PostListKeywordFilterSettings.didChangeNotification,
            object: settings,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.reloadData()
            }
        }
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

    private func applyTheme() {
        view.backgroundColor = ReadingColors.groupedBackground
        AppAppearanceCoordinator.refreshTableViewAppearance(
            tableView,
            backgroundColor: ReadingColors.groupedBackground,
            cellBackgroundColor: ReadingColors.secondaryGroupedBackground
        )
        tableView.reloadData()
    }

    private func reloadData() {
        keywords = settings.keywords
        tableView.reloadData()
        updateNavigationItems()
    }

    private func updateNavigationItems() {
        let addItem = UIBarButtonItem(
            barButtonSystemItem: .add,
            target: self,
            action: #selector(addButtonTapped)
        )
        addItem.accessibilityIdentifier = "post-list-keyword-filter-add-button"

        if keywords.isEmpty {
            navigationItem.rightBarButtonItems = [addItem]
        } else {
            let clearItem = UIBarButtonItem(
                title: "清空",
                style: .plain,
                target: self,
                action: #selector(clearButtonTapped)
            )
            clearItem.tintColor = .systemRed
            clearItem.accessibilityIdentifier = "post-list-keyword-filter-clear-button"
            navigationItem.rightBarButtonItems = [addItem, clearItem]
        }
    }

    @objc private func addButtonTapped() {
        let alert = UIAlertController(
            title: "添加过滤关键词",
            message: "当「首页 - 全部」中的帖子标题包含该关键词时，将自动隐藏。",
            preferredStyle: .alert
        )
        alert.addTextField { textField in
            textField.placeholder = "例如：抽奖、拼车、广告"
            textField.returnKeyType = .done
            textField.clearButtonMode = .whileEditing
            textField.accessibilityIdentifier = "post-list-keyword-filter-input"
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "添加", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let input = alert?.textFields?.first?.text ?? ""
            self.submitKeyword(input)
        })
        present(alert, animated: true)
    }

    private func submitKeyword(_ rawKeyword: String) {
        let trimmed = rawKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard settings.addKeyword(trimmed) else {
            let duplicateAlert = UIAlertController(
                title: "关键词已存在",
                message: "「\(trimmed)」已在过滤列表中。",
                preferredStyle: .alert
            )
            duplicateAlert.addAction(UIAlertAction(title: "知道了", style: .default))
            present(duplicateAlert, animated: true)
            return
        }
        reloadData()
    }

    @objc private func clearButtonTapped() {
        let alert = UIAlertController(
            title: "清空过滤关键词",
            message: "确认移除全部 \(keywords.count) 个过滤关键词吗？",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "清空", style: .destructive) { [weak self] _ in
            self?.settings.removeAllKeywords()
            self?.reloadData()
        })
        present(alert, animated: true)
    }

    // MARK: - UITableViewDataSource

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        max(1, keywords.count)
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "仅对「首页 - 全部」生效（忽略大小写），左滑或点击关键词可删除。"
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.backgroundColor = ReadingColors.secondaryGroupedBackground
        if keywords.isEmpty {
            cell.textLabel?.text = "暂无过滤关键词，点击右上角 + 添加"
            cell.textLabel?.textColor = .secondaryLabel
            cell.textLabel?.numberOfLines = 0
            cell.selectionStyle = .none
            cell.accessibilityIdentifier = "post-list-keyword-filter-empty-cell"
            return cell
        }
        let keyword = keywords[indexPath.row]
        cell.textLabel?.text = keyword
        cell.textLabel?.textColor = ReadingColors.text
        cell.imageView?.image = UIImage(systemName: "line.3.horizontal.decrease.circle")
        cell.imageView?.tintColor = .secondaryLabel
        cell.accessibilityIdentifier = "post-list-keyword-filter-cell-\(indexPath.row)"
        return cell
    }

    override func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        !keywords.isEmpty
    }

    override func tableView(
        _ tableView: UITableView,
        commit editingStyle: UITableViewCell.EditingStyle,
        forRowAt indexPath: IndexPath
    ) {
        guard editingStyle == .delete, keywords.indices.contains(indexPath.row) else { return }
        settings.removeKeyword(at: indexPath.row)
        reloadData()
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard keywords.indices.contains(indexPath.row) else { return }
        let keyword = keywords[indexPath.row]
        let alert = UIAlertController(
            title: "删除关键词",
            message: "确认删除「\(keyword)」吗？",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            self?.settings.removeKeyword(at: indexPath.row)
            self?.reloadData()
        })
        present(alert, animated: true)
    }
}
