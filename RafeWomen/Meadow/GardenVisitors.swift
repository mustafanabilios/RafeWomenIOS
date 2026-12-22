//
//  GardenVisitors.swift
//  RafeWomen
//
//  Now and then something small stops by on a day she logged. It never
//  depends on calories, goals or Pro, and nothing is ever missing: only the
//  visitors that came are shown. Which day brings whom is drawn from the
//  day itself, so an undone meal or a relaunch never changes the answer.
//

import SwiftUI

enum GardenVisitor: String, CaseIterable, Identifiable {
    case butterfly, bird, bee, snail

    var id: String { rawValue }

    var name: String {
        switch self {
        case .butterfly: "Butterfly"
        case .bird: "Bird"
        case .bee: "Bee"
        case .snail: "Snail"
        }
    }

    /// "a bee", inside a sentence.
    var phrase: String {
        switch self {
        case .butterfly: "a butterfly"
        case .bird: "a little bird"
        case .bee: "a bee"
        case .snail: "a snail"
        }
    }

    var arrivalLine: String {
        switch self {
        case .butterfly: "a butterfly found your garden."
        case .bird: "a little bird stopped by."
        case .bee: "a bee came for the clover."
        case .snail: "a snail took the long way round."
        }
    }

    /// Flies above the plant, or stands on the hill.
    var flies: Bool { self == .butterfly || self == .bee }
}

struct GardenVisit: Equatable, Identifiable {
    let day: Date
    let visitor: GardenVisitor
    var id: Date { day }
}

enum GardenVisitors {
    static let sinceKey = "rafe.visitors.since"
    static let seedKey = "rafe.visitors.seed"
    /// About one logged day in three.
    private static let chance = 34

    /// Visitors begin on the day this version first runs, so no day before
    /// it can claim one she never saw.
    static func beginIfNeeded(now: Date = .now, defaults: UserDefaults = .standard) {
        guard defaults.object(forKey: sinceKey) == nil else { return }
        defaults.set(Calendar.current.startOfDay(for: now), forKey: sinceKey)
        defaults.set(Int.random(in: 1...999_999), forKey: seedKey)
    }

    static func visitor(
        on date: Date,
        loggedDays: [Date],
        since: Date?,
        seed: Int,
        calendar: Calendar = .current
    ) -> GardenVisitor? {
        guard let since else { return nil }
        let day = calendar.startOfDay(for: date)
        guard day >= since, loggedDays.contains(day) else { return nil }
        // Her first logged day with visitors always brings the butterfly.
        if loggedDays.filter({ $0 >= since }).min() == day { return .butterfly }
        let number = RafeDice.dayNumber(day, calendar: calendar)
        guard RafeDice.roll(number, "visit\(seed)") % 100 < chance else { return nil }
        let all = GardenVisitor.allCases
        return all[RafeDice.roll(number, "who\(seed)") % all.count]
    }

    /// Diagnostics: shows this one today, whatever the day drew.
    static let previewKey = "rafe.visitors.preview"

    static func visitor(on date: Date, loggedDays: [Date], defaults: UserDefaults = .standard) -> GardenVisitor? {
        if let preview = defaults.string(forKey: previewKey).flatMap(GardenVisitor.init(rawValue:)),
           Calendar.current.isDateInToday(date) {
            return preview
        }
        return visitor(
            on: date,
            loggedDays: loggedDays,
            since: defaults.object(forKey: sinceKey) as? Date,
            seed: defaults.integer(forKey: seedKey)
        )
    }

    /// Who came, newest first.
    static func visits(loggedDays: [Date], defaults: UserDefaults = .standard) -> [GardenVisit] {
        loggedDays.sorted(by: >).compactMap { day in
            visitor(on: day, loggedDays: loggedDays, defaults: defaults).map { GardenVisit(day: day, visitor: $0) }
        }
    }

    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: sinceKey)
        defaults.removeObject(forKey: seedKey)
    }
}

// MARK: - Drawing

/// Each visitor in a 64 × 64 box, from the garden's own ovals and colours.
struct GardenVisitorArt: View {
    let visitor: GardenVisitor
    /// On the night poster: light feelers and body instead of dark ones.
    var onNight = false
    /// 0 = wings open, 1 = wings folded in.
    var fold: CGFloat = 0

