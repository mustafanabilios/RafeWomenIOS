//
//  HitchMeter.swift
//  RafeWomen
//
//  A smoothness meter for TestFlight testing without a Mac. Off by default:
//  nothing runs and nothing shows until it's switched on from the hidden
//  diagnostics sheet (long-press App Icon in You).
//
//  When on, a display link compares each frame with the moment it was due.
//  Late time adds up per screen as Apple's "hitch time ratio": milliseconds
//  of hitching per second of use. Under 5 ms/s feels smooth; over 10 ms/s
//  people notice.
//

import QuartzCore
import SwiftUI
import UIKit

final class HitchMeter: NSObject {
    static let shared = HitchMeter()
    static let enabledKey = "rafe.diag.hitchMeter"

    struct Screen: Identifiable, Equatable {
        let name: String
        var seconds: Double = 0
        var hitchSeconds: Double = 0
        var worst: Double = 0
        var frames = 0
        var id: String { name }

        /// Milliseconds of hitching per second on this screen.
        var ratio: Double { seconds > 0 ? hitchSeconds * 1000 / seconds : 0 }
    }

    private(set) var screens: [String: Screen] = [:]
    private var stack: [String] = []
    private var link: CADisplayLink?
    private var lastTarget: CFTimeInterval = 0
    private var lastTimestamp: CFTimeInterval = 0

    var isEnabled: Bool { UserDefaults.standard.bool(forKey: Self.enabledKey) }

    private var current: String { stack.last ?? "Other" }

    func setEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
        enabled ? start() : stop()
    }

    /// Called once at launch: resumes measuring if it was left on.
    func resumeIfEnabled() {
        if isEnabled { start() }
    }

    func enter(_ name: String) {
        stack.append(name)
        resetTiming()
    }

    func leave(_ name: String) {
        if let index = stack.lastIndex(of: name) { stack.remove(at: index) }
        resetTiming()
    }

    func reset() {
        screens = [:]
        resetTiming()
    }

    var report: String {
        let rows = screens.values.sorted { $0.ratio > $1.ratio }.map {
            String(format: "%@: %.1f ms/s · worst %.0f ms · %.0f s",
                   $0.name, $0.ratio, $0.worst * 1000, $0.seconds)
        }
        let device = UIDevice.current.model + " iOS " + UIDevice.current.systemVersion
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return (["Rafe smoothness · \(version) (\(build)) · \(device)"] + rows).joined(separator: "\n")
    }

    private func start() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
        resetTiming()
    }

    private func stop() {
        link?.invalidate()
        link = nil
    }

    private func resetTiming() {
        lastTarget = 0
        lastTimestamp = 0
    }

    @objc private func tick(_ link: CADisplayLink) {
        defer {
            lastTarget = link.targetTimestamp
            lastTimestamp = link.timestamp
        }
        guard lastTarget > 0, lastTimestamp > 0 else { return }
        let elapsed = link.timestamp - lastTimestamp
        // Ignore pauses longer than a second (app in background, alerts).
        guard elapsed > 0, elapsed < 1 else { return }
        let late = max(link.timestamp - lastTarget, 0)
        var screen = screens[current] ?? Screen(name: current)
        screen.seconds += elapsed
        screen.frames += 1
        if late > 0.0005 {
            screen.hitchSeconds += late
            screen.worst = max(screen.worst, late)
        }
        screens[current] = screen
    }
}

// MARK: - Naming a screen

private struct HitchScreenModifier: ViewModifier {
    let name: String

    func body(content: Content) -> some View {
        content
            .onAppear { HitchMeter.shared.enter(name) }
            .onDisappear { HitchMeter.shared.leave(name) }
    }
}

extension View {
    /// Names this screen in the smoothness meter. Costs nothing when the meter is off.
    func hitchScreen(_ name: String) -> some View {
        modifier(HitchScreenModifier(name: name))
    }
}

// MARK: - The diagnostics section

struct HitchMeterSection: View {
    @AppStorage(HitchMeter.enabledKey) private var enabled = false
    @State private var screens: [HitchMeter.Screen] = []

    var body: some View {
        Section {
            Toggle("Measure smoothness", isOn: Binding(
                get: { enabled },
                set: { HitchMeter.shared.setEnabled($0); enabled = $0 }
            ))
            if enabled {
                if screens.isEmpty {
                    Text("Use the app for a minute, then come back here.")
                        .foregroundStyle(.secondary)
                }
                ForEach(screens) { screen in
                    HStack {
                        Circle()
                            .fill(color(for: screen.ratio))
                            .frame(width: 10, height: 10)
                        Text(screen.name)
                        Spacer()
                        Text(String(format: "%.1f ms/s", screen.ratio))
                            .monospacedDigit()
                        Text(String(format: "%.0f ms", screen.worst * 1000))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                Button("Refresh") { load() }
                ShareLink(item: HitchMeter.shared.report) {
                    Label("Send the numbers", systemImage: "square.and.arrow.up")
                }
                Button("Start over", role: .destructive) {
                    HitchMeter.shared.reset()
                    load()
                }
            }
        } header: {
            Text("Smoothness")
        } footer: {
            Text("Milliseconds of stutter per second on each screen, and the worst single stutter. Green is under 5, amber under 10.")
        }
        .onAppear { load() }
    }

    private func load() {
        screens = HitchMeter.shared.screens.values.sorted { $0.ratio > $1.ratio }
    }

    private func color(for ratio: Double) -> Color {
        switch ratio {
        case ..<5: return .green
        case ..<10: return .orange
        default: return .red
        }
    }
}
