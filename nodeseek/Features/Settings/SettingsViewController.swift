//
//  SettingsViewController.swift
//  nodeseek
//
//  Created by Codex on 2026/5/2.
//

import UIKit
import UserNotifications

struct SettingsBuildInfo: Equatable {
    let appVersion: String
    let buildNumber: String
    let gitSHA: String?
    let workflowName: String?
    let githubRunID: String?
    let githubRunURL: URL?

    init(
        appVersion: String,
        buildNumber: String,
        gitSHA: String? = nil,
        workflowName: String? = nil,
        githubRunID: String? = nil,
        githubRunURL: URL? = nil
    ) {
        self.appVersion = appVersion
        self.buildNumber = buildNumber
        self.gitSHA = gitSHA
        self.workflowName = workflowName
        self.githubRunID = githubRunID
        self.githubRunURL = githubRunURL
    }

    init(bundle: Bundle = .main) {
        let info = bundle.infoDictionary ?? [:]
        self.init(
            appVersion: Self.stringValue(info["CFBundleShortVersionString"]) ?? "未知",
            buildNumber: Self.stringValue(info["CFBundleVersion"]) ?? "未知",
            gitSHA: Self.stringValue(info["Build Git SHA"]),
            workflowName: Self.stringValue(info["Build Workflow"]),
            githubRunID: Self.stringValue(info["Build GitHub Run ID"]),
            githubRunURL: Self.urlValue(info["Build GitHub Run URL"])
        )
    }

    var shortGitSHA: String {
        guard let gitSHA, gitSHA.isEmpty == false else {
            return "未注入"
        }
        return String(gitSHA.prefix(7))
    }

    var workflowDisplayText: String {
        switch (workflowName, githubRunID) {
        case let (workflow?, runID?) where !workflow.isEmpty && !runID.isEmpty:
            return "\(workflow) #\(runID)"
        case let (workflow?, _) where !workflow.isEmpty:
            return workflow
        case let (_, runID?) where !runID.isEmpty:
            return "Run #\(runID)"
        default:
            return "本地构建"
        }
    }

    private static func stringValue(_ value: Any?) -> String? {
        guard let string = value as? String else { return nil }
        return string.isEmpty ? nil : string
    }

    private static func urlValue(_ value: Any?) -> URL? {
        guard let string = stringValue(value) else { return nil }
        return URL(string: string)
    }
}

@MainActor
protocol NodeImageAuthorizationPresenting: AnyObject {
    func presentAuthorization(
        from presentingViewController: UIViewController,
        onAPIKey: @escaping @MainActor (String) -> Void
    )
}

@MainActor
final class DefaultNodeImageAuthorizationPresenter: NodeImageAuthorizationPresenting {
    func presentAuthorization(
        from presentingViewController: UIViewController,
        onAPIKey: @escaping @MainActor (String) -> Void
    ) {
        let authViewController = NodeImageAuthViewController { [weak presentingViewController] apiKey in
            presentingViewController?.dismiss(animated: true) {
                Task { @MainActor in
                    onAPIKey(apiKey)
                }
            }
        }
        presentingViewController.present(UINavigationController(rootViewController: authViewController), animated: true)
    }
}

class SettingsViewController: UITableViewController {
    private enum Section: Int, CaseIterable {
        case reading
        case homeCustomization
        case features
        case notifications
        case storage
        case debug
        case about
        case account
    }

    private enum HomeCustomizationRow: Int, CaseIterable {
        case toggleHeader
        case preview
        case density
        case titleSize
        case titleBold
        case titleMaxLines
        case showsAvatar
        case showsAuthorName
        case showsViewCount
        case metadataSize
        case showsSeparator
        case topBarOpacity
        case bottomBarOpacity
        case composeButtonOpacity
        case reset
    }

    private enum ReadingRow: Int, CaseIterable {
        case navigationLayout
        case categoryPreferences
        case homeSearchEntry
        case sortPreferences
        case textSize
        case signatureDisplay
        case replyPagination
        case imageDimming
        case imageDimmingLevel
        case hidePinnedPosts
        case commentTree
        case autoSwitchBackground
        case manualAppearanceMode
        case textColor
        case darkBackgroundShade
    }

    private enum FeatureRow: Int, CaseIterable {
        case nodeImage
        case specialFollow
        case postKeywordFilter
        case autoCheckIn
    }

    private enum NotificationRow: Int, CaseIterable {
        case pushNotification
    }

    private enum AccountRow: Int, CaseIterable {
        case management
        case logout
    }

    private let cacheManager: SettingsCacheManaging
    private let sessionManager: SettingsSessionManaging
    private let currentAccountStore: CurrentAccountStore
    private let accountVaultStore: AccountVaultStore
    private let buildInfo: SettingsBuildInfo
    private let nodeImageAPIKeyStore: NodeImageAPIKeyStoring
    private let nodeImageAuthorizationPresenter: NodeImageAuthorizationPresenting
    private let textSizeSettings: AppTextSizeSettings
    private let homeLayoutSettings: HomePostLayoutSettings
    private let signatureDisplaySettings: PostSignatureDisplaySettings
    private let replyPaginationSettings: ReplyPaginationDisplaySettings
    private let imageDimmingSettings: DetailImageDimmingSettings
    private let searchEntrySettings: PostListSearchEntrySettings
    private let hidePinnedSettings: PostListHidePinnedSettings
    private let commentTreeSettings: CommentTreeDisplaySettings
    private let appAppearanceSettings: AppAppearanceSettings
    private let sortPreferenceStore: PostListSortPreferenceStoring
    private let categoryPreferenceStore: PostCategoryPreferenceStore
    private let specialFollowKeywordStore: SpecialFollowKeywordStore
    private let postKeywordFilterSettings: PostListKeywordFilterSettings
    private let pushAuthorizationStatusProvider: @MainActor () async -> UNAuthorizationStatus
    private let autoCheckInSummaryProvider: @MainActor () -> String
    private let autoCheckInSettingsViewControllerFactory: @MainActor () -> UIViewController
    private let confirmsActionsImmediately: Bool
    private let onLogout: @MainActor () -> Void
    private let onLogFile: @MainActor () -> Void
    private let onDetailTest: (@MainActor () -> Void)?
    private var cacheByteSize: UInt64?
    private var pushAuthorizationStatus: UNAuthorizationStatus = .notDetermined
    private var isLoggedIn = false
    private var isClearingCache = false
    private var isLoggingOut = false
    private var isHomeCustomizationExpanded = false

