//
//  SettingsViewControllerTests.swift
//  nodeseekTests
//
//  Created by Codex on 2026/5/2.
//

import Testing
import UIKit
import UserNotifications
@testable import nodeseek

@MainActor
struct SettingsViewControllerTests {
    @Test func settingsPageShowsCacheActionAndLogoutAtBottomWhenLoggedIn() async throws {
        try await withFileLoggingConfigIsolation {
            NodeSeekDebugConfig.enableFileLogging = false
            let defaults = try #require(UserDefaults(suiteName: "settings-account-\(UUID().uuidString)"))
            let accountStore = CurrentAccountStore(userDefaults: defaults, storageKey: "account")
            await accountStore.save(AccountResponse(displayName: "mistj", isLoggedIn: true))
            let categoryStore = makeCategoryPreferenceStore()
            let textSizeDefaults = try #require(UserDefaults(suiteName: "settings-text-size-\(UUID().uuidString)"))
            let textSizeSettings = AppTextSizeSettings(userDefaults: textSizeDefaults, storageKey: "text-size")
            let searchEntrySettings = makeSettingsPostListSearchEntrySettings()
            let hidePinnedSuite = "settings-hide-pinned-\(UUID().uuidString)"
            let appearanceSuite = "settings-appearance-\(UUID().uuidString)"
            let hidePinnedDefaults = try #require(UserDefaults(suiteName: hidePinnedSuite))
            let appearanceDefaults = try #require(UserDefaults(suiteName: appearanceSuite))
            defer {
                hidePinnedDefaults.removePersistentDomain(forName: hidePinnedSuite)
                appearanceDefaults.removePersistentDomain(forName: appearanceSuite)
            }
            let imageDimmingDefaults = try #require(UserDefaults(suiteName: "settings-image-dimming-\(UUID().uuidString)"))
            let viewController = SettingsViewController(
                cacheManager: FakeSettingsCacheManager(cacheByteSize: 4_096),
                sessionManager: FakeSettingsSessionManager(),
                currentAccountStore: accountStore,
                buildInfo: .testFlightFixture,
                nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
                textSizeSettings: textSizeSettings,
                imageDimmingSettings: DetailImageDimmingSettings(userDefaults: imageDimmingDefaults),
                searchEntrySettings: searchEntrySettings,
                hidePinnedSettings: PostListHidePinnedSettings(userDefaults: hidePinnedDefaults),
                appAppearanceSettings: AppAppearanceSettings(userDefaults: appearanceDefaults),
                categoryPreferenceStore: categoryStore,
                pushAuthorizationStatusProvider: { .notDetermined },
                autoCheckInSummaryProvider: { "未开启" }
            )
            viewController.overrideUserInterfaceStyle = .light
            viewController.loadViewIfNeeded()
            viewController.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
            viewController.view.layoutIfNeeded()
            try await waitUntil { viewController.tableView.numberOfRows(inSection: 7) == 2 }

            let tableView = try #require(viewController.tableView)
            #expect(viewController.title == "设置")
            #expect(tableView.numberOfSections == 8)
            #expect(tableView.numberOfRows(inSection: 0) == 13)
            #expect(tableView.numberOfRows(inSection: 1) == 1)
            #expect(tableView.numberOfRows(inSection: 2) == 4)
            #expect(tableView.numberOfRows(inSection: 3) == 1)
            #expect(tableView.numberOfRows(inSection: 4) == 1)
            #expect(tableView.numberOfRows(inSection: 5) == 1)
            #expect(tableView.numberOfRows(inSection: 6) == 1)
            #expect(tableView.numberOfRows(inSection: 7) == 2)
            #expect(tableView.dataSource?.tableView?(tableView, titleForHeaderInSection: 0) == "阅读")
            #expect(tableView.dataSource?.tableView?(tableView, titleForHeaderInSection: 1) == nil)
            #expect(tableView.dataSource?.tableView?(tableView, titleForHeaderInSection: 2) == "功能")
            #expect(tableView.dataSource?.tableView?(tableView, titleForHeaderInSection: 3) == "通知")
            #expect(tableView.dataSource?.tableView?(tableView, titleForHeaderInSection: 4) == "存储")
            #expect(tableView.dataSource?.tableView?(tableView, titleForHeaderInSection: 5) == nil)
            #expect(tableView.dataSource?.tableView?(tableView, titleForHeaderInSection: 6) == nil)

            let homeCustomizationCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 0, section: 1)
            ))
            #expect(homeCustomizationCell.textLabel?.text == "帖子样式自定义")

            let cacheCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 0, section: 4)
            ))
            let nodeImageCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 0, section: 2)
            ))
            let specialFollowCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 1, section: 2)
            ))
            let keywordFilterCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 2, section: 2)
            ))
            #expect(keywordFilterCell.textLabel?.text == "关键词过滤帖子")
            let autoCheckInCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 3, section: 2)
            ))
            let pushNotificationCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 0, section: 3)
            ))
            let categoryPreferencesCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 1, section: 0)
            ))
            let textSizeCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 4, section: 0)
            ))
            let searchEntryCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 2, section: 0)
            ))
            let signatureCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 5, section: 0)
            ))
            let debugCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 0, section: 5)
            ))
            let aboutCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 0, section: 6)
            ))
            let accountManagementCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 0, section: 7)
            ))
            let logoutCell = try #require(tableView.dataSource?.tableView(
                tableView,
                cellForRowAt: IndexPath(row: 1, section: 7)
            ))

            #expect(cacheCell.textLabel?.text == "清除缓存")
            #expect(cacheCell.detailTextLabel?.text == "4 KB")
            #expect(nodeImageCell.textLabel?.text == "NodeImage 授权")
            #expect(nodeImageCell.accessoryType == .disclosureIndicator)
            #expect(specialFollowCell.textLabel?.text == "特别关注")
            #expect(specialFollowCell.detailTextLabel?.text == "帖子列表关键字高亮展示")
            #expect(categoryPreferencesCell.textLabel?.text == "首页分类")
            #expect(categoryPreferencesCell.detailTextLabel?.text == "全部、日常、技术等 16 个")
            #expect(categoryPreferencesCell.accessoryType == .disclosureIndicator)
            #expect(textSizeCell.textLabel?.text == "字体大小")
            #expect(textSizeCell.detailTextLabel?.text == "标准")
            #expect(textSizeCell.accessoryType == .disclosureIndicator)
            #expect(searchEntryCell.textLabel?.text == "首页搜索入口")
            let searchEntrySwitch = try #require(searchEntryCell.accessoryView as? UISwitch)
            #expect(searchEntrySwitch.isOn == false)
            #expect(autoCheckInCell.textLabel?.text == "自动签到")
            #expect(autoCheckInCell.detailTextLabel?.text == "Beta · 未开启")
            #expect(autoCheckInCell.accessoryType == .disclosureIndicator)
            #expect(pushNotificationCell.textLabel?.text == "推送通知")
            #expect(pushNotificationCell.detailTextLabel?.text == "未开启")
            #expect(pushNotificationCell.accessoryType == .disclosureIndicator)
            #expect(signatureCell.textLabel?.text == "显示帖子签名")
            let signatureSwitch = try #require(signatureCell.accessoryView as? UISwitch)
            #expect(signatureSwitch.isOn == true)
            #expect(debugCell.textLabel?.text == "调试")
            #expect(debugCell.accessoryType == .disclosureIndicator)
            #expect(aboutCell.textLabel?.text == "关于")
            #expect(aboutCell.accessoryType == .disclosureIndicator)
            #expect(accountManagementCell.textLabel?.text == "账号管理")
            #expect(accountManagementCell.accessoryType == .disclosureIndicator)
            #expect(logoutCell.textLabel?.text == "退出登录")
            #expect(logoutCell.textLabel?.textColor == .systemRed)
        }
    }

    @Test func settingsIconsUseMonochromeTint() throws {
        let defaults = try #require(UserDefaults(suiteName: "settings-tint-\(UUID().uuidString)"))
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 4_096),
            sessionManager: FakeSettingsSessionManager(),
            currentAccountStore: CurrentAccountStore(userDefaults: defaults, storageKey: "account"),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore()
        )
        viewController.loadViewIfNeeded()

        let cell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 0, section: 0)
        ))
        #expect(cell.imageView?.image != nil)
        viewController.tableView.addSubview(cell)
        let light = UITraitCollection(userInterfaceStyle: .light)
        let iconTint = try #require(cell.imageView?.tintColor).resolvedColor(with: light)
        #expect(iconTint.cgColor.components == UIColor.label.resolvedColor(with: light).cgColor.components)
    }

    @Test func settingsPageHidesLogoutWhenNotLoggedIn() async throws {
        let defaults = try #require(UserDefaults(suiteName: "settings-account-\(UUID().uuidString)"))
        let accountStore = CurrentAccountStore(userDefaults: defaults, storageKey: "account")
        let vaultStore = AccountVaultStore(userDefaults: defaults)
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 4_096),
            sessionManager: FakeSettingsSessionManager(),
            currentAccountStore: accountStore,
            accountVaultStore: vaultStore,
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore()
        )

        viewController.loadViewIfNeeded()
        try await waitUntil { viewController.tableView.numberOfRows(inSection: 7) == 0 }

        #expect(viewController.tableView.numberOfRows(inSection: 7) == 0)
    }

    @Test func imageDimmingDefaultsOnAndLevelRowFollowsSwitch() throws {
        let suiteName = "settings-image-dimming-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let hidePinnedSuite = "settings-hide-pinned-\(UUID().uuidString)"
        let hidePinnedDefaults = try #require(UserDefaults(suiteName: hidePinnedSuite))
        let appearanceSuite = "settings-appearance-\(UUID().uuidString)"
        let appearanceDefaults = try #require(UserDefaults(suiteName: appearanceSuite))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            hidePinnedDefaults.removePersistentDomain(forName: hidePinnedSuite)
            appearanceDefaults.removePersistentDomain(forName: appearanceSuite)
        }
        let settings = DetailImageDimmingSettings(userDefaults: defaults)
        let controller = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
            imageDimmingSettings: settings,
            hidePinnedSettings: PostListHidePinnedSettings(userDefaults: hidePinnedDefaults),
            appAppearanceSettings: AppAppearanceSettings(userDefaults: appearanceDefaults)
        )
        controller.overrideUserInterfaceStyle = .light
        controller.loadViewIfNeeded()
        let tableView = try #require(controller.tableView)
        let cell = controller.tableView(tableView, cellForRowAt: IndexPath(row: 7, section: 0))
        let control = try #require(cell.accessoryView as? UISwitch)
        #expect(cell.textLabel?.text == "深色模式图片变暗")
        #expect(control.isOn)
        #expect(tableView.numberOfRows(inSection: 0) == 13)

        let levelCell = controller.tableView(tableView, cellForRowAt: IndexPath(row: 8, section: 0))
        let levelControl = try #require(levelCell.accessoryView as? UISegmentedControl)
        #expect(levelCell.textLabel?.text == "变暗程度")
        #expect(levelControl.numberOfSegments == 3)
        #expect(levelControl.selectedSegmentIndex == 1)
        levelControl.selectedSegmentIndex = 2
        levelControl.sendActions(for: .valueChanged)
        #expect(DetailImageDimmingSettings(userDefaults: defaults).level == .strong)

        control.isOn = false
        control.sendActions(for: .valueChanged)
        #expect(!DetailImageDimmingSettings(userDefaults: defaults).isEnabled)
        #expect(tableView.numberOfRows(inSection: 0) == 12)
        control.isOn = true
        control.sendActions(for: .valueChanged)
        #expect(DetailImageDimmingSettings(userDefaults: defaults).isEnabled)
        #expect(tableView.numberOfRows(inSection: 0) == 13)
        #expect(DetailImageDimmingSettings(userDefaults: defaults).level == .strong)
    }

    @Test func postSignatureDisplayDefaultsToEnabledWhenUnset() throws {
        let suiteName = "settings-signature-display-default-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let signatureSettings = PostSignatureDisplaySettings(userDefaults: defaults, storageKey: "show-signatures")

        #expect(defaults.object(forKey: "show-signatures") == nil)
        #expect(signatureSettings.showsSignatures == true)
    }

    @Test func replyPaginationSwitchDefaultsOnAndPersists() throws {
        let suiteName = "settings-reply-pagination-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = ReplyPaginationDisplaySettings(userDefaults: defaults, storageKey: "reply-pagination")
        #expect(settings.showsInlineBar == true)
        let controller = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
            replyPaginationSettings: settings
        )
        controller.loadViewIfNeeded()
        let tableView = try #require(controller.tableView)
        let cell = controller.tableView(tableView, cellForRowAt: IndexPath(row: 6, section: 0))
        let control = try #require(cell.accessoryView as? UISwitch)
        #expect(cell.textLabel?.text == "主帖下方显示回复页码")
        #expect(control.isOn)

        control.isOn = false
        control.sendActions(for: .valueChanged)
        #expect(ReplyPaginationDisplaySettings(userDefaults: defaults, storageKey: "reply-pagination").showsInlineBar == false)
    }

    @Test func togglingSignatureDisplaySwitchPersistsPreference() throws {
        let suiteName = "settings-signature-display-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let signatureSettings = PostSignatureDisplaySettings(userDefaults: defaults, storageKey: "show-signatures")
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
            signatureDisplaySettings: signatureSettings
        )
        viewController.loadViewIfNeeded()

        let cell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 5, section: 0)
        ))
        let signatureSwitch = try #require(cell.accessoryView as? UISwitch)
        #expect(signatureSwitch.isOn == true)

        signatureSwitch.isOn = false
        signatureSwitch.sendActions(for: .valueChanged)

        #expect(signatureSettings.showsSignatures == false)
    }

    @Test func homeSortPreferencesPersistIndependentlyAndReflectExternalChanges() throws {
        let suite = "settings-sort-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PostListSortPreferenceStore(userDefaults: defaults)
        let controller = PostListSortSettingsViewController(store: store)
        controller.loadViewIfNeeded()
        let table = try #require(controller.tableView)
        #expect(table.tintColor == .label)
        #expect(table.accessibilityIdentifier == "settings-post-list-sort-table-view")
        #expect(controller.numberOfSections(in: table) == 1)
        #expect(store.sortMode == .replyTime)
        let postRow = IndexPath(row: 0, section: 0)
        controller.tableView(table, didSelectRowAt: postRow)
        let reopenedStore = PostListSortPreferenceStore(userDefaults: defaults)
        #expect(reopenedStore.sortMode == .postTime)
        #expect(controller.tableView(table, cellForRowAt: postRow).accessoryType == .checkmark)
        reopenedStore.sortMode = .replyTime
        controller.beginAppearanceTransition(true, animated: false)
        controller.endAppearanceTransition()
        #expect(controller.tableView(table, cellForRowAt: postRow).accessoryType == .none)
        #expect(controller.tableView(table, cellForRowAt: IndexPath(row: 1, section: 0)).accessoryType == .checkmark)
    }

    @Test func settingsPageShowsHomeSortSummaryAndPushesSortSettingsWithInjectedStore() throws {
        let sortStore = InMemoryPostListSortPreferenceStore()
        sortStore.sortMode = .postTime
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
            sortPreferenceStore: sortStore
        )
        let navigationController = UINavigationController(rootViewController: viewController)
        viewController.loadViewIfNeeded()

        let indexPath = IndexPath(row: 3, section: 0)
        let cell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: indexPath
        ))
        #expect(cell.accessibilityIdentifier == "settings-post-list-sort-cell")
        #expect(cell.textLabel?.textColor == ReadingColors.text)
        #expect(cell.detailTextLabel?.text == PostListSortMode.postTime.accessibilityTitle)
        #expect(cell.accessoryType == .disclosureIndicator)

        viewController.tableView.delegate?.tableView?(viewController.tableView, didSelectRowAt: indexPath)
        let pushed = try #require(navigationController.topViewController as? PostListSortSettingsViewController)
        pushed.loadViewIfNeeded()
        let pushedTable = try #require(pushed.tableView)
        pushed.tableView(pushedTable, didSelectRowAt: IndexPath(row: 1, section: 0))
        #expect(sortStore.sortMode == .replyTime)

        viewController.viewWillAppear(false)
        let refreshedCell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: indexPath
        ))
        #expect(refreshedCell.detailTextLabel?.text == PostListSortMode.replyTime.accessibilityTitle)
    }

    @Test func postListSearchEntryDefaultsToDisabledWhenUnset() throws {
        let suiteName = "settings-home-search-entry-default-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let searchEntrySettings = PostListSearchEntrySettings(userDefaults: defaults, storageKey: "home-search-entry")

        #expect(defaults.object(forKey: "home-search-entry") == nil)
        #expect(searchEntrySettings.showsTopSearchEntry == false)
    }

    @Test func togglingPostListSearchEntrySwitchPersistsPreferenceAndPostsNotification() throws {
        let suiteName = "settings-home-search-entry-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let searchEntrySettings = PostListSearchEntrySettings(userDefaults: defaults, storageKey: "home-search-entry")
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
            searchEntrySettings: searchEntrySettings
        )
        var notificationCount = 0
        let observer = NotificationCenter.default.addObserver(
            forName: PostListSearchEntrySettings.didChangeNotification,
            object: searchEntrySettings,
            queue: nil
        ) { _ in
            notificationCount += 1
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        viewController.loadViewIfNeeded()

        let cell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 2, section: 0)
        ))
        #expect(cell.textLabel?.text == "首页搜索入口")
        let searchEntrySwitch = try #require(cell.accessoryView as? UISwitch)
        #expect(searchEntrySwitch.isOn == false)

        searchEntrySwitch.isOn = true
        searchEntrySwitch.sendActions(for: .valueChanged)

        #expect(searchEntrySettings.showsTopSearchEntry == true)
        #expect(notificationCount == 1)
    }

    @Test func textSizeSliderPersistsOffsetAndUpdatesPreview() throws {
        let suiteName = "settings-text-size-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let textSizeSettings = AppTextSizeSettings(userDefaults: defaults, storageKey: "text-size")
        let viewController = SettingsTextSizeViewController(textSizeSettings: textSizeSettings)
        viewController.loadViewIfNeeded()
        viewController.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        viewController.view.layoutIfNeeded()

        let adjustmentCell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 0, section: 0)
        ) as? SettingsTextSizeAdjustmentCell)
        let previewCell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 1, section: 0)
        ) as? SettingsTextSizePreviewCell)

        adjustmentCell.slider.value = 2
        adjustmentCell.slider.sendActions(for: .valueChanged)
        previewCell.configure(pointOffset: textSizeSettings.pointOffset)

        #expect(textSizeSettings.pointOffset == 2)
        #expect(previewCell.debugListTitleFont?.pointSize == 19)
        #expect(previewCell.debugCommentBodyFont?.pointSize == 19)
    }

    @Test func selectingTextSizePushesTextSizeSettingsScreen() throws {
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore()
        )
        let navigationController = UINavigationController(rootViewController: viewController)
        viewController.loadViewIfNeeded()

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 4, section: 0)
        )

        #expect(navigationController.topViewController is SettingsTextSizeViewController)
    }

    @Test func textSizePreviewCellRecalculatesFlexibleHeightForLargeFont() {
        let cell = SettingsTextSizePreviewCell(style: .default, reuseIdentifier: nil)
        cell.bounds = CGRect(x: 0, y: 0, width: 390, height: 1)
        cell.contentView.bounds = CGRect(x: 0, y: 0, width: 390, height: 1)

        cell.configure(pointOffset: 0)
        let standardHeight = cell.contentView.systemLayoutSizeFitting(
            CGSize(width: 390, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height

        cell.configure(pointOffset: AppTextSizeSettings.maximumPointOffset)
        let largeHeight = cell.contentView.systemLayoutSizeFitting(
            CGSize(width: 390, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height

        #expect(largeHeight > standardHeight)
        #expect(cell.debugCommentActionNumberOfLines == 0)
    }

    @Test func textSizeSettingsUsesExpandedAdjustmentRange() {
        #expect(AppTextSizeSettings.normalizedPointOffset(-100) == -4)
        #expect(AppTextSizeSettings.normalizedPointOffset(100) == 8)
        #expect(AppTextSizeSettings.displayText(for: 8) == "+8")
    }

    @Test func settingsPageShowsSpecialFollowCountAndPushesKeywordList() throws {
        let store = makeSpecialFollowStore()
        try store.save(keyword: "NodeImage")
        try store.save(keyword: "mist", colorHex: "#34C759")
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
            specialFollowKeywordStore: store
        )
        let navigationController = UINavigationController(rootViewController: viewController)
        viewController.loadViewIfNeeded()

        let cell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 1, section: 2)
        ))
        #expect(cell.textLabel?.text == "特别关注")
        #expect(cell.detailTextLabel?.text == "帖子列表关键字高亮展示 · 2 个")
        #expect(cell.accessoryType == .disclosureIndicator)

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 1, section: 2)
        )

        #expect(navigationController.topViewController is SpecialFollowKeywordsViewController)
    }

    @Test func settingsPageShowsPostCategoryPreferencesSummaryAndPushesEditor() throws {
        let categoryStore = makeCategoryPreferenceStore()
        categoryStore.hideCategory(.tech)
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
            categoryPreferenceStore: categoryStore
        )
        let navigationController = UINavigationController(rootViewController: viewController)
        viewController.loadViewIfNeeded()

        let cell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 1, section: 0)
        ))
        #expect(cell.textLabel?.text == "首页分类")
        #expect(cell.detailTextLabel?.text == "显示 15 个，隐藏 1 个")
        #expect(cell.accessoryType == .disclosureIndicator)

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 1, section: 0)
        )

        #expect(navigationController.topViewController is PostCategoryPreferencesViewController)
    }

    @Test func settingsPageRefreshesPostCategoryPreferencesSummaryWhenInjectedStoreChanges() async throws {
        let categoryStore = makeCategoryPreferenceStore()
        let otherCategoryStore = makeCategoryPreferenceStore()
        let viewController = SpySettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
            categoryPreferenceStore: categoryStore
        )
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = viewController
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        viewController.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        viewController.view.layoutIfNeeded()
        viewController.tableView.layoutIfNeeded()

        let indexPath = IndexPath(row: 1, section: 0)
        let initialCell = try #require(viewController.tableView.cellForRow(at: indexPath))
        #expect(initialCell.detailTextLabel?.text == "全部、日常、技术等 16 个")
        let initialRequestCount = viewController.categoryPreferencesCellRequestCount

        otherCategoryStore.hideCategory(.tech)
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(viewController.categoryPreferencesCellRequestCount == initialRequestCount)
        #expect(viewController.tableView.cellForRow(at: indexPath)?.detailTextLabel?.text == "全部、日常、技术等 16 个")

        let animationsEnabled = UIView.areAnimationsEnabled
        UIView.setAnimationsEnabled(false)
        defer { UIView.setAnimationsEnabled(animationsEnabled) }
        categoryStore.hideCategory(.tech)
        viewController.tableView.layoutIfNeeded()
        try await waitUntil {
            viewController.categoryPreferencesCellRequestCount > initialRequestCount
                && viewController.tableView.cellForRow(at: indexPath)?.detailTextLabel?.text == "显示 15 个，隐藏 1 个"
        }

        #expect(viewController.categoryPreferencesCellRequestCount > initialRequestCount)
        #expect(viewController.tableView.cellForRow(at: indexPath)?.detailTextLabel?.text == "显示 15 个，隐藏 1 个")
    }

    @Test func selectingAboutPushesAboutScreen() throws {
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            buildInfo: .testFlightFixture,
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore()
        )
        let navigationController = UINavigationController(rootViewController: viewController)
        viewController.loadViewIfNeeded()

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 0, section: 6)
        )

        #expect(navigationController.topViewController is SettingsAboutViewController)
    }

    @Test func aboutScreenShowsBuildInfo() throws {
        let viewController = SettingsAboutViewController(buildInfo: .testFlightFixture, showsWhatsNew: true)
        viewController.loadViewIfNeeded()

        #expect(viewController.title == "关于")
        #expect(viewController.tableView.numberOfRows(inSection: 0) == 7)

        let appVersionCell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 0, section: 0)
        ))
        let whatsNewCell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 1, section: 0)
        ))
        let buildNumberCell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 2, section: 0)
        ))
        let gitCell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 3, section: 0)
        ))
        let repositoryCell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 4, section: 0)
        ))
        let workflowCell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 5, section: 0)
        ))
        let githubCell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 6, section: 0)
        ))

        #expect(appVersionCell.textLabel?.text == "版本")
        #expect(appVersionCell.detailTextLabel?.text == "1.0.1")
        #expect(whatsNewCell.textLabel?.text == "新功能")
        #expect(buildNumberCell.textLabel?.text == "Build")
        #expect(buildNumberCell.detailTextLabel?.text == "42")
        #expect(gitCell.textLabel?.text == "Git")
        #expect(gitCell.detailTextLabel?.text == "abcdef1")
        #expect(repositoryCell.textLabel?.text == "仓库")
        #expect(repositoryCell.detailTextLabel?.text == "https://github.com/tyrad/nodeseek")
        #expect(repositoryCell.accessoryType == .disclosureIndicator)
        #expect(workflowCell.textLabel?.text == "Workflow")
        #expect(workflowCell.detailTextLabel?.text == "TestFlight #25443881348")
        #expect(githubCell.textLabel?.text == "GitHub")
        #expect(githubCell.detailTextLabel?.text == "https://github.com/tyrad/nodeseek/actions/runs/25443881348")
    }

    @Test func aboutScreenHidesWhatsNewWithoutContent() throws {
        let viewController = SettingsAboutViewController(buildInfo: .testFlightFixture, showsWhatsNew: false)
        viewController.loadViewIfNeeded()

        #expect(viewController.tableView.numberOfRows(inSection: 0) == 6)
        let secondCell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 1, section: 0)
        ))
        #expect(secondCell.textLabel?.text == "Build")
    }

    @Test func selectingAutoCheckInPushesModuleSettingsScreen() throws {
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore()
        )
        let navigationController = UINavigationController(rootViewController: viewController)
        viewController.loadViewIfNeeded()

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 2, section: 2)
        )

        #expect(navigationController.topViewController is AutoCheckInSettingsViewController)
    }

    @Test func selectingPushNotificationPushesSettingsScreen() throws {
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore()
        )
        let navigationController = UINavigationController(rootViewController: viewController)
        viewController.loadViewIfNeeded()

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 0, section: 3)
        )

        #expect(navigationController.topViewController is PushNotificationSettingsViewController)
    }

    @Test func settingsPageShowsClosedPushNotificationSummaryWhenDenied() async throws {
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
            pushAuthorizationStatusProvider: { .denied }
        )
        viewController.loadViewIfNeeded()
        try await waitUntil {
            viewController.tableView.dataSource?.tableView(
                viewController.tableView,
                cellForRowAt: IndexPath(row: 0, section: 3)
            ).detailTextLabel?.text == "系统已关闭"
        }
    }

    @Test func returningToSettingsRefreshesAutoCheckInSummary() throws {
        let summary = AutoCheckInSummaryBox("未开启")
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
            autoCheckInSummaryProvider: { summary.value }
        )
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = viewController
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
        }
        viewController.loadViewIfNeeded()
        viewController.view.frame = window.bounds
        viewController.view.layoutIfNeeded()
        let indexPath = IndexPath(row: 2, section: 2)
        viewController.tableView.scrollToRow(at: indexPath, at: .middle, animated: false)
        viewController.tableView.layoutIfNeeded()

        let cell = try #require(viewController.tableView.cellForRow(at: indexPath))
        #expect(cell.detailTextLabel?.text == "Beta · 未开启")

        summary.value = "已开启 · 试试手气"
        #expect(cell.detailTextLabel?.text == "Beta · 未开启")
        viewController.viewWillAppear(false)
        viewController.tableView.layoutIfNeeded()
        let refreshedCell = try #require(viewController.tableView.cellForRow(at: indexPath))

        #expect(refreshedCell.detailTextLabel?.text == "Beta · 已开启 · 试试手气")
    }

    @Test func specialFollowKeywordListEditsAndDeletesKeywords() throws {
        let store = makeSpecialFollowStore()
        let viewController = SpecialFollowKeywordsViewController(store: store)
        viewController.loadViewIfNeeded()

        #expect(viewController.title == "特别关注")
        try viewController.saveKeywordForTesting(keyword: "NodeImage", colorHex: "#34C759")

        #expect(viewController.tableView.numberOfRows(inSection: 0) == 1)
        let cell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 0, section: 0)
        ))
        #expect(cell.textLabel?.text == "NodeImage")
        #expect(cell.detailTextLabel?.text == "#34C759")
        #expect(cell.imageView?.image?.renderingMode == .alwaysOriginal)
        let footerText = viewController.tableView.dataSource?.tableView?(
            viewController.tableView,
            titleForFooterInSection: 0
        )
        #expect(footerText?.contains("滑动删除") == true)

        try viewController.saveKeywordForTesting(keyword: "nodeimage", colorHex: "#007AFF")
        #expect(store.keywords == [
            SpecialFollowKeyword(keyword: "nodeimage", colorHex: "#007AFF")
        ])

        viewController.deleteKeywordForTesting(keyword: "nodeimage")
        #expect(store.keywords.isEmpty)
        #expect(viewController.tableView.numberOfRows(inSection: 0) == 0)
    }

    @Test func selectingClearCacheClearsCacheWithoutLoggingOut() async throws {
        let cacheManager = FakeSettingsCacheManager(cacheByteSize: 4_096)
        let sessionManager = FakeSettingsSessionManager()
        let viewController = SettingsViewController(
            cacheManager: cacheManager,
            sessionManager: sessionManager,
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
            confirmsActionsImmediately: true
        )
        viewController.loadViewIfNeeded()

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 0, section: 4)
        )
        try await Task.sleep(nanoseconds: 100_000_000)

        #expect(cacheManager.clearCount == 1)
        #expect(sessionManager.logoutCount == 0)
    }

    @Test func selectingLogoutLogsOutAndRunsCallback() async throws {
        let cacheManager = FakeSettingsCacheManager(cacheByteSize: 4_096)
        let sessionManager = FakeSettingsSessionManager()
        let defaults = try #require(UserDefaults(suiteName: "settings-account-\(UUID().uuidString)"))
        let accountStore = CurrentAccountStore(userDefaults: defaults, storageKey: "account")
        await accountStore.save(AccountResponse(displayName: "mistj", isLoggedIn: true))
        var logoutCallbackCount = 0
        let viewController = SettingsViewController(
            cacheManager: cacheManager,
            sessionManager: sessionManager,
            currentAccountStore: accountStore,
            accountVaultStore: AccountVaultStore(userDefaults: defaults),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
            confirmsActionsImmediately: true,
            onLogout: {
                logoutCallbackCount += 1
            }
        )
        viewController.loadViewIfNeeded()
        try await waitUntil { viewController.tableView.numberOfRows(inSection: 7) == 2 }

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 1, section: 7)
        )
        try await Task.sleep(nanoseconds: 100_000_000)

        #expect(cacheManager.clearCount == 0)
        #expect(sessionManager.logoutCount == 1)
        #expect(logoutCallbackCount == 1)
    }

    @Test func selectingDebugPushesDebugSettingsScreen() throws {
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore()
        )
        let navigationController = UINavigationController(rootViewController: viewController)
        viewController.loadViewIfNeeded()

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 0, section: 5)
        )

        #expect(navigationController.topViewController is SettingsDebugViewController)
    }

    @Test func selectingDebugRowsRunsDebugCallbacks() throws {
        var logFileTapCount = 0
        var detailTestTapCount = 0
        let viewController = SettingsDebugViewController(
            onLogFile: {
                logFileTapCount += 1
            },
            onDetailTest: {
                detailTestTapCount += 1
            }
        )
        viewController.loadViewIfNeeded()

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 1, section: 0)
        )
        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 2, section: 0)
        )

        #expect(logFileTapCount == 1)
        #expect(detailTestTapCount == 1)
    }

    @Test func selectingDetailTestKeepsSettingsOnNavigationStack() throws {
        var detailTestTapCount = 0
        let rootViewController = UIViewController()
        let viewController = SettingsDebugViewController(
            onDetailTest: {
                detailTestTapCount += 1
            }
        )
        let navigationController = UINavigationController(rootViewController: rootViewController)
        navigationController.pushViewController(viewController, animated: false)
        viewController.loadViewIfNeeded()

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 2, section: 0)
        )

        #expect(detailTestTapCount == 1)
        #expect(navigationController.viewControllers == [rootViewController, viewController])
    }

    @Test func selectingDebugLinksPushesDebugListFromSettings() throws {
        let viewController = SettingsDebugViewController()
        let navigationController = UINavigationController(rootViewController: viewController)
        viewController.loadViewIfNeeded()

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 3, section: 0)
        )

        #expect(navigationController.viewControllers.count == 2)
        #expect(navigationController.topViewController is PostDetailDebugLinksViewController)
    }

    @Test func detailDebugLinksListShowsFixedCasesAndReturnsSelectedTarget() throws {
        var selectedTarget: PostDetailTestTarget?
        let viewController = PostDetailDebugLinksViewController { target, _ in
            selectedTarget = target
        }
        viewController.loadViewIfNeeded()

        #expect(viewController.title == "调试链接")
        #expect(viewController.tableView.numberOfRows(inSection: 0) == 2)

        let quoteCell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 0, section: 0)
        ))
        let svgCell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 1, section: 0)
        ))

        #expect(quoteCell.textLabel?.text == "qute嵌套")
        #expect(quoteCell.detailTextLabel?.text == "https://www.nodeseek.com/post-720543-1")
        #expect(svgCell.textLabel?.text == "svg兼容问题")
        #expect(svgCell.detailTextLabel?.text == "https://www.nodeseek.com/post-720369-1")

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 1, section: 0)
        )

        #expect(selectedTarget?.post.id == "720369")
        #expect(selectedTarget?.page == 1)
    }

    @Test func togglingFileLoggingSwitchUpdatesRuntimeConfig() async throws {
        try await withFileLoggingConfigIsolation {
            NodeSeekDebugConfig.enableFileLogging = false
            let viewController = SettingsDebugViewController()
            viewController.loadViewIfNeeded()

            let cell = try #require(viewController.tableView.dataSource?.tableView(
                viewController.tableView,
                cellForRowAt: IndexPath(row: 0, section: 0)
            ))
            let loggingSwitch = try #require(cell.accessoryView as? UISwitch)
            loggingSwitch.isOn = true
            loggingSwitch.sendActions(for: .valueChanged)

            #expect(NodeSeekDebugConfig.enableFileLogging == true)
        }
    }

    @Test func togglingNetworkDiagnosticsSwitchUpdatesRuntimeConfigAndAppendsReport() async throws {
        let previous = NodeSeekDebugConfig.enableNetworkDiagnostics
        NodeSeekDebugConfig.enableNetworkDiagnostics = false
        NetworkDiagnosticRecorder.shared.clear()
        defer {
            NodeSeekDebugConfig.enableNetworkDiagnostics = previous
            NetworkDiagnosticRecorder.shared.clear()
        }

        let viewController = SettingsDebugViewController()
        viewController.loadViewIfNeeded()

        let cell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 0, section: 1)
        ))
        let toggle = try #require(cell.accessoryView as? UISwitch)
        toggle.isOn = true
        toggle.sendActions(for: .valueChanged)

        #expect(NodeSeekDebugConfig.enableNetworkDiagnostics == true)

        let url = URL(string: "https://www.nodeseek.com/post-123-1")!
        NetworkDiagnosticRecorder.shared.beginTrace(url: url, module: "HTML页面", method: "GET")
        NetworkDiagnosticRecorder.shared.appendStep(url: url, detail: "HTTP 异常: timedOut")
        NetworkDiagnosticRecorder.shared.finishFailure(url: url, module: "HTML页面", summary: "超时")

        let message = UserFacingError.detailedMessage(
            for: URLError(.badServerResponse),
            fallback: "帖子加载失败，请稍后刷新。",
            matchingPathContains: "post-123"
        )
        #expect(message.contains("【网络调试诊断】"))
        #expect(message.contains("HTTP 异常: timedOut"))

        AppLog.info(.service, "测试最近日志输出_diag_marker")
        let exportedText = NetworkDiagnosticRecorder.shared.exportReportText()
        #expect(exportedText.contains("【运行环境与 Cookie 状态】"))
        #expect(exportedText.contains("【最近运行日志 (内存环形缓冲)】"))
        #expect(exportedText.contains("测试最近日志输出_diag_marker"))

        let fileURL = try #require(NetworkDiagnosticRecorder.shared.exportDiagnosticsFileURL())
        defer { try? FileManager.default.removeItem(at: fileURL) }
        let fileContent = try String(contentsOf: fileURL, encoding: .utf8)
        #expect(fileContent.contains("HTTP 异常: timedOut"))

        let diagnosticsVC = NetworkDiagnosticsViewController()
        diagnosticsVC.loadViewIfNeeded()
        #expect(diagnosticsVC.navigationItem.rightBarButtonItems?.contains(where: { $0.accessibilityLabel == "导出诊断报告" }) == true)
    }

    @Test func nodeImageCellShowsCancelAuthorizationWhenAPIKeyExists() throws {
        let nodeImageAPIKeyStore = FakeNodeImageAPIKeyStore()
        nodeImageAPIKeyStore.save(apiKey: "nodeimage-key")
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: nodeImageAPIKeyStore
        )
        viewController.loadViewIfNeeded()

        let cell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 0, section: 2)
        ))

        #expect(cell.textLabel?.text == "取消 NodeImage 授权")
        #expect(cell.textLabel?.textColor == .systemRed)
        #expect(cell.accessoryType == .none)
    }

    @Test func selectingNodeImageAuthorizationStoresAPIKeyAndRefreshesCell() throws {
        let nodeImageAPIKeyStore = FakeNodeImageAPIKeyStore()
        let authorizationPresenter = FakeNodeImageAuthorizationPresenter(apiKeyToReturn: "new-nodeimage-key")
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: nodeImageAPIKeyStore,
            nodeImageAuthorizationPresenter: authorizationPresenter,
            confirmsActionsImmediately: true
        )
        viewController.loadViewIfNeeded()

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 0, section: 2)
        )

        #expect(authorizationPresenter.presentCount == 1)
        #expect(nodeImageAPIKeyStore.apiKey() == "new-nodeimage-key")
        let cell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 0, section: 2)
        ))
        #expect(cell.textLabel?.text == "取消 NodeImage 授权")
    }

    @Test func selectingNodeImageAuthorizationDoesNotShowSuccessAlertAfterSavingAPIKey() throws {
        let nodeImageAPIKeyStore = FakeNodeImageAPIKeyStore()
        let authorizationPresenter = FakeNodeImageAuthorizationPresenter(apiKeyToReturn: "new-nodeimage-key")
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: nodeImageAPIKeyStore,
            nodeImageAuthorizationPresenter: authorizationPresenter
        )
        viewController.loadViewIfNeeded()

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 0, section: 2)
        )

        #expect(nodeImageAPIKeyStore.apiKey() == "new-nodeimage-key")
        #expect(viewController.presentedViewController == nil)
    }

    @Test func selectingCancelNodeImageAuthorizationClearsAPIKeyAndRefreshesCell() throws {
        let nodeImageAPIKeyStore = FakeNodeImageAPIKeyStore()
        nodeImageAPIKeyStore.save(apiKey: "nodeimage-key")
        let viewController = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: nodeImageAPIKeyStore,
            confirmsActionsImmediately: true
        )
        viewController.loadViewIfNeeded()

        viewController.tableView.delegate?.tableView?(
            viewController.tableView,
            didSelectRowAt: IndexPath(row: 0, section: 2)
        )

        #expect(nodeImageAPIKeyStore.clearCount == 1)
        #expect(nodeImageAPIKeyStore.apiKey() == nil)
        let cell = try #require(viewController.tableView.dataSource?.tableView(
            viewController.tableView,
            cellForRowAt: IndexPath(row: 0, section: 2)
        ))
        #expect(cell.textLabel?.text == "NodeImage 授权")
    }

    @Test func logoutCleansSessionAgainAtLaunchUnlessLoginSucceeded() async throws {
        let nodeImageAPIKeyStore = FakeNodeImageAPIKeyStore()
        nodeImageAPIKeyStore.save(apiKey: "nodeimage-key")
        let defaults = try #require(UserDefaults(suiteName: "settings-session-\(UUID().uuidString)"))
        let accountStore = CurrentAccountStore(userDefaults: defaults, storageKey: "account")
        let cookieStorage = try #require(URLSessionConfiguration.ephemeral.httpCookieStorage)
        let manager = DefaultSettingsSessionManager(
            cookieBridge: CookieBridge(
                webCookieStore: FakeWebCookieStore(),
                urlCookieStorage: cookieStorage,
                allowedDomains: []
            ),
            currentAccountStore: accountStore,
            nodeImageAPIKeyStore: nodeImageAPIKeyStore,
            defaults: defaults
        )

        #expect(manager.startPendingCleanup() == nil)
        await manager.logout()
        // 退出登录不清空全局共用的 NodeImage API Key。
        #expect(nodeImageAPIKeyStore.clearCount == 0)
        #expect(nodeImageAPIKeyStore.apiKey() == "nodeimage-key")

        let member = AccountResponse(displayName: "测试账号", isLoggedIn: true)
        await accountStore.save(AccountResponse(displayName: "游客", isLoggedIn: false))
        let cleanup = try #require(manager.startPendingCleanup())
        await cleanup.value
        #expect(await accountStore.snapshot() == nil)
        #expect(manager.startPendingCleanup() == nil)

        await manager.logout()
        await accountStore.save(member)
        #expect(manager.startPendingCleanup() == nil)
        #expect(await accountStore.snapshot()?.account == member)
    }

    @Test func hidePinnedPostsSwitchDefaultsOffAndPersists() throws {
        let suiteName = "settings-hide-pinned-toggle-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let imageDimmingSuite = "settings-dimming-for-pinned-\(UUID().uuidString)"
        let imageDimmingDefaults = try #require(UserDefaults(suiteName: imageDimmingSuite))
        let appearanceSuite = "settings-appearance-for-pinned-\(UUID().uuidString)"
        let appearanceDefaults = try #require(UserDefaults(suiteName: appearanceSuite))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            imageDimmingDefaults.removePersistentDomain(forName: imageDimmingSuite)
            appearanceDefaults.removePersistentDomain(forName: appearanceSuite)
        }
        let hidePinnedSettings = PostListHidePinnedSettings(userDefaults: defaults, storageKey: "hide-pinned")
        #expect(!hidePinnedSettings.hidesPinnedPosts)

        let controller = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
            imageDimmingSettings: DetailImageDimmingSettings(userDefaults: imageDimmingDefaults),
            hidePinnedSettings: hidePinnedSettings,
            appAppearanceSettings: AppAppearanceSettings(userDefaults: appearanceDefaults)
        )
        controller.overrideUserInterfaceStyle = .light
        controller.loadViewIfNeeded()
        let tableView = try #require(controller.tableView)

        let cell = controller.tableView(tableView, cellForRowAt: IndexPath(row: 9, section: 0))
        let toggle = try #require(cell.accessoryView as? UISwitch)
        #expect(cell.textLabel?.text == "隐藏置顶帖")
        #expect(!toggle.isOn)

        toggle.isOn = true
        toggle.sendActions(for: .valueChanged)
        #expect(PostListHidePinnedSettings(userDefaults: defaults, storageKey: "hide-pinned").hidesPinnedPosts)

        toggle.isOn = false
        toggle.sendActions(for: .valueChanged)
        #expect(!PostListHidePinnedSettings(userDefaults: defaults, storageKey: "hide-pinned").hidesPinnedPosts)
    }

    @Test func appAppearanceSettingsControlsManualModeTenGrayShadesAndTextSlider() throws {
        let suiteName = "settings-appearance-control-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let imageDimmingSuite = "settings-dimming-for-appearance-\(UUID().uuidString)"
        let imageDimmingDefaults = try #require(UserDefaults(suiteName: imageDimmingSuite))
        let hidePinnedSuite = "settings-hide-pinned-for-appearance-\(UUID().uuidString)"
        let hidePinnedDefaults = try #require(UserDefaults(suiteName: hidePinnedSuite))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            imageDimmingDefaults.removePersistentDomain(forName: imageDimmingSuite)
            hidePinnedDefaults.removePersistentDomain(forName: hidePinnedSuite)
        }

        // 所有 10 档灰度均以原“浅灰”为最深色（非纯黑），递增至纯白微灰
        #expect(DarkBackgroundShade.allCases.count == 10)
        #expect(DarkBackgroundShade.ash.title == "浅灰")
        var prevRed: CGFloat = 0
        for shade in DarkBackgroundShade.allCases {
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            var alpha: CGFloat = 0
            #expect(shade.baseColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
            #expect(red >= prevRed && green > 0 && blue > 0 && alpha == 1)
            prevRed = red
            #expect(shade.elevatedColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
            #expect(red > 0 && green > 0 && blue > 0 && alpha == 1)
        }

        let previousSharedShade = AppAppearanceSettings.shared.darkShade
        let previousSharedTextBrightness = AppAppearanceSettings.shared.textBrightness
        let previousCustomActive = AppAppearanceSettings.isCustomShadeActive
        defer {
            AppAppearanceSettings.shared.setDarkShade(previousSharedShade)
            AppAppearanceSettings.shared.setTextBrightness(previousSharedTextBrightness)
            AppAppearanceSettings.setCustomShadeActive(previousCustomActive)
        }
        AppAppearanceSettings.shared.setTextBrightness(0.0)
        AppAppearanceSettings.shared.setDarkShade(.mistWhite)
        AppAppearanceSettings.setCustomShadeActive(true)
        // 选择背景灰度不自动改文字颜色，文字仍保持纯黑默认
        #expect(AppAppearanceSettings.shared.textBrightness == 0.0)
        var textRed: CGFloat = 0
        var textGreen: CGFloat = 0
        var textBlue: CGFloat = 0
        var textAlpha: CGFloat = 0
        let darkTraits = UITraitCollection(userInterfaceStyle: .dark)
        #expect(ReadingColors.text.resolvedColor(with: darkTraits).getRed(&textRed, green: &textGreen, blue: &textBlue, alpha: &textAlpha))
        #expect(textRed == 0 && textGreen == 0 && textBlue == 0 && textAlpha == 1)

        // 手动调整到纯白
        AppAppearanceSettings.shared.setTextBrightness(1.0)
        #expect(ReadingColors.text.resolvedColor(with: darkTraits).getRed(&textRed, green: &textGreen, blue: &textBlue, alpha: &textAlpha))
        #expect(textRed == 1 && textGreen == 1 && textBlue == 1 && textAlpha == 1)

        var bgRed: CGFloat = 0
        var bgGreen: CGFloat = 0
        var bgBlue: CGFloat = 0
        var bgAlpha: CGFloat = 0
        #expect(ReadingColors.background.resolvedColor(with: darkTraits).getRed(&bgRed, green: &bgGreen, blue: &bgBlue, alpha: &bgAlpha))
        #expect(bgRed > 0.9 && bgGreen > 0.9 && bgBlue > 0.9 && bgAlpha == 1)
        #expect(ReadingColors.groupedBackground.resolvedColor(with: darkTraits).getRed(&bgRed, green: &bgGreen, blue: &bgBlue, alpha: &bgAlpha))
        #expect(bgRed > 0.9 && bgGreen > 0.9 && bgBlue > 0.9 && bgAlpha == 1)

        let settings = AppAppearanceSettings(userDefaults: defaults)
        #expect(settings.autoSwitchBackground)
        #expect(settings.manualMode == .dark)
        #expect(settings.darkShade == .ash)
        #expect(settings.textBrightness == 0.0)

        let controller = SettingsViewController(
            cacheManager: FakeSettingsCacheManager(cacheByteSize: 0),
            sessionManager: FakeSettingsSessionManager(),
            nodeImageAPIKeyStore: FakeNodeImageAPIKeyStore(),
            imageDimmingSettings: DetailImageDimmingSettings(userDefaults: imageDimmingDefaults),
            hidePinnedSettings: PostListHidePinnedSettings(userDefaults: hidePinnedDefaults),
            appAppearanceSettings: settings
        )
        controller.overrideUserInterfaceStyle = .light
        controller.loadViewIfNeeded()
        let tableView = try #require(controller.tableView)

        // 评论区评论树在第 10 行（默认开启），第 11 行“自动切换背景”，第 12 行“文字颜色”，共 13 行
        #expect(tableView.numberOfRows(inSection: 0) == 13)
        let treeCell = controller.tableView(tableView, cellForRowAt: IndexPath(row: 10, section: 0))
        let treeSwitch = try #require(treeCell.accessoryView as? UISwitch)
        #expect(treeCell.textLabel?.text == "评论区评论树")
        #expect(treeSwitch.isOn)

        let autoCell = controller.tableView(tableView, cellForRowAt: IndexPath(row: 11, section: 0))
        let autoSwitch = try #require(autoCell.accessoryView as? UISwitch)
        #expect(autoCell.textLabel?.text == "自动切换背景")
        #expect(autoSwitch.isOn)

        // 关闭自动切换后，依次为：外观模式(12) -> 文字颜色(13) -> 背景灰度(14)，共 15 行
        autoSwitch.isOn = false
        autoSwitch.sendActions(for: .valueChanged)
        #expect(!settings.autoSwitchBackground)
        #expect(tableView.numberOfRows(inSection: 0) == 15)

        let modeCell = controller.tableView(tableView, cellForRowAt: IndexPath(row: 12, section: 0))
        let modeControl = try #require(modeCell.accessoryView as? UISegmentedControl)
        #expect(modeCell.textLabel?.text == "外观模式")
        #expect(modeControl.numberOfSegments == 2)
        #expect(modeControl.selectedSegmentIndex == 1) // 默认深色

        let textColorCell = controller.tableView(tableView, cellForRowAt: IndexPath(row: 13, section: 0))
        #expect(textColorCell.accessibilityIdentifier == "settings-text-color-cell")
        let slider = try #require(findControl(
            in: textColorCell.contentView,
            accessibilityIdentifier: "settings-text-color-slider"
        ) as? UISlider)
        #expect(slider.value == 0)
        slider.value = 1.0
        slider.sendActions(for: .valueChanged)
        #expect(settings.textBrightness == 1.0)

        let shadeCell = controller.tableView(tableView, cellForRowAt: IndexPath(row: 14, section: 0))
        #expect(shadeCell.accessibilityIdentifier == "settings-dark-background-shade-cell")

        // 选中第 10 档（微灰）不应重置手动文字颜色
        let tenthControl = findControl(
            in: shadeCell.contentView,
            accessibilityIdentifier: "settings-dark-shade-\(DarkBackgroundShade.mistWhite.rawValue)"
        )
        let targetControl = try #require(tenthControl)
        targetControl.sendActions(for: .touchUpInside)
        #expect(settings.darkShade == .mistWhite)
        #expect(settings.textBrightness == 1.0)

        // 手动切换到浅色后，“背景灰度”收起，保留“外观模式”与“文字颜色”，共 14 行
        modeControl.selectedSegmentIndex = 0
        modeControl.sendActions(for: .valueChanged)
        #expect(settings.manualMode == .light)
        #expect(tableView.numberOfRows(inSection: 0) == 14)
    }

    @Test func windowCoordinatorAndMarkdownEditorFollowManualTextColorAcrossModals() throws {
        let suiteName = "settings-modal-appearance-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let previousShade = AppAppearanceSettings.shared.darkShade
        let previousBrightness = AppAppearanceSettings.shared.textBrightness
        let previousCustomActive = AppAppearanceSettings.isCustomShadeActive
        let previousWindowManaged = AppAppearanceSettings.isWindowManaged
        defer {
            AppAppearanceSettings.shared.setDarkShade(previousShade)
            AppAppearanceSettings.shared.setTextBrightness(previousBrightness)
            AppAppearanceSettings.setCustomShadeActive(previousCustomActive)
            AppAppearanceSettings.setWindowManaged(previousWindowManaged)
        }

        AppAppearanceSettings.shared.setDarkShade(.mistWhite)
        AppAppearanceSettings.shared.setTextBrightness(0.0)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let rootVC = UIViewController()
        window.rootViewController = rootVC

        // 文字颜色为纯黑时，window 本身应用 .light，确保所有模态弹出页面和键盘不串成白色。
        let customSettings = AppAppearanceSettings(userDefaults: defaults)
        customSettings.setAutoSwitchBackground(false)
        customSettings.setManualMode(.dark)
        customSettings.setDarkShade(.mistWhite)
        customSettings.setTextBrightness(0.0)
        AppAppearanceCoordinator.apply(to: window, settings: customSettings)
        #expect(window.overrideUserInterfaceStyle == .light)
        #expect(rootVC.overrideUserInterfaceStyle == .unspecified)

        // 验证发帖正文样式在深色 trait 下依然取手动纯黑文字颜色。
        let darkTraits = UITraitCollection(userInterfaceStyle: .dark)
        let editorColor = try #require(MarkdownEditorStyler.baseAttributes(compatibleWith: darkTraits)[.foregroundColor] as? UIColor)
        var r: CGFloat = 1
        var g: CGFloat = 1
        var b: CGFloat = 1
        var a: CGFloat = 0
        #expect(editorColor.resolvedColor(with: darkTraits).getRed(&r, green: &g, blue: &b, alpha: &a))
        #expect(r == 0 && g == 0 && b == 0 && a == 1)

        // 拉到纯白后 window 切换为 .dark，但不影响背景灰度本身。
        customSettings.setTextBrightness(1.0)
        AppAppearanceCoordinator.apply(to: window, settings: customSettings)
        #expect(window.overrideUserInterfaceStyle == .dark)
    }

    private func findControl(in root: UIView, accessibilityIdentifier: String) -> UIControl? {
        if let control = root as? UIControl, control.accessibilityIdentifier == accessibilityIdentifier {
            return control
        }
        for subview in root.subviews {
            if let match = findControl(in: subview, accessibilityIdentifier: accessibilityIdentifier) {
                return match
            }
        }
        return nil
    }
}