    private var ink: Color { onNight ? InsightsDeckPalette.cream : Theme.textPrimary }
    private let pine = InsightsDeckPalette.pine

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 64
            var canvas = context
            canvas.translateBy(x: (size.width - 64 * scale) / 2, y: (size.height - 64 * scale) / 2)
            canvas.scaleBy(x: scale, y: scale)
            switch visitor {
            case .butterfly: drawButterfly(&canvas)
            case .bird: drawBird(&canvas)
            case .bee: drawBee(&canvas)
            case .snail: drawSnail(&canvas)
            }
        }
        .accessibilityHidden(true)
    }

    private func oval(
        _ canvas: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat,
        _ rx: CGFloat, _ ry: CGFloat, _ color: Color, degrees: Double = 0
    ) {
        var local = canvas
        local.translateBy(x: x, y: y)
        local.rotate(by: .degrees(degrees))
        local.fill(Path(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2)), with: .color(color))
    }

    private func line(_ canvas: inout GraphicsContext, _ color: Color, _ width: CGFloat, _ build: (inout Path) -> Void) {
        var path = Path()
        build(&path)
        canvas.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private func drawButterfly(_ canvas: inout GraphicsContext) {
        canvas.translateBy(x: 32, y: 32)
        canvas.rotate(by: .degrees(-12))
        let open = 1 - 0.55 * fold
        for side in [CGFloat(-1), 1] {
            var wing = canvas
            wing.scaleBy(x: open, y: 1)
            let upper = side < 0 ? InsightsDeckPalette.summaryPetal : InsightsDeckPalette.summaryButter
            oval(&wing, side * 12, -7, 13, 17, upper, degrees: Double(side) * 24)
            oval(&wing, side * 9, 12, 8.5, 10, upper)
            oval(&wing, side * 9, 12, 8.5, 10, InsightsDeckPalette.pine.opacity(0.08))
        }
        canvas.fill(Path(roundedRect: CGRect(x: -2, y: -15, width: 4, height: 33), cornerRadius: 2), with: .color(ink))
        line(&canvas, ink, 1.8) {
            $0.move(to: CGPoint(x: -1, y: -14))
            $0.addQuadCurve(to: CGPoint(x: -9, y: -23), control: CGPoint(x: -4, y: -21))
            $0.move(to: CGPoint(x: 1, y: -14))
            $0.addQuadCurve(to: CGPoint(x: 9, y: -23), control: CGPoint(x: 4, y: -21))
        }
    }

    private func drawBird(_ canvas: inout GraphicsContext) {
        let feather = InsightsDeckPalette.macrosPeriwinkle
        let wing = Color(hex: 0x7F90CF)
        line(&canvas, Theme.accentWarm, 2.2) {
            $0.move(to: CGPoint(x: 29, y: 51)); $0.addLine(to: CGPoint(x: 29, y: 60))
            $0.move(to: CGPoint(x: 36, y: 51)); $0.addLine(to: CGPoint(x: 36, y: 60))
        }
        var tail = Path()
        tail.move(to: CGPoint(x: 46, y: 38))
        tail.addLine(to: CGPoint(x: 61, y: 30))
        tail.addLine(to: CGPoint(x: 58, y: 40))
        tail.addLine(to: CGPoint(x: 50, y: 45))
        tail.closeSubpath()
        canvas.fill(tail, with: .color(wing))
        oval(&canvas, 32, 36, 19, 17, feather)
        oval(&canvas, 20, 24, 12, 12, feather)
        var belly = Path()
        belly.move(to: CGPoint(x: 15, y: 34))
        belly.addCurve(to: CGPoint(x: 34, y: 53), control1: CGPoint(x: 15, y: 46), control2: CGPoint(x: 24, y: 53))
        belly.addCurve(to: CGPoint(x: 15, y: 34), control1: CGPoint(x: 30, y: 45), control2: CGPoint(x: 24, y: 38))
        canvas.fill(belly, with: .color(InsightsDeckPalette.cream))
        var fold = Path()
        fold.move(to: CGPoint(x: 28, y: 31))
        fold.addCurve(to: CGPoint(x: 50, y: 42), control1: CGPoint(x: 38, y: 27), control2: CGPoint(x: 48, y: 32))
        fold.addCurve(to: CGPoint(x: 28, y: 31), control1: CGPoint(x: 40, y: 46), control2: CGPoint(x: 30, y: 42))
        canvas.fill(fold, with: .color(wing))
        var beak = Path()
        beak.move(to: CGPoint(x: 9, y: 22))
        beak.addLine(to: CGPoint(x: 1, y: 26))
        beak.addLine(to: CGPoint(x: 10, y: 29))
        beak.closeSubpath()
        canvas.fill(beak, with: .color(InsightsDeckPalette.summaryButter))
        oval(&canvas, 17, 22, 2.3, 2.3, pine)
    }

    private func drawBee(_ canvas: inout GraphicsContext) {
        let lift = 1 - 0.35 * fold
        oval(&canvas, 28, 20, 9 * lift, 14, InsightsDeckPalette.macrosAqua.opacity(0.6), degrees: -22)
        oval(&canvas, 42, 20, 9 * lift, 14, InsightsDeckPalette.macrosAqua, degrees: 20)
        let body = Path(ellipseIn: CGRect(x: 13, y: 25, width: 42, height: 30))
        canvas.fill(body, with: .color(InsightsDeckPalette.summaryButter))
        var striped = canvas
        striped.clip(to: body)
        striped.fill(Path(CGRect(x: 26.2, y: 20, width: 5.6, height: 40)), with: .color(pine))
        striped.fill(Path(CGRect(x: 37.2, y: 20, width: 5.6, height: 40)), with: .color(pine))
        oval(&canvas, 18.5, 38, 2.3, 2.3, pine)
        line(&canvas, ink, 2) {
            $0.move(to: CGPoint(x: 15, y: 29))
            $0.addQuadCurve(to: CGPoint(x: 6, y: 23), control: CGPoint(x: 12, y: 23))
        }
    }

    private func drawSnail(_ canvas: inout GraphicsContext) {
        let skin = Color(hex: 0xD9C3A2)
        line(&canvas, skin, 2.4) {
            $0.move(to: CGPoint(x: 8, y: 28)); $0.addLine(to: CGPoint(x: 5, y: 18))
            $0.move(to: CGPoint(x: 12, y: 28)); $0.addLine(to: CGPoint(x: 14, y: 18))
        }
        var body = Path()
        body.move(to: CGPoint(x: 6, y: 30))
        body.addCurve(to: CGPoint(x: 13, y: 30), control1: CGPoint(x: 6, y: 24), control2: CGPoint(x: 13, y: 24))
        body.addLine(to: CGPoint(x: 13, y: 43))
        body.addLine(to: CGPoint(x: 50, y: 43))
        body.addCurve(to: CGPoint(x: 62, y: 53), control1: CGPoint(x: 57, y: 43), control2: CGPoint(x: 61, y: 48))
        body.addLine(to: CGPoint(x: 16, y: 53))
        body.addCurve(to: CGPoint(x: 6, y: 43), control1: CGPoint(x: 9, y: 53), control2: CGPoint(x: 6, y: 49))
        body.closeSubpath()
        canvas.fill(body, with: .color(skin))
        oval(&canvas, 36, 32, 17, 17, InsightsDeckPalette.summaryPetal)
        line(&canvas, Theme.accentWarm, 2.6) {
            $0.move(to: CGPoint(x: 36, y: 32))
            $0.addCurve(to: CGPoint(x: 42, y: 33), control1: CGPoint(x: 36, y: 28), control2: CGPoint(x: 42, y: 28))
            $0.addCurve(to: CGPoint(x: 29, y: 32), control1: CGPoint(x: 42, y: 40), control2: CGPoint(x: 30, y: 41))
            $0.addCurve(to: CGPoint(x: 47, y: 27), control1: CGPoint(x: 28, y: 22), control2: CGPoint(x: 41, y: 19))
        }
        oval(&canvas, 9.5, 33, 1.6, 1.6, pine)
    }
}

