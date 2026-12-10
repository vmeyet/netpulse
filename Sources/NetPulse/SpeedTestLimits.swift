import Foundation

struct ServerRefusal: Equatable {
    let retryAt: Date?

    init?(_ response: HTTPURLResponse, receivedAt now: Date) {
        guard !(200..<300).contains(response.statusCode) else { return nil }
        let seconds = response.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init)
        retryAt = seconds.map { now.addingTimeInterval($0) }
    }

    func blocksTest(at now: Date) -> Bool {
        waitLeft(at: now) != nil
    }

    func message(at now: Date) -> String {
        guard let waitLeft = waitLeft(at: now) else { return "Server refused the test" }
        return "Rate-limited · retry in \(Int((waitLeft / 60).rounded(.up))) min"
    }

    private func waitLeft(at now: Date) -> TimeInterval? {
        guard let retryAt, retryAt > now else { return nil }
        return retryAt.timeIntervalSince(now)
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
