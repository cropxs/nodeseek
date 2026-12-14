//
//  LotteryTests.swift
//  nodeseekTests
//

import Foundation
import Testing
@testable import nodeseek

private final class LotteryFixtureToken {}

@MainActor
struct LotteryTests {

    @Test func officialDraw1024765MatchesExpectedWinners() throws {
        let draw = LuckyDrawParams(
            postID: 1024765,
            drawAtMillis: 1_793_546_010_000,
            prizeCount: 10,
            startFloor: 1,
            dedupeFloors: false
        )
        let round = LotteryResults.round(drawAtMillis: draw.drawAtMillis)
        #expect(round == 6_603_832)

        let floors = try LotteryResults.floors(from: fixtureData("lottery-1024765-floors"))
        let randomness = try LotteryResults.randomness(
            from: fixtureData("lottery-6603832-beacon"),
            expectedRound: 6_603_832
        )
        let winners = LotteryResults.winners(params: draw, floors: floors, randomness: randomness)
        #expect(winners.map(\.floor) == [14, 15, 35, 58, 63, 69, 76, 92, 96, 117])
    }

    @Test func officialDraw1022241MatchesExpectedDeduplicatedWinnersAndUIDs() throws {
        let draw = LuckyDrawParams(
            postID: 1022241,
            drawAtMillis: 1_793_592_000_000,
            prizeCount: 10,
            startFloor: 1,
            dedupeFloors: true
        )
        let round = LotteryResults.round(drawAtMillis: draw.drawAtMillis)
        #expect(round == 6_605_365)

        let floors = try LotteryResults.floors(from: fixtureData("lottery-1022241-floors"))
        let randomness = try LotteryResults.randomness(
            from: fixtureData("lottery-6605365-beacon"),
            expectedRound: 6_605_365
        )
        let winners = LotteryResults.winners(params: draw, floors: floors, randomness: randomness)
        #expect(winners.map(\.floor) == [20, 54, 61, 65, 76, 87, 101, 115, 140, 142])
        #expect(winners.map(\.uid) == [48929, 55077, 69639, 1473, 72836, 35076, 72200, 9180, 25581, 68154])
    }

    @Test func deduplicationUsesArrayIndexOrderBeforeShuffle() throws {
        let draw = LuckyDrawParams(
            postID: 1024765,
            drawAtMillis: 1_793_546_010_000,
            prizeCount: 10,
            startFloor: 1,
            dedupeFloors: true
        )
        let floors = try LotteryResults.floors(from: fixtureData("lottery-1024765-floors"))
        let randomness = try LotteryResults.randomness(
            from: fixtureData("lottery-6603832-beacon"),
            expectedRound: 6_603_832
        )
        let repeated = floors.map { entry in
            [1, 14, 15].contains(entry.floor)
                ? LotteryFloor(uid: 999, floor: entry.floor, name: entry.name)
                : entry
        }
        let result = LotteryResults.winners(params: draw, floors: repeated, randomness: randomness)
        #expect(result.count == 10)
        #expect(Set(result.map(\.uid)).count == 10)
        #expect(result.contains(where: { $0.floor == 14 || $0.floor == 15 }) == false)
    }

