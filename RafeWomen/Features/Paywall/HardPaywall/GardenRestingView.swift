//
//  GardenRestingView.swift
//  RafeWomen
//
//  Hard paywall test, screen 5: what a `test` user sees when her trial or
//  plan has ended. Nothing is deleted: her meals, plan and flowers wait.
//  She can open the garden again, restore a purchase, or take her meals
//  with her as a PDF, plan or no plan.
//

import SwiftUI
import SwiftData

struct GardenRestingView: View {
    /// Set when shown from Diagnostics, so it can be closed.
    var onClose: (() -> Void)? = nil

    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.modelContext) private var modelContext
    @Environment(\.rafeStage) private var room
    @State private var mealCount = 0
    @State private var dayCount = 0
    @State private var showPlans = false
    @State private var shareURL: RestingShareItem?
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        ZStack {
            Color.rafeLinen.ignoresSafeArea()
            // The words and the meadow, then what is hers and the way back in.
            RafeBookSpread {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        RestingMeadow()
                            .frame(height: 180)
                            .padding(.top, onClose == nil ? 36 : 8)
                            .accessibilityHidden(true)

                        Text("Your garden is resting")
                            .font(.themeSerif(size: 28, weight: .bold))
                            .foregroundStyle(Color.rafeStroke)
                            .multilineTextAlignment(.center)
                            .padding(.top, 18)
                        Text("Your plan has ended. Nothing is lost: your meals, your plan and every flower are kept, ready for when you come back.")
                            .font(.system(size: 15))
                            .foregroundStyle(Color.rafeSub)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 10)
                            .padding(.horizontal, 8)
                        if !room.isBook { keptForHer.padding(.top, 20) }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, room.isBook ? 60 : 0)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !room.isBook { waysBack }
                }
            } second: {
                ScrollView(showsIndicators: false) {
                    keptForHer
                        .padding(.horizontal, 22)
                        .padding(.top, 96)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) { waysBack }
            }
            // On an iPad the words and the way back stay together.
            .frame(maxHeight: room.isVeryTall ? 760 : .infinity)
        }
        .overlay(alignment: .topTrailing) {
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.rafeStroke)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.rafeSurf))
                }
                .buttonStyle(.rafePress)
                .accessibilityLabel("Close")
                .padding(.trailing, 16)
                .padding(.top, 8)
            }
        }
        .fullScreenCover(isPresented: $showPlans) {
            HardPaywallView(
                source: "resting",
                name: YouLogic.displayName(data),
                asksBeforeLeaving: false,
                onLeave: { showPlans = false },
                onFinish: {
                    showPlans = false
                    Task { await Gatekeeper.shared.refresh() }
                }
            )
            .rafeBookContent()
        }
        .rafePageSheet(item: $shareURL) { item in
            RestingShareSheet(url: item.url)
        }
        .onAppear {
            RafeAnalytics.capture("resting_viewed")
            loadCounts()
        }
    }

    /// Her numbers, still there.
    private var keptForHer: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                statRow("Meals logged", mealCount.formatted())
                Divider().overlay(Color.rafeHairline)
                statRow("Days in your garden", dayCount.formatted())
                Divider().overlay(Color.rafeHairline)
                statRow("Your daily target", "\(data.target.formatted()) kcal")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.rafeSurf))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.rafeHairline, lineWidth: 1))

            if let message {
                Text(message)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)
            }
        }
    }

    private var waysBack: some View {
        VStack(spacing: 4) {
            Button {
                RafeAnalytics.capture("resting_reopen_tapped")
                showPlans = true
            } label: {
                Text("Open my garden again").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(Capsule().fill(Color.rafeBrand))
            }
            .buttonStyle(.rafePress)
            HStack(spacing: 18) {
                Button("Download my meals (PDF)") { exportMeals() }
                Button("Restore") { restore() }
            }
            .font(.system(size: 14.5, weight: .semibold))
            .foregroundStyle(Color.rafeStroke)
            .frame(minHeight: 44)
            .disabled(busy)
            Text("your data is yours, plan or no plan")
                .font(.themeSerif(size: 13.5, weight: .medium).italic())
                .foregroundStyle(Color.rafeSub)
        }
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Color.rafeLinen.ignoresSafeArea(edges: .bottom))
    }

    private func statRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.system(size: 15)).foregroundStyle(Color.rafeStroke)
            Spacer()
            Text(value).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.rafeStroke)
        }
        .frame(minHeight: 46)
        .accessibilityElement(children: .combine)
    }

    private func loadCounts() {
        let descriptor = FetchDescriptor<Meal>(predicate: #Predicate<Meal> { !$0.isPantryTemplate })
        mealCount = (try? modelContext.fetchCount(descriptor)) ?? 0
        var recent = FetchDescriptor<Meal>(
            predicate: #Predicate<Meal> { !$0.isPantryTemplate },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        recent.fetchLimit = 2000
        let meals = (try? modelContext.fetch(recent)) ?? []
        let calendar = Calendar.current
        dayCount = Set(meals.map { calendar.startOfDay(for: $0.createdAt) }).count
    }

    private func exportMeals() {
        RafeAnalytics.capture("resting_export_tapped")
        let descriptor = FetchDescriptor<Meal>(
            predicate: #Predicate<Meal> { !$0.isPantryTemplate },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        let meals = (try? modelContext.fetch(descriptor)) ?? []
        if let url = MealReportPDF.fileURL(meals: meals, name: YouLogic.displayName(data)) {
            shareURL = RestingShareItem(url: url)
        } else {
            message = "The meal report could not be prepared."
        }
    }

    private func restore() {
        busy = true
        Task {
            let restored = await PremiumStatus.restore()
            busy = false
            message = restored ? nil : "No active Rafe plan was found on this Apple ID."
        }
    }
}

private struct RestingShareItem: Identifiable {
    let url: URL
    var id: URL { url }
}

private struct RestingShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// A still meadow: one flower in bloom, the rest asleep. No motion.
private struct RestingMeadow: View {
    var body: some View {
        Canvas { context, size in
            var hill = Path()
            hill.move(to: CGPoint(x: 0, y: size.height * 0.8))
            hill.addCurve(
                to: CGPoint(x: size.width, y: size.height * 0.7),
                control1: CGPoint(x: size.width * 0.3, y: size.height * 0.62),
                control2: CGPoint(x: size.width * 0.7, y: size.height * 0.82)
            )
            hill.addLine(to: CGPoint(x: size.width, y: size.height))
            hill.addLine(to: CGPoint(x: 0, y: size.height))
            hill.closeSubpath()
            context.fill(hill, with: .color(Color.rafeBrand.opacity(0.12)))

            let stems: [(x: CGFloat, top: CGFloat, r: CGFloat, awake: Bool)] = [
                (0.2, 0.52, 8, false), (0.35, 0.4, 10, false), (0.5, 0.28, 13, true),
                (0.65, 0.4, 10, false), (0.8, 0.5, 8, false),
            ]
            for stem in stems {
                let x = size.width * stem.x
                let top = size.height * stem.top
                var path = Path()
                path.move(to: CGPoint(x: x, y: size.height * 0.8))
                path.addLine(to: CGPoint(x: x, y: top))
                context.stroke(path, with: .color(Color.rafeBrand.opacity(0.55)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                let bloom = CGRect(x: x - stem.r, y: top - stem.r * 1.7, width: stem.r * 2, height: stem.r * 2)
                context.fill(Path(ellipseIn: bloom), with: .color(stem.awake ? Color.rafeAccent : Color.rafeTrack))
                if stem.awake {
                    context.fill(Path(ellipseIn: bloom.insetBy(dx: stem.r * 0.62, dy: stem.r * 0.62)), with: .color(Color.rafeButter))
                }
            }
        }
    }
}
