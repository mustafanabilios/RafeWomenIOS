import SwiftUI
import StoreKit
import UIKit

/// When Rafe may ask for a kind word, and what she answered.
///
/// The main moment is right after a meal lands on Home, on her 3rd, 10th and
/// 30th day with Rafe: she has just seen it work, and nothing else is on
/// screen. Never twice in 30 days, never after she has answered, three asks
/// at most. The You page keeps a one-tap way in for anyone, any day.
@MainActor
enum RatingMoments {
    private static let lastKey = "rafe.rate.lastAsk"
    private static let countKey = "rafe.rate.askCount"
    private static let chosenKey = "rafe.rate.chosen"
    /// Logged days that earn each ask.
    private static let loggedDayMilestones = [3, 10, 30]
    /// The App Store's own review page for Rafe: stars and words in one place.
    static let writeReviewURL = URL(string: "https://apps.apple.com/app/id6821346711?action=write-review")!

    static var chosen: String? { UserDefaults.standard.string(forKey: chosenKey) }
    static var askCount: Int { UserDefaults.standard.integer(forKey: countKey) }
    private static var lastAsk: Date? { UserDefaults.standard.object(forKey: lastKey) as? Date }

    static func canAsk() -> Bool {
        guard chosen == nil, askCount < loggedDayMilestones.count, Gatekeeper.shared.seedDay >= 3 else { return false }
        if let last = lastAsk, Date().timeIntervalSince(last) < 30 * 86400 { return false }
        return true
    }

    /// Right after a meal is logged, once she has used Rafe on enough days.
    static func shouldAskAfterMeal(loggedDays: Int) -> Bool {
        guard canAsk(), !RafeSession.isFirstSession else { return false }
        return loggedDays >= loggedDayMilestones[askCount]
    }

    static func shouldAskBouquet(bouquets: Int) -> Bool {
        canAsk() && bouquets >= 1 && Gatekeeper.shared.seedDay >= 6
    }
    static func shouldAskHarvest() -> Bool { canAsk() && HarvestLogic.shown }
    static func shouldAskShare() -> Bool { canAsk() }
    static func registerAsk() {
        UserDefaults.standard.set(Date(), forKey: lastKey)
        UserDefaults.standard.set(askCount + 1, forKey: countKey)
    }
    static func snooze() { UserDefaults.standard.set(Date(), forKey: lastKey) }
    static func registerChoice(_ c: String) { UserDefaults.standard.set(c, forKey: chosenKey) }
}

/// The kind-word sheet: Rafe's own icon in a small meadow, a warm ask, and one
/// tap to the App Store's review page.
struct KindWordCard: View {
    var onDismiss: () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var icons = AppIconStore.shared
    @State private var bloom = false
    @State private var thanks = false
    @State private var awaitingReturn = false
    @State private var leftForStore = false