    @Test func emptyParticipantsOrInvalidPayloadsAreHandledCleanly() throws {
        let draw = LuckyDrawParams(
            postID: 1024765,
            drawAtMillis: 1_793_546_010_000,
            prizeCount: 10,
            startFloor: 999,
            dedupeFloors: false
        )
        let floors = try LotteryResults.floors(from: fixtureData("lottery-1024765-floors"))
        let randomness = try LotteryResults.randomness(
            from: fixtureData("lottery-6603832-beacon"),
            expectedRound: 6_603_832
        )
        #expect(LotteryResults.winners(params: draw, floors: [], randomness: randomness).isEmpty)
        #expect(LotteryResults.winners(params: draw, floors: floors, randomness: randomness).isEmpty)

        #expect(throws: LotteryResultsError.invalidFloorResponse) {
            _ = try LotteryResults.floors(from: #"{"success":false}"#)
        }
        #expect(throws: LotteryResultsError.invalidBeaconResponse) {
            _ = try LotteryResults.randomness(
                from: fixtureData("lottery-6603832-beacon"),
                expectedRound: 6_603_833
            )
        }
    }

    @Test func luckyDrawParseAndFindValidateOfficialURLs() {
        let draw = LuckyDrawParams(
            postID: 1024765,
            drawAtMillis: 1_793_546_010_000,
            prizeCount: 10,
            startFloor: 1,
            dedupeFloors: false
        )
        let link = LuckyDraw.link(for: draw)
        #expect(LuckyDraw.parse(link) == draw)
        #expect(LuckyDraw.parse("https://www.nodeseek.com.evil.test/lucky?post=1024765&mode=view") == nil)
        #expect(LuckyDraw.parse(link.replacingOccurrences(of: "&count=10", with: "")) == nil)
        #expect(LuckyDraw.parse(link.replacingOccurrences(of: "&duplicate=true", with: "&duplicate=maybe")) == nil)
        #expect(LuckyDraw.parse(link.replacingOccurrences(of: "https://", with: "https://user@")) == nil)

        let otherPostDraw = LuckyDrawParams(
            postID: 99,
            drawAtMillis: 1_793_546_010_000,
            prizeCount: 2,
            startFloor: 1,
            dedupeFloors: true
        )
        let markdown = """
        [查看抽奖](\(link))
        \(LuckyDraw.link(for: otherPostDraw))
        """
        let html = "<p><a href=\"\(link.replacingOccurrences(of: "&", with: "&amp;"))\">抽奖</a></p>"
        let found = LuckyDraw.find(inMarkdown: markdown, contentHTML: html, postID: "1024765")
        #expect(found == [draw])
    }

    @Test func lotteryServiceWatchesAndEvaluatesWonOutcome() async throws {
        let suite = "lottery-service-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = LotteryStore(userDefaults: defaults, storageKey: "entries")
        let accountStore = CurrentAccountStore(userDefaults: defaults, storageKey: "account")
        await accountStore.save(
            AccountResponse(
                displayName: "winner",
                isLoggedIn: true,
                profileURL: URL(string: "https://www.nodeseek.com/space/48929")
            )
        )

        let draw = LuckyDrawParams(
            postID: 1022241,
            drawAtMillis: 1_793_592_000_000,
            prizeCount: 10,
            startFloor: 1,
            dedupeFloors: true
        )
        let floors = try LotteryResults.floors(from: fixtureData("lottery-1022241-floors"))
        let randomness = try LotteryResults.randomness(
            from: fixtureData("lottery-6605365-beacon"),
            expectedRound: 6_605_365
        )
        let fetcher = StubLotteryFetcher(floors: floors, randomness: randomness)
        let scheduler = SpyLotteryScheduler()
        let service = LotteryService(
            store: store,
            fetcher: fetcher,
            accountStore: accountStore,
            scheduler: scheduler,
            nowMillisProvider: { 1_793_592_005_000 }
        )

        try await service.watch(draw: draw, title: "年终抽奖帖")
        let entry = try #require(store.entry(forKey: draw.key))
        #expect(entry.outcome == .won)
        #expect(entry.winningFloors == [20])
        #expect(entry.resultNotified == true)
        #expect(store.unreadResultsCount == 1)

        service.markAllResultsRead()
        #expect(store.unreadResultsCount == 0)
    }

    private func fixtureData(_ name: String) throws -> Data {
        #if SWIFT_PACKAGE
        if let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures") {
            return try Data(contentsOf: url)
        }
        #else
        if let url = Bundle(for: LotteryFixtureToken.self).url(forResource: name, withExtension: "json") {
            return try Data(contentsOf: url)
        }
        if let url = Bundle(for: LotteryFixtureToken.self).url(forResource: name, withExtension: "json", subdirectory: "Fixtures") {
            return try Data(contentsOf: url)
        }
        #endif
        throw NSError(domain: "LotteryTests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing fixture \(name)"])
    }
}

private struct StubLotteryFetcher: LotteryDataFetching {
    let floors: [LotteryFloor]
    let randomness: String

    func fetchFloorData(draw: LuckyDrawParams) async throws -> [LotteryFloor] {
        floors
    }

    func fetchRandomness(round: Int64) async throws -> String {
        randomness
    }
}

private final class SpyLotteryScheduler: LotteryNotificationScheduling {
    func sync(entries: [LotteryEntry]) {}
    func notifyResult(_ entry: LotteryEntry) async -> Bool { true }
}
