//
//  CycleStudioView.swift
//  RafeWomen
//
//  "My cycle": the full-screen period tracker that opens from the Home
//  cycle card. One scroll, read top to bottom: today, one big button,
//  three numbers, calories, the calendar with the chosen day's log, and
//  her history. Built so a ten-year-old can use it: plain words, big
//  targets, one action per row.
//

import SwiftUI

// MARK: - Colors and words

enum CycleColors {
    // Fixed colours, the same in every theme, so a period day always reads
    // as a period day (some themes have no rose of their own).
    static let period = dynamic(light: 0xD2697C, dark: 0xE38C9C)
    static let fertile = dynamic(light: 0x7CC7C2, dark: 0x6FB8B3)
    static let ovulation = dynamic(light: 0xEDC85E, dark: 0xE5C05A)
    static var empty: Color { Theme.textPrimary.opacity(0.12) }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        func color(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                    green: CGFloat((hex >> 8) & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255,
                    alpha: 1)
        }
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? color(dark) : color(light) })
    }

    static func fill(_ kind: CycleDayKind, showsFertility: Bool = true) -> Color {
        switch kind {
        case .period: return period
        case .predictedPeriod: return period.opacity(0.32)
        case .ovulation: return showsFertility ? ovulation : empty
        case .fertile: return showsFertility ? fertile : empty
        case .none: return empty
        }
    }
}

enum CycleText {
    static func phaseName(_ phase: CyclePhase?) -> String {
        phase.flatMap { LifeStageClinicalConfig.Cycle.phaseDisplayName[$0] } ?? "Your cycle"
    }

    static func eyebrow(_ forecast: CycleForecast) -> String {
        guard forecast.hasData else { return "Your cycle" }
        return "Day \(forecast.snapshot.dayOfCycle) · \(phaseName(forecast.snapshot.phase))"
    }

    static func headline(_ forecast: CycleForecast) -> String {
        guard forecast.hasData else { return "When did your last period start?" }
        if let day = forecast.periodDayNumber { return "Period day \(day)" }
        if forecast.daysLate > 0 {
            return forecast.daysLate == 1 ? "1 day late" : "\(forecast.daysLate) days late"
        }
        guard let days = forecast.daysUntilNextPeriod else { return "Your cycle" }
        switch days {
        case ...0: return "Period may start today"
        case 1: return "Period tomorrow"
        default: return "Period in \(days) days"
        }
    }

    static func quickTitle(_ forecast: CycleForecast) -> String {
        forecast.isInPeriod ? "Period ended" : "Period started"
    }

    struct Chip {
        let text: String
        let symbol: String
        let tint: Color
    }

    static func fertilityChip(_ forecast: CycleForecast, shows: Bool) -> Chip? {
        guard shows, forecast.hasData, !forecast.isInPeriod, let window = forecast.fertileWindow else { return nil }
        if window.contains(forecast.today) {
            let chance = forecast.chance(on: forecast.today)
            return Chip(text: "Fertile today · \(chance.title) chance", symbol: "sparkles", tint: CycleColors.fertile)
        }
        let days = forecast.days(from: forecast.today, to: window.lowerBound)
        guard days > 0, days <= 14 else { return nil }
        return Chip(
            text: days == 1 ? "Fertile days start tomorrow" : "Fertile days in \(days) days",
            symbol: "sparkles",
            tint: CycleColors.fertile
        )
    }

    static func relative(_ days: Int) -> String {
        switch days {
        case ..<0: return days == -1 ? "yesterday" : "\(-days) days ago"
        case 0: return "today"
        case 1: return "tomorrow"
        default: return "in \(days) days"
        }
    }

    static func describe(_ kind: CycleDayKind, showsFertility: Bool) -> String {
        switch kind {
        case .period: return "Period day"
        case .predictedPeriod: return "Period expected"
        case .ovulation: return showsFertility ? "Estimated ovulation" : "A regular day"
        case .fertile: return showsFertility ? "Fertile day (estimate)" : "A regular day"
        case .none: return "A regular day"
        }
    }

    static let notBirthControl = "Estimates from your period dates. Not birth control and not medical advice."
}

// MARK: - Ring

/// The current cycle as a ring of small petals, one per day: rose for
/// period days, aqua for fertile days, butter for ovulation.
///
/// Drawn in one Canvas (one layer, however many days) and revealed with a
/// single animated sweep the first time it shows. Nothing animates while
/// she just looks at it, so Home stays light and scrolls at full speed.
struct CyclePetalRing<Center: View>: View {
    let days: [CycleRingDay]
    var size: CGFloat
    var thickness: CGFloat
    var showsFertility: Bool = true
    /// The dot she tapped, drawn bigger.
    var selectedIndex: Int? = nil
    /// Set to let her tap a dot; nil taps the middle.
    var onSelect: ((Int?) -> Void)? = nil
    @ViewBuilder var center: () -> Center

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reveal: CGFloat = 0
    @State private var todayPop = false

