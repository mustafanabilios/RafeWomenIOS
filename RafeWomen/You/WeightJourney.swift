import Foundation
import SwiftUI
import Charts
import UIKit

struct WeightRecord: Codable, Identifiable, Hashable {
    let id: UUID
    let date: Date
    let kg: Double

    init(id: UUID = UUID(), date: Date = .now, kg: Double) {
        self.id = id
        self.date = date
        self.kg = kg
    }
}

struct WeightHistorySnapshot: Codable {
    var entries: [WeightRecord]
    var goalKilograms: Double?
}

final class WeightStore: ObservableObject {
    static let shared = WeightStore()

    private let entriesKey = "rafe.weightJourney.history.v1"
    private let goalKey = "rafe.weightJourney.goal.v1"
    private let migrationKey = "rafe.weightJourney.legacyMigration.v1"

    @Published private(set) var entries: [WeightRecord] = []
    @Published private(set) var goalKilograms: Double?
    @Published private(set) var saveCount = 0

    private init() {
        if let data = UserDefaults.standard.data(forKey: entriesKey),
           let snapshot = try? JSONDecoder().decode(WeightHistorySnapshot.self, from: data) {
            entries = snapshot.entries.sorted { $0.date < $1.date }
            goalKilograms = snapshot.goalKilograms
        } else {
            goalKilograms = UserDefaults.standard.object(forKey: goalKey) as? Double
        }
    }

    @discardableResult
    func log(_ kilograms: Double, at date: Date = .now) -> WeightRecord? {
        guard (30...300).contains(kilograms) else { return nil }
        let entry = WeightRecord(date: date, kg: kilograms)
        mergeEntries([entry])
        Task { @MainActor in RafeFeedback.haptic(.success) }
        NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
        return entry
    }

    func setGoal(_ kilograms: Double?) {
        if let kilograms, !(30...300).contains(kilograms) { return }
        goalKilograms = kilograms
        persist()
    }

    func clear() {
        let hadEntries = !entries.isEmpty
        entries = []
        goalKilograms = nil
        persist()
        if hadEntries { saveCount += 1 }
    }

    func importLegacyEntries(_ entries: [WeightRecord]) {
        guard !entries.isEmpty else { return }
        mergeEntries(entries)
    }

    func migrateLegacyOnce(onboardingEntries: [YouLogic.WeightEntry], swiftDataEntries: [WeightRecord]) {
        let alreadyMigrated = UserDefaults.standard.bool(forKey: migrationKey)
        let onboarding = alreadyMigrated
            ? []
            : onboardingEntries.map { WeightRecord(id: $0.id, date: $0.date, kg: $0.kg) }
        mergeEntries(onboarding + swiftDataEntries)
        if !alreadyMigrated { UserDefaults.standard.set(true, forKey: migrationKey) }
    }

    var currentKilograms: Double? { entries.last?.kg }

    var delta30: Double? {
        guard let latest = entries.last,
              let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: latest.date),
              let earlier = entries.last(where: { $0.date <= cutoff }) else { return nil }
        return latest.kg - earlier.kg
    }

    var syncSnapshot: WeightHistorySnapshot {
        WeightHistorySnapshot(entries: entries, goalKilograms: goalKilograms)
    }

    func mergeSyncedSnapshot(_ snapshot: WeightHistorySnapshot) {
        mergeEntries(snapshot.entries)
        goalKilograms = snapshot.goalKilograms
        persist()
    }

    private func mergeEntries(_ incoming: [WeightRecord]) {
        var merged = entries
        for candidate in incoming {
            guard !merged.contains(where: { existing in
                existing.id == candidate.id ||
                (abs(existing.date.timeIntervalSince(candidate.date)) < 1 && abs(existing.kg - candidate.kg) < 0.01)
            }) else { continue }
            merged.append(candidate)
        }
        let didAddEntries = merged.count > entries.count
        entries = merged.sorted { $0.date < $1.date }
        persist()
        if didAddEntries { saveCount += 1 }
    }

    private func persist() {
        let snapshot = WeightHistorySnapshot(entries: entries, goalKilograms: goalKilograms)
        guard let encoded = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(encoded, forKey: entriesKey)
        UserDefaults.standard.set(goalKilograms, forKey: goalKey)
    }
}

