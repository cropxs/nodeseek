//
//  LotteryService.swift
//  nodeseek
//

import Foundation
import UserNotifications

enum LotteryRequestError: Error {
    case cloudflareChallenge
    case signInRequired
    case network(Error)
    case httpStatus(Int)
    case invalidFloorData
    case invalidBeaconData
}

protocol LotteryDataFetching: Sendable {
    func fetchFloorData(draw: LuckyDrawParams) async throws -> [LotteryFloor]
    func fetchRandomness(round: Int64) async throws -> String
}

protocol LotteryNotificationScheduling: AnyObject {
    func sync(entries: [LotteryEntry])
    func notifyResult(_ entry: LotteryEntry) async -> Bool
}

struct DefaultLotteryDataFetcher: LotteryDataFetching {
    private let baseURL: URL
    private let forumSession: URLSession
    private let beaconSession: URLSession

    init(
        baseURL: URL = NodeSeekSite.baseURL,
        forumSession: URLSession = .shared,
        beaconSession: URLSession? = nil
    ) {
        self.baseURL = baseURL
        self.forumSession = forumSession
        if let beaconSession {
            self.beaconSession = beaconSession
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.httpShouldSetCookies = false
            config.httpCookieAcceptPolicy = .never
            self.beaconSession = URLSession(configuration: config)
        }
    }

    func fetchFloorData(draw: LuckyDrawParams) async throws -> [LotteryFloor] {
        guard let url = LotteryResults.floorDataURL(
            postID: draw.postID,
            drawAtMillis: draw.drawAtMillis,
            baseURL: baseURL
        ) else {
            throw LotteryRequestError.invalidFloorData
        }

        let cookieSession = NodeSeekCookieSession()
        await cookieSession.prepareHTTPLoad()

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        let referer = URL(string: LuckyDraw.link(for: draw, origin: baseURL.absoluteString))
        WebRequestFingerprint.applyJSONHeaders(to: &request, referer: referer)

        var data = Data()
        var statusCode = 0
        if CloudflareRoutingState.shared.shouldPreferWebView() {
            let fallback = try await executeViaWebView(request: request)
            statusCode = fallback.0
            data = fallback.1
        } else {
            do {
                let (httpData, response) = try await forumSession.data(for: request)
                data = httpData
                statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
                if let httpResponse = response as? HTTPURLResponse,
                   WebViewAPIRequestExecutor.needsWebViewFallback(data: data, response: httpResponse) {
                    let fallback = try await executeViaWebView(request: request)
                    statusCode = fallback.0
                    data = fallback.1
                }
            } catch {
                throw LotteryRequestError.network(error)
            }
        }

        let bodyText = String(data: data, encoding: .utf8) ?? ""
        let challengePayload = HTMLResponse(statusCode: statusCode, headers: [:], finalURL: url, html: bodyText)
        switch ChallengeDetector().detect(response: challengePayload) {
        case .cloudflare, .blocked:
            throw LotteryRequestError.cloudflareChallenge
        case .loginRequired:
            throw LotteryRequestError.signInRequired
        case .unsupported, nil:
            break
        }
        if statusCode == 401 {
            throw LotteryRequestError.signInRequired
        }
        guard (200..<300).contains(statusCode) else {
            throw LotteryRequestError.httpStatus(statusCode)
        }

        do {
            return try LotteryResults.floors(from: data)
        } catch {
            throw LotteryRequestError.invalidFloorData
        }
    }

    func fetchRandomness(round: Int64) async throws -> String {
        guard let url = LotteryResults.beaconURL(round: round) else {
            throw LotteryRequestError.invalidBeaconData
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await beaconSession.data(for: request)
        } catch {
            throw LotteryRequestError.network(error)
        }

        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(statusCode) else {
            throw LotteryRequestError.httpStatus(statusCode)
        }

        do {
            return try LotteryResults.randomness(from: data, expectedRound: round)
        } catch {
            throw LotteryRequestError.invalidBeaconData
        }
    }

    @MainActor
    private func executeViaWebView(request: URLRequest) async throws -> (Int, Data) {
        do {
            return try await WebViewAPIRequestExecutor.execute(request, allowInteractiveChallenge: false)
        } catch let error as WebViewAPIRequestExecutor.RequestError {
            if error.reason.localizedCaseInsensitiveContains("challenge")
                || error.reason.localizedCaseInsensitiveContains("cloudflare") {
                throw LotteryRequestError.cloudflareChallenge
            }
            throw LotteryRequestError.network(error)
        } catch {
            throw LotteryRequestError.network(error)
        }
    }
}