    /// Presented with `.rafeSheet` by `KindWordHost` — a bottom sheet
    /// (see DesignSystem/RafeSheet.swift) with the shared chrome.
    var body: some View {
        RafeSheetChrome {
            VStack(spacing: 0) {
                KindWordArt(icon: icons.current, bloom: bloom || reduceMotion)
                if thanks {
                    thankYou
                } else {
                    invitation
                }
            }
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            RafeFeedback.haptic(.soft())
            withAnimation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.78)) {
                bloom = true
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard awaitingReturn else { return }
            if phase != .active {
                leftForStore = true
            } else if leftForStore {
                awaitingReturn = false
                showThanks()
            }
        }
    }

    private var invitation: some View {
        VStack(spacing: 0) {
            Text("Give Rafe a kind word")
                .font(.themeSerif(size: 24, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 20)
            Text("Rafe is small and made with care. If it has made your days feel a little gentler, a few words from you on the App Store help another woman find her way here.")
                .font(.themeSans(size: 15, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            Text("Every review is read — every single one.")
                .font(.themeSerif(size: 15, weight: .semibold).italic())
                .foregroundStyle(Color.rafeBrand)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            Button { leaveKindWord() } label: {
                Label("Leave a kind word", systemImage: "heart.fill")
            }
            .buttonStyle(KindWordPrimaryButtonStyle())
            .accessibilityHint("Opens the App Store review page")
            .padding(.top, 22)
            Text("Opens the App Store · takes a minute")
                .font(.themeSans(size: 12, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
            Button("Not now") { notNow() }
                .buttonStyle(RafeSheetSecondaryButtonStyle())
                .padding(.top, 14)
            Button { tellUs() } label: {
                Text("Have an idea for Rafe? Tell us")
                    .font(.themeSans(size: 13, weight: .semibold))
                    .foregroundStyle(Color.rafeSub)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.rafePress)
            .padding(.top, 2)
        }
        .transition(.opacity)
    }

    private var thankYou: some View {
        VStack(spacing: 8) {
            Text("Thank you")
                .font(.themeSerif(size: 24, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .accessibilityAddTraits(.isHeader)
            Text("Kind words travel far. Yours may be the reason another woman finds Rafe.")
                .font(.themeSans(size: 15, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 20)
        .padding(.bottom, 14)
        .transition(.opacity)
    }

    // MARK: - Actions

    /// One tap: straight to the App Store's review page, where the stars and
    /// the words live together. Thanks her when she comes back.
    private func leaveKindWord() {
        RatingMoments.registerChoice("store")
        RafeFeedback.haptic(.soft())
        awaitingReturn = true
        leftForStore = false
        openURL(RatingMoments.writeReviewURL) { accepted in
            guard !accepted else { return }
            // No App Store to open: ask in place instead.
            Task { @MainActor in
                awaitingReturn = false
                if let scene = UIApplication.shared.connectedScenes
                    .compactMap({ $0 as? UIWindowScene })
                    .first(where: { $0.activationState == .foregroundActive }) {
                    AppStore.requestReview(in: scene)
                }
                showThanks()
            }
        }
        // If the App Store never took over, still close kindly.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            guard awaitingReturn, !leftForStore else { return }
            awaitingReturn = false
            showThanks()
        }
    }

    private func showThanks() {
        RafeFeedback.haptic(.success)
        withAnimation(.rafeFade) { thanks = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { onDismiss() }
    }

    private func notNow() {
        RatingMoments.snooze()
        onDismiss()
    }

    private func tellUs() {
        RatingMoments.registerChoice("private")
        openURL(RafeLegal.supportURL)
        onDismiss()
    }
}

/// The kind word's main button: taller than a standard sheet button.
private struct KindWordPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.themeSans(size: 17, weight: .semibold))
            .foregroundStyle(Color.rafeOnBrand)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Capsule().fill(Color.rafeBrand))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

// MARK: - Artwork

/// The app's own icon resting in a small meadow: two soft hills, a few of the
/// Garden's flowers and three sparkles, all in the selected theme.
struct KindWordArt: View {
    let icon: AppIconOption
    var bloom: Bool = true

    private struct Spot {
        let x: CGFloat
        let y: CGFloat
        let size: CGFloat
        let tone: Int
    }

    private static let flowerSpots: [Spot] = [
        Spot(x: 0.11, y: 0.74, size: 20, tone: 0),
        Spot(x: 0.23, y: 0.86, size: 14, tone: 1),
        Spot(x: 0.34, y: 0.78, size: 11, tone: 2),
        Spot(x: 0.70, y: 0.82, size: 12, tone: 1),
        Spot(x: 0.81, y: 0.70, size: 21, tone: 0),
        Spot(x: 0.92, y: 0.86, size: 14, tone: 2)
    ]

    private static let sparkleSpots: [Spot] = [
        Spot(x: 0.30, y: 0.24, size: 13, tone: 1),
        Spot(x: 0.69, y: 0.30, size: 10, tone: 0),
        Spot(x: 0.62, y: 0.11, size: 7, tone: 3)
    ]

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color.rafeLinen, Color.rafeOat], startPoint: .top, endPoint: .bottom)
            KindWordHill(crest: 0.50, dip: 0.70)
                .fill(Color.rafeBrand.opacity(0.10))
            KindWordHill(crest: 0.66, dip: 0.86)
                .fill(Color.rafeBrand.opacity(0.17))
            GeometryReader { geo in
                ForEach(Self.flowerSpots.indices, id: \.self) { index in
                    let spot = Self.flowerSpots[index]
                    KindWordFlower(petals: tone(spot.tone), size: spot.size)
                        .scaleEffect(bloom ? 1 : 0.2)
                        .opacity(bloom ? 1 : 0)
                        .animation(.spring(response: 0.55, dampingFraction: 0.7).delay(0.12 + Double(index) * 0.05),
                                   value: bloom)
                        .position(x: geo.size.width * spot.x, y: geo.size.height * spot.y)
                }
                ForEach(Self.sparkleSpots.indices, id: \.self) { index in
                    let spot = Self.sparkleSpots[index]
                    KindWordSparkle()
                        .fill(tone(spot.tone))
                        .frame(width: spot.size, height: spot.size)
                        .opacity(bloom ? 1 : 0)
                        .animation(.easeOut(duration: 0.4).delay(0.3 + Double(index) * 0.08), value: bloom)
                        .position(x: geo.size.width * spot.x, y: geo.size.height * spot.y)
                }
            }
            AppIconThumb(option: icon, size: 84)
                .shadow(color: Color.rafeStroke.opacity(0.18), radius: 14, y: 8)
                .scaleEffect(bloom ? 1 : 0.88)
                .offset(y: -6)
        }
        .frame(height: 156)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityHidden(true)
    }

    private func tone(_ index: Int) -> Color {
        switch index {
        case 0: return Color.rafeAccent
        case 1: return Color.rafeButter
        case 2: return Color.rafePeri
        default: return Color.rafeBrand.opacity(0.6)
        }
    }
}

/// A hill across the art: from the left edge at `crest`, dipping toward
/// `dip`, as fractions of the height.
private struct KindWordHill: Shape {
    let crest: CGFloat
    let dip: CGFloat

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + h * dip))
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + h * (dip - 0.06)),
            control1: CGPoint(x: rect.minX + w * 0.32, y: rect.minY + h * crest),
            control2: CGPoint(x: rect.minX + w * 0.66, y: rect.minY + h * (dip + 0.10))
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// One of the Garden's flowers on a short stem.
private struct KindWordFlower: View {
    let petals: Color
    let size: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            GardenBloomShape(petalCount: 5)
                .fill(petals)
                .overlay {
                    Circle()
                        .fill(Color.rafeButter)
                        .frame(width: size * 0.28, height: size * 0.28)
                }
                .frame(width: size, height: size)
            Capsule()
                .fill(Color.rafeBrand.opacity(0.45))
                .frame(width: 1.5, height: size * 0.6)
        }
    }
}