    init(
        cacheManager: SettingsCacheManaging? = nil,
        sessionManager: SettingsSessionManaging? = nil,
        currentAccountStore: CurrentAccountStore = .shared,
        accountVaultStore: AccountVaultStore = .shared,
        buildInfo: SettingsBuildInfo = SettingsBuildInfo(),
        nodeImageAPIKeyStore: NodeImageAPIKeyStoring = KeychainNodeImageAPIKeyStore(),
        nodeImageAuthorizationPresenter: NodeImageAuthorizationPresenting? = nil,
        textSizeSettings: AppTextSizeSettings = .shared,
        homeLayoutSettings: HomePostLayoutSettings = .shared,
        signatureDisplaySettings: PostSignatureDisplaySettings = .shared,
        replyPaginationSettings: ReplyPaginationDisplaySettings = .shared,
        imageDimmingSettings: DetailImageDimmingSettings = .shared,
        searchEntrySettings: PostListSearchEntrySettings = .shared,
        hidePinnedSettings: PostListHidePinnedSettings = .shared,
        commentTreeSettings: CommentTreeDisplaySettings = .shared,
        appAppearanceSettings: AppAppearanceSettings = .shared,
        sortPreferenceStore: PostListSortPreferenceStoring = PostListSortPreferenceStore.shared,
        categoryPreferenceStore: PostCategoryPreferenceStore = .shared,
        specialFollowKeywordStore: SpecialFollowKeywordStore = .shared,
        postKeywordFilterSettings: PostListKeywordFilterSettings = .shared,
        pushAuthorizationStatusProvider: @escaping @MainActor () async -> UNAuthorizationStatus = {
            await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        },
        autoCheckInSummaryProvider: @escaping @MainActor () -> String = { AutoCheckInModule.settingsSummary },
        autoCheckInSettingsViewControllerFactory: @escaping @MainActor () -> UIViewController = {
            AutoCheckInModule.makeSettingsViewController()
        },
        confirmsActionsImmediately: Bool = false,
        onLogout: @escaping @MainActor () -> Void = {},
        onLogFile: @escaping @MainActor () -> Void = {},
        onDetailTest: (@MainActor () -> Void)? = nil
    ) {
        self.cacheManager = cacheManager ?? DefaultSettingsCacheManager()
        self.sessionManager = sessionManager ?? DefaultSettingsSessionManager()
        self.currentAccountStore = currentAccountStore
        self.accountVaultStore = accountVaultStore
        self.buildInfo = buildInfo
        self.nodeImageAPIKeyStore = nodeImageAPIKeyStore
        self.nodeImageAuthorizationPresenter = nodeImageAuthorizationPresenter ?? DefaultNodeImageAuthorizationPresenter()
        self.textSizeSettings = textSizeSettings
        self.homeLayoutSettings = homeLayoutSettings
        self.signatureDisplaySettings = signatureDisplaySettings
        self.replyPaginationSettings = replyPaginationSettings
        self.imageDimmingSettings = imageDimmingSettings
        self.searchEntrySettings = searchEntrySettings
        self.hidePinnedSettings = hidePinnedSettings
        self.commentTreeSettings = commentTreeSettings
        self.appAppearanceSettings = appAppearanceSettings
        self.sortPreferenceStore = sortPreferenceStore
        self.categoryPreferenceStore = categoryPreferenceStore
        self.specialFollowKeywordStore = specialFollowKeywordStore
        self.postKeywordFilterSettings = postKeywordFilterSettings
        self.pushAuthorizationStatusProvider = pushAuthorizationStatusProvider
        self.autoCheckInSummaryProvider = autoCheckInSummaryProvider
        self.autoCheckInSettingsViewControllerFactory = autoCheckInSettingsViewControllerFactory
        self.confirmsActionsImmediately = confirmsActionsImmediately
        self.onLogout = onLogout
        self.onLogFile = onLogFile
        self.onDetailTest = onDetailTest
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = ReadingColors.groupedBackground
        title = "设置"
        // 黑白主题：图标等跟随 tableView 着色，不用系统蓝
        tableView.tintColor = .label
        tableView.accessibilityIdentifier = "settings-table-view"
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 72
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "SettingsCell")
        tableView.register(HomeCustomizationPreviewCell.self, forCellReuseIdentifier: HomeCustomizationPreviewCell.reuseIdentifier)
        tableView.register(TextColorSliderCell.self, forCellReuseIdentifier: TextColorSliderCell.reuseIdentifier)
        tableView.register(DarkBackgroundShadeCell.self, forCellReuseIdentifier: DarkBackgroundShadeCell.reuseIdentifier)
        refreshCacheSize()
        refreshAccountState()
        refreshPushAuthorizationStatus()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(specialFollowKeywordsDidChange(_:)),
            name: SpecialFollowKeywordStore.didChangeNotification,
            object: specialFollowKeywordStore
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(postKeywordFilterDidChange(_:)),
            name: PostListKeywordFilterSettings.didChangeNotification,
            object: postKeywordFilterSettings
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(postCategoryPreferencesDidChange(_:)),
            name: PostCategoryPreferenceStore.didChangeNotification,
            object: categoryPreferenceStore
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appAppearanceDidChange(_:)),
            name: AppAppearanceSettings.didChangeNotification,
            object: nil
        )
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) else { return }
        AppAppearanceCoordinator.refreshTableViewAppearance(
            tableView,
            backgroundColor: ReadingColors.groupedBackground,
            cellBackgroundColor: ReadingColors.secondaryGroupedBackground
        )
        if appAppearanceSettings.autoSwitchBackground {
            UIView.performWithoutAnimation {
                tableView.reloadSections(IndexSet(integer: Section.reading.rawValue), with: .none)
            }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 在转场开始前刷新并布局完；否则新行会按估算高度出现，在推入动画里滑到正位，看起来在跳
        UIView.performWithoutAnimation {
            tableView.reloadSections(
                IndexSet([Section.reading.rawValue, Section.features.rawValue, Section.debug.rawValue]),
                with: .none
            )
            tableView.layoutIfNeeded()
        }
        refreshPushAuthorizationStatus()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        Section.allCases.count
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch Section(rawValue: section) {
        case .reading:
            return visibleReadingRows.count
        case .homeCustomization:
            return isHomeCustomizationExpanded ? HomeCustomizationRow.allCases.count : 1
        case .features:
            return FeatureRow.allCases.count
        case .notifications:
            return NotificationRow.allCases.count
        case .storage:
            return 1
        case .debug:
            return 1
        case .about:
            return 1
        case .account:
            return visibleAccountRows.count
        case .none:
            return 0
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch Section(rawValue: section) {
        case .reading:
            return "阅读"
        case .homeCustomization:
            return nil
        case .features:
            return "功能"
        case .notifications:
            return "通知"
        case .storage:
            return "存储"
        case .debug:
            return nil
        case .about:
            return nil
        case .account:
            return visibleAccountRows.isEmpty ? nil : "账号"
        case .none:
            return nil
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch Section(rawValue: indexPath.section) {
        case .reading:
            return readingCell(for: indexPath)
        case .homeCustomization:
            return homeCustomizationCell(for: indexPath)
        case .features:
            return featureCell(for: indexPath)
        case .notifications:
            return notificationCell(for: indexPath)
        case .storage:
            return cacheCell(for: indexPath)
        case .debug:
            return debugEntryCell(for: indexPath)
        case .about:
            return aboutCell(for: indexPath)
        case .account:
            let rows = visibleAccountRows
            guard rows.indices.contains(indexPath.row) else { return UITableViewCell() }
            switch rows[indexPath.row] {
            case .management:
                return accountManagementCell(for: indexPath)
            case .logout:
                return logoutCell(for: indexPath)
            }
        case .none:
            return UITableViewCell()
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch Section(rawValue: indexPath.section) {
        case .reading:
            handleReadingSelection(at: indexPath)
        case .homeCustomization:
            handleHomeCustomizationSelection(at: indexPath)
        case .features:
            handleFeatureSelection(at: indexPath)
        case .notifications:
            handleNotificationSelection(at: indexPath)
        case .storage:
            confirmClearCache()
        case .debug:
            showDebugSettings()
        case .about:
            showAboutSettings()
        case .account:
            let rows = visibleAccountRows
            guard rows.indices.contains(indexPath.row) else { return }
            switch rows[indexPath.row] {
            case .management:
                navigationController?.pushViewController(AccountManagementViewController(vaultStore: accountVaultStore), animated: true)
            case .logout:
                guard isLoggedIn else { return }
                confirmLogout()
            }
        case .none:
            break
        }
    }

    private var visibleAccountRows: [AccountRow] {
        var rows: [AccountRow] = []
        if isLoggedIn || accountVaultStore.accounts.isEmpty == false {
            rows.append(.management)
        }
        if isLoggedIn {
            rows.append(.logout)
        }
        return rows
    }

    private func cacheCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = isClearingCache ? "正在清除缓存..." : "清除缓存"
        cell.detailTextLabel?.text = cacheDetailText
        cell.accessoryType = .disclosureIndicator
        cell.selectionStyle = isClearingCache ? .none : .default
        cell.isUserInteractionEnabled = !isClearingCache
        cell.accessibilityIdentifier = "settings-clear-cache-cell"

        return cell
    }

    override func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        cell.backgroundColor = ReadingColors.secondaryGroupedBackground
    }

    private var visibleReadingRows: [ReadingRow] {
        var rows: [ReadingRow] = [
            .navigationLayout,
            .categoryPreferences,
            .homeSearchEntry,
            .sortPreferences,
            .textSize,
            .signatureDisplay,
            .replyPagination,
            .imageDimming
        ]
        if imageDimmingSettings.isEnabled {
            rows.append(.imageDimmingLevel)
        }
        rows.append(.hidePinnedPosts)
        rows.append(.commentTree)
        rows.append(.autoSwitchBackground)
        if !appAppearanceSettings.autoSwitchBackground {
            rows.append(.manualAppearanceMode)
        }
        rows.append(.textColor)
        let branchTraits = view.window?.windowScene?.traitCollection ?? view.window?.traitCollection ?? traitCollection
        if appAppearanceSettings.isDarkActive(for: branchTraits) {
            rows.append(.darkBackgroundShade)
        }
        return rows
    }

    private func readingCell(for indexPath: IndexPath) -> UITableViewCell {
        let rows = visibleReadingRows
        guard rows.indices.contains(indexPath.row) else { return UITableViewCell() }
        switch rows[indexPath.row] {
        case .navigationLayout:
            return navigationLayoutCell()
        case .categoryPreferences:
            return categoryPreferencesCell(for: indexPath)
        case .homeSearchEntry:
            return homeSearchEntryCell(for: indexPath)
        case .sortPreferences:
            return sortPreferencesCell()
        case .textSize:
            return textSizeCell(for: indexPath)
        case .signatureDisplay:
            return signatureDisplayCell(for: indexPath)
        case .replyPagination:
            return replyPaginationCell()
        case .imageDimming:
            return imageDimmingCell()
        case .imageDimmingLevel:
            return imageDimmingLevelCell()
        case .hidePinnedPosts:
            return hidePinnedPostsCell()
        case .commentTree:
            return commentTreeCell()
        case .autoSwitchBackground:
            return autoSwitchBackgroundCell()
        case .manualAppearanceMode:
            return manualAppearanceModeCell()
        case .textColor:
            return textColorCell(for: indexPath)
        case .darkBackgroundShade:
            return darkBackgroundShadeCell(for: indexPath)
        }
    }

    private func homeCustomizationCell(for indexPath: IndexPath) -> UITableViewCell {
        let style = homeLayoutSettings.currentStyle
        switch HomeCustomizationRow(rawValue: indexPath.row) {
        case .toggleHeader:
            let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
            cell.textLabel?.textColor = ReadingColors.text
            cell.textLabel?.text = "帖子样式自定义"
            cell.detailTextLabel?.text = homeLayoutSettings.summaryText
            cell.detailTextLabel?.textColor = .secondaryLabel
            cell.imageView?.image = UIImage(systemName: "slider.horizontal.3")
            let chevronName = isHomeCustomizationExpanded ? "chevron.up" : "chevron.down"
            let chevron = UIImageView(image: UIImage(systemName: chevronName))
            chevron.tintColor = .secondaryLabel
            chevron.contentMode = .scaleAspectFit
            cell.accessoryView = chevron
            cell.accessibilityIdentifier = "settings-home-customization-header-cell"
            return cell

        case .preview:
            guard let cell = tableView.dequeueReusableCell(
                withIdentifier: HomeCustomizationPreviewCell.reuseIdentifier,
                for: indexPath
            ) as? HomeCustomizationPreviewCell else {
                return UITableViewCell()
            }
            cell.configure(with: style)
            return cell

        case .density:
            let cell = HomeCustomizationSegmentedCell(style: .default, reuseIdentifier: nil)
            let densities = HomePostLayoutDensity.allCases
            cell.configure(
                title: "排版密度",
                items: densities.map(\.title),
                selectedIndex: densities.firstIndex(of: style.density) ?? 2,
                accessibilityIdentifier: "settings-home-customization-density"
            ) { [weak self] index in
                guard let self, densities.indices.contains(index) else { return }
                self.homeLayoutSettings.setDensity(densities[index])
                self.refreshHomeCustomizationPreview()
            }
            return cell

        case .titleSize:
            let cell = HomeCustomizationStepperCell(style: .default, reuseIdentifier: nil)
            let isDefaultSize = style.titlePointSize == HomePostLayoutStyle.defaultTitlePointSize
            cell.configure(
                title: "标题大小",
                valueText: isDefaultSize ? "\(Int(style.titlePointSize)) pt（默认）" : "\(Int(style.titlePointSize)) pt",
                minimumValue: Double(HomePostLayoutStyle.minimumTitlePointSize),
                maximumValue: Double(HomePostLayoutStyle.maximumTitlePointSize),
                value: Double(style.titlePointSize),
                accessibilityIdentifier: "settings-home-customization-title-size"
            ) { [weak self] value in
                guard let self else { return }
                self.homeLayoutSettings.setTitlePointSize(CGFloat(value))
                self.refreshHomeCustomizationPreview(includesTitleSize: true)
            }
            return cell

        case .titleBold:
            return makeHomeCustomizationSwitchCell(
                title: "标题字体加粗",
                isOn: style.isTitleBold,
                accessibilityIdentifier: "settings-home-customization-title-bold",
                action: #selector(homeTitleBoldSwitchChanged(_:))
            )

        case .titleMaxLines:
            let cell = HomeCustomizationSegmentedCell(style: .default, reuseIdentifier: nil)
            let options = HomePostLayoutStyle.lineLimitOptions
            cell.configure(
                title: "标题最多行数",
                items: options.map { $0 == 0 ? "不限" : "\($0)行" },
                selectedIndex: options.firstIndex(of: style.titleMaxLines) ?? 3,
                accessibilityIdentifier: "settings-home-customization-title-lines"
            ) { [weak self] index in
                guard let self, options.indices.contains(index) else { return }
                self.homeLayoutSettings.setTitleMaxLines(options[index])
                self.refreshHomeCustomizationPreview()
            }
            return cell

        case .showsAvatar:
            return makeHomeCustomizationSwitchCell(
                title: "显示作者头像",
                isOn: style.showsAvatar,
                accessibilityIdentifier: "settings-home-customization-show-avatar",
                action: #selector(homeShowAvatarSwitchChanged(_:))
            )

        case .showsAuthorName:
            return makeHomeCustomizationSwitchCell(
                title: "显示作者名称",
                isOn: style.showsAuthorName,
                accessibilityIdentifier: "settings-home-customization-show-author",
                action: #selector(homeShowAuthorSwitchChanged(_:))
            )

        case .showsViewCount:
            return makeHomeCustomizationSwitchCell(
                title: "显示浏览量",
                isOn: style.showsViewCount,
                accessibilityIdentifier: "settings-home-customization-show-views",
                action: #selector(homeShowViewCountSwitchChanged(_:))
            )

        case .metadataSize:
            let cell = HomeCustomizationSegmentedCell(style: .default, reuseIdentifier: nil)
            let sizes = HomePostMetadataSize.allCases
            cell.configure(
                title: "信息栏字号",
                items: sizes.map(\.title),
                selectedIndex: sizes.firstIndex(of: style.metadataSize) ?? 1,
                accessibilityIdentifier: "settings-home-customization-metadata-size"
            ) { [weak self] index in
                guard let self, sizes.indices.contains(index) else { return }
                self.homeLayoutSettings.setMetadataSize(sizes[index])
                self.refreshHomeCustomizationPreview()
            }
            return cell

        case .showsSeparator:
            return makeHomeCustomizationSwitchCell(
                title: "显示帖子分割线",
                isOn: style.showsSeparator,
                accessibilityIdentifier: "settings-home-customization-show-separator",
                action: #selector(homeShowSeparatorSwitchChanged(_:))
            )

        case .topBarOpacity:
            let cell = HomeCustomizationSliderCell(style: .default, reuseIdentifier: nil)
            cell.configure(
                title: "顶部栏透明度",
                minimumValue: Float(HomePostLayoutStyle.minimumAlpha),
                maximumValue: Float(HomePostLayoutStyle.maximumAlpha),
                value: Float(style.topBarAlpha),
                accessibilityIdentifier: "settings-home-customization-top-bar-opacity"
            ) { [weak self] value in
                guard let self else { return }
                self.homeLayoutSettings.setTopBarAlpha(CGFloat(value))
                self.refreshHomeCustomizationSummaryAndReset()
            }
            return cell

        case .bottomBarOpacity:
            let cell = HomeCustomizationSliderCell(style: .default, reuseIdentifier: nil)
            cell.configure(
                title: "底部栏透明度",
                minimumValue: Float(HomePostLayoutStyle.minimumAlpha),
                maximumValue: Float(HomePostLayoutStyle.maximumAlpha),
                value: Float(style.bottomBarAlpha),
                accessibilityIdentifier: "settings-home-customization-bottom-bar-opacity"
            ) { [weak self] value in
                guard let self else { return }
                self.homeLayoutSettings.setBottomBarAlpha(CGFloat(value))
                self.refreshHomeCustomizationSummaryAndReset()
            }
            return cell

        case .composeButtonOpacity:
            let cell = HomeCustomizationSliderCell(style: .default, reuseIdentifier: nil)
            cell.configure(
                title: "发帖按钮透明度",
                minimumValue: Float(HomePostLayoutStyle.minimumAlpha),
                maximumValue: Float(HomePostLayoutStyle.maximumAlpha),
                value: Float(style.composeButtonAlpha),
                accessibilityIdentifier: "settings-home-customization-compose-opacity"
            ) { [weak self] value in
                guard let self else { return }
                self.homeLayoutSettings.setComposeButtonAlpha(CGFloat(value))
                self.refreshHomeCustomizationSummaryAndReset()
            }
            return cell

        case .reset:
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            let isDefault = homeLayoutSettings.isDefault
            cell.textLabel?.text = "恢复默认排版"
            cell.textLabel?.textAlignment = .center
            cell.textLabel?.textColor = isDefault ? .secondaryLabel : .systemRed
            cell.selectionStyle = isDefault ? .none : .default
            cell.accessibilityIdentifier = "settings-home-customization-reset-cell"
            return cell

        case .none:
            return UITableViewCell()
        }
    }

    private func makeHomeCustomizationSwitchCell(
        title: String,
        isOn: Bool,
        accessibilityIdentifier: String,
        action: Selector
    ) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = title
        let toggle = UISwitch()
        toggle.isOn = isOn
        toggle.accessibilityLabel = title
        toggle.accessibilityIdentifier = "\(accessibilityIdentifier)-switch"
        toggle.addTarget(self, action: action, for: .valueChanged)
        cell.accessoryView = toggle
        cell.selectionStyle = .none
        cell.accessibilityIdentifier = accessibilityIdentifier
        return cell
    }

    private func handleHomeCustomizationSelection(at indexPath: IndexPath) {
        switch HomeCustomizationRow(rawValue: indexPath.row) {
        case .toggleHeader:
            toggleHomeCustomizationExpanded()
        case .reset:
            guard !homeLayoutSettings.isDefault else { return }
            homeLayoutSettings.reset()
            tableView.reloadSections(IndexSet(integer: Section.homeCustomization.rawValue), with: .none)
        default:
            break
        }
    }

    private func toggleHomeCustomizationExpanded() {
        let section = Section.homeCustomization.rawValue
        let childPaths = (1..<HomeCustomizationRow.allCases.count).map {
            IndexPath(row: $0, section: section)
        }
        isHomeCustomizationExpanded.toggle()
        tableView.performBatchUpdates {
            if isHomeCustomizationExpanded {
                tableView.insertRows(at: childPaths, with: .fade)
            } else {
                tableView.deleteRows(at: childPaths, with: .fade)
            }
        }
        tableView.reloadRows(at: [IndexPath(row: HomeCustomizationRow.toggleHeader.rawValue, section: section)], with: .none)
    }

    private func refreshHomeCustomizationPreview(includesTitleSize: Bool = false) {
        guard isHomeCustomizationExpanded else { return }
        let section = Section.homeCustomization.rawValue
        var rowsToReload = [
            IndexPath(row: HomeCustomizationRow.toggleHeader.rawValue, section: section),
            IndexPath(row: HomeCustomizationRow.preview.rawValue, section: section),
            IndexPath(row: HomeCustomizationRow.reset.rawValue, section: section)
        ]
        if includesTitleSize {
            rowsToReload.append(IndexPath(row: HomeCustomizationRow.titleSize.rawValue, section: section))
        }
        UIView.performWithoutAnimation {
            tableView.reloadRows(at: rowsToReload, with: .none)
        }
    }

    private func refreshHomeCustomizationSummaryAndReset() {
        guard isHomeCustomizationExpanded else { return }
        let section = Section.homeCustomization.rawValue
        let rowsToReload = [
            IndexPath(row: HomeCustomizationRow.toggleHeader.rawValue, section: section),
            IndexPath(row: HomeCustomizationRow.reset.rawValue, section: section)
        ]
        UIView.performWithoutAnimation {
            tableView.reloadRows(at: rowsToReload, with: .none)
        }
    }

    @objc private func homeTitleBoldSwitchChanged(_ sender: UISwitch) {
        homeLayoutSettings.setTitleBold(sender.isOn)
        refreshHomeCustomizationPreview()
    }

    @objc private func homeShowAvatarSwitchChanged(_ sender: UISwitch) {
        homeLayoutSettings.setShowsAvatar(sender.isOn)
        refreshHomeCustomizationPreview()
    }

    @objc private func homeShowAuthorSwitchChanged(_ sender: UISwitch) {
        homeLayoutSettings.setShowsAuthorName(sender.isOn)
        refreshHomeCustomizationPreview()
    }

    @objc private func homeShowViewCountSwitchChanged(_ sender: UISwitch) {
        homeLayoutSettings.setShowsViewCount(sender.isOn)
        refreshHomeCustomizationPreview()
    }

    @objc private func homeShowSeparatorSwitchChanged(_ sender: UISwitch) {
        homeLayoutSettings.setShowsSeparator(sender.isOn)
        refreshHomeCustomizationPreview()
    }

    private func featureCell(for indexPath: IndexPath) -> UITableViewCell {
        switch FeatureRow(rawValue: indexPath.row) {
        case .nodeImage:
            return nodeImageAuthorizationCell(for: indexPath)
        case .specialFollow:
            return specialFollowCell(for: indexPath)
        case .postKeywordFilter:
            return postKeywordFilterCell(for: indexPath)
        case .autoCheckIn:
            return autoCheckInCell(for: indexPath)
        case .none:
            return UITableViewCell()
        }
    }

    private func notificationCell(for indexPath: IndexPath) -> UITableViewCell {
        switch NotificationRow(rawValue: indexPath.row) {
        case .pushNotification:
            return pushNotificationCell(for: indexPath)
        case .none:
            return UITableViewCell()
        }
    }

    private func nodeImageAuthorizationCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        if hasNodeImageAuthorization {
            cell.textLabel?.text = "取消 NodeImage 授权"
            cell.textLabel?.textColor = .systemRed
            cell.imageView?.image = UIImage(systemName: "xmark.circle")
            cell.imageView?.tintColor = .systemRed
            cell.accessoryType = .none
        } else {
            cell.textLabel?.text = "NodeImage 授权"
            cell.imageView?.image = UIImage(systemName: "photo.badge.plus")
            cell.accessoryType = .disclosureIndicator
        }
        cell.accessibilityIdentifier = "settings-nodeimage-authorization-cell"

        return cell
    }

    private func signatureDisplayCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "显示帖子签名"
        cell.imageView?.image = UIImage(systemName: "signature")
        let signatureSwitch = UISwitch()
        signatureSwitch.isOn = signatureDisplaySettings.showsSignatures
        signatureSwitch.accessibilityIdentifier = "settings-post-signature-switch"
        signatureSwitch.addTarget(self, action: #selector(signatureDisplaySwitchChanged(_:)), for: .valueChanged)
        cell.accessoryView = signatureSwitch
        cell.selectionStyle = .none
        cell.accessibilityIdentifier = "settings-post-signature-cell"

        return cell
    }

    private func replyPaginationCell() -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "主帖下方显示回复页码"
        cell.imageView?.image = UIImage(systemName: "list.number")
        let paginationSwitch = UISwitch()
        paginationSwitch.isOn = replyPaginationSettings.showsInlineBar
        paginationSwitch.accessibilityIdentifier = "settings-reply-pagination-switch"
        paginationSwitch.addTarget(self, action: #selector(replyPaginationSwitchChanged(_:)), for: .valueChanged)
        cell.accessoryView = paginationSwitch
        cell.selectionStyle = .none
        cell.accessibilityIdentifier = "settings-reply-pagination-cell"

        return cell
    }

    private func imageDimmingCell() -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "深色模式图片变暗"
        cell.imageView?.image = UIImage(systemName: "moon")
        let dimmingSwitch = UISwitch()
        dimmingSwitch.isOn = imageDimmingSettings.isEnabled
        dimmingSwitch.accessibilityLabel = "深色模式图片变暗"
        dimmingSwitch.accessibilityIdentifier = "settings-image-dimming-switch"
        dimmingSwitch.addTarget(self, action: #selector(imageDimmingSwitchChanged(_:)), for: .valueChanged)
        cell.accessoryView = dimmingSwitch
        cell.selectionStyle = .none
        cell.accessibilityIdentifier = "settings-image-dimming-cell"

        return cell
    }

    private func imageDimmingLevelCell() -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "变暗程度"
        let levels = DetailImageDimmingSettings.Level.allCases
        let control = UISegmentedControl(items: levels.map(\.title))
        control.selectedSegmentIndex = levels.firstIndex(of: imageDimmingSettings.level) ?? UISegmentedControl.noSegment
        control.accessibilityLabel = "变暗程度"
        control.accessibilityIdentifier = "settings-image-dimming-level-control"
        control.addTarget(self, action: #selector(imageDimmingLevelChanged(_:)), for: .valueChanged)
        control.sizeToFit()
        cell.accessoryView = control
        cell.selectionStyle = .none
        cell.accessibilityIdentifier = "settings-image-dimming-level-cell"

        return cell
    }

    @objc private func imageDimmingSwitchChanged(_ sender: UISwitch) {
        imageDimmingSettings.setEnabled(sender.isOn)
        let levelIndexPath = IndexPath(row: ReadingRow.imageDimmingLevel.rawValue, section: Section.reading.rawValue)
        if sender.isOn {
            tableView.insertRows(at: [levelIndexPath], with: .fade)
        } else {
            tableView.deleteRows(at: [levelIndexPath], with: .fade)
        }
    }

    @objc private func imageDimmingLevelChanged(_ sender: UISegmentedControl) {
        let levels = DetailImageDimmingSettings.Level.allCases
        guard levels.indices.contains(sender.selectedSegmentIndex) else { return }
        imageDimmingSettings.setLevel(levels[sender.selectedSegmentIndex])
    }

    private func hidePinnedPostsCell() -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "隐藏置顶帖"
        cell.imageView?.image = UIImage(systemName: "pin.slash")
        let toggle = UISwitch()
        toggle.isOn = hidePinnedSettings.hidesPinnedPosts
        toggle.accessibilityLabel = "隐藏置顶帖"
        toggle.accessibilityIdentifier = "settings-hide-pinned-posts-switch"
        toggle.addTarget(self, action: #selector(hidePinnedPostsSwitchChanged(_:)), for: .valueChanged)
        cell.accessoryView = toggle
        cell.selectionStyle = .none
        cell.accessibilityIdentifier = "settings-hide-pinned-posts-cell"
        return cell
    }

    private func commentTreeCell() -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "评论区评论树"
        cell.detailTextLabel?.text = "将楼中回复折叠缩进并连线展示"
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.imageView?.image = UIImage(systemName: "list.bullet.indent")
        let toggle = UISwitch()
        toggle.isOn = commentTreeSettings.isEnabled
        toggle.accessibilityLabel = "评论区评论树"
        toggle.accessibilityIdentifier = "settings-comment-tree-switch"
        toggle.addTarget(self, action: #selector(commentTreeSwitchChanged(_:)), for: .valueChanged)
        cell.accessoryView = toggle
        cell.selectionStyle = .none
        cell.accessibilityIdentifier = "settings-comment-tree-cell"
        return cell
    }

    private func autoSwitchBackgroundCell() -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "自动切换背景"
        cell.imageView?.image = UIImage(systemName: "circle.lefthalf.filled")
        let toggle = UISwitch()
        toggle.isOn = appAppearanceSettings.autoSwitchBackground
        toggle.accessibilityLabel = "自动切换背景"
        toggle.accessibilityIdentifier = "settings-auto-switch-background-switch"
        toggle.addTarget(self, action: #selector(autoSwitchBackgroundChanged(_:)), for: .valueChanged)
        cell.accessoryView = toggle
        cell.selectionStyle = .none
        cell.accessibilityIdentifier = "settings-auto-switch-background-cell"
        return cell
    }

    private func manualAppearanceModeCell() -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "外观模式"
        cell.imageView?.image = UIImage(systemName: "sun.max")
        let modes = ManualAppearanceMode.allCases
        let control = UISegmentedControl(items: modes.map(\.title))
        control.selectedSegmentIndex = modes.firstIndex(of: appAppearanceSettings.manualMode) ?? 1
        control.accessibilityLabel = "外观模式"
        control.accessibilityIdentifier = "settings-manual-appearance-mode-control"
        control.addTarget(self, action: #selector(manualAppearanceModeChanged(_:)), for: .valueChanged)
        control.sizeToFit()
        cell.accessoryView = control
        cell.selectionStyle = .none
        cell.accessibilityIdentifier = "settings-manual-appearance-mode-cell"
        return cell
    }

    private func textColorCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(
            withIdentifier: TextColorSliderCell.reuseIdentifier,
            for: indexPath
        ) as? TextColorSliderCell ?? TextColorSliderCell()
        cell.configure(brightness: appAppearanceSettings.textBrightness) { [weak self] brightness in
            self?.appAppearanceSettings.setTextBrightness(brightness)
        }
        return cell
    }

    private func darkBackgroundShadeCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(
            withIdentifier: DarkBackgroundShadeCell.reuseIdentifier,
            for: indexPath
        ) as? DarkBackgroundShadeCell ?? DarkBackgroundShadeCell()
        cell.configure(selectedShade: appAppearanceSettings.darkShade) { [weak self] shade in
            self?.selectDarkShade(shade)
        }
        return cell
    }

    private func selectDarkShade(_ shade: DarkBackgroundShade) {
        if appAppearanceSettings.darkShade != shade {
            appAppearanceSettings.setDarkShade(shade)
        }
        AppAppearanceCoordinator.refreshTableViewAppearance(
            tableView,
            backgroundColor: ReadingColors.groupedBackground,
            cellBackgroundColor: ReadingColors.secondaryGroupedBackground
        )
        if let shadeRow = visibleReadingRows.firstIndex(of: .darkBackgroundShade) {
            let indexPath = IndexPath(row: shadeRow, section: Section.reading.rawValue)
            if let cell = tableView.cellForRow(at: indexPath) as? DarkBackgroundShadeCell {
                cell.configure(selectedShade: shade) { [weak self] nextShade in
                    self?.selectDarkShade(nextShade)
                }
            }
        }
    }

    @objc private func hidePinnedPostsSwitchChanged(_ sender: UISwitch) {
        hidePinnedSettings.setHidesPinnedPosts(sender.isOn)
    }

    @objc private func commentTreeSwitchChanged(_ sender: UISwitch) {
        commentTreeSettings.setEnabled(sender.isOn)
    }

    @objc private func autoSwitchBackgroundChanged(_ sender: UISwitch) {
        appAppearanceSettings.setAutoSwitchBackground(sender.isOn)
        UIView.performWithoutAnimation {
            tableView.reloadSections(IndexSet(integer: Section.reading.rawValue), with: .none)
        }
    }

    @objc private func manualAppearanceModeChanged(_ sender: UISegmentedControl) {
        let modes = ManualAppearanceMode.allCases
        guard modes.indices.contains(sender.selectedSegmentIndex) else { return }
        appAppearanceSettings.setManualMode(modes[sender.selectedSegmentIndex])
        UIView.performWithoutAnimation {
            tableView.reloadSections(IndexSet(integer: Section.reading.rawValue), with: .none)
        }
    }

    @objc private func appAppearanceDidChange(_ notification: Notification) {
        tableView.tintColor = .label
        AppAppearanceCoordinator.refreshTableViewAppearance(
            tableView,
            backgroundColor: ReadingColors.groupedBackground,
            cellBackgroundColor: ReadingColors.secondaryGroupedBackground
        )
        for cell in tableView.visibleCells {
            cell.textLabel?.textColor = ReadingColors.text
            (cell as? TextColorSliderCell)?.refreshTheme()
            (cell as? DarkBackgroundShadeCell)?.refreshTheme()
        }
    }

    private func homeSearchEntryCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "首页搜索入口"
        cell.imageView?.image = UIImage(systemName: "magnifyingglass")
        let searchEntrySwitch = UISwitch()
        searchEntrySwitch.isOn = searchEntrySettings.showsTopSearchEntry
        searchEntrySwitch.accessibilityIdentifier = "settings-home-search-entry-switch"
        searchEntrySwitch.addTarget(self, action: #selector(homeSearchEntrySwitchChanged(_:)), for: .valueChanged)
        cell.accessoryView = searchEntrySwitch
        cell.selectionStyle = .none
        cell.accessibilityIdentifier = "settings-home-search-entry-cell"

        return cell
    }

    private func sortPreferencesCell() -> UITableViewCell {
        let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = NSLocalizedString("sort.title", tableName: "PostList", comment: "")
        cell.detailTextLabel?.text = sortPreferenceStore.sortMode.accessibilityTitle
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.imageView?.image = UIImage(systemName: "arrow.up.arrow.down")
        cell.accessoryType = .disclosureIndicator
        cell.accessibilityIdentifier = "settings-post-list-sort-cell"
        return cell
    }

    private func navigationLayoutCell() -> UITableViewCell {
        let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "界面布局"
        cell.detailTextLabel?.text = AppNavigationLayoutSettings.shared.layout.title
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.imageView?.image = UIImage(systemName: "rectangle.split.3x1")
        cell.accessoryType = .disclosureIndicator
        cell.accessibilityIdentifier = "settings-navigation-layout-cell"

        return cell
    }

    private func categoryPreferencesCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "首页分类"
        cell.detailTextLabel?.text = categoryPreferenceDetailText
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.detailTextLabel?.numberOfLines = 2
        cell.imageView?.image = UIImage(systemName: "list.bullet.rectangle")
        cell.accessoryType = .disclosureIndicator
        cell.accessibilityIdentifier = "settings-post-category-preferences-cell"

        return cell
    }

    private func textSizeCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "字体大小"
        cell.detailTextLabel?.text = textSizeSettings.displayText
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.imageView?.image = UIImage(systemName: "textformat.size")
        cell.accessoryType = .disclosureIndicator
        cell.accessibilityIdentifier = "settings-text-size-cell"

        return cell
    }

    private func specialFollowCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "特别关注"
        cell.detailTextLabel?.text = specialFollowDetailText
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.detailTextLabel?.numberOfLines = 2
        cell.imageView?.image = UIImage(systemName: "star.circle")
        cell.accessoryType = .disclosureIndicator
        cell.accessibilityIdentifier = "settings-special-follow-cell"

        return cell
    }

    private func postKeywordFilterCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "关键词过滤帖子"
        cell.detailTextLabel?.text = "仅首页-全部 · \(postKeywordFilterSettings.summaryText)"
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.detailTextLabel?.numberOfLines = 2
        cell.imageView?.image = UIImage(systemName: "line.3.horizontal.decrease.circle")
        cell.accessoryType = .disclosureIndicator
        cell.accessibilityIdentifier = "settings-post-keyword-filter-cell"

        return cell
    }

    private func autoCheckInCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "自动签到"
        cell.detailTextLabel?.text = "Beta · \(autoCheckInSummaryProvider())"
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.imageView?.image = UIImage(systemName: "checkmark.circle")
        cell.accessoryType = .disclosureIndicator
        cell.accessibilityIdentifier = "settings-auto-check-in-cell"

        return cell
    }

    private func pushNotificationCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "推送通知"
        cell.detailTextLabel?.text = PushNotificationSettingsCopy.listSummary(for: pushAuthorizationStatus)
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.imageView?.image = UIImage(systemName: "bell")
        cell.accessoryType = .disclosureIndicator
        cell.accessibilityIdentifier = "settings-push-notification-cell"

        return cell
    }

    private func accountManagementCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = AccountsL10n.text("账号管理")
        let count = accountVaultStore.accounts.count
        cell.detailTextLabel?.text = count > 0
            ? AccountsL10n.format("%d 个账号", count)
            : AccountsL10n.text("未保存")
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.imageView?.image = UIImage(systemName: "person.2")
        cell.accessoryType = .disclosureIndicator
        cell.accessibilityIdentifier = "settings-account-management-cell"

        return cell
    }

    private func logoutCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = isLoggingOut ? "正在退出登录..." : "退出登录"
        cell.textLabel?.textColor = .systemRed
        cell.textLabel?.textAlignment = .center
        cell.selectionStyle = isLoggingOut ? .none : .default
        cell.isUserInteractionEnabled = !isLoggingOut
        cell.accessibilityIdentifier = "settings-logout-cell"

        return cell
    }

    private func aboutCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "关于"
        cell.imageView?.image = UIImage(systemName: "info.circle")
        cell.accessoryType = .disclosureIndicator
        cell.accessibilityIdentifier = "settings-about-cell"

        return cell
    }

    private func debugEntryCell(for indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = "调试"
        cell.detailTextLabel?.text = NodeSeekDebugConfig.enableNetworkDiagnostics ? "网络诊断已开启" : nil
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.imageView?.image = UIImage(systemName: "hammer")
        cell.accessoryType = .disclosureIndicator
        cell.accessibilityIdentifier = "settings-debug-cell"

        return cell
    }

    private var cacheDetailText: String {
        guard let cacheByteSize else {
            return "计算中"
        }
        return ByteCountFormatter.string(fromByteCount: Int64(cacheByteSize), countStyle: .file)
    }

    private var hasNodeImageAuthorization: Bool {
        nodeImageAPIKeyStore.apiKey()?.isEmpty == false
    }

    private var specialFollowDetailText: String {
        let count = specialFollowKeywordStore.count
        guard count > 0 else {
            return "帖子列表关键字高亮展示"
        }
        return "帖子列表关键字高亮展示 · \(count) 个"
    }

    private var categoryPreferenceDetailText: String {
        let visible = categoryPreferenceStore.visibleCategoryItems
        let hiddenCount = categoryPreferenceStore.hiddenCategoryItems.count
        guard hiddenCount == 0 else {
            return "显示 \(visible.count) 个，隐藏 \(hiddenCount) 个"
        }

        let prefix = visible.prefix(3).map(\.title).joined(separator: "、")
        if visible.count > 3 {
            return "\(prefix)等 \(visible.count) 个"
        }
        return prefix
    }

    private func refreshCacheSize() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            cacheByteSize = await cacheManager.cacheByteSize()
            tableView.reloadSections(IndexSet(integer: Section.storage.rawValue), with: .none)
        }
    }

    private func refreshPushAuthorizationStatus() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            pushAuthorizationStatus = await pushAuthorizationStatusProvider()
            tableView.reloadSections(IndexSet(integer: Section.notifications.rawValue), with: .none)
        }
    }

    private func refreshAccountState() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let snapshot = await currentAccountStore.snapshot()
            isLoggedIn = snapshot?.account.isLoggedIn == true
            tableView.reloadSections(IndexSet(integer: Section.account.rawValue), with: .none)
        }
    }

    private func handleFeatureSelection(at indexPath: IndexPath) {
        switch FeatureRow(rawValue: indexPath.row) {
        case .nodeImage:
            handleNodeImageAuthorizationSelection()
        case .specialFollow:
            showSpecialFollowKeywords()
        case .postKeywordFilter:
            showPostKeywordFilter()
        case .autoCheckIn:
            showAutoCheckInSettings()
        case .none:
            break
        }
    }

    private func handleNotificationSelection(at indexPath: IndexPath) {
        switch NotificationRow(rawValue: indexPath.row) {
        case .pushNotification:
            showPushNotificationSettings()
        case .none:
            break
        }
    }

    private func handleReadingSelection(at indexPath: IndexPath) {
        let rows = visibleReadingRows
        guard rows.indices.contains(indexPath.row) else { return }
        switch rows[indexPath.row] {
        case .navigationLayout:
            navigationController?.pushViewController(LayoutChooserViewController(mode: .settings), animated: true)
        case .categoryPreferences:
            showPostCategoryPreferences()
        case .sortPreferences:
            navigationController?.pushViewController(
                PostListSortSettingsViewController(store: sortPreferenceStore),
                animated: true
            )
        case .textSize:
            showTextSizeSettings()
        case .homeSearchEntry, .signatureDisplay, .replyPagination, .imageDimming, .imageDimmingLevel, .hidePinnedPosts, .commentTree, .autoSwitchBackground, .manualAppearanceMode, .textColor, .darkBackgroundShade:
            break
        }
    }

    private func confirmClearCache() {
        guard !isClearingCache else { return }
        guard !confirmsActionsImmediately else {
            performClearCache()
            return
        }

        let alert = UIAlertController(
            title: "清除缓存",
            message: "将清除图片、网页和网络缓存，但会保留登录状态。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "清除", style: .destructive) { [weak self] _ in
            self?.performClearCache()
        })
        present(alert, animated: true)
    }

    private func handleNodeImageAuthorizationSelection() {
        if hasNodeImageAuthorization {
            confirmCancelNodeImageAuthorization()
        } else {
            presentNodeImageAuthorization()
        }
    }

    private func showSpecialFollowKeywords() {
        let viewController = SpecialFollowKeywordsViewController(store: specialFollowKeywordStore)
        navigationController?.pushViewController(viewController, animated: true)
    }

    private func showPostKeywordFilter() {
        let viewController = PostListKeywordFilterViewController(settings: postKeywordFilterSettings)
        navigationController?.pushViewController(viewController, animated: true)
    }

    private func showPostCategoryPreferences() {
        let viewController = PostCategoryPreferencesViewController(store: categoryPreferenceStore)
        navigationController?.pushViewController(viewController, animated: true)
    }

    private func showTextSizeSettings() {
        let viewController = SettingsTextSizeViewController(textSizeSettings: textSizeSettings)
        navigationController?.pushViewController(viewController, animated: true)
    }

    private func showAutoCheckInSettings() {
        navigationController?.pushViewController(autoCheckInSettingsViewControllerFactory(), animated: true)
    }

    private func showPushNotificationSettings() {
        navigationController?.pushViewController(PushNotificationSettingsViewController(), animated: true)
    }

    private func showAboutSettings() {
        let viewController = SettingsAboutViewController(buildInfo: buildInfo)
        navigationController?.pushViewController(viewController, animated: true)
    }

    private func showDebugSettings() {
        let viewController = SettingsDebugViewController(
            onLogFile: onLogFile,
            onDetailTest: onDetailTest
        )
        navigationController?.pushViewController(viewController, animated: true)
    }

    private func confirmCancelNodeImageAuthorization() {
        guard !confirmsActionsImmediately else {
            performCancelNodeImageAuthorization()
            return
        }

        let alert = UIAlertController(
            title: "取消 NodeImage 授权",
            message: "将清除本机保存的 NodeImage API Key，不会退出 NodeSeek。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "取消授权", style: .destructive) { [weak self] _ in
            self?.performCancelNodeImageAuthorization()
        })
        present(alert, animated: true)
    }

    private func performCancelNodeImageAuthorization() {
        nodeImageAPIKeyStore.clear()
        tableView.reloadSections(IndexSet(integer: Section.features.rawValue), with: .none)
        showAlert(title: "已取消 NodeImage 授权", message: "之后上传图片时需要重新授权。")
    }

    private func presentNodeImageAuthorization() {
        nodeImageAuthorizationPresenter.presentAuthorization(from: self) { [weak self] apiKey in
            guard let self else { return }
            nodeImageAPIKeyStore.save(apiKey: apiKey)
            tableView.reloadSections(IndexSet(integer: Section.features.rawValue), with: .none)
        }
    }

    private func confirmLogout() {
        guard !isLoggingOut else { return }
        guard !confirmsActionsImmediately else {
            performLogout()
            return
        }

        let alert = UIAlertController(
            title: "退出登录",
            message: "将清除 NodeSeek 登录 Cookie 和本地账号状态。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "退出登录", style: .destructive) { [weak self] _ in
            self?.performLogout()
        })
        present(alert, animated: true)
    }

    @objc private func signatureDisplaySwitchChanged(_ sender: UISwitch) {
        signatureDisplaySettings.setShowsSignatures(sender.isOn)
    }

    @objc private func replyPaginationSwitchChanged(_ sender: UISwitch) {
        replyPaginationSettings.setShowsInlineBar(sender.isOn)
    }

    @objc private func homeSearchEntrySwitchChanged(_ sender: UISwitch) {
        searchEntrySettings.setShowsTopSearchEntry(sender.isOn)
    }

    @objc private func specialFollowKeywordsDidChange(_ notification: Notification) {
        tableView.reloadSections(IndexSet(integer: Section.features.rawValue), with: .none)
    }

    @objc private func postKeywordFilterDidChange(_ notification: Notification) {
        tableView.reloadSections(IndexSet(integer: Section.features.rawValue), with: .none)
    }

    @objc private func postCategoryPreferencesDidChange(_ notification: Notification) {
        let indexPath = IndexPath(row: ReadingRow.categoryPreferences.rawValue, section: Section.reading.rawValue)
        tableView.reloadRows(at: [indexPath], with: .none)
    }

    private func performClearCache() {
        isClearingCache = true
        tableView.reloadRows(at: [IndexPath(row: 0, section: Section.storage.rawValue)], with: .none)
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await cacheManager.clearPreservingCookies()
                cacheByteSize = await cacheManager.cacheByteSize()
                isClearingCache = false
                tableView.reloadSections(IndexSet(integer: Section.storage.rawValue), with: .none)
                showAlert(title: "已清除缓存", message: "登录状态已保留。")
            } catch {
                isClearingCache = false
                tableView.reloadSections(IndexSet(integer: Section.storage.rawValue), with: .none)
                showAlert(title: "清除失败", message: error.localizedDescription)
            }
        }
    }

    private func performLogout() {
        isLoggingOut = true
        tableView.reloadRows(at: [IndexPath(row: 0, section: Section.account.rawValue)], with: .none)
        Task { @MainActor [weak self] in
            guard let self else { return }
            await sessionManager.logout()
            isLoggingOut = false
            isLoggedIn = false
            tableView.reloadSections(IndexSet(integer: Section.account.rawValue), with: .none)
            onLogout()
            navigationController?.popViewController(animated: true)
        }
    }

    private func showAlert(title: String, message: String) {
        guard !confirmsActionsImmediately else { return }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "确定", style: .default))
        present(alert, animated: true)
    }
}

