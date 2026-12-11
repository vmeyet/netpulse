import Foundation

struct ThroughputMeter {
    private struct Sample {
        let elapsed: TimeInterval
        let bytes: Int
    }

    let rampUp: TimeInterval
    let window: TimeInterval
    private(set) var peakMbps: Double?
    private var recent: [Sample] = []
    private var steadyStart: Sample?
    private var steadyEnd: Sample?

    init(rampUp: TimeInterval, window: TimeInterval) {
        self.rampUp = rampUp
        self.window = window
    }

    var liveMbps: Double? {
        guard let first = recent.first, let last = recent.last else { return nil }
        return Self.mbps(from: first, to: last)
    }

    var resultMbps: Double? {
        guard let steadyStart, let end = steadyEnd ?? recent.last else { return nil }
        return Self.mbps(from: steadyStart, to: end)
    }

    mutating func record(bytes: Int, at elapsed: TimeInterval) {
        guard elapsed >= rampUp, steadyEnd == nil else { return }
        let sample = Sample(elapsed: elapsed, bytes: bytes)
        if steadyStart == nil { steadyStart = sample }
        recent.removeAll { elapsed - $0.elapsed > window }
        recent.append(sample)
        guard let live = liveMbps else { return }
        peakMbps = max(peakMbps ?? 0, live)
    }

    mutating func endSteadyPhase(bytes: Int, at elapsed: TimeInterval) {
        guard steadyStart != nil, steadyEnd == nil else { return }
        steadyEnd = Sample(elapsed: elapsed, bytes: bytes)
    }

    private static func mbps(from start: Sample, to end: Sample) -> Double? {
        let seconds = end.elapsed - start.elapsed
        guard seconds > 0 else { return nil }
        return Double(end.bytes - start.bytes) * 8 / seconds / 1_000_000
    }
}
