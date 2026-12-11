import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

@main
struct NetPulseApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var tester = SpeedTester()
    @StateObject private var monitor = StatusMonitor()

    var body: some Scene {
        MenuBarExtra {
            DropdownView(tester: tester, monitor: monitor)
        } label: {
            if tester.isRunning || tester.mbps != nil {
                Text("\(reading(tester.mbps, format: "%.0f")) Mbps")
            } else {
                Image(systemName: "speedometer")
            }
        }
        // .window runs a real SwiftUI view and lets us detect open/close.
        .menuBarExtraStyle(.window)
    }
}

private func reading(_ mbps: Double?, format: String) -> String {
    mbps.map { String(format: format, $0) } ?? "—"
}

struct DropdownView: View {
    @ObservedObject var tester: SpeedTester
    @ObservedObject var monitor: StatusMonitor

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Image(systemName: "speedometer")
                Text("Internet Speed").font(.headline)
                Spacer()
            }

            VStack(spacing: 2) {
                Text(reading(tester.mbps, format: "%.1f"))
                    .font(.system(size: 46, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("Mbps  ·  download")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // Scaled against peak so the bar stays lively on any link.
            ProgressView(value: min(tester.mbps ?? 0, barTotal), total: barTotal)
                .tint(.green)

            HStack {
                Label("peak \(reading(tester.peakMbps, format: "%.0f"))", systemImage: "arrow.up.forward")
                Spacer()
                Label(String(format: "%.0f MB", Double(tester.bytesDownloaded) / 1_000_000),
                      systemImage: "arrow.down.circle")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Divider()

            ServicesSection(monitor: monitor)

            Divider()

            HStack {
                if tester.isRunning {
                    ProgressView().controlSize(.small)
                    Text("Testing…").font(.caption).foregroundStyle(.secondary)
                } else if let refusal = tester.refusal {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(refusal.message(at: context.date)).font(.caption).foregroundStyle(.orange)
                    }
                } else {
                    Text("Stopped").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(.borderless)
                    .font(.caption)
            }
        }
        .padding(16)
        .frame(width: 300)
        .onPopupToggle(popupToggled)
    }

    private var barTotal: Double {
        max(tester.peakMbps ?? 0, 1)
    }

    private func popupToggled(isOpen: Bool) {
        if isOpen {
            tester.start()
            Task { await monitor.refresh() }
        } else {
            tester.stop()
        }
    }
}