    var body: some View {
        ZStack {
            Canvas { context, canvasSize in
                draw(in: &context, size: canvasSize)
            }
            .mask {
                Circle()
                    .trim(from: 0, to: reveal)
                    .stroke(style: StrokeStyle(lineWidth: thickness * 2.2))
                    .rotationEffect(.degrees(-90))
                    .padding(thickness / 2)
            }

            if let today = days.first(where: { $0.isToday }) {
                Circle()
                    .fill(Theme.textPrimary)
                    .frame(width: thickness * 0.6, height: thickness * 0.6)
                    .scaleEffect(todayPop ? 1 : 0.2)
                    .offset(y: -(size - thickness) / 2 + thickness * 1.25)
                    .rotationEffect(.degrees(angle(today.index)))
            }

            center()
                .allowsHitTesting(onSelect == nil)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .onTapGesture(coordinateSpace: .local) { location in
            guard let onSelect else { return }
            onSelect(index(at: location))
        }
        .onAppear {
            guard reveal == 0 else { return }
            if reduceMotion {
                reveal = 1
                todayPop = true
            } else {
                withAnimation(.easeOut(duration: 0.7)) { reveal = 1 }
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6).delay(0.55)) { todayPop = true }
            }
        }
    }

    private func draw(in context: inout GraphicsContext, size canvasSize: CGSize) {
        let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
        let radius = (min(canvasSize.width, canvasSize.height) - thickness) / 2

        // The faint track under the petals.
        let track = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        context.stroke(track, with: .color(CycleColors.empty), lineWidth: max(thickness * 0.3, 2))

        for day in days {
            let isSelected = day.index == selectedIndex
            let width = segmentWidth * (isSelected ? 1.5 : 1)
            let length = isSelected ? thickness * 1.7 : (day.isToday ? thickness * 1.4 : thickness)
            let petal = Path(
                roundedRect: CGRect(x: -width / 2, y: -length / 2, width: width, height: length),
                cornerRadius: width / 2
            )
            let radians = angle(day.index) * .pi / 180
            let transform = CGAffineTransform(translationX: center.x, y: center.y)
                .rotated(by: radians)
                .translatedBy(x: 0, y: -radius)
            let color = CycleColors.fill(day.kind, showsFertility: showsFertility)
                .opacity(day.isPast || day.isToday || day.kind != .none ? 1 : 0.55)
            context.fill(petal.applying(transform), with: .color(color))
            if isSelected {
                context.stroke(petal.applying(transform), with: .color(Theme.textPrimary), lineWidth: 2)
            }
        }
    }

    /// The day under a tap on the ring, or nil for the middle.
    private func index(at point: CGPoint) -> Int? {
        guard !days.isEmpty else { return nil }
        let dx = point.x - size / 2
        let dy = point.y - size / 2
        let distance = (dx * dx + dy * dy).squareRoot()
        let radius = (size - thickness) / 2
        guard distance > radius - thickness * 2 else { return nil }
        var angle = atan2(dx, -dy)
        if angle < 0 { angle += 2 * .pi }
        let raw = Int((angle / (2 * .pi) * Double(days.count)).rounded())
        return raw % days.count
    }

    private var segmentWidth: CGFloat {
        let circumference = CGFloat.pi * (size - thickness)
        let perDay = circumference / CGFloat(max(days.count, 1))
        return max(min(perDay * 0.6, thickness), 2.5)
    }

    private func angle(_ index: Int) -> Double {
        Double(index) / Double(max(days.count, 1)) * 360
    }
}

struct CycleRingCenter: View {
    let forecast: CycleForecast
    var large = false