private extension SettingsBuildInfo {
    static let testFlightFixture = SettingsBuildInfo(
        appVersion: "1.0.1",
        buildNumber: "42",
        gitSHA: "abcdef1234567890",
        workflowName: "TestFlight",
        githubRunID: "25443881348",
        githubRunURL: URL(string: "https://github.com/tyrad/nodeseek/actions/runs/25443881348")
    )
}

private func makeSpecialFollowStore() -> SpecialFollowKeywordStore {
    let suiteName = "settings-special-follow-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return SpecialFollowKeywordStore(userDefaults: defaults, storageKey: "keywords")
}

private func makeCategoryPreferenceStore() -> PostCategoryPreferenceStore {
    let suiteName = "settings-category-preferences-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return PostCategoryPreferenceStore(userDefaults: defaults, storageKey: "categories")
}

@MainActor
private final class SpySettingsViewController: SettingsViewController {
    private(set) var categoryPreferencesCellRequestCount = 0

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = super.tableView(tableView, cellForRowAt: indexPath)
        if indexPath == IndexPath(row: 1, section: 0) {
            categoryPreferencesCellRequestCount += 1
        }
        return cell
    }
}

@MainActor
private func withFileLoggingConfigIsolation(_ body: () async throws -> Void) async throws {
    try await FileLoggingTestGate.shared.withExclusiveAccess {
        let previousFileLogging = NodeSeekDebugConfig.enableFileLogging
        let previousAvatarLogging = NodeSeekDebugConfig.enableAvatarImageLogs
        defer {
            NodeSeekDebugConfig.enableFileLogging = previousFileLogging
            NodeSeekDebugConfig.enableAvatarImageLogs = previousAvatarLogging
        }
        try await body()
    }
}

