//
//  LotteryModels.swift
//  nodeseek
//

import Foundation

nonisolated enum LotteryOutcome: String, Codable, Equatable, Sendable {
    case won
    case lost
    case notEntered
}

nonisolated enum LotteryFailure: String, Codable, Equatable, Sendable {
    case network
    case verification
    case signIn
    case response
    case service
    case other
}

nonisolated enum LotteryFailureSource: String, Codable, Equatable, Sendable {
    case forum
    case beacon
}

nonisolated struct LotteryEntry: Codable, Equatable, Sendable {
    let draw: LuckyDrawParams
    let title: String
    let ownerUID: Int
    let ownerName: String
    let origin: String
    var outcome: LotteryOutcome?
    var winningFloors: [Int]
    var checkedAtMillis: Int64?
    var nextCheckMillis: Int64
    var failure: LotteryFailure?
    var failureSource: LotteryFailureSource?
    var failureHTTPStatus: Int?
    var resultNotified: Bool
    var resultRead: Bool

    init(
        draw: LuckyDrawParams,
        title: String,
        ownerUID: Int,
        ownerName: String,
        origin: String = NodeSeekSite.baseURL.absoluteString,
        outcome: LotteryOutcome? = nil,
        winningFloors: [Int] = [],
        checkedAtMillis: Int64? = nil,
        nextCheckMillis: Int64 = 0,
        failure: LotteryFailure? = nil,
        failureSource: LotteryFailureSource? = nil,
        failureHTTPStatus: Int? = nil,
        resultNotified: Bool = false,
        resultRead: Bool = false
    ) {
        self.draw = draw
        self.title = title
        self.ownerUID = ownerUID
        self.ownerName = ownerName
        self.origin = origin
        self.outcome = outcome
        self.winningFloors = winningFloors
        self.checkedAtMillis = checkedAtMillis
        self.nextCheckMillis = nextCheckMillis
        self.failure = failure
        self.failureSource = failureSource
        self.failureHTTPStatus = failureHTTPStatus
        self.resultNotified = resultNotified
        self.resultRead = resultRead
    }

    var key: String {
        draw.key
    }

    var postURL: URL? {
        let base = origin.hasSuffix("/") ? String(origin.dropLast()) : origin
        return URL(string: "\(base)/post-\(draw.postID)-1")
    }

    var officialURL: URL? {
        URL(string: LuckyDraw.link(for: draw, origin: origin))
    }
}

nonisolated enum LotteryStoreError: LocalizedError, Equatable {
    case pendingLimitReached(Int)
    case loginRequired

    var errorDescription: String? {
        switch self {
        case .pendingLimitReached(let limit):
            return "最多同时关注 \(limit) 条待开奖抽奖。"
        case .loginRequired:
            return "请先登录账号后再开启开奖提醒。"
        }
    }
}
