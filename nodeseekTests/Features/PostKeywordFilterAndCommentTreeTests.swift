//
//  PostKeywordFilterAndCommentTreeTests.swift
//  nodeseekTests
//

import Foundation
import Testing
@testable import nodeseek

@MainActor
struct PostKeywordFilterAndCommentTreeTests {
    @Test func keywordFilterAddRemoveAndCaseInsensitiveAllCategoryOnly() throws {
        let suite = "keyword-filter-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = PostListKeywordFilterSettings(userDefaults: defaults)
        #expect(settings.keywords.isEmpty)
        #expect(settings.summaryText == "未添加")

        #expect(settings.addKeyword("   ") == false)
        #expect(settings.addKeyword(" 抽奖 ") == true)
        #expect(settings.addKeyword("抽奖") == false)
        #expect(settings.addKeyword("VPS") == true)
        #expect(settings.addKeyword("vps") == false)
        #expect(settings.keywords == ["抽奖", "VPS"])
        #expect(settings.summaryText == "已添加 2 个")

        // 仅对「首页 - 全部」(.all) 生效，大小写不敏感
        #expect(settings.shouldHidePost(title: "年末大抽奖活动", category: .all) == true)
        #expect(settings.shouldHidePost(title: "低价 vps 出售", category: .all) == true)
        #expect(settings.shouldHidePost(title: "普通技术分享", category: .all) == false)

        // 其余板块不受关键词过滤影响
        #expect(settings.shouldHidePost(title: "年末大抽奖活动", category: .tech) == false)
        #expect(settings.shouldHidePost(title: "低价 vps 出售", category: .daily) == false)
        #expect(settings.shouldHidePost(title: "年末大抽奖活动", category: .trade) == false)

        #expect(settings.removeKeyword(at: 0) == true)
        #expect(settings.keywords == ["VPS"])
        #expect(settings.shouldHidePost(title: "年末大抽奖活动", category: .all) == false)

        settings.removeAllKeywords()
        #expect(settings.keywords.isEmpty)
    }

    @Test func hostPresenterAppliesKeywordFilterOnlyForAllCategoryAndUpdatesLive() async throws {
        let suite = "host-keyword-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let hidePinned = PostListHidePinnedSettings(userDefaults: defaults, storageKey: "hide-pinned")
        let keywordSettings = PostListKeywordFilterSettings(userDefaults: defaults, storageKey: "keywords")
        keywordSettings.addKeyword("抽奖")

        let allInteractor = StubKeywordHostInteractor()
        let allView = SpyKeywordHostView()
        let allPresenter = PostListHostPresenter(
            category: .all,
            interactor: allInteractor,
            visitedStore: KeywordEmptyVisitedStore(),
            sortPreferenceStore: InMemoryPostListSortPreferenceStore(),
            hidePinnedSettings: hidePinned,
            keywordFilterSettings: keywordSettings
        )
        allPresenter.setView(allView)
        allPresenter.viewDidLoad()

        let generationAll = try #require(allInteractor.lastGeneration)
        let p1 = makeSummary(id: "1", title: "日常闲聊")
        let p2 = makeSummary(id: "2", title: "送鸡腿抽奖帖")
        let p3 = makeSummary(id: "3", title: "Docker 部署笔记")
        allPresenter.didLoadPosts([p1, p2, p3], category: .all, sortMode: .replyTime, generation: generationAll)
        #expect(allView.lastItems?.map(\.post.id) == ["1", "3"])

        // 分页加载也按规则过滤
        let p4 = makeSummary(id: "4", title: "新一轮抽奖")
        let p5 = makeSummary(id: "5", title: "Cloudflare 规则笔记")
        allPresenter.didLoadMorePosts([p4, p5], page: 2, category: .all, sortMode: .replyTime, generation: generationAll)
        #expect(allView.lastItems?.map(\.post.id) == ["1", "3", "5"])

        // 新增关键词实时刷新可见列表
        keywordSettings.addKeyword("cloudflare")
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(allView.lastItems?.map(\.post.id) == ["1", "3"])

        // 删除关键词后恢复展示
        keywordSettings.removeKeyword(at: 0) // remove "抽奖"
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(allView.lastItems?.map(\.post.id) == ["1", "2", "3", "4"])

        // 其他分类（如 .tech）不触发过滤
        let techInteractor = StubKeywordHostInteractor()
        let techView = SpyKeywordHostView()
        let techPresenter = PostListHostPresenter(
            category: .tech,
            interactor: techInteractor,
            visitedStore: KeywordEmptyVisitedStore(),
            sortPreferenceStore: InMemoryPostListSortPreferenceStore(),
            hidePinnedSettings: hidePinned,
            keywordFilterSettings: keywordSettings
        )
        techPresenter.setView(techView)
        techPresenter.viewDidLoad()
        let techGen = try #require(techInteractor.lastGeneration)
        techPresenter.didLoadPosts([p5], category: .tech, sortMode: .replyTime, generation: techGen)
        #expect(techView.lastItems?.map(\.post.id) == ["5"])
    }

    @Test func commentTreeSettingDefaultsEnabledAndPersists() throws {
        let suite = "comment-tree-setting-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = CommentTreeDisplaySettings(userDefaults: defaults)
        #expect(settings.isEnabled == true)
        settings.setEnabled(false)
        #expect(CommentTreeDisplaySettings(userDefaults: defaults).isEnabled == false)
        settings.setEnabled(true)
        #expect(CommentTreeDisplaySettings(userDefaults: defaults).isEnabled == true)
    }

