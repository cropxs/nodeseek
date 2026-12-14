//
//  LotteryHubViewController.swift
//  nodeseek
//

import UIKit

@MainActor
final class LotteryHubViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    enum Tab: Int, CaseIterable {
        case pending
        case results
    }

    enum ResultFilter: Int, CaseIterable {
        case all
        case won
        case lost
        case notEntered

        var title: String {
            switch self {
            case .all: return "全部"
            case .won: return "已中奖"
            case .lost: return "未中奖"
            case .notEntered: return "未参与"
            }
        }

        func matches(_ entry: LotteryEntry) -> Bool {
            switch self {
            case .all: return true
            case .won: return entry.outcome == .won
            case .lost: return entry.outcome == .lost
            case .notEntered: return entry.outcome == .notEntered
            }
        }
    }

    private let store: LotteryStore
    private let service: LotteryService
    private let nowMillisProvider: () -> Int64

    private var selectedTab: Tab = .pending
    private var selectedFilter: ResultFilter = .all
    private var displayedEntries: [LotteryEntry] = []
    private var storeObserver: NSObjectProtocol?
    private var appearanceObserver: NSObjectProtocol?

    private let headerContainer = UIView()
    private let segmentedControl = UISegmentedControl(items: ["提醒中", "已查结果"])
    private let filterRow = UIStackView()
    private var filterButtons: [ResultFilter: UIButton] = [:]
    private let markAllReadButton = UIButton(type: .system)
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let refreshControl = UIRefreshControl()

    init(
        store: LotteryStore = .shared,
        service: LotteryService = .shared,
        nowMillisProvider: @escaping () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }
    ) {
        self.store = store
        self.service = service
        self.nowMillisProvider = nowMillisProvider
        super.init(nibName: nil, bundle: nil)
        title = "抽奖助手"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let storeObserver {
            NotificationCenter.default.removeObserver(storeObserver)
        }
        if let appearanceObserver {
            NotificationCenter.default.removeObserver(appearanceObserver)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = ReadingColors.groupedBackground
        view.accessibilityIdentifier = "lottery-hub-view"
        setupNavigationItems()
        setupLayout()
        reloadData()

        if store.unreadResultsCount > 0 && store.entries.allSatisfy({ $0.outcome != nil }) {
            selectedTab = .results
            segmentedControl.selectedSegmentIndex = Tab.results.rawValue
            reloadData()
        }

        storeObserver = NotificationCenter.default.addObserver(
            forName: LotteryStore.didChangeNotification,
            object: store,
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

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadData()
        Task { [weak self] in
            await self?.service.refreshDue()
        }
    }

    private func setupNavigationItems() {
        let createItem = UIBarButtonItem(
            image: UIImage(systemName: "plus"),
            style: .plain,
            target: self,
            action: #selector(createDrawTapped)
        )
        createItem.accessibilityLabel = "发起抽奖"
        createItem.accessibilityIdentifier = "lottery-hub-create-button"

        let checkItem = UIBarButtonItem(
            image: UIImage(systemName: "arrow.clockwise"),
            style: .plain,
            target: self,
            action: #selector(checkNowTapped)
        )
        checkItem.accessibilityLabel = "检查结果"
        checkItem.accessibilityIdentifier = "lottery-hub-check-button"

        let helpItem = UIBarButtonItem(
            image: UIImage(systemName: "questionmark.circle"),
            style: .plain,
            target: self,
            action: #selector(helpTapped)
        )
        helpItem.accessibilityLabel = "抽奖说明"
        helpItem.accessibilityIdentifier = "lottery-hub-help-button"

        navigationItem.rightBarButtonItems = [createItem, checkItem, helpItem]
    }

    private func setupLayout() {
        headerContainer.translatesAutoresizingMaskIntoConstraints = false
        headerContainer.backgroundColor = ReadingColors.groupedBackground
        view.addSubview(headerContainer)

        segmentedControl.selectedSegmentIndex = 0
        segmentedControl.addTarget(self, action: #selector(tabChanged(_:)), for: .valueChanged)
        segmentedControl.translatesAutoresizingMaskIntoConstraints = false
        segmentedControl.accessibilityIdentifier = "lottery-hub-tab-control"
        headerContainer.addSubview(segmentedControl)

        filterRow.axis = .horizontal
        filterRow.spacing = 6
        filterRow.alignment = .center
        filterRow.translatesAutoresizingMaskIntoConstraints = false
        for filter in ResultFilter.allCases {
            let button = UIButton(type: .system)
            button.tag = filter.rawValue
            var config = UIButton.Configuration.filled()
            config.title = filter.title
            config.cornerStyle = .capsule
            config.contentInsets = NSDirectionalEdgeInsets(top: 5, leading: 10, bottom: 5, trailing: 10)
            button.configuration = config
            button.titleLabel?.font = .preferredFont(forTextStyle: .caption1)
            button.addTarget(self, action: #selector(filterButtonTapped(_:)), for: .touchUpInside)
            filterButtons[filter] = button
            filterRow.addArrangedSubview(button)
        }
        filterRow.addArrangedSubview(UIView())

        var readConfig = UIButton.Configuration.plain()
        readConfig.title = "全部已读"
        readConfig.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 6, bottom: 4, trailing: 6)
        markAllReadButton.configuration = readConfig
        markAllReadButton.addTarget(self, action: #selector(markAllReadTapped), for: .touchUpInside)
        markAllReadButton.accessibilityIdentifier = "lottery-hub-mark-all-read"
        filterRow.addArrangedSubview(markAllReadButton)
        headerContainer.addSubview(filterRow)

        tableView.backgroundColor = ReadingColors.groupedBackground
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 128
        tableView.register(LotteryEntryTableCell.self, forCellReuseIdentifier: LotteryEntryTableCell.reuseIdentifier)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.accessibilityIdentifier = "lottery-hub-table"
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.refreshControl = refreshControl
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            headerContainer.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            headerContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            headerContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            segmentedControl.topAnchor.constraint(equalTo: headerContainer.topAnchor, constant: 8),
            segmentedControl.leadingAnchor.constraint(equalTo: headerContainer.leadingAnchor, constant: 16),
            segmentedControl.trailingAnchor.constraint(equalTo: headerContainer.trailingAnchor, constant: -16),

            filterRow.topAnchor.constraint(equalTo: segmentedControl.bottomAnchor, constant: 8),
            filterRow.leadingAnchor.constraint(equalTo: headerContainer.leadingAnchor, constant: 16),
            filterRow.trailingAnchor.constraint(equalTo: headerContainer.trailingAnchor, constant: -16),
            filterRow.bottomAnchor.constraint(equalTo: headerContainer.bottomAnchor, constant: -4),

            tableView.topAnchor.constraint(equalTo: headerContainer.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func applyTheme() {
        view.backgroundColor = ReadingColors.groupedBackground
        headerContainer.backgroundColor = ReadingColors.groupedBackground
        AppAppearanceCoordinator.refreshTableViewAppearance(
            tableView,
            backgroundColor: ReadingColors.groupedBackground,
            cellBackgroundColor: ReadingColors.secondaryGroupedBackground
        )
        updateFilterAppearance()
        tableView.reloadData()
    }

    private func reloadData() {
        let all = store.entries
        let pending = all
            .filter { $0.outcome == nil }
            .sorted { $0.draw.drawAtMillis < $1.draw.drawAtMillis }
        let results = all
            .filter { $0.outcome != nil }
            .sorted { ($0.checkedAtMillis ?? $0.draw.drawAtMillis) > ($1.checkedAtMillis ?? $1.draw.drawAtMillis) }

        let unread = store.unreadResultsCount
        segmentedControl.setTitle("提醒中 (\(pending.count))", forSegmentAt: 0)
        let resultsTitle = unread > 0 ? "已查结果 (\(results.count) · \(unread) 未读)" : "已查结果 (\(results.count))"
        segmentedControl.setTitle(resultsTitle, forSegmentAt: 1)

        filterRow.isHidden = selectedTab != .results
        markAllReadButton.isHidden = unread == 0
        updateFilterAppearance()

        switch selectedTab {
        case .pending:
            displayedEntries = pending
        case .results:
            displayedEntries = results.filter { selectedFilter.matches($0) }
        }
        tableView.reloadData()
    }

    private func updateFilterAppearance() {
        for (filter, button) in filterButtons {
            let isSelected = filter == selectedFilter
            var config = button.configuration
            config?.baseBackgroundColor = isSelected ? ReadingColors.text : ReadingColors.secondaryGroupedBackground
            config?.baseForegroundColor = isSelected ? ReadingColors.background : ReadingColors.text
            button.configuration = config
        }
        markAllReadButton.tintColor = NodeSeekLinkStyle.color
    }

    @objc private func tabChanged(_ sender: UISegmentedControl) {
        selectedTab = Tab(rawValue: sender.selectedSegmentIndex) ?? .pending
        reloadData()
    }

    @objc private func filterButtonTapped(_ sender: UIButton) {
        selectedFilter = ResultFilter(rawValue: sender.tag) ?? .all
        reloadData()
    }

    @objc private func markAllReadTapped() {
        service.markAllResultsRead()
        reloadData()
    }

    @objc private func pullToRefresh() {
        Task { [weak self] in
            guard let self else { return }
            await self.service.refreshDue(force: true)
            self.refreshControl.endRefreshing()
            self.reloadData()
        }
    }

    @objc private func checkNowTapped() {
        Task { [weak self] in
            guard let self else { return }
            await self.service.refreshDue(force: true)
            self.reloadData()
        }
    }

    @objc private func createDrawTapped() {
        let controller = LuckyDrawGeneratorViewController(service: service)
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func helpTapped() {
        let alert = UIAlertController(
            title: "抽奖助手说明",
            message: "1. 在帖子内检测到官方「/lucky?...&mode=view」公证抽奖链接时，可一键开启开奖提醒。\n2. 到开奖时间后，应用会依据官方算法拉取楼层快照与 drand 随机信标自动计算结果，并标记「已中奖 / 未中奖 / 未参与」。\n3. 点击右上角「+」可生成规范的官方抽奖链接并粘贴到帖子中使用。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "知道了", style: .default))
        present(alert, animated: true)
    }

    // MARK: - UITableViewDataSource & Delegate

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        max(1, displayedEntries.count)
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        cell.backgroundColor = ReadingColors.secondaryGroupedBackground
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if displayedEntries.isEmpty {
            let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
            cell.backgroundColor = ReadingColors.secondaryGroupedBackground
            cell.selectionStyle = .none
            cell.textLabel?.textColor = ReadingColors.text
            cell.textLabel?.text = selectedTab == .pending ? "暂无提醒中的抽奖" : "暂无已出结果的抽奖"
            cell.detailTextLabel?.textColor = .secondaryLabel
            cell.detailTextLabel?.numberOfLines = 0
            cell.detailTextLabel?.text = selectedTab == .pending
                ? "在包含官方抽奖链接的帖子点击「开启提醒」，或点右上角 + 发起抽奖。"
                : "开奖时间到达并完成结果核对后，会在这里保留中奖状态。"
            cell.accessibilityIdentifier = "lottery-hub-empty-cell"
            return cell
        }

        let entry = displayedEntries[indexPath.row]
        let cell = tableView.dequeueReusableCell(
            withIdentifier: LotteryEntryTableCell.reuseIdentifier,
            for: indexPath
        ) as! LotteryEntryTableCell
        cell.configure(
            entry: entry,
            nowMillis: nowMillisProvider(),
            onCheckNow: { [weak self] in
                Task { [weak self] in
                    await self?.service.refreshDue(key: entry.key, force: true)
                    self?.reloadData()
                }
            },
            onOpenOfficial: { [weak self] in
                self?.openOfficialDraw(entry)
            }
        )
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard displayedEntries.indices.contains(indexPath.row) else { return }
        let entry = displayedEntries[indexPath.row]
        if entry.outcome != nil && !entry.resultRead {
            service.markResultsRead([entry])
        }
        openPost(entry)
    }

    func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        guard displayedEntries.indices.contains(indexPath.row) else { return nil }
        let entry = displayedEntries[indexPath.row]
        let deleteAction = UIContextualAction(style: .destructive, title: "移除") { [weak self] _, _, done in
            self?.service.remove(key: entry.key)
            done(true)
        }
        var actions = [deleteAction]
        if entry.outcome != nil && !entry.resultRead {
            let readAction = UIContextualAction(style: .normal, title: "标为已读") { [weak self] _, _, done in
                self?.service.markResultsRead([entry])
                done(true)
            }
            readAction.backgroundColor = NodeSeekLinkStyle.color
            actions.append(readAction)
        }
        return UISwipeActionsConfiguration(actions: actions)
    }

    private func openPost(_ entry: LotteryEntry) {
        guard let url = entry.postURL else { return }
        let post = PostSummary(
            id: String(entry.draw.postID),
            title: entry.title,
            url: url,
            authorName: "",
            nodeName: nil,
            replyCount: 0,
            lastActivityText: nil
        )
        let detail = PostDetailRouter.createModule(post: post, page: 1, initialAnchorID: nil)
        navigationController?.pushViewController(detail, animated: true)
    }

    private func openOfficialDraw(_ entry: LotteryEntry) {
        guard let url = entry.officialURL else { return }
        let web = NodeSeekWebViewController(url: url)
        navigationController?.pushViewController(web, animated: true)
    }
}

@MainActor
private final class LotteryEntryTableCell: UITableViewCell {
    static let reuseIdentifier = "LotteryEntryTableCell"

    private let unreadDot = UIView()
    private let titleLabel = UILabel()
    private let statusBadge = UILabel()
    private let metaLabel = UILabel()
    private let errorLabel = UILabel()
    private let actionRow = UIStackView()
    private let checkButton = UIButton(type: .system)
    private let officialButton = UIButton(type: .system)

    private var onCheckNow: (() -> Void)?
    private var onOpenOfficial: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        unreadDot.backgroundColor = .systemRed
        unreadDot.layer.cornerRadius = 4
        unreadDot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            unreadDot.widthAnchor.constraint(equalToConstant: 8),
            unreadDot.heightAnchor.constraint(equalToConstant: 8)
        ])

        titleLabel.font = .preferredFont(forTextStyle: .headline)
        titleLabel.numberOfLines = 2
        titleLabel.adjustsFontForContentSizeCategory = true

        statusBadge.font = .preferredFont(forTextStyle: .caption1)
        statusBadge.adjustsFontForContentSizeCategory = true
        statusBadge.setContentHuggingPriority(.required, for: .horizontal)
        statusBadge.setContentCompressionResistancePriority(.required, for: .horizontal)

        let topRow = UIStackView(arrangedSubviews: [unreadDot, titleLabel, UIView(), statusBadge])
        topRow.spacing = 8
        topRow.alignment = .center

        metaLabel.font = .preferredFont(forTextStyle: .subheadline)
        metaLabel.textColor = .secondaryLabel
        metaLabel.numberOfLines = 0
        metaLabel.adjustsFontForContentSizeCategory = true

        errorLabel.font = .preferredFont(forTextStyle: .caption1)
        errorLabel.textColor = .systemOrange
        errorLabel.numberOfLines = 0
        errorLabel.adjustsFontForContentSizeCategory = true

        checkButton.setTitle("检查结果", for: .normal)
        checkButton.titleLabel?.font = .preferredFont(forTextStyle: .subheadline)
        checkButton.addTarget(self, action: #selector(checkTapped), for: .touchUpInside)

        officialButton.setTitle("官网开奖页", for: .normal)
        officialButton.titleLabel?.font = .preferredFont(forTextStyle: .subheadline)
        officialButton.addTarget(self, action: #selector(officialTapped), for: .touchUpInside)

        actionRow.axis = .horizontal
        actionRow.spacing = 16
        actionRow.addArrangedSubview(checkButton)
        actionRow.addArrangedSubview(officialButton)
        actionRow.addArrangedSubview(UIView())

        let rootStack = UIStackView(arrangedSubviews: [topRow, metaLabel, errorLabel, actionRow])
        rootStack.axis = .vertical
        rootStack.spacing = 6
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(rootStack)

        NSLayoutConstraint.activate([
            rootStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            rootStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            rootStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            rootStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12)
        ])
    }

    func configure(
        entry: LotteryEntry,
        nowMillis: Int64,
        onCheckNow: @escaping () -> Void,
        onOpenOfficial: @escaping () -> Void
    ) {
        self.onCheckNow = onCheckNow
        self.onOpenOfficial = onOpenOfficial

        titleLabel.text = entry.title
        titleLabel.textColor = ReadingColors.text
        unreadDot.isHidden = !(entry.outcome != nil && !entry.resultRead)

        let drawTime = LuckyDraw.formatDrawTime(millis: entry.draw.drawAtMillis)
        let dedupeText = entry.draw.dedupeFloors ? "每人限中一次" : "允许重复中奖"
        let accountText = entry.ownerName.isEmpty ? "UID \(entry.ownerUID)" : entry.ownerName
        metaLabel.text = "开奖时间：\(drawTime) · 账号：\(accountText)\n奖品 \(entry.draw.prizeCount) 份 · 第 \(entry.draw.startFloor) 楼起 · \(dedupeText)"

        if let outcome = entry.outcome {
            errorLabel.isHidden = true
            checkButton.isHidden = true
            switch outcome {
            case .won:
                let floors = entry.winningFloors.map { "#\($0)" }.joined(separator: "、")
                statusBadge.text = floors.isEmpty ? "已中奖" : "中奖 \(floors)"
                statusBadge.textColor = .systemGreen
            case .lost:
                statusBadge.text = "未中奖"
                statusBadge.textColor = .secondaryLabel
            case .notEntered:
                statusBadge.text = "未参与"
                statusBadge.textColor = .tertiaryLabel
            }
        } else {
            let isDue = nowMillis > entry.draw.drawAtMillis
            statusBadge.text = isDue ? "已到期" : "等待开奖"
            statusBadge.textColor = isDue ? .systemOrange : NodeSeekLinkStyle.color
            checkButton.isHidden = !isDue
            checkButton.setTitle(entry.failure != nil ? "重试查奖" : "立即查奖", for: .normal)
            checkButton.tintColor = NodeSeekLinkStyle.color
            if let failure = entry.failure {
                errorLabel.isHidden = false
                errorLabel.text = Self.failureDescription(failure, status: entry.failureHTTPStatus)
            } else {
                errorLabel.isHidden = true
            }
        }
        officialButton.tintColor = NodeSeekLinkStyle.color
    }

    private static func failureDescription(_ failure: LotteryFailure, status: Int?) -> String {
        switch failure {
        case .verification:
            return "需要完成安全验证后才能查询结果，可先点右侧在官网查看。"
        case .signIn:
            return "当前账号登录状态已失效，请重新登录后再试。"
        case .network:
            return "网络请求失败，稍后将自动重试，也可手动点击重试。"
        case .service:
            if let status {
                return "服务暂时返回状态码 \(status)，请稍后重试。"
            }
            return "开奖服务暂时不可用，请稍后重试。"
        case .response:
            return "楼层或随机信标数据格式异常，请稍后重试。"
        case .other:
            return "查奖遇到未知错误，请稍后重试。"
        }
    }

    @objc private func checkTapped() {
        onCheckNow?()
    }

    @objc private func officialTapped() {
        onOpenOfficial?()
    }
}