// MARK: - On Home

/// Today's visitor beside the first-meal plant. It arrives once, in under
/// two seconds, then rests: nothing here keeps drawing.
struct HomeGardenVisitor: View {
    let visitor: GardenVisitor
    let reduceMotion: Bool

    @Environment(\.rafeIsCovered) private var isCovered
    @State private var arrived = false
    @State private var fold: CGFloat = 0
    @AppStorage("rafe.visitors.greetedDay") private var greetedDay = 0

    private var side: CGFloat { visitor.flies ? 34 : 32 }

    var body: some View {
        FoldingVisitor(visitor: visitor, fold: fold)
            .frame(width: side, height: side)
            .offset(resting)
            .offset(arrived ? .zero : entrance)
            .opacity(arrived ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(visitor.arrivalLine))
            .task(id: isCovered) { await arrive() }
    }

    /// Above the plant for the ones that fly, on the grass for the others.
    private var resting: CGSize {
        visitor.flies ? CGSize(width: -4, height: -112) : CGSize(width: -86, height: -12)
    }

    private var entrance: CGSize {
        visitor.flies ? CGSize(width: 46, height: -48) : CGSize(width: -26, height: 0)
    }

    @MainActor
    private func arrive() async {
        guard !isCovered, !arrived else { return }
        let today = RafeDice.dayNumber(.now)
        guard greetedDay != today, !reduceMotion else {
            arrived = true
            return
        }
        try? await Task.sleep(for: .milliseconds(700))
        guard !Task.isCancelled else { return }
        greetedDay = today
        RafeAnalytics.capture("garden_visitor_seen")
        withAnimation(.spring(response: 1.1, dampingFraction: 0.78)) { arrived = true }
        guard visitor.flies else { return }
        for _ in 0..<3 {
            withAnimation(.easeInOut(duration: 0.16)) { fold = 1 }
            try? await Task.sleep(for: .milliseconds(170))
            withAnimation(.easeInOut(duration: 0.2)) { fold = 0 }
            try? await Task.sleep(for: .milliseconds(210))
        }
    }
}

