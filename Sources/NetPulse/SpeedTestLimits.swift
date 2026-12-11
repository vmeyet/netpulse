import Foundation

struct ServerRefusal: Equatable {
    // Retrying right away would only extend the rate limit.
    static let defaultCooldown: TimeInterval = 5 * 60

    let retryAt: Date

    init?(_ response: HTTPURLResponse, receivedAt now: Date) {
        guard !(200..<300).contains(response.statusCode) else { return nil }
        let seconds = response.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init)
        retryAt = now.addingTimeInterval(seconds ?? Self.defaultCooldown)
    }

    func blocksTest(at now: Date) -> Bool {
        retryAt > now
    }

    func message(at now: Date) -> String {
        guard blocksTest(at: now) else { return "Server ready · reopen to test" }
        let waitLeft = Duration.seconds(retryAt.timeIntervalSince(now).rounded(.up))
        return "Server refused · retry in \(waitLeft.formatted(.time(pattern: .minuteSecond)))"
    }
}

struct ChunkBudget {
    let maxBytes: Int
    let chunkBytes: Int
    private(set) var launched = 0
    private(set) var finished = 0

    init(maxBytes: Int, chunkBytes: Int) {
        self.maxBytes = maxBytes
        self.chunkBytes = chunkBytes
    }

    var canLaunch: Bool { (launched + 1) * chunkBytes <= maxBytes }
    var isSpent: Bool { !canLaunch && finished == launched }

    mutating func launch() { launched += 1 }
    mutating func finish() { finished += 1 }
}