final class LotteryNotificationScheduler: LotteryNotificationScheduling {
    static let shared = LotteryNotificationScheduler()
    static let dueIdentifierPrefix = "nodeseek.lottery.due."
    static let resultIdentifierPrefix = "nodeseek.lottery.result."

    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func requestAuthorizationIfNeeded() async {
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    func sync(entries: [LotteryEntry]) {
        center.getPendingNotificationRequests { [center] requests in
            let managedIDs = requests
                .map(\.identifier)
                .filter { $0.hasPrefix(Self.dueIdentifierPrefix) }
            if !managedIDs.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: managedIDs)
            }

            let nowMillis = Int64(Date().timeIntervalSince1970 * 1000)
            for entry in entries where entry.outcome == nil && entry.draw.drawAtMillis > nowMillis {
                let triggerDate = Date(timeIntervalSince1970: TimeInterval(entry.draw.drawAtMillis) / 1000.0)
                let components = Calendar.current.dateComponents(
                    [.year, .month, .day, .hour, .minute, .second],
                    from: triggerDate
                )
                let content = UNMutableNotificationContent()
                content.title = "抽奖开奖时间已到"
                content.body = "\(entry.title.isEmpty ? "帖子 #\(entry.draw.postID)" : entry.title) · 点击打开抽奖助手查询结果"
                content.sound = .default
                content.userInfo = ["lotteryKey": entry.key, "route": "lotteryHub"]
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                let request = UNNotificationRequest(
                    identifier: Self.dueIdentifierPrefix + entry.key,
                    content: content,
                    trigger: trigger
                )
                center.add(request)
            }
        }
    }

    func notifyResult(_ entry: LotteryEntry) async -> Bool {
        guard let outcome = entry.outcome else { return false }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized
            || settings.authorizationStatus == .provisional
            || settings.authorizationStatus == .ephemeral else {
            return false
        }

        let content = UNMutableNotificationContent()
        switch outcome {
        case .won:
            content.title = "恭喜中奖"
            let floorsText = entry.winningFloors.map { "#\($0)" }.joined(separator: "、")
            content.body = "\(entry.title.isEmpty ? "帖子 #\(entry.draw.postID)" : entry.title)（中奖楼层 \(floorsText)）"
        case .lost:
            content.title = "抽奖已开奖"
            content.body = "\(entry.title.isEmpty ? "帖子 #\(entry.draw.postID)" : entry.title) · 本次未中奖"
        case .notEntered:
            content.title = "抽奖已开奖"
            content.body = "\(entry.title.isEmpty ? "帖子 #\(entry.draw.postID)" : entry.title) · 未检测到参与楼层"
        }
        content.sound = .default
        content.userInfo = ["lotteryKey": entry.key, "route": "lotteryHub"]

        let request = UNNotificationRequest(
            identifier: Self.resultIdentifierPrefix + entry.key,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 0.5, repeats: false)
        )
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }
}

final class LotteryService {
    static let shared = LotteryService()
    static let retryDelayMillis: Int64 = 15 * 60 * 1000

    private let store: LotteryStore
    private let fetcher: LotteryDataFetching
    private let accountStore: CurrentAccountStore
    private let scheduler: LotteryNotificationScheduling
    private let nowMillisProvider: () -> Int64
    private var refreshTask: Task<Void, Never>?
    private var sessionChallengeBlocked = false

