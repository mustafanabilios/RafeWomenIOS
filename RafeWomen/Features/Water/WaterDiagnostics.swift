import SwiftUI
import Foundation
import os

enum WaterGate {
    static let key = "rafe.water.enabled"
    static var enabled: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
    static func set(_ v: Bool) { UserDefaults.standard.set(v, forKey: key) }
}

enum WaterDiagnostics {
    static let matchedGeometryKey = "rafe.water.diagnostics.matchedGeometry"
    static let timelineChipsKey = "rafe.water.diagnostics.timelineChips"
    static let waveBubblesKey = "rafe.water.diagnostics.waveBubbles"
    static let lastMarkerKey = "rafe.water.diagnostics.lastMarker"
    static let renderedKey = "rafe.water.rendered"
    private static let hotMarkerThrottleKey = "rafe.water.diagnostics.hotMarkerThrottle"

    static func log(_ marker: String) {
        #if DEBUG
        print(marker)
        #endif
        let defaults = UserDefaults.standard
        if marker == "WATER:bottle-geometry" || marker == "WATER:wave-path" {
            let now = ProcessInfo.processInfo.systemUptime
            let last = defaults.double(forKey: hotMarkerThrottleKey)
            guard last == 0 || now < last || now - last >= 0.25 else { return }
            defaults.set(now, forKey: hotMarkerThrottleKey)
        }
        if defaults.string(forKey: lastMarkerKey) != marker {
            defaults.set(marker, forKey: lastMarkerKey)
        }
    }

    static func markHomeRendered() {
        UserDefaults.standard.set(true, forKey: renderedKey)
    }

    static func clearHomeRendered() {
        UserDefaults.standard.set(false, forKey: renderedKey)
    }

    static func recoverIfHomeWasRendered() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: renderedKey) else { return }
        defaults.set(false, forKey: renderedKey)
        WaterGate.set(false)
        log("WATER:sentinel-tripped")
    }

    static func configureDebugDefaultIfNeeded() {
        #if DEBUG
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: WaterGate.key) == nil else { return }
        WaterGate.set(true)
        log("WATER:debug-default-enabled")
        #endif
    }

    static func clearLastMarker() {
        UserDefaults.standard.removeObject(forKey: lastMarkerKey)
    }
}

struct WaterDiagnosticsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var waterEnabled = WaterGate.enabled
    @AppStorage(WaterDiagnostics.timelineChipsKey) private var timelineChipsEnabled = true
    @AppStorage(WaterDiagnostics.waveBubblesKey) private var waveBubblesEnabled = true
    @AppStorage(WaterDiagnostics.lastMarkerKey) private var lastMarker = ""
    @AppStorage(RafeSheetGrowth.key) private var addMealGrows = true
    /// Paywall test previews. Presented from here, not from inside the
    /// Form: a cover attached to a Form section is copied onto every row,
    /// and the copies fight and close everything.
    @State private var paywallPreview: PaywallPreview?

    var body: some View {
        NavigationStack {
            Form {
                HitchMeterSection()

                Section {
                    Toggle("Add meal grows from the + button", isOn: $addMealGrows)
                } header: {
                    Text("Motion")
                } footer: {
                    Text("Off uses the ordinary sheet, to compare the two.")
                }

                HabitsTestSection()
                AddMealLayoutTestSection()
                PaywallModelTestSection(preview: $paywallPreview)

                Section("Water isolation") {
                    Toggle("Water card", isOn: Binding(
                        get: { waterEnabled },
                        set: { enabled in
                            WaterGate.set(enabled)
                            waterEnabled = enabled
                        }
                    ))
                    .accessibilityHint("Turns the Home water feature on or off.")
                }

                Section("Water diagnostics") {
                    Toggle("Timeline chips", isOn: $timelineChipsEnabled)
                    Toggle("Wave + bubbles animation", isOn: $waveBubblesEnabled)
                }

                Section("Last water stage") {
                    Text(lastMarker.isEmpty ? "No WATER stage recorded yet." : lastMarker)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                    Button("Clear last stage") {
                        WaterDiagnostics.clearLastMarker()
                        lastMarker = ""
                    }
                }

                Section {
                    Text("Enable one diagnostic at a time and visit Home. The last WATER stage is saved here on your iPhone. If the Home water card was still rendered at the last launch, Water turns off once so you can return to Diagnostics.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Diagnostics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .tint(Color.rafeBrand)
        }
        .fullScreenCover(item: $paywallPreview) { preview in
            PaywallPreviewScreen(preview: preview) { paywallPreview = nil }
                .rafeCenteredContent()
        }
    }
}

enum WaterHero {
    static let spring = Animation.spring(response: 0.55, dampingFraction: 0.86)
    private static let cardReduceMotionID = "rafe.water.hero.card.reduce-motion"
    private static let screenReduceMotionID = "rafe.water.hero.screen.reduce-motion"

    static func cardID(reduceMotion: Bool) -> String {
        reduceMotion ? cardReduceMotionID : "rafe.water.hero.bottle"
    }

    static func screenID(reduceMotion: Bool) -> String {
        reduceMotion ? screenReduceMotionID : "rafe.water.hero.bottle"
    }

    static func animation(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.22) : spring
    }

    #if DEBUG
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "RafeWomen",
        category: "WATER-HERO"
    )

    static func logFrame(_ label: String, _ frame: CGRect) {
        let values = String(
            format: "x=%.1f y=%.1f w=%.1f h=%.1f",
            Double(frame.minX), Double(frame.minY), Double(frame.width), Double(frame.height)
        )
        logger.debug("WATER-HERO \(label, privacy: .public) \(values, privacy: .public)")
    }
    #else
    static func logFrame(_ label: String, _ frame: CGRect) {}
    #endif
}

struct WaterHeroHold: View {
    var body: some View {
        Color.clear
            .frame(width: 72, height: 151)
            .accessibilityHidden(true)
    }
}

/// Keeps the card bottle alive (fully visible) for the length of the hero
/// animation when it is removed on open, so matched geometry has a "from"
/// frame and the bottle flies card -> screen. Insertion on close is
/// visually identical to `.identity` (0.999 vs 1 opacity).
private struct WaterHeroHoldModifier: ViewModifier {
    let opacity: Double

    func body(content: Content) -> some View {
        content.opacity(opacity)
    }
}

extension AnyTransition {
    static var waterHeroHold: AnyTransition {
        .modifier(active: WaterHeroHoldModifier(opacity: 0.999),
                  identity: WaterHeroHoldModifier(opacity: 1))
    }
}

extension View {
    func waterHeroDebugFrame(_ label: String) -> some View {
        #if DEBUG
        onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            WaterHero.logFrame(label, frame)
        }
        #else
        self
        #endif
    }
}