    var body: some View {
        VStack(spacing: large ? 2 : 0) {
            if forecast.hasData {
                Text("Day")
                    .font(.themeSans(size: large ? 15 : 11, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text("\(forecast.snapshot.dayOfCycle)")
                    .font(.themeSerif(size: large ? 64 : 32, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText())
                if large {
                    Text(CycleText.phaseName(forecast.snapshot.phase))
                        .font(.themeSans(size: 15, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                }
            } else {
                Image(systemName: "drop")
                    .font(.system(size: large ? 40 : 24, weight: .medium))
                    .foregroundStyle(CycleColors.period)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// What the middle of the ring says after she taps a dot.
struct CycleRingDayDetail: View {
    let day: CycleRingDay
    let forecast: CycleForecast
    var showsFertility: Bool

    var body: some View {
        VStack(spacing: 3) {
            Text("Day \(day.index + 1)")
                .font(.themeSans(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            Text(day.date.formatted(.dateTime.month(.abbreviated).day()))
                .font(.themeSerif(size: 40, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("\(CycleText.phaseName(forecast.phase(onCycleDay: day.index + 1))) phase")
                .font(.themeSans(size: 15, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
            Text(note)
                .font(.themeSans(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: 170)
        .accessibilityElement(children: .combine)
    }

    private var note: String {
        let when = day.isToday ? "Today" : CycleText.relative(forecast.days(from: forecast.today, to: day.date)).capitalizedFirst
        switch day.kind {
        case .fertile, .ovulation:
            guard showsFertility else { return when }
            return "\(when) · \(forecast.chance(on: day.date).title) chance"
        case .period, .predictedPeriod:
            return "\(when) · \(CycleText.describe(day.kind, showsFertility: showsFertility))"
        case .none:
            return when
        }
    }
}

private extension String {
    var capitalizedFirst: String {
        guard let first else { return self }
        return String(first).uppercased() + String(dropFirst())
    }
}

// MARK: - Buttons, chips, undo

struct CycleFilledButtonStyle: ButtonStyle {
    var tint: Color
    var height: CGFloat = 48

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.themeSans(size: 16, weight: .semibold))
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: height)
            .padding(.horizontal, 14)
            .background(Capsule().fill(tint))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct CycleSoftButtonStyle: ButtonStyle {
    var height: CGFloat = 48

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.themeSans(size: 16, weight: .semibold))
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(minHeight: height)
            .padding(.horizontal, 18)
            .background(Capsule().fill(Theme.surfaceInset))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct CycleChip: View {
    let text: String
    let symbol: String
    let tint: Color

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.themeSans(size: 13, weight: .semibold))
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(tint.opacity(0.35)))
    }
}

struct CycleUndoBar: View {
    let message: String
    let onUndo: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Theme.accent)
            Text(message)
                .font(.themeSans(size: 14, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
            Spacer(minLength: 8)
            Button("Undo", action: onUndo)
                .font(.themeSans(size: 14, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surfaceInset))
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .task(id: message) {
            try? await Task.sleep(for: .seconds(6))
            onClose()
        }
    }
}

struct CycleStartConflict: Identifiable, Equatable {
    let existing: Date
    let new: Date
    var id: Date { existing }
}

extension View {
    /// Asks before saving a period start a few days from another one.
    func cycleStartConflictAlert(model: CycleStudioModel, conflict: Binding<CycleStartConflict?>) -> some View {
        alert(
            "Another period start is close by",
            isPresented: Binding(
                get: { conflict.wrappedValue != nil },
                set: { if !$0 { conflict.wrappedValue = nil } }
            ),
            presenting: conflict.wrappedValue
        ) { item in
            Button("Move it to \(model.shortDate(item.new))") {
                model.replaceStart(item.existing, with: item.new)
            }
            Button("Keep both") {
                model.startAnyway(on: item.new)
            }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text("You logged one on \(model.shortDate(item.existing)). Periods are usually at least 10 days apart.")
        }
    }
}

// MARK: - My cycle

struct CycleStudioView: View {
    @Bindable var model: CycleStudioModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.rafeStage) private var stage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(CycleFertileReminder.showFertilityKey) private var showFertility = true

    @State private var selectedDay = Calendar.current.startOfDay(for: .now)
    @State private var shownMonth = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
    @State private var showingSettings = false
    @State private var pickingDate: DatePurpose?
    @State private var conflict: CycleStartConflict?
    @State private var ringSelection: Int?
    @State private var editingPeriod: CyclePeriodEdit?

    enum DatePurpose: String, Identifiable {
        case start, end
        var id: String { rawValue }
    }

    private var forecast: CycleForecast { model.forecast }

    /// Under today's ring on a phone, beside it with two pages.
    @ViewBuilder
    private var monthAndHistory: some View {
        if forecast.hasData {
            calories
        }
        calendarCard
        if forecast.hasData {
            historyCard
        }
        Text(CycleText.notBirthControl)
            .font(.themeSans(size: 12, weight: .regular))
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .multilineTextAlignment(.center)
            .padding(.top, 4)
            .padding(.bottom, 90)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.background.ignoresSafeArea()

            RafeBookSpread {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        hero
                        if forecast.hasData {
                            numbers
                        }
                        if !stage.isBook { monthAndHistory }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8 + stage.topClearance)
                    .padding(.bottom, stage.isBook ? 28 : 0)
                }
                .scrollIndicators(.hidden)
            } second: {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        monthAndHistory
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8 + stage.topClearance)
                }
                .scrollIndicators(.hidden)
            }

            if let undo = model.undo {
                CycleUndoBar(message: undo.message, onUndo: undo.revert) {
                    withAnimation { model.undo = nil }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
                .rafeOverSecondPage(besideRail: false)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85), value: forecast.snapshot)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: model.undo != nil)
        // The Home card underneath plays the save haptic, once.
        .rafePageSheet(isPresented: $showingSettings) {
            CycleStudioSettings(model: model)
        }
        .rafePageSheet(item: $pickingDate) { purpose in
            CycleDatePickSheet(model: model, purpose: purpose) { day in
                pickingDate = nil
                perform(purpose, on: day)
            }
            .presentationDetents([.large])
        }
        .cycleStartConflictAlert(model: model, conflict: $conflict)
        .rafePageSheet(item: $editingPeriod) { edit in
            CyclePeriodEditSheet(model: model, edit: edit)
        }
        .hitchScreen("My cycle")
    }

    private func perform(_ purpose: DatePurpose, on day: Date) {
        switch purpose {
        case .end:
            model.endPeriod(on: day)
        case .start:
            switch model.startPeriod(on: day) {
            case .saved: break
            case .nearExisting(let existing):
                conflict = CycleStartConflict(existing: existing, new: day)
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.surfaceInset))
            }
            .accessibilityLabel("Close")

            Spacer()
            Text("My cycle")
                .font(.themeSerif(size: 22, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Spacer()

            Button {
                showingSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.surfaceInset))
            }
            .accessibilityLabel("Cycle settings")
        }
    }

    // MARK: Today

    private var hero: some View {
        VStack(spacing: 18) {
            CyclePetalRing(
                days: forecast.ringDays,
                size: 250,
                thickness: 16,
                showsFertility: showFertility,
                selectedIndex: ringSelection,
                onSelect: { index in
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { ringSelection = index }
                    if let index, forecast.ringDays.indices.contains(index) {
                        let date = forecast.ringDays[index].date
                        selectedDay = date
                        shownMonth = Calendar.current.dateInterval(of: .month, for: date)?.start ?? shownMonth
                    }
                    RafeFeedback.haptic(.selection)
                }
            ) {
                if let index = ringSelection, forecast.ringDays.indices.contains(index) {
                    CycleRingDayDetail(day: forecast.ringDays[index], forecast: forecast, showsFertility: showFertility)
                        .transition(.opacity)
                } else {
                    CycleRingCenter(forecast: forecast, large: true)
                        .transition(.opacity)
                }
            }
            .padding(.top, 6)
            .onChange(of: forecast.lastStart) { _, _ in ringSelection = nil }

            if forecast.hasData {
                Text(ringSelection == nil ? "Tap any dot to see that day" : "Tap the middle to go back to today")
                    .font(.themeSans(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .contentTransition(.opacity)
            }

            VStack(spacing: 6) {
                Text(CycleText.headline(forecast))
                    .font(.themeSerif(size: 28, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .contentTransition(.opacity)
                if forecast.daysLate > 0 {
                    Text(LifeStageClinicalConfig.Cycle.latenessNote(daysLate: forecast.daysLate))
                        .font(.themeSans(size: 14))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                } else if let chip = CycleText.fertilityChip(forecast, shows: showFertility) {
                    CycleChip(text: chip.text, symbol: chip.symbol, tint: chip.tint)
                }
            }

            VStack(spacing: 10) {
                if forecast.isInPeriod {
                    Button {
                        model.endPeriod(on: .now)
                    } label: {
                        Label("My period ended today", systemImage: "checkmark")
                    }
                    .buttonStyle(CycleFilledButtonStyle(tint: Theme.primaryFill, height: 56))

                    HStack(spacing: 18) {
                        Button("Change start day") { editRunningOrLast() }
                        Button("Ended another day") { pickingDate = .end }
                    }
                    .font(.themeSans(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 44)
                } else {
                    Button {
                        perform(.start, on: .now)
                    } label: {
                        Label("My period started today", systemImage: "drop.fill")
                    }
                    .buttonStyle(CycleFilledButtonStyle(tint: CycleColors.period, height: 56))

                    HStack(spacing: 18) {
                        Button("Started another day") { pickingDate = .start }
                        if forecast.hasData {
                            Button("Edit last period") { editRunningOrLast() }
                        }
                    }
                    .font(.themeSans(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 44)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.surface))
    }

    private func editRunningOrLast() {
        guard let last = model.logs.last else { return }
        editingPeriod = CyclePeriodEdit(start: last.startDate, end: last.endDate)
    }

    // MARK: Three numbers

    private var numbers: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: showFertility ? 3 : 2)
        return LazyVGrid(columns: columns, spacing: 10) {
            if let next = forecast.nextPeriodStart {
                tile(
                    symbol: "drop.fill", tint: CycleColors.period,
                    title: "Next period",
                    value: model.shortDate(next),
                    detail: CycleText.relative(forecast.days(from: forecast.today, to: next))
                )
            }
            if showFertility {
                if let ovulation = forecast.upcomingOvulation {
                    tile(
                        symbol: "sun.max.fill", tint: CycleColors.ovulation,
                        title: "Ovulation",
                        value: model.shortDate(ovulation),
                        detail: CycleText.relative(forecast.days(from: forecast.today, to: ovulation))
                    )
                }
                let chance = forecast.chance(on: forecast.today)
                tile(
                    symbol: "heart.fill", tint: CycleColors.fertile,
                    title: "Pregnancy chance",
                    value: chance.title,
                    detail: "today"
                )
            } else {
                tile(
                    symbol: "arrow.triangle.2.circlepath", tint: Theme.accent,
                    title: "Your cycle",
                    value: "\(forecast.averageCycleLength) days",
                    detail: "on average"
                )
            }
        }
    }

    private func tile(symbol: String, tint: Color, title: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(Circle().fill(tint.opacity(0.22)))
            Text(title)
                .font(.themeSans(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            Text(value)
                .font(.themeSerif(size: 20, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            Text(detail)
                .font(.themeSans(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.surface))
        .accessibilityElement(children: .combine)
    }

    // MARK: Calories

    private var calories: some View {
        let phase = forecast.snapshot.phase ?? .follicular
        let shift = LifeStageClinicalConfig.Cycle.calorieShift[phase] ?? (value: "Same as usual", note: "")
        let chips = LifeStageClinicalConfig.Cycle.phaseFocusChips[phase] ?? []
        return VStack(alignment: .leading, spacing: 10) {
            Text("Your calories now")
                .font(.themeSans(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            Text(shift.value)
                .font(.themeSerif(size: 28, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text(shift.note)
                .font(.themeSans(size: 15))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if !chips.isEmpty {
                HStack(spacing: 8) {
                    ForEach(chips, id: \.self) { chip in
                        Text(chip).lineLimit(1).minimumScaleFactor(0.8)
                            .font(.themeSans(size: 13, weight: .medium))
                            .foregroundStyle(Theme.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Theme.surfaceInset))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.surface))
    }

    // MARK: Calendar and the chosen day

    private var calendarCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            CycleMonthCalendar(
                forecast: forecast,
                month: $shownMonth,
                selected: $selectedDay,
                showsFertility: showFertility
            )
            Divider().overlay(Theme.hairline)
            CycleDayPanel(
                model: model,
                day: selectedDay,
                showsFertility: showFertility,
                onStart: { perform(.start, on: selectedDay) },
                onEnd: { model.endPeriod(on: selectedDay) }
            )
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.surface))
    }

    // MARK: History

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Your cycles")
                .font(.themeSerif(size: 22, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)

            HStack(spacing: 10) {
                stat(value: "\(forecast.averageCycleLength)", unit: "days", label: "Cycle length")
                stat(value: "\(forecast.averagePeriodLength)", unit: "days", label: "Period length")
            }

            if forecast.isIrregular {
                Text("Your cycles vary by more than a week, so dates are rougher guesses. That's common; if it worries you, a doctor can help.")
                    .font(.themeSans(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 10) {
                ForEach(forecast.history) { entry in
                    historyRow(entry)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.surface))
    }

    private func stat(value: String, unit: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.themeSerif(size: 30, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(unit)
                    .font(.themeSans(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
            }
            Text(label)
                .font(.themeSans(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surfaceInset))
    }

    private func historyRow(_ entry: CycleHistoryEntry) -> some View {
        let logged = entry.cycleDays.map { $0 <= CycleForecast.maxLoggedCycleDays } ?? true
        let total = CGFloat(min(max(logged ? (entry.cycleDays ?? forecast.averageCycleLength) : 45, entry.periodDays, 1), 45))
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(model.shortDate(entry.start))
                    .font(.themeSans(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(logged ? (entry.cycleDays.map { "\($0) days" } ?? "Now") : "Some periods not logged")
                    .font(.themeSans(size: 13))
                    .foregroundStyle(Theme.textSecondary)
            }
            GeometryReader { proxy in
                // One scale for every row, so cycles compare at a glance.
                let scale = proxy.size.width / 45
                HStack(spacing: 2) {
                    Capsule().fill(CycleColors.period)
                        .frame(width: max(CGFloat(entry.periodDays) * scale, 6))
                    Capsule().fill(CycleColors.empty.opacity(logged ? 1 : 0.4))
                        .frame(width: max((total - CGFloat(entry.periodDays)) * scale, 0))
                }
            }
            .frame(height: 10)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Started \(model.shortDate(entry.start)), period \(entry.periodDays) days, cycle \(entry.cycleDays.map { "\($0) days" } ?? "still going")")
    }
}

// MARK: - Month calendar

struct CycleMonthCalendar: View {
    let forecast: CycleForecast
    @Binding var month: Date
    @Binding var selected: Date
    var showsFertility: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let calendar = Calendar.current

    private struct Cell: Identifiable {
        let id: Int
        let date: Date?
    }

    private var cells: [Cell] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let count = calendar.range(of: .day, in: .month, for: month)?.count else { return [] }
        let first = interval.start
        let lead = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        var result: [Cell] = (0..<lead).map { Cell(id: -1 - $0, date: nil) }
        for offset in 0..<count {
            result.append(Cell(id: offset, date: calendar.date(byAdding: .day, value: offset, to: first)))
        }
        return result
    }

    private var weekdays: [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button { move(-1) } label: {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Previous month")
                Spacer()
                Text(month.formatted(.dateTime.month(.wide).year()))
                    .font(.themeSerif(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Button { move(1) } label: {
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Next month")
            }
            .foregroundStyle(Theme.textPrimary)

            HStack(spacing: 0) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.themeSans(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                ForEach(cells) { cell in
                    if let date = cell.date {
                        dayCell(date)
                    } else {
                        Color.clear.frame(height: 40)
                    }
                }
            }
            .id(month)
            .transition(.opacity)

            legend
        }
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                if value.translation.width < -40 { move(1) }
                if value.translation.width > 40 { move(-1) }
            }
        )
    }

    private func move(_ months: Int) {
        guard let next = calendar.date(byAdding: .month, value: months, to: month) else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { month = next }
        RafeFeedback.haptic(.selection)
    }

    private func dayCell(_ date: Date) -> some View {
        let kind = forecast.kind(of: date)
        let isToday = calendar.isDate(date, inSameDayAs: forecast.today)
        let isSelected = calendar.isDate(date, inSameDayAs: selected)
        let fill = CycleColors.fill(kind, showsFertility: showsFertility)
        let hasFill = kind == .period || kind == .predictedPeriod || (showsFertility && kind != .none)
        return Button {
            selected = calendar.startOfDay(for: date)
            RafeFeedback.haptic(.selection)
        } label: {
            ZStack {
                if hasFill {
                    Circle().fill(fill)
                }
                if kind == .predictedPeriod {
                    Circle().strokeBorder(CycleColors.period, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                }
                if isToday {
                    Circle().strokeBorder(Theme.textPrimary, lineWidth: 2)
                }
                if isSelected {
                    Circle().strokeBorder(Theme.accent, lineWidth: 3).padding(-3)
                }
                Text("\(calendar.component(.day, from: date))")
                    .font(.themeSans(size: 15, weight: isToday || isSelected ? .bold : .medium))
                    .foregroundStyle(kind == .period ? Color.white : Theme.textPrimary)
            }
            .frame(width: 38, height: 38)
            .frame(maxWidth: .infinity)
            .scaleEffect(isSelected ? 1.08 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.7), value: isSelected)
        }
        .buttonStyle(.rafePress)
        .accessibilityLabel("\(date.formatted(.dateTime.month(.wide).day())), \(CycleText.describe(kind, showsFertility: showsFertility))")
    }

    private var legend: some View {
        HStack(spacing: 14) {
            legendItem(CycleColors.period, "Period")
            legendItem(CycleColors.period.opacity(0.32), "Expected")
            if showsFertility {
                legendItem(CycleColors.fertile, "Fertile")
                legendItem(CycleColors.ovulation, "Ovulation")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func legendItem(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(title)
                .font(.themeSans(size: 12, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
        }
    }
}

// MARK: - The chosen day

struct CycleDayPanel: View {
    @Bindable var model: CycleStudioModel
    let day: Date
    var showsFertility: Bool
    var onStart: () -> Void
    var onEnd: () -> Void

    private let calendar = Calendar.current

    var body: some View {
        let forecast = model.forecast
        let kind = forecast.kind(of: day)
        let isFuture = day > forecast.today
        let _ = model.dayFlagsVersion // redraw after each change

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(day.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.themeSerif(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                HStack(spacing: 6) {
                    Circle().fill(CycleColors.fill(kind, showsFertility: showsFertility)).frame(width: 10, height: 10)
                    Text(dayLine(kind, forecast: forecast))
                        .font(.themeSans(size: 14, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            if isFuture {
                Text("You can log this day when it comes.")
                    .font(.themeSans(size: 14))
                    .foregroundStyle(Theme.textSecondary)
            } else {
                flowRow
                symptoms
                periodAction(kind: kind, forecast: forecast)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func dayLine(_ kind: CycleDayKind, forecast: CycleForecast) -> String {
        let base = CycleText.describe(kind, showsFertility: showsFertility)
        guard showsFertility, kind == .fertile || kind == .ovulation else { return base }
        return "\(base) · \(forecast.chance(on: day).title) chance of pregnancy"
    }

    private var flowRow: some View {
        let current = model.flow(on: day)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Bleeding")
                .font(.themeSans(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            HStack(spacing: 8) {
                ForEach(CycleStudioModel.flowKinds, id: \.self) { kind in
                    let isOn = current == kind
                    Button {
                        model.setFlow(isOn ? nil : kind, on: day)
                        RafeFeedback.haptic(.selection)
                    } label: {
                        VStack(spacing: 4) {
                            HStack(spacing: 1) {
                                ForEach(0..<kind.flowDrops, id: \.self) { _ in
                                    Image(systemName: "drop.fill").font(.system(size: 9, weight: .bold))
                                }
                            }
                            Text(kind.cycleTitle)
                                .font(.themeSans(size: 12, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(isOn ? Color.white : Theme.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isOn ? CycleColors.period : Theme.surfaceInset)
                        )
                    }
                    .buttonStyle(.rafePress)
                    .accessibilityLabel("\(kind.cycleTitle) bleeding")
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
    }

    private var symptoms: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How do you feel?")
                .font(.themeSans(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                ForEach(CycleStudioModel.symptomKinds, id: \.self) { kind in
                    let isOn = model.hasSymptom(kind, on: day)
                    Button {
                        model.toggleSymptom(kind, on: day)
                        RafeFeedback.haptic(.selection)
                    } label: {
                        Label(kind.cycleTitle, systemImage: kind.cycleSymbol)
                            .font(.themeSans(size: 13, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(isOn ? Theme.onPrimary : Theme.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Capsule().fill(isOn ? Theme.primaryFill : Theme.surfaceInset))
                    }
                    .buttonStyle(.rafePress)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
    }

    @ViewBuilder
    private func periodAction(kind: CycleDayKind, forecast: CycleForecast) -> some View {
        if let start = forecast.runningPeriodStart, day >= start {
            Button(action: onEnd) {
                Label("My period ended this day", systemImage: "checkmark")
            }
            .buttonStyle(CycleSoftButtonStyle())
        } else if kind != .period {
            Button(action: onStart) {
                Label("My period started this day", systemImage: "drop.fill")
            }
            .buttonStyle(CycleSoftButtonStyle())
        }
    }
}

// MARK: - Picking another day

struct CycleDatePickSheet: View {
    let model: CycleStudioModel
    let purpose: CycleStudioView.DatePurpose
    var onSave: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var date = Date.now

    private var range: ClosedRange<Date> {
        let today = Date.now
        let floor: Date
        if purpose == .end, let start = model.forecast.runningPeriodStart ?? model.forecast.lastStart {
            floor = start
        } else {
            floor = Calendar.current.date(byAdding: .year, value: -1, to: today) ?? today
        }
        return min(floor, today)...today
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                DatePicker(
                    purpose == .start ? "When did it start?" : "When did it end?",
                    selection: $date,
                    in: range,
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .tint(CycleColors.period)

                Button {
                    onSave(date)
                } label: {
                    Text(purpose == .start ? "Save start day" : "Save end day")
                }
                .buttonStyle(CycleFilledButtonStyle(tint: purpose == .start ? CycleColors.period : Theme.primaryFill, height: 54))
                Spacer()
            }
            .padding(20)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(purpose == .start ? "Period started" : "Period ended")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Settings

struct CycleStudioSettings: View {
    @Bindable var model: CycleStudioModel

    @Environment(\.dismiss) private var dismiss
    @AppStorage(CycleFertileReminder.showFertilityKey) private var showFertility = true
    @AppStorage(CycleFertileReminder.enabledKey) private var fertileReminder = false
    @State private var editingPeriod: CyclePeriodEdit?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(
                        "Cycle length: \(model.settings.typicalCycleLength) days",
                        value: Binding(get: { model.settings.typicalCycleLength }, set: { model.setCycleLength($0) }),
                        in: 21...45
                    )
                    Stepper(
                        "Period length: \(model.settings.typicalPeriodLength) days",
                        value: Binding(get: { model.settings.typicalPeriodLength }, set: { model.setPeriodLength($0) }),
                        in: 2...10
                    )
                } header: {
                    Text("Your cycle")
                } footer: {
                    Text("After two logged periods, Rafe uses your real dates instead.")
                }

                Section {
                    Toggle("Ovulation and pregnancy chance", isOn: $showFertility)
                } header: {
                    Text("Show")
                } footer: {
                    Text(CycleText.notBirthControl)
                }

                Section("Reminders") {
                    Toggle("The day before my period", isOn: Binding(
                        get: { model.settings.remindersOn },
                        set: { isOn in
                            Task { @MainActor in
                                if isOn { _ = await CycleFertileReminder.requestPermission() }
                                model.setRemindersOn(isOn)
                            }
                        }
                    ))
                    if showFertility {
                        Toggle("When my fertile days start", isOn: Binding(
                            get: { fertileReminder },
                            set: { isOn in
                                Task { @MainActor in
                                    let allowed = isOn ? await CycleFertileReminder.requestPermission() : true
                                    fertileReminder = isOn && allowed
                                    CycleFertileReminder.reschedule(forecast: model.forecast)
                                }
                            }
                        ))
                    }
                }

                if !model.logs.isEmpty {
                    Section {
                        ForEach(model.logs.reversed()) { log in
                            Button {
                                editingPeriod = CyclePeriodEdit(start: log.startDate, end: log.endDate)
                            } label: {
                            HStack {
                                Text(rangeText(log))
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer()
                                if let end = log.endDate {
                                    let days = (Calendar.current.dateComponents([.day], from: log.startDate, to: end).day ?? 0) + 1
                                    Text("\(days) days")
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Image(systemName: "chevron.forward")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            }
                        }
                        .onDelete { offsets in
                            let reversed = Array(model.logs.reversed())
                            for index in offsets where reversed.indices.contains(index) {
                                model.deletePeriod(reversed[index])
                            }
                        }
                    } header: {
                        Text("Past periods")
                    } footer: {
                        Text("Tap a period to change its dates. Swipe left to delete it.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .onChange(of: showFertility) { _, _ in
                CycleFertileReminder.reschedule(forecast: model.forecast)
            }
            .rafePageSheet(item: $editingPeriod) { edit in
                CyclePeriodEditSheet(model: model, edit: edit)
            }
            .navigationTitle("Cycle settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func rangeText(_ log: PeriodLogRecord) -> String {
        let start = model.shortDate(log.startDate)
        guard let end = log.endDate else {
            return log.id == model.logs.last?.id && model.forecast.isInPeriod ? "\(start) – now" : start
        }
        return "\(start) – \(model.shortDate(end))"
    }
}

// MARK: - Editing a period

struct CyclePeriodEdit: Identifiable {
    let id = UUID()
    /// Nil adds a new period.
    let start: Date?
    let end: Date?
}

/// Change when a period started and ended, in plain steps.
struct CyclePeriodEditSheet: View {
    let model: CycleStudioModel
    let edit: CyclePeriodEdit

    @Environment(\.dismiss) private var dismiss
    @State private var start = Date.now
    @State private var hasEnded = false
    @State private var end = Date.now
    @State private var problem: String?
    @State private var confirmingDelete = false

    private var today: Date { Date.now }
    private var floor: Date { Calendar.current.date(byAdding: .year, value: -2, to: today) ?? today }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Started", selection: $start, in: floor...today, displayedComponents: .date)
                        .tint(CycleColors.period)
                    Toggle("It has ended", isOn: $hasEnded.animation())
                    if hasEnded {
                        DatePicker("Ended", selection: $end, in: min(start, today)...today, displayedComponents: .date)
                            .tint(CycleColors.period)
                    }
                } footer: {
                    if let problem {
                        Text(problem).foregroundStyle(CycleColors.period)
                    }
                }

                Section {
                    Button {
                        save()
                    } label: {
                        Text("Save")
                            .font(.themeSans(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    if edit.start != nil {
                        Button("Delete this period", role: .destructive) { confirmingDelete = true }
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(edit.start == nil ? "Add a period" : "Edit period")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onChange(of: start) { _, newStart in
                if end < newStart { end = newStart }
            }
            .confirmationDialog("Delete this period?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let original = edit.start,
                       let log = model.logs.first(where: { Calendar.current.isDate($0.startDate, inSameDayAs: original) }) {
                        model.deletePeriod(log)
                    }
                    dismiss()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            start = edit.start ?? today
            hasEnded = edit.end != nil
            end = edit.end ?? start
        }
    }

    private func save() {
        switch model.updatePeriod(originalStart: edit.start, start: start, end: hasEnded ? end : nil) {
        case .saved:
            dismiss()
        case .nearExisting(let other):
            problem = "Another period starts on \(model.shortDate(other)). Periods are usually at least 10 days apart; change that one first."
        }
    }
}
