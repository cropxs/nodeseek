//
//  HomePostLayoutSettingsTests.swift
//  nodeseekTests
//
//  Created by Codex on 2026/12/4.
//

import Foundation
import Testing
import UIKit
@testable import nodeseek

@MainActor
struct HomePostLayoutSettingsTests {
    @Test func defaultsPersistMutateAndReset() throws {
        let suite = "HomePostLayoutSettingsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = HomePostLayoutSettings(userDefaults: defaults)
        #expect(settings.isDefault)
        #expect(settings.currentStyle == .default)
        #expect(settings.summaryText == "默认")

        settings.setDensity(.ultraCompact)
        settings.setTitlePointSize(14)
        settings.setTitleBold(true)
        settings.setTitleMaxLines(1)
        settings.setShowsAvatar(false)
        settings.setShowsAuthorName(false)
        settings.setShowsViewCount(false)
        settings.setMetadataSize(.small)
        settings.setShowsSeparator(false)
        settings.setTopBarAlpha(0.55)
        settings.setBottomBarAlpha(0.7)
        settings.setComposeButtonAlpha(0.4)

        let reloaded = HomePostLayoutSettings(userDefaults: defaults)
        #expect(!reloaded.isDefault)
        #expect(reloaded.currentStyle.density == .ultraCompact)
        #expect(reloaded.currentStyle.titlePointSize == 14)
        #expect(reloaded.currentStyle.isTitleBold == true)
        #expect(reloaded.currentStyle.titleMaxLines == 1)
        #expect(reloaded.currentStyle.showsAvatar == false)
        #expect(reloaded.currentStyle.showsAuthorName == false)
        #expect(reloaded.currentStyle.showsViewCount == false)
        #expect(reloaded.currentStyle.metadataSize == .small)
        #expect(reloaded.currentStyle.showsSeparator == false)
        #expect(abs(reloaded.currentStyle.topBarAlpha - 0.55) < 0.01)
        #expect(abs(reloaded.currentStyle.bottomBarAlpha - 0.70) < 0.01)
        #expect(abs(reloaded.currentStyle.composeButtonAlpha - 0.40) < 0.01)
        #expect(reloaded.currentStyle.titleWeight == .bold)

        reloaded.reset()
        #expect(reloaded.isDefault)
        #expect(reloaded.currentStyle == .default)
        #expect(reloaded.currentStyle.titleWeight == .regular)
        #expect(reloaded.currentStyle.topBarAlpha == 1.0)
        #expect(reloaded.currentStyle.bottomBarAlpha == 1.0)
        #expect(reloaded.currentStyle.composeButtonAlpha == 1.0)
    }

    @Test func compactLayoutWithHiddenAvatarAndLineLimitReducesRowHeight() {
        let post = PostSummary(
            id: "1001",
            title: "这是一段非常长非常长非常长非常长非常长非常长非常长非常长的帖子标题用于测试行数限制和紧凑布局",
            url: URL(string: "https://www.nodeseek.com/post-1001-1")!,
            authorName: "TestUser",
            nodeName: "技术",
            replyCount: 12,
            viewCount: 345,
            lastActivityText: "1分钟前"
        )
        let item = PostListItem(post: post, isVisited: false)
        let traits = UITraitCollection(traitsFrom: [
            UITraitCollection(userInterfaceStyle: .light),
            UITraitCollection(displayScale: 2)
        ])

        let standardLayout = PostSummaryLayout.make(
            item: item,
            context: .current(width: 390, traitCollection: traits, homeStyle: .default)
        )
        let compactStyle = HomePostLayoutStyle(
            density: .ultraCompact,
            titlePointSize: 14,
            isTitleBold: true,
            titleMaxLines: 1,
            showsAvatar: false,
            showsAuthorName: true,
            showsViewCount: false,
            metadataSize: .small,
            showsSeparator: true
        )
        let compactLayout = PostSummaryLayout.make(
            item: item,
            context: .current(width: 390, traitCollection: traits, homeStyle: compactStyle)
        )

        #expect(standardLayout.avatarFrame != nil)
        #expect(compactLayout.avatarFrame == nil)
        #expect(compactLayout.height < standardLayout.height)
    }

    @Test func settingsHomeCustomizationSectionStartsCollapsedAndTogglesOnTap() throws {
        let suite = "HomePostLayoutSettingsUI.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = HomePostLayoutSettings(userDefaults: defaults)
        let controller = SettingsViewController(
            homeLayoutSettings: settings,
            nodeImageAPIKeyStore: FakeHomeSettingsKeyStore()
        )
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        controller.view.layoutIfNeeded()

        #expect(controller.tableView.numberOfRows(inSection: 1) == 1)
        controller.tableView.delegate?.tableView?(
            controller.tableView,
            didSelectRowAt: IndexPath(row: 0, section: 1)
        )
        #expect(controller.tableView.numberOfRows(inSection: 1) == 15)

        controller.tableView.delegate?.tableView?(
            controller.tableView,
            didSelectRowAt: IndexPath(row: 0, section: 1)
        )
        #expect(controller.tableView.numberOfRows(inSection: 1) == 1)
    }
}

@MainActor
private final class FakeHomeSettingsKeyStore: NodeImageAPIKeyStoring {
    func apiKey() -> String? { nil }
    func save(apiKey: String) {}
    func clear() {}
}
