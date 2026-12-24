//
//  LearnedSheet.swift
//  RafeWomen
//
//  "What Rafe learned": the meals she has come back to, one flower each.
//  She can see all of it, open the last one to fix its numbers, or have
//  Rafe forget it.
//

import SwiftData
import SwiftUI

struct LearnedSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var memory = HabitMemory.shared
    @State private var chosen: LearnedMeal?
    @State private var editing: Meal?
    @State private var showsAll = false

    private var learned: [LearnedMeal] { memory.snapshot.learned }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                RafeSheetGrabber()
                    .frame(maxWidth: .infinity)
                Text("What Rafe learned")
                    .font(.themeSerif(size: 28, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.top, 14)
                    .accessibilityAddTraits(.isHeader)

                counter
                    .padding(.top, 16)

                Text(learned.isEmpty
                     ? "Log a meal on two different days and Rafe learns it. Then Home can offer it in one tap."
                     : "The one you usually have waits on Home at its time, ready in one tap and without an analysis.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)
                    .padding(.horizontal, 4)

                if !learned.isEmpty {
                    Text("The ones you come back to")
                        .rafeEyebrow()
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.top, 22)
                    list
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .background(Theme.background.ignoresSafeArea())
        .confirmationDialog(
            chosen?.title ?? "",
            isPresented: Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } }),
            titleVisibility: .visible,
            presenting: chosen
        ) { meal in
            Button("Edit the last one") { edit(meal) }
            Button("Forget this meal", role: .destructive) { forget(meal) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Forgetting only stops Rafe from offering it. Your diary stays as it is.")
        }
        .rafePageSheet(item: $editing) { meal in
            MealQuickEditSheet(meal: meal) {
                try? MealRepository(modelContext: modelContext).update(meal)
                memory.refresh(container: modelContext.container)
            }
            .rafeCenteredContent()
        }
        .task {
            memory.refresh(container: modelContext.container)
            RafeAnalytics.capture("learned_opened")
        }
    }

    private var counter: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(learned.count)")
                    .font(.themeSerif(size: 56, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText())
                Text(learned.count == 1 ? "meal, by heart" : "of your meals, by heart")
                    .font(.themeSerif(size: 20, weight: .medium, italic: true))
                    .foregroundStyle(Theme.accent)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 18)
            LearnedMeadow(count: learned.count)
                .frame(height: 124)
        }
        .padding(.top, 16)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var list: some View {
        let shown = showsAll ? learned : Array(learned.prefix(4))
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, meal in
                Button { chosen = meal } label: { row(meal, index: index) }
                    .buttonStyle(.rafePress)
                    .accessibilityHint(Text("Edit or forget"))
                if index < shown.count - 1 {
                    Rectangle().fill(Theme.hairline).frame(height: 1)
                }
            }
            if learned.count > 4, !showsAll {
                Button {
                    withAnimation(reduceMotion ? nil : .rafeSpring) { showsAll = true }
                } label: {
                    Text("See all \(learned.count)").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 46)
                        .background(Capsule().fill(Theme.surfaceInset))
                        .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
                }
                .buttonStyle(.rafePress)
                .padding(.top, 14)
            }
            Text("Tap a meal to edit it, or to have Rafe forget it.")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .padding(.top, 14)
                .padding(.horizontal, 4)
        }
        .padding(.top, 4)
    }

    private func row(_ meal: LearnedMeal, index: Int) -> some View {
        HStack(spacing: 13) {
            GardenBloomShape(petalCount: LearnedMeadow.petals(index))
                .fill(LearnedMeadow.color(index))
                .overlay { Circle().fill(LearnedMeadow.centre(index)).frame(width: 8, height: 8) }
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(meal.title)
                    .font(.themeSerif(size: 17, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.leading)
                Text(detail(meal))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)
            Text("\(meal.kcal) kcal")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.vertical, 11)
        .frame(minHeight: 66)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func detail(_ meal: LearnedMeal) -> String {
        guard let minute = meal.usualMinute else { return "\(meal.count) times" }
        return "\(meal.count) times · near \(RafeClock.text(minute))"
    }

    private func edit(_ learned: LearnedMeal) {
        let id = learned.latestMealID
        var descriptor = FetchDescriptor<Meal>(predicate: #Predicate<Meal> { $0.id == id })
        descriptor.fetchLimit = 1
        let meal = try? modelContext.fetch(descriptor).first
        // The dialog has to leave before a sheet can come up.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { editing = meal }
    }

    private func forget(_ meal: LearnedMeal) {
        RootIndex.shared.forget(key: meal.key)
        memory.refresh(container: modelContext.container)
    }
}

/// Minutes after midnight, the way her iPhone writes times.
enum RafeClock {
    static func text(_ minute: Int) -> String {
        let date = Calendar.current.date(bySettingHour: (minute / 60) % 24, minute: minute % 60, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}

/// One flower for each meal Rafe knows, up to a full meadow.
struct LearnedMeadow: View {
    let count: Int

    /// x and y as fractions of the width and height, radius, in planting order.
    private static let places: [(x: CGFloat, y: CGFloat, r: CGFloat)] = [
        (0.52, 0.32, 12), (0.24, 0.36, 12), (0.80, 0.38, 11), (0.38, 0.44, 11),
        (0.66, 0.50, 10), (0.10, 0.46, 11), (0.90, 0.46, 10), (0.31, 0.60, 9),
        (0.46, 0.60, 9), (0.17, 0.62, 9), (0.73, 0.64, 9), (0.59, 0.62, 9),
        (0.43, 0.20, 10), (0.86, 0.64, 9), (0.05, 0.64, 8), (0.95, 0.62, 8)
    ]
    private static let petalCounts = [5, 4, 3, 6]

    static func petals(_ index: Int) -> Int { petalCounts[index % petalCounts.count] }
    static func color(_ index: Int) -> Color {
        [Theme.accentRose, Theme.periwinkle, Theme.butter][index % 3]
    }
    static func centre(_ index: Int) -> Color { index % 3 == 2 ? Theme.accentRose : Theme.butter }

    var body: some View {
        Canvas { context, size in
            let ground = size.height * 0.84
            let shown = Array(Self.places.prefix(max(count, 0)).enumerated())
            for (_, place) in shown {
                let x = place.x * size.width
                let y = place.y * size.height
                var stem = Path()
                stem.move(to: CGPoint(x: x, y: y + 3))
                stem.addQuadCurve(to: CGPoint(x: x, y: ground + 6), control: CGPoint(x: x + 3, y: (y + ground) / 2))
                context.stroke(stem, with: .color(Theme.accent.opacity(0.62)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
            var hill = Path()
            hill.move(to: CGPoint(x: 0, y: ground))
            hill.addCurve(
                to: CGPoint(x: size.width * 0.55, y: ground - 1),
                control1: CGPoint(x: size.width * 0.2, y: ground - 13),
                control2: CGPoint(x: size.width * 0.38, y: ground - 7)
            )
            hill.addCurve(
                to: CGPoint(x: size.width, y: ground - 9),
                control1: CGPoint(x: size.width * 0.72, y: ground + 5),
                control2: CGPoint(x: size.width * 0.88, y: ground - 6)
            )
            hill.addLine(to: CGPoint(x: size.width, y: size.height))
            hill.addLine(to: CGPoint(x: 0, y: size.height))
            hill.closeSubpath()
            context.fill(hill, with: .color(Theme.surface))
            context.fill(hill, with: .color(Theme.accent.opacity(0.18)))
            for (index, place) in shown {
                let centre = CGPoint(x: place.x * size.width, y: place.y * size.height)
                let box = CGRect(x: centre.x - place.r, y: centre.y - place.r, width: place.r * 2, height: place.r * 2)
                context.fill(GardenBloomShape(petalCount: Self.petals(index)).path(in: box), with: .color(Self.color(index)))
                let dot = place.r * 0.27
                context.fill(
                    Path(ellipseIn: CGRect(x: centre.x - dot, y: centre.y - dot, width: dot * 2, height: dot * 2)),
                    with: .color(Self.centre(index))
                )
            }
        }
        .accessibilityHidden(true)
    }
}
