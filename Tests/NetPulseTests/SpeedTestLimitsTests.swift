import Foundation
import Testing
@testable import NetPulse

struct ServerRefusalTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func response(status: Int, retryAfter: String? = nil) -> HTTPURLResponse {
        HTTPURLResponse(
            url: URL(string: "https://speed.cloudflare.com/__down")!,
            statusCode: status,
            httpVersion: nil,
            headerFields: retryAfter.map { ["Retry-After": $0] })!
    }

    @Test(arguments: [200, 204, 299])
    func acceptsSuccess(status: Int) {
        #expect(ServerRefusal(response(status: status), receivedAt: now) == nil)
    }

    @Test func rateLimitBlocksUntilRetryAfter() throws {
        let refusal = try #require(ServerRefusal(response(status: 429, retryAfter: "3600"), receivedAt: now))
        #expect(refusal.blocksTest(at: now.addingTimeInterval(3599)))
        #expect(!refusal.blocksTest(at: now.addingTimeInterval(3600)))
    }

    @Test(arguments: [
        (0.0, "Server refused · retry in 60:00"),
        (3540.5, "Server refused · retry in 1:00"),
        (3599.2, "Server refused · retry in 0:01"),
        (3600.0, "Server ready · reopen to test"),
    ])
    func refusalMessageCountsDownToRetry(elapsed: TimeInterval, expected: String) throws {
        let refusal = try #require(ServerRefusal(response(status: 429, retryAfter: "3600"), receivedAt: now))
        #expect(refusal.message(at: now.addingTimeInterval(elapsed)) == expected)
    }

    @Test(arguments: [nil, "Wed, 21 Oct 2026 07:28:00 GMT"])
    func refusalWithoutRetrySecondsBlocksForDefaultCooldown(retryAfter: String?) throws {
        let refusal = try #require(ServerRefusal(response(status: 503, retryAfter: retryAfter), receivedAt: now))
        #expect(refusal.blocksTest(at: now.addingTimeInterval(ServerRefusal.defaultCooldown - 1)))
        #expect(!refusal.blocksTest(at: now.addingTimeInterval(ServerRefusal.defaultCooldown)))
    }
}

struct ChunkBudgetTests {
    @Test func launchesWhileNextChunkFitsUnderCap() {
        var budget = ChunkBudget(maxBytes: 100, chunkBytes: 25)
        for _ in 0..<4 {
            #expect(budget.canLaunch)
            budget.launch()
        }
        #expect(!budget.canLaunch)
    }

    @Test func isSpentOnlyOnceEveryLaunchedChunkFinished() {
        var budget = ChunkBudget(maxBytes: 50, chunkBytes: 25)
        budget.launch()
        budget.launch()
        budget.finish()
        #expect(!budget.isSpent)
        budget.finish()
        #expect(budget.isSpent)
    }

    @Test func freshBudgetIsNotSpent() {
        #expect(!ChunkBudget(maxBytes: 100, chunkBytes: 25).isSpent)
    }
}
