import UIKit

final class PostListSortSettingsViewController: UITableViewController {
    private let store: PostListSortPreferenceStoring

    init(store: PostListSortPreferenceStoring = PostListSortPreferenceStore.shared) {
        self.store = store
        super.init(style: .insetGrouped)
        title = NSLocalizedString("sort.title", tableName: "PostList", comment: "")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = ReadingColors.groupedBackground
        // 黑白主题：勾选标记等跟随 tableView 着色，不用系统蓝
        tableView.tintColor = .label
        tableView.accessibilityIdentifier = "settings-post-list-sort-table-view"
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tableView.reloadData()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 1 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        PostListSortMode.allCases.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "首页帖子列表接口"
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "默认使用“新评论”（?sortBy=replyTime），切换后回到首页将按所选接口重新加载。"
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        var content = cell.defaultContentConfiguration()
        content.textProperties.color = ReadingColors.text
        let mode = PostListSortMode.allCases[indexPath.row]
        content.text = mode.accessibilityTitle
        content.secondaryText = mode == .replyTime
            ? "按最新回复排序 · ?sortBy=replyTime（默认）"
            : "按发帖时间排序 · ?sortBy=postTime"
        content.secondaryTextProperties.color = .secondaryLabel
        cell.accessoryType = mode == store.sortMode ? .checkmark : .none
        if mode == store.sortMode { cell.accessibilityTraits.insert(.selected) }
        cell.accessibilityIdentifier = "settings-post-list-sort-mode-\(mode.rawValue)"
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        store.sortMode = PostListSortMode.allCases[indexPath.row]
        tableView.reloadSections(IndexSet(integer: 0), with: .none)
    }
}