final class SettingsTextSizeViewController: UITableViewController {
    private enum Row: Int, CaseIterable {
        case adjustment
        case preview
    }

    private let textSizeSettings: AppTextSizeSettings

    init(textSizeSettings: AppTextSizeSettings = .shared) {
        self.textSizeSettings = textSizeSettings
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = ReadingColors.groupedBackground
        title = "字体大小"
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 72
        tableView.accessibilityIdentifier = "settings-text-size-table-view"
        tableView.register(
            SettingsTextSizeAdjustmentCell.self,
            forCellReuseIdentifier: "SettingsTextSizeAdjustmentCell"
        )
        tableView.register(
            SettingsTextSizePreviewCell.self,
            forCellReuseIdentifier: "SettingsTextSizePreviewCell"
        )
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        Row.allCases.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch Row(rawValue: indexPath.row) {
        case .adjustment:
            guard let cell = tableView.dequeueReusableCell(
                withIdentifier: "SettingsTextSizeAdjustmentCell",
                for: indexPath
            ) as? SettingsTextSizeAdjustmentCell else {
                return UITableViewCell()
            }
            cell.configure(pointOffset: textSizeSettings.pointOffset)
            cell.onPointOffsetChanged = { [weak self] pointOffset in
                self?.updateTextSize(pointOffset: pointOffset)
            }

            return cell
        case .preview:
            guard let cell = tableView.dequeueReusableCell(
                withIdentifier: "SettingsTextSizePreviewCell",
                for: indexPath
            ) as? SettingsTextSizePreviewCell else {
                return UITableViewCell()
            }
            cell.configure(pointOffset: textSizeSettings.pointOffset)
            return cell
        case .none:
            return UITableViewCell()
        }
    }