    @Test func commentTreeBuilderNestsRepliesAndKeepsHotCommentsFlat() {
        let hot = makeComment(id: "hot-2", floor: 2, isHot: true, markdown: "热评原楼")
        let c1 = makeComment(id: "c1", floor: 1, markdown: "一楼主题讨论")
        let c2 = makeComment(id: "c2", floor: 2, markdown: "二楼独立观点")
        let c3 = makeComment(id: "c3", floor: 3, markdown: "@user1 [#1](/post-900-1#1) 同意一楼")
        let c4 = makeComment(id: "c4", floor: 4, markdown: "@user3 [#3](/post-900-1#3) 确实有道理")
        let c5 = makeComment(id: "c5", floor: 5, markdown: "@user1 [#1](/post-900-1#1) 补充一个细节")
        let c6 = makeComment(id: "c6", floor: 6, markdown: "@user4 [#4](/post-900-1#4) 第四层测试")
        let c7 = makeComment(id: "c7", floor: 7, markdown: "@user6 [#6](/post-900-1#6) 第五层钳位缩进")

        let layout = CommentTreeBuilder.build(
            comments: [hot, c1, c2, c3, c4, c5, c6, c7],
            postID: "900"
        )

        #expect(layout.nodes.map { $0.floor } == [2, 1, 3, 4, 6, 7, 5, 2])
        #expect(layout.nodes[0].visualDepth == 0) // hot stays flat root
        #expect(layout.nodes[1].hasChildren == true) // #1
        #expect(layout.nodes[2].parentFloor == 1) // #3
        #expect(layout.nodes[2].visualDepth == 1)
        #expect(layout.nodes[2].isLastSibling == false)
        #expect(layout.nodes[2].displayMarkdown == "同意一楼")
        #expect(layout.nodes[3].parentFloor == 3) // #4
        #expect(layout.nodes[3].visualDepth == 2)
        #expect(layout.nodes[4].parentFloor == 4) // #6
        #expect(layout.nodes[4].visualDepth == 3)
        #expect(layout.nodes[5].parentFloor == 6) // #7 clamped to maxVisualDepth = 3
        #expect(layout.nodes[5].visualDepth == CommentTreeNode.maxVisualDepth)
        #expect(layout.nodes[6].parentFloor == 1) // #5
        #expect(layout.nodes[6].isLastSibling == true)
    }

    @Test func commentTreeBuilderExtractsHTMLTargetFallback() {
        let c1 = makeComment(id: "c1", floor: 1, markdown: nil, html: "<p>一楼原帖</p>")
        let c2 = makeComment(
            id: "c2",
            floor: 2,
            markdown: nil,
            html: "<p><a href=\"/post-900-1#1\">#1</a> 网页回帖</p>"
        )
        let layout = CommentTreeBuilder.build(comments: [c1, c2], postID: "900")
        #expect(layout.nodes.map(\.floor) == [1, 2])
        #expect(layout.nodes[1].parentFloor == 1)
        #expect(layout.nodes[1].visualDepth == 1)
    }

    private func makeSummary(id: String, title: String) -> PostSummary {
        PostSummary(
            id: id,
            title: title,
            url: URL(string: "https://www.nodeseek.com/post-\(id)-1")!,
            authorName: "tester",
            nodeName: "日常",
            replyCount: 0,
            lastActivityText: "刚刚"
        )
    }

    private func makeComment(
        id: String,
        floor: Int,
        isHot: Bool = false,
        markdown: String?,
        html: String = "<p>body</p>"
    ) -> Comment {
        Comment(
            id: id,
            anchorID: String(floor),
            authorName: "user\(floor)",
            isHot: isHot,
            floorText: "#\(floor)",
            createdAtText: "1m",
            contentHTML: html,
            markdown: markdown,
            hasVisibleMarkdown: markdown != nil
        )
    }
}

private final class KeywordEmptyVisitedStore: VisitedPostStoreProtocol {
    func isVisited(postID: String) -> Bool { false }
    func markVisited(post: PostSummary, visitedAt: Date) {}
    func recentVisitedPosts(limit: Int?) -> [VisitedPostRecord] { [] }
    func remove(postID: String) {}
    func removeAll() {}
}

@MainActor
private final class StubKeywordHostInteractor: PostListHostInteractorInput {
    weak var presenter: PostListHostInteractorOutput?
    private(set) var lastGeneration: Int?

    func loadPosts(category: PostListCategoryItem, sortMode: PostListSortMode, generation: Int) {
        lastGeneration = generation
    }

    func loadMorePosts(page: Int, category: PostListCategoryItem, sortMode: PostListSortMode, generation: Int) {}
}

@MainActor
private final class SpyKeywordHostView: PostListHostViewProtocol {
    private(set) var lastItems: [PostListItem]?
    func setItems(_ items: [PostListItem]) { lastItems = items }
    func showLoadingSkeleton() {}
    func hideLoadingSkeleton() {}
    func showFirstPageError(message: String) {}
    func hideFirstPageError() {}
    func showRefreshing() {}
    func hideRefreshing() {}
    func showLoadingMore() {}
    func hideLoadingMore() {}
    func hideTabRefreshLoading(failureMessage: String?) {}
    func scrollToTop(animated: Bool) {}
}