/// Lets SwiftUI animate the wings, since a Canvas has no animatable value.
private struct FoldingVisitor: View, Animatable {
    let visitor: GardenVisitor
    var fold: CGFloat
    var animatableData: CGFloat {
        get { fold }
        set { fold = newValue }
    }
    var body: some View { GardenVisitorArt(visitor: visitor, fold: fold) }
}

// MARK: - In the Garden card

/// Who came by lately. Tapping one opens its day in the calendar below.
struct GardenVisitorsRow: View {
    let visits: [GardenVisit]
    let onSelect: (Date) -> Void

    var body: some View {
        if let newest = visits.first {
            VStack(alignment: .leading, spacing: 12) {
                Text("WHO CAME BY")
                    .font(.rafeSans(11.5, .bold))
                    .tracking(1.84)
                    .foregroundStyle(InsightsDeckPalette.highlight)
                Text(newest.visitor.arrivalLine)
                    .font(.rafeSerif(20, .regular).italic())
                    .foregroundStyle(InsightsDeckPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .top, spacing: 8) {
                    ForEach(visits.prefix(4)) { visit in
                        Button { onSelect(visit.day) } label: { chip(visit) }
                            .buttonStyle(.rafePress)
                    }
                    ForEach(0..<max(0, 4 - visits.count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                }
                Text("They come in their own time, on days you log.")
                    .font(.rafeSans(12.5, .medium))
                    .foregroundStyle(InsightsDeckPalette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 4)
        }
    }

    private func chip(_ visit: GardenVisit) -> some View {
        VStack(spacing: 4) {
            GardenVisitorArt(visitor: visit.visitor)
                .frame(width: 44, height: 44)
                .frame(width: 66, height: 66)
                .background(Circle().fill(InsightsDeckPalette.ink.opacity(0.06)))
            Text(visit.visitor.name)
                .font(.rafeSans(13, .semibold))
                .foregroundStyle(InsightsDeckPalette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(dayText(visit.day))
                .font(.rafeSans(12, .medium))
                .foregroundStyle(InsightsDeckPalette.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Opens that day"))
    }

    private func dayText(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        let days = calendar.dateComponents([.day], from: day, to: calendar.startOfDay(for: .now)).day ?? 0
        return days < 7
            ? day.formatted(.dateTime.weekday(.wide))
            : day.formatted(.dateTime.day().month(.abbreviated))
    }
}