enum WeightJourneyRange: String, CaseIterable, Identifiable, Hashable {
    case week, month, quarter, all

    var id: String { rawValue }
    var title: String {
        switch self {
        case .week: "7D"
        case .month: "30D"
        case .quarter: "90D"
        case .all: "All"
        }
    }
    var days: Int? {
        switch self {
        case .week: 7
        case .month: 30
        case .quarter: 90
        case .all: nil
        }
    }
}

enum WeightPace {
    static func kilogramsPerWeek(for entries: [WeightRecord]) -> Double? {
        guard entries.count >= 3, let first = entries.first else { return nil }
        let xValues = entries.map { $0.date.timeIntervalSince(first.date) / 86_400 }
        let yValues = entries.map(\.kg)
        guard xValues.allSatisfy({ $0.isFinite }), yValues.allSatisfy({ $0.isFinite }) else { return nil }
        let meanX = xValues.reduce(0, +) / Double(xValues.count)
        let meanY = yValues.reduce(0, +) / Double(yValues.count)
        let denominator = xValues.reduce(0) { $0 + pow($1 - meanX, 2) }
        guard denominator > 0.01 else { return nil }
        let slopePerDay = zip(xValues, yValues).reduce(0) {
            $0 + ($1.0 - meanX) * ($1.1 - meanY)
        } / denominator
        let kilogramsPerWeek = slopePerDay * 7
        guard kilogramsPerWeek.isFinite else { return nil }
        return kilogramsPerWeek
    }

    static func formattedPerWeek(
        for entries: [WeightRecord],
        unit: WeightDisplayUnit = .preferred,
        locale: Locale = .current
    ) -> String? {
        guard let pace = kilogramsPerWeek(for: entries) else { return nil }
        return unit.formattedChange(kilograms: pace, locale: locale)
    }
}

struct WeightJourneyChart: View {
    @ObservedObject var store: WeightStore
    var range: WeightJourneyRange
    var compact = false
    var interactive = true

    @State private var selectedEntryID: UUID?
    @AppStorage(WeightNumberVisibility.key) private var hideWeightNumbers = false

    private var unit: WeightDisplayUnit { .preferred }

