import SwiftUI
import StoreKit
import UIKit

@MainActor
enum RatingMoments {
    private static let lastKey = "rafe.rate.lastAsk"
    private static let countKey = "rafe.rate.askCount"
    private static let chosenKey = "rafe.rate.chosen"
    static var chosen: String? { UserDefaults.standard.string(forKey: chosenKey) }
    static var askCount: Int { UserDefaults.standard.integer(forKey: countKey) }
    private static var lastAsk: Date? { UserDefaults.standard.object(forKey: lastKey) as? Date }

    static func canAsk() -> Bool {
        guard chosen == nil, askCount < 2, Gatekeeper.shared.seedDay >= 5 else { return false }
        if let last = lastAsk, Date().timeIntervalSince(last) < 30 * 86400 { return false }
        return true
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

struct KindWordCard: View {
    var onDismiss: () -> Void
    @State private var panel = 1
    @State private var note = ""
    @State private var echoLine: String? = nil
    var body: some View {
        VStack(spacing: 0) {
            if let e = echoLine {
                Text(e).font(.system(size: 13.5, weight: .semibold, design: .serif).italic())
                    .foregroundStyle(Color.rafeBrand).multilineTextAlignment(.center)
                    .padding(.vertical, 18).transition(.opacity)
            } else if panel == 1 {
                Text("If this felt gentler than counting alone, a kind word in the App Store helps another woman find her meadow.")
                    .font(.system(size: 14.5, weight: .semibold, design: .serif).italic())
                    .foregroundStyle(Color.rafeStroke).multilineTextAlignment(.leading)
                door("Leave a kind word", brand: true) { chooseStore() }
                door("Tell Rafe privately", brand: false) {
                    RatingMoments.registerChoice("private")
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    withAnimation(.rafeFade) { panel = 2 }
                }
                Button { chooseLater() } label: {
                    Text("not now — the meadow remembers kindness either way")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(Color.rafeSub)
                        .padding(.top, 9).opacity(0.9)
                }
            } else {
                Text("What could Rafe tend better? Your note stays on this device.")
                    .font(.system(size: 14.5, weight: .semibold, design: .serif).italic())
                    .foregroundStyle(Color.rafeStroke).multilineTextAlignment(.leading)
                TextField("the water tracker confuses me…", text: $note, axis: .vertical)
                    .font(.system(size: 13, weight: .medium)).lineLimit(3...5)
                    .padding(12).background(RoundedRectangle(cornerRadius: 16).fill(Color.rafeOat))
                    .padding(.top, 12)
                door("Save privately", brand: true) { sendPrivate() }
                Button { withAnimation(.rafeFade) { panel = 1 } } label: {
                    Text("back").font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.rafeSub).padding(.top, 8)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.rafeSurf))
        .shadow(color: Color.rafeStroke.opacity(0.14), radius: 24, y: 10)
        .onAppear { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    }
    private func door(_ t: String, brand: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(t).font(.system(size: brand ? 14 : 13, weight: .semibold))
                .foregroundStyle(brand ? Color.rafeOnBrand : Color.rafeStroke)
                .frame(maxWidth: .infinity).padding(.vertical, brand ? 13 : 12)
                .background(Capsule().fill(brand ? Color.rafeBrand : Color.rafeOat))
        }.padding(.top, 12)
    }
    private func finish(_ line: String) {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        withAnimation(.rafeFade) { echoLine = line }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { onDismiss() }
    }
    private func chooseStore() {
        RatingMoments.registerChoice("store")
        if let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene }).first {
            if #available(iOS 16.4, *) { SKStoreReviewController.requestReview(in: scene) }
            else { SKStoreReviewController.requestReview() }
        } else {
            SKStoreReviewController.requestReview()
        }
        finish("thank you for helping the meadow grow 🌿")
    }
    private func sendPrivate() {
        var notes = UserDefaults.standard.array(forKey: "rafe.notes") as? [String] ?? []
        notes.append("\(Int(Date().timeIntervalSince1970))|\(note)")
        UserDefaults.standard.set(notes, forKey: "rafe.notes")
        finish("saved privately on this device — thank you for trusting Rafe.")
    }
    private func chooseLater() {
        RatingMoments.snooze()
        finish("the meadow remembers kindness either way.")
    }
}

struct KindWordHost: ViewModifier {
    @Binding var show: Bool
    var register: Bool = true
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if show {
                KindWordCard { withAnimation(.rafeFade) { show = false } }
                    .padding(.horizontal, 16).padding(.bottom, 24)
                    .transition(UIAccessibility.isReduceMotionEnabled
                        ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.rafeSpring, value: show)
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