/// A four-point sparkle.
private struct KindWordSparkle: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let rx = rect.width / 2, ry = rect.height / 2
        var path = Path()
        path.move(to: CGPoint(x: c.x, y: c.y - ry))
        path.addQuadCurve(to: CGPoint(x: c.x + rx, y: c.y), control: c)
        path.addQuadCurve(to: CGPoint(x: c.x, y: c.y + ry), control: c)
        path.addQuadCurve(to: CGPoint(x: c.x - rx, y: c.y), control: c)
        path.addQuadCurve(to: CGPoint(x: c.x, y: c.y - ry), control: c)
        path.closeSubpath()
        return path
    }
}

/// Shows the kind-word card as a Rafe bottom sheet. A swipe down counts as
/// "not now": the ask is already recorded when the sheet appears.
struct KindWordHost: ViewModifier {
    @Binding var show: Bool
    var register: Bool = true
    func body(content: Content) -> some View {
        content
            .rafeSheet(isPresented: $show) {
                KindWordCard { show = false }
            }
            .onChange(of: show) { _, v in
                if v && register { RatingMoments.registerAsk() }
            }
    }
}
extension View {
    func kindWordHost(show: Binding<Bool>, register: Bool = true) -> some View {
        modifier(KindWordHost(show: show, register: register))
    }
}