    private var visibleEntries: [WeightRecord] {
        guard let days = range.days,
              let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: .now) else {
            return store.entries
        }
        return store.entries.filter { $0.date >= cutoff }
    }

    private var chartDomain: ClosedRange<Date> {
        let now = Date.now
        let startDate: Date
        if let days = range.days {
            startDate = Calendar.current.date(byAdding: .day, value: -days, to: now) ?? now
        } else {
            startDate = store.entries.first?.date ?? Calendar.current.date(byAdding: .day, value: -30, to: now) ?? now
        }
        let endDate = max(now, startDate.addingTimeInterval(86_400))
        return startDate...endDate
    }

    private var chartValues: [Double] { visibleEntries.map { unit.value(fromKilograms: $0.kg) } }

    private var chartYDomain: ClosedRange<Double> {
        guard let minimum = chartValues.min(), let maximum = chartValues.max() else { return 50...70 }
        let padding = max((maximum - minimum) * 0.18, 0.6)
        return (minimum - padding)...(maximum + padding)
    }

    private var selectedEntry: WeightRecord? {
        guard let selectedEntryID else { return nil }
        return visibleEntries.first { $0.id == selectedEntryID }
    }

    var body: some View {
        Chart {
            if visibleEntries.count > 1 {
                ForEach(visibleEntries) { entry in
                    LineMark(
                        x: .value("Date", entry.date),
                        y: .value("Weight", unit.value(fromKilograms: entry.kg)),
                        series: .value("Line", "Recorded")
                    )
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: compact ? 2.2 : 2.8, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Color.rafeBrand)
                }
            }

            ForEach(visibleEntries) { entry in
                PointMark(x: .value("Date", entry.date), y: .value("Weight", unit.value(fromKilograms: entry.kg)))
                    .symbolSize(entry.id == selectedEntryID ? 66 : (compact ? 15 : 25))
                    .foregroundStyle(Color.rafeBrand)
            }

            if let selectedEntry, !compact, !hideWeightNumbers {
                RuleMark(x: .value("Selected date", selectedEntry.date))
                    .foregroundStyle(Color.rafeSub.opacity(0.45))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .annotation(position: .top, alignment: .leading) {
                        Text(unit.formatted(kilograms: selectedEntry.kg))
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.rafeStroke)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.rafeOat))
                    }
            }
        }
        .chartXScale(domain: chartDomain)
        .chartYScale(domain: chartYDomain)
        .chartXAxis {
            if !compact {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(Color.rafeTrack.opacity(0.45))
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                        .foregroundStyle(Color.rafeSub)
                }
            }
        }
        .chartYAxis {
            if !compact && !hideWeightNumbers {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(Color.rafeTrack.opacity(0.45))
                    AxisValueLabel().foregroundStyle(Color.rafeSub)
                }
            }
        }
        .chartPlotStyle { plot in
            plot.background(Color.rafeLinen.opacity(0.32), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .chartOverlay { proxy in
            if interactive {
                GeometryReader { geometry in
                    Color.rafeLinen.opacity(0)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 5)
                                .onChanged { value in
                                    guard let plotFrame = proxy.plotFrame else { return }
                                    let plotRect = geometry[plotFrame]
                                    guard plotRect.contains(value.location), !visibleEntries.isEmpty else { return }
                                    let x = value.location.x - plotRect.origin.x
                                    guard let date = proxy.value(atX: x, as: Date.self),
                                          let nearest = visibleEntries.min(by: {
                                              abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
                                          }) else { return }
                                    selectedEntryID = nearest.id
                                }
                        )
                }
            }
        }
        .sensoryFeedback(trigger: selectedEntryID) { _, _ in
            RafeFeedback.isEnabled ? .selection : nil
        }
        .onChange(of: range) { _, _ in selectedEntryID = nil }
        .frame(height: compact ? 44 : 228)
        .overlay {
            if store.entries.isEmpty {
                Text("Your first check-in will begin the line.")
                    .font(.themeSerif(size: 11, weight: .medium).italic())
                    .foregroundStyle(Color.rafeSub)
                    .padding(10)
                    .background(Capsule().fill(Color.rafeLinen))
            } else if visibleEntries.count < 2 && !compact {
                Text("A few check-ins make a gentler trend.")
                    .font(.themeSerif(size: 11, weight: .medium).italic())
                    .foregroundStyle(Color.rafeSub)
                    .padding(10)
                    .background(Capsule().fill(Color.rafeLinen))
            }
        }
        .accessibilityLabel(Text("Weight history chart. Drag to inspect recorded check-ins."))
        .accessibilityHidden(hideWeightNumbers)
    }
}

struct WeightStripView: View {
    @ObservedObject private var store = WeightStore.shared
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingPeek = false
    @State private var showingPath = false
    @State private var pressStartedAt: Date?
    @State private var didLongPress = false
    @State private var pressCancelled = false
    @State private var pulseActive = false