private func makeSettingsPostListSearchEntrySettings() -> PostListSearchEntrySettings {
    let suiteName = "settings-post-list-search-entry-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    return PostListSearchEntrySettings(userDefaults: defaults, storageKey: "shows-top-search-entry")
}

@MainActor
private final class AutoCheckInSummaryBox {
    var value: String

    init(_ value: String) {
        self.value = value
    }
}

@MainActor
private final class FakeSettingsCacheManager: SettingsCacheManaging {
    private(set) var clearCount = 0
    private var byteSize: UInt64

    init(cacheByteSize: UInt64) {
        self.byteSize = cacheByteSize
    }

    func cacheByteSize() async -> UInt64 {
        byteSize
    }

    func clearPreservingCookies() async throws {
        clearCount += 1
        byteSize = 0
    }
}

@MainActor
private final class FakeSettingsSessionManager: SettingsSessionManaging {
    private(set) var logoutCount = 0

    func logout() async {
        logoutCount += 1
    }
}

final class FakeNodeImageAPIKeyStore: NodeImageAPIKeyStoring {
    private(set) var clearCount = 0
    private var storedAPIKey: String?

    func apiKey() -> String? {
        storedAPIKey
    }

    func save(apiKey: String) {
        storedAPIKey = apiKey
    }

    func clear() {
        clearCount += 1
        storedAPIKey = nil
    }
}

@MainActor
private final class FakeNodeImageAuthorizationPresenter: NodeImageAuthorizationPresenting {
    private(set) var presentCount = 0
    private let apiKeyToReturn: String

    init(apiKeyToReturn: String) {
        self.apiKeyToReturn = apiKeyToReturn
    }

    func presentAuthorization(
        from presentingViewController: UIViewController,
        onAPIKey: @escaping @MainActor (String) -> Void
    ) {
        presentCount += 1
        onAPIKey(apiKeyToReturn)
    }
}

@MainActor
private final class FakeWebCookieStore: WebCookieStore {
    func allCookies() async -> [HTTPCookie] {
        []
    }

    func setCookie(_ cookie: HTTPCookie) async {}

    func deleteCookie(_ cookie: HTTPCookie) async {}
}

@MainActor
private func waitUntil(
    timeoutNanoseconds: UInt64 = 1_000_000_000,
    condition: @escaping @MainActor () -> Bool
) async throws {
    let step: UInt64 = 25_000_000
    var waited: UInt64 = 0
    while waited < timeoutNanoseconds {
        if condition() {
            return
        }
        try await Task.sleep(nanoseconds: step)
        waited += step
    }
}
