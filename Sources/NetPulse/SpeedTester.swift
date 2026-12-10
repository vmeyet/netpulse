import Foundation
import os

private final class ByteCounter: Sendable {
    private struct State {
        var session: URLSession?
        var total = 0
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    func add(_ count: Int, from session: URLSession) {
        state.withLock { state in
            guard state.session === session else { return }
            state.total += count
        }
    }

    func read() -> Int {
        state.withLock { $0.total }
    }

    func reset(for session: URLSession?) {
        state.withLock { $0 = State(session: session) }
    }
}

@MainActor
final class SpeedTester: NSObject, ObservableObject {
    @Published var mbps: Double = 0
    @Published var peakMbps: Double = 0
    @Published var isRunning = false
    @Published var bytesDownloaded: Int = 0
    @Published private(set) var refusal: ServerRefusal?

    private let connections = 6
    private let maxDuration: TimeInterval = 15
    // TCP ramp-up would under-read short tests on fast links.
    private let rampUp: TimeInterval = 1
    private let retryDelay: Duration = .seconds(1)
    // Cloudflare stalls on requests over ~25 MB.
    private static let chunkBytes = 25_000_000
    // Cloudflare rate-limits an IP for an hour after ~600 MB in a short window.
    private static let maxBytes = 400_000_000
    private static let chunkURL = URL(string: "https://speed.cloudflare.com/__down?bytes=\(chunkBytes)")!
    private static let fullBudget = ChunkBudget(maxBytes: maxBytes, chunkBytes: chunkBytes)

    private let counter = ByteCounter()
    private var session: URLSession?
    private var budget = SpeedTester.fullBudget
    private var sampler: Timer?
    private var startTime = Date()
    private var lastSampleBytes = 0
    private var lastSampleTime = Date()
    private var hasReading = false
    private var activity: NSObjectProtocol?

    func start() {
        guard !isRunning else { return }
        if let refusal, refusal.blocksTest(at: Date()) { return }
        refusal = nil
        isRunning = true
        hasReading = false
        bytesDownloaded = 0
        budget = Self.fullBudget

        // Background menu-bar apps get throttled by App Nap, which starves the
        // download to a trickle. Hold a user-initiated activity for the test.
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .latencyCritical],
            reason: "Running internet speed test")

        let session = makeSession()
        self.session = session
        counter.reset(for: session)
        for _ in 0..<connections { launchTask(on: session) }

        startTime = Date()
        lastSampleBytes = 0
        lastSampleTime = startTime
        startSampler()
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        sampler?.invalidate()
        sampler = nil
        session?.invalidateAndCancel()
        session = nil
        bytesDownloaded = counter.read()
        counter.reset(for: nil)
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    private func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.timeoutIntervalForRequest = 30
        config.httpMaximumConnectionsPerHost = connections
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }

    private func startSampler() {
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sample() }
        }
        RunLoop.main.add(timer, forMode: .common)
        sampler = timer
    }

    private func launchTask(on session: URLSession) {
        guard budget.canLaunch else { return }
        budget.launch()
        session.dataTask(with: Self.chunkURL).resume()
    }

    private func finishTask(on session: URLSession, after error: Error?) async {
        guard session === self.session else { return }
        budget.finish()
        if budget.isSpent { return stop() }
        if error != nil { try? await Task.sleep(for: retryDelay) }
        guard isRunning, session === self.session else { return }
        launchTask(on: session)
    }

    private func refuse(_ refusal: ServerRefusal, on session: URLSession) {
        guard session === self.session else { return }
        stop()
        self.refusal = refusal
    }

    private func sample() {
        let now = Date()
        let totalBytes = counter.read()
        let elapsed = now.timeIntervalSince(startTime)
        if elapsed > rampUp {
            record(bytes: totalBytes - lastSampleBytes, over: now.timeIntervalSince(lastSampleTime))
        }
        lastSampleBytes = totalBytes
        lastSampleTime = now
        bytesDownloaded = totalBytes

        if elapsed >= maxDuration { stop() }
    }

    private func record(bytes: Int, over seconds: TimeInterval) {
        guard seconds > 0 else { return }
        let instantMbps = Double(bytes) * 8 / seconds / 1_000_000
        mbps = hasReading ? mbps * 0.7 + instantMbps * 0.3 : instantMbps
        peakMbps = hasReading ? max(peakMbps, mbps) : mbps
        hasReading = true
    }
}

extension SpeedTester: URLSessionDataDelegate {
    nonisolated func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        guard let http = response as? HTTPURLResponse,
              let refusal = ServerRefusal(http, receivedAt: Date())
        else { return completionHandler(.allow) }
        completionHandler(.cancel)
        Task { @MainActor [weak self] in self?.refuse(refusal, on: session) }
    }

    nonisolated func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        counter.add(data.count, from: session)
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        Task { @MainActor [weak self] in
            await self?.finishTask(on: session, after: error)
        }
    }
}