    private var pressGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if abs(value.translation.width) > 18 || abs(value.translation.height) > 18 {
                    pressStartedAt = nil
                    pressCancelled = true
                    return
                }
                guard pressStartedAt == nil, !pressCancelled else { return }
                let started = Date()
                pressStartedAt = started
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    guard pressStartedAt == started, !pressCancelled else { return }
                    didLongPress = true
                    RafeFeedback.haptic(.rigid(0.5))
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.28)) { pulseActive = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                        withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { pulseActive = false }
                    }
                    showingPeek = true
                }
            }
            .onEnded { _ in
                let shouldOpenPath = !pressCancelled && !didLongPress
                pressStartedAt = nil
                pressCancelled = false
                didLongPress = false
                if shouldOpenPath { showingPath = true }
            }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("The lightness strip")
                    .font(.themeSerif(size: 11, weight: .medium).italic())
                    .foregroundStyle(Color.rafeSub)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.rafeBrand)
            }
            WeightJourneyChart(store: store, range: .month, compact: true, interactive: false)
                .allowsHitTesting(false)
            HStack(spacing: 5) {
                Image(systemName: "hand.tap")
                    .font(.system(size: 9, weight: .semibold))
                Text("hold to peek · tap for the path")
                    .font(.system(size: 9.5, weight: .medium))
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.rafeSub)
        }
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .contentShape(Rectangle())
        .overlay {
            if pulseActive {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(Color.rafeBrand.opacity(0.7), lineWidth: 1.5)
                    .padding(-5)
                    .scaleEffect(reduceMotion ? 1 : 1.035)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .simultaneousGesture(pressGesture)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Tap to open Lightness Path. Press and hold for a 30-day preview."))
        .accessibilityAction { showingPath = true }
        .rafePageSheet(isPresented: $showingPeek) {
            WeightJourneyPeek(store: store) {
                showingPeek = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showingPath = true }
            }
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
            .presentationBackground(Color.rafeLinen)
        }
        .fullScreenCover(isPresented: $showingPath) {
            WeightJourneyPage()
                .presentationBackground(Color.rafeLinen)
        }
    }
}

private struct WeightJourneyPeek: View {
    @ObservedObject var store: WeightStore
    var onOpenFullPath: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Weight Journey")
                        .font(.themeSerif(size: 23, weight: .bold))
                        .foregroundStyle(Color.rafeStroke)
                    Text("The last 30 days, gently in view.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                }
                Spacer()
                Image(systemName: "leaf")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.rafeBrand)
            }
            WeightJourneyChart(store: store, range: .month, compact: false, interactive: true)
                .frame(height: 164)
            Button(action: onOpenFullPath) {
                HStack {
                    Text("Open Lightness Path").lineLimit(1).minimumScaleFactor(0.8)
                    Spacer()
                    Image(systemName: "arrow.forward")
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.rafeOnBrand)
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .background(Capsule().fill(Color.rafeBrand))
            }
            .buttonStyle(.rafePress)
        }
        .padding(20)
        .background(Color.rafeLinen.ignoresSafeArea())
    }
}

