//
//  LotteryResults.swift
//  nodeseek
//

import Foundation

nonisolated struct LotteryFloor: Codable, Equatable, Sendable {
    let uid: Int
    let floor: Int
    let name: String

    enum CodingKeys: String, CodingKey {
        case uid = "member_id"
        case floor = "floor_id"
        case name = "member_name"
    }

    init(uid: Int, floor: Int, name: String = "") {
        self.uid = uid
        self.floor = floor
        self.name = name
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        uid = try container.decode(Int.self, forKey: .uid)
        floor = try container.decode(Int.self, forKey: .floor)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
    }
}

nonisolated enum LotteryResultsError: Error, Equatable {
    case invalidFloorResponse
    case invalidBeaconResponse
}

nonisolated enum LotteryResults {
    static let beaconBaseURL = "https://api.drand.sh/8990e7a9aaed2ffed73dbd7092123d6f289930540d7651336225dc172e51b2ce/public/"
    static let genesisMillis: Int64 = 1_595_431_050_000
    static let periodMillis: Int64 = 30_000

    static func round(drawAtMillis: Int64) -> Int64 {
        (drawAtMillis - genesisMillis) / periodMillis
    }

    static func beaconURL(round: Int64) -> URL? {
        URL(string: "\(beaconBaseURL)\(round)")
    }

    static func floorDataURL(postID: Int, drawAtMillis: Int64, baseURL: URL = NodeSeekSite.baseURL) -> URL? {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        components?.path = "/api/content/floor-data"
        components?.queryItems = [
            URLQueryItem(name: "postId", value: String(postID)),
            URLQueryItem(name: "time", value: String(drawAtMillis))
        ]
        return components?.url
    }

    static func floors(from data: Data) throws -> [LotteryFloor] {
        guard let decoded = try? JSONDecoder().decode(FloorResponse.self, from: data),
              decoded.success,
              let floors = decoded.data else {
            throw LotteryResultsError.invalidFloorResponse
        }
        var seenFloors = Set<Int>()
        for entry in floors {
            guard entry.uid > 0, entry.floor >= 0, seenFloors.insert(entry.floor).inserted else {
                throw LotteryResultsError.invalidFloorResponse
            }
        }
        return floors
    }

    static func floors(from body: String) throws -> [LotteryFloor] {
        try floors(from: Data(body.utf8))
    }

    static func randomness(from data: Data, expectedRound: Int64) throws -> String {
        guard let decoded = try? JSONDecoder().decode(BeaconResponse.self, from: data),
              decoded.round == expectedRound,
              decoded.randomness.count == 64,
              decoded.randomness.unicodeScalars.allSatisfy({
                  ($0.value >= 48 && $0.value <= 57) || ($0.value >= 97 && $0.value <= 102)
              }) else {
            throw LotteryResultsError.invalidBeaconResponse
        }
        return decoded.randomness
    }

    static func randomness(from body: String, expectedRound: Int64) throws -> String {
        try randomness(from: Data(body.utf8), expectedRound: expectedRound)
    }

    static func winners(params: LuckyDrawParams, floors: [LotteryFloor], randomness: String) -> [LotteryFloor] {
        guard !floors.isEmpty, params.prizeCount > 0 else { return [] }
        var seenUIDs = Set<Int>()
        // 官方算法在这里用数组下标过滤起抽楼层并去重，随后再用 floor_id 做资格过滤。
        let duplicate = floors.enumerated().map { index, floor in
            index >= params.startFloor && !seenUIDs.insert(floor.uid).inserted
        }
        var picked: [LotteryFloor] = []
        picked.reserveCapacity(min(params.prizeCount, floors.count))
        for index in order(seed: randomness, size: floors.count) {
            let entry = floors[index]
            guard entry.floor >= params.startFloor else { continue }
            if params.dedupeFloors && duplicate[index] { continue }
            picked.append(entry)
            if picked.count >= params.prizeCount { break }
        }
        return picked.sorted { $0.floor < $1.floor }
    }

    static func order(seed: String, size: Int) -> [Int] {
        guard size > 0 else { return [] }
        var a: UInt32 = 1_779_033_703
        var b: UInt32 = 3_144_134_277
        var c: UInt32 = 1_013_904_242
        var d: UInt32 = 2_773_480_762

        for scalar in seed.utf16 {
            let value = UInt32(scalar)
            a = b ^ ((a ^ value) &* 597_399_067)
            b = c ^ ((b ^ value) &* 2_869_860_233)
            c = d ^ ((c ^ value) &* 951_274_213)
            d = a ^ ((d ^ value) &* 2_716_044_179)
        }

        a = (c ^ (a >> 18)) &* 597_399_067
        b = (d ^ (b >> 22)) &* 2_869_860_233
        c = (a ^ (c >> 17)) &* 951_274_213
        d = (b ^ (d >> 19)) &* 2_716_044_179

        let first = a ^ b ^ c ^ d
        b ^= a
        c ^= a
        d ^= a
        a = first

        var values = [UInt32]()
        values.reserveCapacity(size)
        for _ in 0..<size {
            var sum = a &+ b
            a = b ^ (b >> 9)
            b = c &+ (c << 3)
            c = (c << 21) | (c >> 11)
            d &+= 1
            sum &+= d
            c &+= sum
            values.append(sum)
        }

        return values.indices.sorted { lhs, rhs in
            if values[lhs] != values[rhs] {
                return values[lhs] < values[rhs]
            }
            return lhs < rhs
        }
    }

    private struct FloorResponse: Decodable {
        let success: Bool
        let data: [LotteryFloor]?
    }

    private struct BeaconResponse: Decodable {
        let round: Int64
        let randomness: String
    }
}