    private func updateTextSize(pointOffset: CGFloat) {
        textSizeSettings.setPointOffset(pointOffset)
        let previewIndexPath = IndexPath(row: Row.preview.rawValue, section: 0)
        if let previewCell = tableView.cellForRow(at: previewIndexPath) as? SettingsTextSizePreviewCell {
            previewCell.configure(pointOffset: textSizeSettings.pointOffset)
            UIView.performWithoutAnimation {
                tableView.beginUpdates()
                tableView.endUpdates()
            }
        } else {
            tableView.reloadRows(at: [previewIndexPath], with: .none)
        }
    }
}

final class SettingsAboutViewController: UITableViewController {
    private enum Row: Int, CaseIterable {
        case appVersion
        case whatsNew
        case buildNumber
        case gitSHA
        case repository
        case workflow
        case githubURL
    }

    private let repositoryURL = URL(string: "https://github.com/tyrad/nodeseek")!
    private let buildInfo: SettingsBuildInfo
    private let rows: [Row]

    init(buildInfo: SettingsBuildInfo = SettingsBuildInfo(), showsWhatsNew: Bool = WhatsNewModule.hasContent) {
        self.buildInfo = buildInfo
        // 没有新功能内容时隐藏入口，避免点了没反应
        self.rows = Row.allCases.filter { showsWhatsNew || $0 != .whatsNew }
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = ReadingColors.groupedBackground
        title = "关于"
        tableView.accessibilityIdentifier = "settings-about-table-view"
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 56
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let row = rows.indices.contains(indexPath.row) ? rows[indexPath.row] : nil
        let usesSubtitle = row == .repository || row == .githubURL
        let cell = UITableViewCell(style: usesSubtitle ? .subtitle : .value1, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.selectionStyle = .none
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.detailTextLabel?.numberOfLines = usesSubtitle ? 2 : 1
        switch row {
        case .appVersion:
            cell.textLabel?.text = "版本"
            cell.detailTextLabel?.text = buildInfo.appVersion
            cell.accessibilityIdentifier = "settings-version-cell"
        case .whatsNew:
            cell.textLabel?.text = "新功能"
            cell.accessoryType = .disclosureIndicator
            cell.selectionStyle = .default
            cell.accessibilityIdentifier = "settings-whats-new-cell"
        case .buildNumber:
            cell.textLabel?.text = "Build"
            cell.detailTextLabel?.text = buildInfo.buildNumber
            cell.accessibilityIdentifier = "settings-build-number-cell"
        case .gitSHA:
            cell.textLabel?.text = "Git"
            cell.detailTextLabel?.text = buildInfo.shortGitSHA
            cell.accessibilityIdentifier = "settings-git-sha-cell"
        case .repository:
            cell.textLabel?.text = "仓库"
            cell.detailTextLabel?.text = repositoryURL.absoluteString
            cell.accessoryType = .disclosureIndicator
            cell.selectionStyle = .default
            cell.accessibilityIdentifier = "settings-github-repository-cell"
        case .workflow:
            cell.textLabel?.text = "Workflow"
            cell.detailTextLabel?.text = buildInfo.workflowDisplayText
            cell.accessoryType = buildInfo.githubRunURL == nil ? .none : .disclosureIndicator
            cell.selectionStyle = buildInfo.githubRunURL == nil ? .none : .default
            cell.accessibilityIdentifier = "settings-workflow-cell"
        case .githubURL:
            cell.textLabel?.text = "GitHub"
            cell.detailTextLabel?.text = buildInfo.githubRunURL?.absoluteString ?? "未注入"
            cell.accessibilityIdentifier = "settings-github-run-url-cell"
        case .none:
            break
        }

        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch rows.indices.contains(indexPath.row) ? rows[indexPath.row] : nil {
        case .whatsNew:
            guard let viewController = WhatsNewModule.makeViewController() else { return }
            present(viewController, animated: true)
        case .repository:
            UIApplication.shared.open(repositoryURL)
        case .workflow:
            guard let githubRunURL = buildInfo.githubRunURL else { return }
            UIApplication.shared.open(githubRunURL)
        case .appVersion, .buildNumber, .gitSHA, .githubURL, .none:
            return
        }
    }
}

final class SettingsDebugViewController: UITableViewController {
    private enum Section: Int, CaseIterable {
        case general
        case networkDiagnostics
    }

