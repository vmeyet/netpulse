import Foundation
import Testing
@testable import NetPulse

private struct Download {
    private static let step: TimeInterval = 0.5

    var meter = ThroughputMeter(rampUp: 1, window: 2)
    private(set) var bytes = 0
    private(set) var elapsed: TimeInterval = 0

    static func pastRampUp() -> Download {
        var download = Download()
        download.run(at: 0, until: 1)
        return download
    }

    mutating func run(at mbps: Double, until end: TimeInterval) {
        while elapsed < end {
            elapsed += Self.step
            bytes += Int(mbps * 1_000_000 / 8 * Self.step)
            meter.record(bytes: bytes, at: elapsed)
        }
    }
}

struct ThroughputMeterTests {
    @Test func ignoresSamplesDuringRampUp() {
        var meter = ThroughputMeter(rampUp: 1, window: 2)
        meter.record(bytes: 1_000_000, at: 0.5)
        #expect(meter.liveMbps == nil)
        #expect(meter.peakMbps == nil)
        #expect(meter.resultMbps == nil)
    }

    @Test func firstSampleAfterRampUpIsTheBaseline() {
        var download = Download.pastRampUp()
        #expect(download.meter.liveMbps == nil)
        download.run(at: 100, until: 1.5)
        #expect(download.meter.liveMbps == 100)
    }

    @Test func liveReadingCoversTheLastWindowWhilePeakKeepsTheHighest() {
        var download = Download.pastRampUp()
        download.run(at: 800, until: 4)
        download.run(at: 200, until: 6)
        #expect(download.meter.liveMbps == 200)
        #expect(download.meter.peakMbps == 800)
    }

    @Test func resultAndLiveReadingIgnoreTheTail() {
        var download = Download.pastRampUp()
        download.run(at: 600, until: 3)
        download.meter.endSteadyPhase(bytes: download.bytes, at: download.elapsed)
        download.run(at: 50, until: 4)
        #expect(download.meter.resultMbps == 600)
        #expect(download.meter.liveMbps == 600)
    }

    @Test func resultRunsToLastSampleWhenSteadyPhaseNeverEnds() {
        var download = Download.pastRampUp()
        download.run(at: 300, until: 5)
        #expect(download.meter.resultMbps == 300)
    }

    @Test func steadyPhaseCannotEndDuringRampUp() {
        var download = Download()
        download.meter.endSteadyPhase(bytes: 0, at: 0.8)
        download.run(at: 400, until: 2)
        #expect(download.meter.resultMbps == 400)
    }
}