    init(
        store: LotteryStore = .shared,
        fetcher: LotteryDataFetching = DefaultLotteryDataFetcher(),
        accountStore: CurrentAccountStore = .shared,
        scheduler: LotteryNotificationScheduling = LotteryNotificationScheduler.shared,
        nowMillisProvider: @escaping () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }
    ) {
        self.store = store
        self.fetcher = fetcher
        self.accountStore = accountStore
        self.scheduler = scheduler
        self.nowMillisProvider = nowMillisProvider
    }

    var isRefreshing: Bool {
        refreshTask != nil
    }

    func watch(draw: LuckyDrawParams, title: String) async throws {
        guard let snapshot = await accountStore.snapshot(),
              snapshot.account.isLoggedIn,
              let uid = snapshot.account.nodeSeekUID, uid > 0 else {
            throw LotteryStoreError.loginRequired
        }
        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = LotteryEntry(
            draw: draw,
            title: cleanedTitle.isEmpty ? "帖子 #\(draw.postID)" : cleanedTitle,
            ownerUID: uid,
            ownerName: snapshot.account.displayName,
            origin: NodeSeekSite.baseURL.absoluteString
        )
        try store.add(entry)
        scheduler.sync(entries: store.entries)
        await (scheduler as? LotteryNotificationScheduler)?.requestAuthorizationIfNeeded()
        if draw.drawAtMillis <= nowMillisProvider() {
            await refreshDue(key: entry.key, force: true)
        }
    }

    func remove(key: String) {
        store.remove(key: key)
        scheduler.sync(entries: store.entries)
    }

    func markResultsRead(_ entries: [LotteryEntry]) {
        store.markResultsRead(entries)
    }

    func markAllResultsRead() {
        store.markAllResultsRead()
    }

    func clearChallengeBlock() {
        sessionChallengeBlocked = false
    }

    func refreshDue(key: String? = nil, force: Bool = false) async {
        if let existingTask = refreshTask {
            await existingTask.value
            return
        }
        if force {
            sessionChallengeBlocked = false
        }
        let task = Task<Void, Never> { @MainActor [weak self] in
            guard let self else { return }
            await self.performRefreshDue(key: key, force: force)
        }
        refreshTask = task
        await task.value
        refreshTask = nil
    }

    private func performRefreshDue(key: String?, force: Bool) async {
        let now = nowMillisProvider()
        let entries = store.entries
        var beaconCache: [Int64: String] = [:]

        for entry in entries {
            if let key, entry.key != key { continue }
            if entry.outcome != nil {
                if !entry.resultNotified {
                    let delivered = await scheduler.notifyResult(entry)
                    if delivered {
                        store.update(key: entry.key, ownerUID: entry.ownerUID) {
                            var copy = $0
                            copy.resultNotified = true
                            return copy
                        }
                    }
                }
                continue
            }

            guard now > entry.draw.drawAtMillis else { continue }
            if !force && (sessionChallengeBlocked || now < entry.nextCheckMillis) {
                continue
            }

            var failureSource: LotteryFailureSource = .forum
            do {
                let floors = try await fetcher.fetchFloorData(draw: entry.draw)
                let winners: [LotteryFloor]
                if floors.isEmpty {
                    winners = []
                } else {
                    failureSource = .beacon
                    let round = LotteryResults.round(drawAtMillis: entry.draw.drawAtMillis)
                    let randomness: String
                    if let cached = beaconCache[round] {
                        randomness = cached
                    } else {
                        let fetched = try await fetcher.fetchRandomness(round: round)
                        beaconCache[round] = fetched
                        randomness = fetched
                    }
                    winners = LotteryResults.winners(params: entry.draw, floors: floors, randomness: randomness)
                }

                let myWinningFloors = winners.filter { $0.uid == entry.ownerUID }.map(\.floor)
                let outcome: LotteryOutcome
                if !myWinningFloors.isEmpty {
                    outcome = .won
                } else if floors.contains(where: { $0.uid == entry.ownerUID && $0.floor >= entry.draw.startFloor }) {
                    outcome = .lost
                } else {
                    outcome = .notEntered
                }

                let updated = store.update(key: entry.key, ownerUID: entry.ownerUID) { current in
                    var next = current
                    next.outcome = outcome
                    next.winningFloors = myWinningFloors
                    next.checkedAtMillis = now
                    next.failure = nil
                    next.failureSource = nil
                    next.failureHTTPStatus = nil
                    return next
                }

                if let updated, !updated.resultNotified {
                    let delivered = await scheduler.notifyResult(updated)
                    if delivered {
                        store.update(key: updated.key, ownerUID: updated.ownerUID) {
                            var next = $0
                            next.resultNotified = true
                            return next
                        }
                    }
                }
            } catch let error as LotteryRequestError {
                let failure: LotteryFailure
                var httpStatus: Int?
                switch error {
                case .cloudflareChallenge:
                    failure = .verification
                    sessionChallengeBlocked = true
                case .signInRequired:
                    failure = .signIn
                case .network:
                    failure = .network
                case .httpStatus(let code):
                    failure = .service
                    httpStatus = code
                case .invalidFloorData, .invalidBeaconData:
                    failure = .response
                }
                store.update(key: entry.key, ownerUID: entry.ownerUID) { current in
                    var next = current
                    next.failure = failure
                    next.failureSource = failureSource
                    next.failureHTTPStatus = httpStatus
                    next.nextCheckMillis = now + Self.retryDelayMillis
                    return next
                }
                if failure == .verification {
                    break
                }
            } catch {
                store.update(key: entry.key, ownerUID: entry.ownerUID) { current in
                    var next = current
                    next.failure = .other
                    next.failureSource = failureSource
                    next.nextCheckMillis = now + Self.retryDelayMillis
                    return next
                }
            }
        }
        scheduler.sync(entries: store.entries)
    }
}