    private enum NetworkRow: Int, CaseIterable {
        case diagnosticOutputSwitch
        case diagnosticHistory
    }

    private enum Row: Int, CaseIterable {
        case fileLogging
        case logFile
        case detailTest
        #if DEBUG
        case debugLinks
        case cloneAccountForTesting
        #endif

        static var visibleRows: [Row] {
            var rows: [Row] = [.fileLogging, .logFile]
            #if DEBUG
            if NodeSeekDebugConfig.enablePostDetailTestEntry {
                rows.append(.detailTest)
                rows.append(.debugLinks)
            }
            rows.append(.cloneAccountForTesting)
            #endif
            return rows
        }
    }

    private let onLogFile: @MainActor () -> Void
    private let onDetailTest: (@MainActor () -> Void)?

    init(
        onLogFile: @escaping @MainActor () -> Void = {},
        onDetailTest: (@MainActor () -> Void)? = nil
    ) {
        self.onLogFile = onLogFile
        self.onDetailTest = onDetailTest
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = ReadingColors.groupedBackground
        title = "调试"
        // 黑白主题：图标等跟随 tableView 着色，不用系统蓝
        tableView.tintColor = .label
        tableView.accessibilityIdentifier = "settings-debug-table-view"
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        Section.allCases.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch Section(rawValue: section) {
        case .general:
            return nil
        case .networkDiagnostics:
            return "网络诊断"
        case .none:
            return nil
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch Section(rawValue: section) {
        case .general:
            return nil
        case .networkDiagnostics:
            return "开启后，帖子详情、通知或列表遇到加载失败时会在错误提示中附带请求链路、HTTP 状态、Cookie 与验证诊断信息（支持一键复制）。"
        case .none:
            return nil
        }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch Section(rawValue: section) {
        case .general:
            return Row.visibleRows.count
        case .networkDiagnostics:
            return NetworkRow.allCases.count
        case .none:
            return 0
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if Section(rawValue: indexPath.section) == .networkDiagnostics {
            return networkDiagnosticsCell(for: indexPath)
        }
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        switch Row.visibleRows[indexPath.row] {
        case .fileLogging:
            cell.textLabel?.text = "记录日志"
            let loggingSwitch = UISwitch()
            loggingSwitch.isOn = NodeSeekDebugConfig.enableFileLogging
            loggingSwitch.accessibilityIdentifier = "settings-file-logging-switch"
            loggingSwitch.addTarget(self, action: #selector(fileLoggingSwitchChanged(_:)), for: .valueChanged)
            cell.accessoryView = loggingSwitch
            cell.selectionStyle = .none
            cell.accessibilityIdentifier = "settings-file-logging-cell"
            return cell
        case .logFile:
            cell.textLabel?.text = "日志文件"
            cell.imageView?.image = UIImage(systemName: "doc.text")
            cell.accessibilityIdentifier = "settings-log-file-cell"
        case .detailTest:
            cell.textLabel?.text = "详情测试"
            cell.imageView?.image = UIImage(systemName: "doc.text.magnifyingglass")
            cell.accessibilityIdentifier = "settings-detail-test-cell"
        #if DEBUG
        case .debugLinks:
            cell.textLabel?.text = "调试链接"
            cell.imageView?.image = UIImage(systemName: "link")
            cell.accessibilityIdentifier = "settings-debug-links-cell"
        case .cloneAccountForTesting:
            cell.textLabel?.text = "克隆当前账号为测试分身"
            cell.imageView?.image = UIImage(systemName: "person.2.badge.gearshape")
            cell.accessibilityIdentifier = "settings-clone-account-cell"
        #endif
        }
        cell.accessoryType = .disclosureIndicator

        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if Section(rawValue: indexPath.section) == .networkDiagnostics {
            if NetworkRow(rawValue: indexPath.row) == .diagnosticHistory {
                navigationController?.pushViewController(NetworkDiagnosticsViewController(), animated: true)
            }
            return
        }
        switch Row.visibleRows[indexPath.row] {
        case .fileLogging:
            break
        case .logFile:
            onLogFile()
        case .detailTest:
            guard let onDetailTest else { return }
            onDetailTest()
        #if DEBUG
        case .debugLinks:
            guard NodeSeekDebugConfig.enablePostDetailTestEntry else { return }
            navigationController?.pushViewController(PostDetailDebugLinksViewController(), animated: true)
        case .cloneAccountForTesting:
            AccountsModule.cloneActiveAccountForTesting(in: self)
        #endif
        }
    }

    private func networkDiagnosticsCell(for indexPath: IndexPath) -> UITableViewCell {
        switch NetworkRow(rawValue: indexPath.row) {
        case .diagnosticOutputSwitch:
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            cell.textLabel?.textColor = ReadingColors.text
            cell.textLabel?.text = "网络异常时输出调试结果"
            cell.imageView?.image = UIImage(systemName: "ladybug")
            let toggle = UISwitch()
            toggle.isOn = NodeSeekDebugConfig.enableNetworkDiagnostics
            toggle.accessibilityIdentifier = "settings-network-diagnostics-switch"
            toggle.addTarget(self, action: #selector(networkDiagnosticsSwitchChanged(_:)), for: .valueChanged)
            cell.accessoryView = toggle
            cell.selectionStyle = .none
            cell.accessibilityIdentifier = "settings-network-diagnostics-cell"
            return cell
        case .diagnosticHistory:
            let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
            cell.textLabel?.textColor = ReadingColors.text
            cell.textLabel?.text = "查看最近网络诊断"
            let count = NetworkDiagnosticRecorder.shared.recentRecords().count
            cell.detailTextLabel?.text = count > 0 ? "\(count) 条" : "暂无"
            cell.detailTextLabel?.textColor = .secondaryLabel
            cell.imageView?.image = UIImage(systemName: "waveform.path.ecg")
            cell.accessoryType = .disclosureIndicator
            cell.accessibilityIdentifier = "settings-network-diagnostics-history-cell"
            return cell
        case .none:
            return UITableViewCell()
        }
    }

    @objc private func fileLoggingSwitchChanged(_ sender: UISwitch) {
        NodeSeekDebugConfig.enableFileLogging = sender.isOn
    }

    @objc private func networkDiagnosticsSwitchChanged(_ sender: UISwitch) {
        NodeSeekDebugConfig.enableNetworkDiagnostics = sender.isOn
    }
}

final class NetworkDiagnosticsViewController: UIViewController {
    private let textView: UITextView = {
        let textView = UITextView()
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.textColor = ReadingColors.text
        textView.backgroundColor = ReadingColors.background
        textView.isEditable = false
        textView.isSelectable = true
        textView.alwaysBounceVertical = true
        textView.textContainerInset = UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        textView.accessibilityIdentifier = "network-diagnostics-text-view"
        textView.translatesAutoresizingMaskIntoConstraints = false
        return textView
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "网络诊断记录"
        view.backgroundColor = ReadingColors.background
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(
                image: UIImage(systemName: "square.and.arrow.up"),
                style: .plain,
                target: self,
                action: #selector(exportTapped)
            ),
            UIBarButtonItem(
                image: UIImage(systemName: "trash"),
                style: .plain,
                target: self,
                action: #selector(clearTapped)
            ),
            UIBarButtonItem(
                image: UIImage(systemName: "doc.on.doc"),
                style: .plain,
                target: self,
                action: #selector(copyTapped)
            ),
            UIBarButtonItem(
                image: UIImage(systemName: "arrow.clockwise"),
                style: .plain,
                target: self,
                action: #selector(refreshTapped)
            )
        ]
        navigationItem.rightBarButtonItems?.first?.accessibilityLabel = "导出诊断报告"
        view.addSubview(textView)
        NSLayoutConstraint.activate([
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            textView.topAnchor.constraint(equalTo: view.topAnchor),
            textView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        reloadContent()
    }

    private func reloadContent() {
        textView.text = NetworkDiagnosticRecorder.shared.formattedHistoryText()
    }

    @objc private func refreshTapped() {
        reloadContent()
    }

    @objc private func copyTapped() {
        UIPasteboard.general.string = textView.text
    }

    @objc private func clearTapped() {
        NetworkDiagnosticRecorder.shared.clear()
        reloadContent()
    }

    @objc private func exportTapped(_ sender: UIBarButtonItem) {
        presentNetworkDiagnosticExport(sourceBarButtonItem: sender)
    }
}

@MainActor
extension UIViewController {
    func presentNetworkDiagnosticExport(
        sourceBarButtonItem: UIBarButtonItem? = nil,
        sourceView: UIView? = nil
    ) {
        let activityItems: [Any]
        if let fileURL = NetworkDiagnosticRecorder.shared.exportDiagnosticsFileURL() {
            activityItems = [fileURL]
        } else {
            activityItems = [NetworkDiagnosticRecorder.shared.exportReportText()]
        }
        let activityController = UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
        if let popover = activityController.popoverPresentationController {
            if let sourceBarButtonItem {
                popover.barButtonItem = sourceBarButtonItem
            } else if let sourceView {
                popover.sourceView = sourceView
                popover.sourceRect = sourceView.bounds
            } else {
                popover.sourceView = view
                popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            }
        }
        present(activityController, animated: true)
    }
}

#if DEBUG
final class PostDetailDebugLinksViewController: UITableViewController {
    private let links: [PostDetailDebugLink]
    private let onSelectTarget: @MainActor (PostDetailTestTarget, UIViewController) -> Void

    init(
        links: [PostDetailDebugLink] = PostDetailDebugLink.allCases,
        onSelectTarget: (@MainActor (PostDetailTestTarget, UIViewController) -> Void)? = nil
    ) {
        self.links = links
        self.onSelectTarget = onSelectTarget ?? { target, viewController in
            let detailViewController = PostDetailRouter.createModule(
                post: target.post,
                page: target.page,
                initialAnchorID: target.anchorID
            )
            viewController.navigationController?.pushViewController(detailViewController, animated: true)
        }
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = ReadingColors.groupedBackground
        title = "调试链接"
        tableView.accessibilityIdentifier = "post-detail-debug-links-table-view"
        var actions = [UIAction(title: "TextKit") { [weak self] _ in
            self?.navigationController?.pushViewController(DetailMarkdownPrototypeController.demo(), animated: true)
        }]
        let targets = ["1067722", "917518"] + links.compactMap { $0.target?.post.id }
        for id in targets {
            actions.append(UIAction(title: "#\(id)") { [weak self] _ in
                Task { await self?.openPrototypePost(id) }
            })
        }
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "TextKit", image: nil, primaryAction: nil, menu: UIMenu(children: actions))
    }

    private func showPrototype(id: String, source: DetailFloorSource) {
        let page = DetailMarkdownPrototypeController(id: id, source: source)
        navigationController?.pushViewController(page, animated: true)
    }

    private func openPrototypePost(_ id: String) async {
        do {
            switch try await NodeSeekService().loadPostDetail(postID: id) {
            case .value(let detail):
                let chooser = UIAlertController(title: detail.title, message: nil, preferredStyle: .actionSheet)
                let floors = [("#0", id, DetailFloorSource(post: detail))] + detail.comments.map {
                    ($0.floorText ?? $0.id, $0.id, DetailFloorSource(comment: $0))
                }
                for (label, floor, source) in floors {
                    chooser.addAction(UIAlertAction(title: label, style: .default) { [weak self] _ in self?.showPrototype(id: floor, source: source) })
                }
                chooser.addAction(UIAlertAction(title: NSLocalizedString("cancel", tableName: "DetailPrototype", comment: ""), style: .cancel))
                chooser.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItem
                present(chooser, animated: true)
            case .challenge(let challenge): showPrototypeError(challenge.logDescription)
            }
        } catch { showPrototypeError(error.localizedDescription) }
    }

    private func showPrototypeError(_ message: String) {
        let alert = UIAlertController(title: "TextKit", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: NSLocalizedString("close", tableName: "DetailPrototype", comment: ""), style: .default))
        present(alert, animated: true)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        links.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let link = links[indexPath.row]
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.textColor = ReadingColors.text
        cell.textLabel?.text = link.title
        cell.detailTextLabel?.text = link.url.absoluteString
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.detailTextLabel?.numberOfLines = 2
        cell.accessoryType = .disclosureIndicator
        cell.accessibilityIdentifier = "post-detail-debug-link-cell-\(indexPath.row)"

        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let target = links[indexPath.row].target else { return }
        onSelectTarget(target, self)
    }
}
#endif