struct WeightJourneyPage: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    @Environment(\.rafeStage) private var stage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var store = WeightStore.shared
    @AppStorage(WeightNumberVisibility.key) private var hideWeightNumbers = false
    @State private var range: WeightJourneyRange = .month
    @State private var selectedFact = 0
    @State private var showingGoalEditor = false
    @State private var showingLogSheet = false
    @State private var showingPetalBurst = false

    private let facts = [
        "One reading is a moment; a longer view tells a kinder story.",
        "Sleep, seasons and daily rhythms can all shift the number a little.",
        "Showing up for a note is enough. No number has to be earned."
    ]

    private var currentWeight: Double { YouLogic.currentWeight(data) }
    private var currentStage: LifeStage { YouLogic.lifeStage(data.stage) }
    private var showsTrendPace: Bool { currentStage != .pregnant && currentStage != .breastfeeding }

    private func displayedWeight(_ kilograms: Double) -> String {
        hideWeightNumbers ? "Hidden" : WeightDisplayUnit.preferred.formatted(kilograms: kilograms)
    }

    private func displayedChange(_ kilograms: Double) -> String {
        hideWeightNumbers ? "Hidden" : WeightDisplayUnit.preferred.formattedChange(kilograms: kilograms)
    }

    private var recentChange: Double? {
        guard let latest = store.entries.last else { return nil }
        let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: latest.date) ?? latest.date
        guard let earlier = store.entries.last(where: { $0.date <= cutoff }) ?? store.entries.first(where: { $0.date < latest.date }) else {
            return nil
        }
        return latest.kg - earlier.kg
    }

    private var selectedRangeEntries: [WeightRecord] {
        guard let days = range.days,
              let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: .now) else {
            return store.entries
        }
        return store.entries.filter { $0.date >= cutoff }
    }

    private var goalProgress: Double {
        guard let goal = store.goalKilograms, let start = store.entries.first?.kg else { return 0 }
        let distance = start - goal
        guard abs(distance) > 0.01 else { return abs(currentWeight - goal) < 0.05 ? 1 : 0 }
        return min(max((start - currentWeight) / distance, 0), 1)
    }

    /// The path over time: under today's number on a phone, beside it with
    /// two pages.
    @ViewBuilder
    private var longerView: some View {
        chartCard
        factsCard
        milestonesCard
        Text("The scale is one small note—not the whole story.")
            .font(.themeSerif(size: 13, weight: .medium).italic())
            .foregroundStyle(Color.rafeSub)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 2)
            .padding(.bottom, 8)
    }

    private var milestones: [JourneyMilestone] {
        let first = store.entries.first
        let goalReached = store.goalKilograms.map { abs(currentWeight - $0) < 0.05 } ?? false
        return [
            JourneyMilestone(title: "First check-in", detail: first?.date.formatted(date: .abbreviated, time: .omitted) ?? "Waiting for your first note", symbol: "leaf", achieved: first != nil),
            JourneyMilestone(title: "Seven check-ins", detail: store.entries.count >= 7 ? "Seven moments recorded" : "\(store.entries.count) of 7 moments", symbol: "7.circle", achieved: store.entries.count >= 7),
            JourneyMilestone(title: "A month of showing up", detail: store.entries.count >= 30 ? "Thirty moments recorded" : "\(store.entries.count) of 30 moments", symbol: "calendar", achieved: store.entries.count >= 30),
            JourneyMilestone(title: "Your chosen goal", detail: store.goalKilograms == nil ? "Set a goal that feels right for you" : (goalReached ? "Reached with care" : "A direction, never a deadline"), symbol: "target", achieved: goalReached)
        ]
    }

    var body: some View {
        RafeBookSpread {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    pageHeader
                    heroCard
                    goalCard
                    if !stage.isBook { longerView }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12 + stage.topClearance)
            }
        } second: {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) { longerView }
                    .padding(.horizontal, 20)
                    .padding(.top, 12 + stage.topClearance)
            }
        }
        .background(Color.rafeLinen.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button { showingLogSheet = true } label: {
                HStack(spacing: 9) {
                    Image(systemName: "plus")
                    Text("Log today").lineLimit(1).minimumScaleFactor(0.8)
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.rafeOnBrand)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(Capsule().fill(Color.rafeBrand))
            }
            .buttonStyle(.rafePress)
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(Color.rafeLinen.opacity(0.96))
            .rafeOverSecondPage(besideRail: false)
        }
        .overlay(alignment: .top) {
            if showingPetalBurst && !reduceMotion {
                WeightPetalBurst()
                    .frame(height: 135)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .rafePageSheet(isPresented: $showingGoalEditor) {
            WeightGoalEditor(store: store)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationBackground(Color.rafeLinen)
        }
        .rafePageSheet(isPresented: $showingLogSheet) {
            LogWeightSheet()
                .environmentObject(data)
                .presentationDetents([.medium, .large])
                .presentationBackground(Color.rafeSurf)
        }
        .onChange(of: store.saveCount) { _, _ in
            guard !reduceMotion else { showingPetalBurst = false; return }
            withAnimation(.smooth(duration: 0.2)) { showingPetalBurst = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                withAnimation(.smooth(duration: 0.25)) { showingPetalBurst = false }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
                    .foregroundStyle(Color.rafeBrand)
            }
        }
    }

    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Lightness Path")
                .font(.themeSerif(size: 29, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
            Text("A gentle record of your changing days.")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Color.rafeSub)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 6) {
                Button { hideWeightNumbers.toggle() } label: {
                    Image(systemName: hideWeightNumbers ? "eye.slash" : "eye")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.rafeStroke)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.rafeOat))
                }
                .buttonStyle(.rafePress)
                .accessibilityLabel(Text(hideWeightNumbers ? "Show weight numbers" : "Hide weight numbers"))

                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.rafeStroke)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.rafeOat))
                }
                .buttonStyle(.rafePress)
                .accessibilityLabel(Text("Close"))
            }
        }
    }

    private var heroCard: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text("TODAY")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(Color.rafeSub)
                Text(displayedWeight(currentWeight))
                    .font(.themeSerif(size: 29, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Color.rafeBrand)
                Text("Your latest note")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
                .fill(Color.rafeTrack.opacity(0.75))
                .frame(width: 1, height: 56)

            VStack(alignment: .leading, spacing: 5) {
                Text(showsTrendPace ? "RECENT CHANGE" : "CHECK-INS")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(Color.rafeSub)
                Text(showsTrendPace ? recentChange.map(displayedChange) ?? "—" : "\(store.entries.count)")
                    .font(.themeSerif(size: 24, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Color.rafeStroke)
                Text(showsTrendPace ? "across your notes" : "moments recorded")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(17)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.rafeOat))
    }

    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Your direction")
                    .font(.themeSerif(size: 17, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                Spacer()
                Button(store.goalKilograms == nil ? "Set goal" : "Edit") { showingGoalEditor = true }
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Color.rafeBrand)
            }
            if let goal = store.goalKilograms {
                HStack(alignment: .firstTextBaseline) {
                    Text(displayedWeight(goal))
                        .font(.themeSerif(size: 21, weight: .bold))
                        .foregroundStyle(Color.rafeBrand)
                    Spacer()
                    if showsTrendPace {
                        Text(hideWeightNumbers ? "Hidden" : "\(Int((goalProgress * 100).rounded()))% of the way")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.rafeSub)
                    } else {
                        Text("Saved direction")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.rafeSub)
                    }
                }
                if showsTrendPace && !hideWeightNumbers {
                    ProgressView(value: goalProgress)
                        .tint(Color.rafeBrand)
                        .animation(reduceMotion ? nil : .smooth(duration: 0.45), value: goalProgress)
                }
                Text(showsTrendPace
                     ? (abs(currentWeight - goal) < 0.05 ? "A moment to celebrate, in your own way." : "A direction to hold lightly—not a deadline.")
                     : "Your check-ins are a record, never a pace to meet.")
                    .font(.themeSerif(size: 11, weight: .medium).italic())
                    .foregroundStyle(Color.rafeSub)
            } else {
                Text("Choose a number that feels meaningful to you. You can change or remove it anytime.")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.rafeSurf))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(Color.rafeTrack.opacity(0.65), lineWidth: 1))
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Your trend")
                    .font(.themeSerif(size: 17, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                Spacer()
                Image(systemName: "hand.draw")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
            }
            HStack(spacing: 5) {
                ForEach(WeightJourneyRange.allCases) { option in
                    Button { range = option } label: {
                        Text(option.title).lineLimit(1).minimumScaleFactor(0.8)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(range == option ? Color.rafeOnBrand : Color.rafeSub)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(range == option ? Color.rafeBrand : Color.rafeOat))
                    }
                    .buttonStyle(.rafePress)
                }
            }
            WeightJourneyChart(store: store, range: range, compact: false, interactive: true)
            HStack(spacing: 7) {
                Circle().fill(Color.rafeBrand).frame(width: 7, height: 7)
                Text("Your notes")
                Spacer()
            }
            .font(.system(size: 9.5, weight: .medium))
            .foregroundStyle(Color.rafeSub)
            if showsTrendPace, let pace = WeightPace.formattedPerWeek(for: selectedRangeEntries) {
                HStack {
                    Text("Trend pace")
                    Spacer()
                    Text(hideWeightNumbers ? "Hidden" : "\(pace)/week")
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(Color.rafeBrand)
                }
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(15)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.rafeOat))
    }

    private var factsCard: some View {
        VStack(spacing: 9) {
            HStack {
                Text("A little perspective")
                    .font(.themeSerif(size: 17, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                Spacer()
                Text("\(selectedFact + 1) / \(facts.count)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.rafeSub)
            }
            TabView(selection: $selectedFact) {
                ForEach(Array(facts.enumerated()), id: \.offset) { index, fact in
                    HStack(spacing: 11) {
                        Image(systemName: "quote.opening")
                            .font(.themeSerif(size: 18, weight: .semibold))
                            .foregroundStyle(Color.rafeBrand)
                        Text(fact)
                            .font(.themeSerif(size: 13, weight: .medium).italic())
                            .foregroundStyle(Color.rafeStroke)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Color.rafeOat))
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 82)
            HStack(spacing: 6) {
                ForEach(facts.indices, id: \.self) { index in
                    Button { selectedFact = index } label: {
                        Capsule()
                            .fill(index == selectedFact ? Color.rafeBrand : Color.rafeTrack)
                            .frame(width: index == selectedFact ? 18 : 6, height: 6)
                    }
                    .buttonStyle(.rafePress)
                    .accessibilityLabel(Text("Fact \(index + 1)"))
                }
            }
        }
        .sensoryFeedback(trigger: selectedFact) { _, _ in
            RafeFeedback.isEnabled ? .selection : nil
        }
    }

    private var milestonesCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Milestones")
                .font(.themeSerif(size: 17, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
            ForEach(milestones) { milestone in
                HStack(spacing: 10) {
                    Image(systemName: milestone.achieved ? "checkmark" : milestone.symbol)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(milestone.achieved ? Color.rafeOnBrand : Color.rafeSub)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(milestone.achieved ? Color.rafeBrand : Color.rafeLinen))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(milestone.title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.rafeStroke)
                        Text(milestone.detail)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Color.rafeSub)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.rafeOat))
    }

}

private struct JourneyMilestone: Identifiable {
    let title: String
    let detail: String
    let symbol: String
    let achieved: Bool
    var id: String { title }
}

private struct WeightGoalEditor: View {
    @ObservedObject var store: WeightStore
    @Environment(\.dismiss) private var dismiss
    @State private var value = ""

    private var unit: WeightDisplayUnit { .preferred }
    private var parsedKilograms: Double? {
        guard let entered = Double(value.replacingOccurrences(of: ",", with: ".")) else { return nil }
        let kilograms = unit.kilograms(fromValue: entered)
        return kilograms.isFinite && (30...300).contains(kilograms) ? kilograms : nil
    }

    var body: some View {
        VStack(spacing: 15) {
            VStack(spacing: 5) {
                Text("A goal that feels like yours")
                    .font(.themeSerif(size: 21, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                Text("You can change it or let it go anytime.")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
            }
            TextField("Weight in \(unit.symbol)", text: $value)
                .keyboardType(.decimalPad)
                .font(.themeSerif(size: 24, weight: .bold))
                .multilineTextAlignment(.center)
                .padding(13)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.rafeOat))
                .foregroundStyle(Color.rafeStroke)
            Button {
                guard let kilograms = parsedKilograms else { return }
                store.setGoal(kilograms)
                dismiss()
            } label: {
                Text("Keep this direction").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Capsule().fill(Color.rafeBrand))
            }
            .buttonStyle(.plain)
            .disabled(parsedKilograms == nil)
            if store.goalKilograms != nil {
                Button("Remove goal") {
                    store.setGoal(nil)
                    dismiss()
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.rafeLinen.ignoresSafeArea())
        .onAppear {
            value = store.goalKilograms.map {
                unit.value(fromKilograms: $0).formatted(.number.precision(.fractionLength(0...1)))
            } ?? ""
        }
    }
}

private struct WeightPetalBurst: View {
    @State private var expanded = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ForEach(0..<8, id: \.self) { index in
                    let angle = Double(index) * .pi / 4
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(index.isMultiple(of: 2) ? Color.rafeAccent : Color.rafeBrand)
                        .offset(
                            x: expanded ? cos(angle) * 62 : 0,
                            y: expanded ? sin(angle) * 45 : 0
                        )
                        .rotationEffect(.degrees(expanded ? Double(index * 45) : 0))
                        .opacity(expanded ? 0 : 1)
                }
            }
            .position(x: geometry.size.width / 2, y: 48)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.8)) { expanded = true }
        }
    }
}
