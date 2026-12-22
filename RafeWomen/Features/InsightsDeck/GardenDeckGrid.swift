//
//  GardenDeckGrid.swift
//  RafeWomen
//
//  The Garden calendar is a seven-column, 60-date view. A limited window
//  keeps older dates as locked date-only cells, never as hidden meal data.
//
//  Every cell reads like a page of a garden diary: the date on top, the day's
//  flower under it. One petal is one meal — a bud is a single meal, a rest day
//  is a seed — so the day can be read by counting, without a legend.
//

import SwiftUI

struct GardenDeckGrid: View {
    let cells: [GardenGridCell]
    let weekdayLabels: [String]
    let selectedIndex: Int
    let cycleEnabled: Bool
    var onSelect: (Int) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(Array(weekdayLabels.enumerated()), id: \.offset) { _, label in
                    Text(label)
                        .font(.rafeSans(11, .bold))
                        .foregroundStyle(InsightsDeckPalette.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Weekdays")

            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(cells.indices, id: \.self) { cellIndex in
                    gridCell(cells[cellIndex])
                }
            }
            .accessibilityIdentifier("insightsGardenGrid")
        }
    }

    @ViewBuilder
    private func gridCell(_ cell: GardenGridCell) -> some View {
        switch cell {
        case .spacer:
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: Self.cellHeight)
                .accessibilityHidden(true)
        case .locked(let date):
            VStack(spacing: 2) {
                GardenDateMark(date: date, state: .locked)
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(InsightsDeckPalette.ink.opacity(0.22))
                    .frame(width: Self.flowerBox, height: Self.flowerBox)
            }
            .frame(maxWidth: .infinity)
            .frame(height: Self.cellHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(date.formatted(date: .complete, time: .omitted)), locked in Rafe Pro"))
        case .day(let index, let day):
            dayCell(day, index: index)
        }
    }

    static let cellHeight: CGFloat = 50
    static let flowerBox: CGFloat = 28

    private func dayCell(_ day: GardenDay, index: Int) -> some View {
        let isSelected = selectedIndex == index
        let isToday = calendarDayIsToday(day.date)
        let state: GardenDateMark.Emphasis = isToday ? .today : (isSelected ? .selected : .normal)
        return Button {
            onSelect(index)
        } label: {
            VStack(spacing: 2) {
                GardenDateMark(date: day.date, state: state)
                GardenDayFlower(day: day)
                    .frame(width: Self.flowerBox, height: Self.flowerBox)
            }
            .frame(maxWidth: .infinity)
            .frame(height: Self.cellHeight)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(InsightsDeckPalette.highlight.opacity(0.14))
                }
            }
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(InsightsDeckPalette.highlight, lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.rafePress)
        .accessibilityLabel(Text(accessibilityLabel(for: day)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func calendarDayIsToday(_ date: Date) -> Bool {
        Calendar.current.isDateInToday(date)
    }

    private func accessibilityLabel(for day: GardenDay) -> String {
        let date = day.date.formatted(date: .complete, time: .omitted)
        guard day.tended else { return "\(date), a resting day" }
        let calories = day.summary.calories.formatted(.number.locale(Locale.current))
        var label = "\(date), \(day.summary.mealCount) meals, \(calories) kilocalories"
        if cycleEnabled, day.summary.lifeStage.stage == .cycle, let phase = day.summary.lifeStage.phase {
            label += ", \(phase.title) phase"
        }
        return label
    }
}

// MARK: - The date

/// The day number above a flower. The first of a month shows the month's name
/// instead, so sixty days read as two or three clear months. Today sits in a
/// small mint capsule.
private struct GardenDateMark: View {
    enum Emphasis { case normal, selected, today, locked }

    let date: Date
    let state: Emphasis

    private var isFirstOfMonth: Bool {
        Calendar.current.component(.day, from: date) == 1
    }

    private var dayNumber: String {
        "\(Calendar.current.component(.day, from: date))"
    }

    private var monthName: String {
        date.formatted(.dateTime.month(.abbreviated)).uppercased()
    }

    var body: some View {
        Group {
            if state == .today {
                Text(isFirstOfMonth ? monthName : dayNumber).lineLimit(1).minimumScaleFactor(0.8)
                    .font(.rafeSans(10.5, .bold).monospacedDigit())
                    .foregroundStyle(InsightsDeckPalette.page)
                    .padding(.horizontal, 6)
                    .frame(height: 15)
                    .background(InsightsDeckPalette.highlight, in: Capsule())
            } else if isFirstOfMonth {
                Text(monthName)
                    .font(.rafeSans(9, .bold))
                    .tracking(0.8)
                    .foregroundStyle(state == .locked
                        ? InsightsDeckPalette.highlight.opacity(0.35)
                        : InsightsDeckPalette.highlight)
                    .frame(height: 15)
            } else {
                Text(dayNumber)
                    .font(.rafeSans(10.5, .semibold).monospacedDigit())
                    .foregroundStyle(color)
                    .frame(height: 15)
            }
        }
        .lineLimit(1)
        .accessibilityHidden(true)
    }

    private var color: Color {
        switch state {
        case .selected: InsightsDeckPalette.ink
        case .locked: InsightsDeckPalette.ink.opacity(0.28)
        default: InsightsDeckPalette.inkSoft
        }
    }
}

// MARK: - The flower

private struct GardenDayFlower: View {
    let day: GardenDay

    @Environment(\.rafeWinter) private var isWinter

    /// One petal per meal, up to six.
    private var petals: Int { min(day.summary.mealCount, 6) }

    var body: some View {
        Group {
            if petals >= 2 {
                GardenBloomShape(petalCount: petals)
                    .fill(day.flowerColor)
                    .overlay {
                        GardenBloomShape(petalCount: petals)
                            .stroke(InsightsDeckPalette.gardenNightInk.opacity(0.35), lineWidth: 0.5)
                    }
                    .overlay {
                        Circle()
                            .fill(day.isOverGoal ? InsightsDeckPalette.gardenOverGoal : InsightsDeckPalette.gardenPetal)
                            .frame(width: 5.4, height: 5.4)
                    }
                    .frame(width: bloomSize, height: bloomSize)
                    .overlay(alignment: .top) {
                        if isWinter { snowCap(width: bloomSize * 0.56).offset(y: -1.6) }
                    }
            } else if petals == 1 {
                GardenBudShape()
                    .fill(InsightsDeckPalette.highlight)
                    .overlay(GardenBudShape().stroke(InsightsDeckPalette.gardenNightInk.opacity(0.35), lineWidth: 0.5))
                    .frame(width: 11, height: 15)
                    .overlay(alignment: .top) {
                        if isWinter { snowCap(width: 8).offset(y: -1.4) }
                    }
            } else {
                Circle()
                    .fill(InsightsDeckPalette.ink.opacity(0.30))
                    .frame(width: 6, height: 6)
            }
        }
        .frame(width: GardenDeckGrid.flowerBox, height: GardenDeckGrid.flowerBox)
        .accessibilityHidden(true)
    }

    /// Winter: a small cap of snow on the flower's top, outlined faintly so
    /// it reads on the light sheet. Still; nothing here moves.
    private func snowCap(width: CGFloat) -> some View {
        SnowCapShape()
            .fill(Color.white)
            .overlay(SnowCapShape().stroke(InsightsDeckPalette.gardenNightInk.opacity(0.22), lineWidth: 0.5))
            .frame(width: width, height: width * 0.34)
    }

    /// The bloom grows with the day's calories but never leaves its cell.
    private var bloomSize: CGFloat {
        min(max(day.flowerSize, 20), GardenDeckGrid.flowerBox)
    }
}

/// A rosette of `petalCount` petals around the centre of `rect`, scaled to fit it.
/// Two petals open like a V; three or more are spread evenly around the circle.
struct GardenBloomShape: Shape {
    let petalCount: Int

    func path(in rect: CGRect) -> Path {
        let count = min(max(petalCount, 2), 6)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let petalWidth = radius * (count <= 3 ? 0.86 : 0.74)
        let petal = Path(ellipseIn: CGRect(
            x: center.x - petalWidth / 2,
            y: center.y - radius,
            width: petalWidth,
            height: radius * 1.05
        ))

        var path = Path()
        for index in 0..<count {
            let angle: CGFloat = count == 2
                ? (index == 0 ? -0.58 : 0.58)
                : CGFloat(index) * 2 * .pi / CGFloat(count)
            // Rotate about the centre: move it to the origin, rotate, move it back.
            let transform = CGAffineTransform(translationX: center.x, y: center.y)
                .rotated(by: angle)
                .translatedBy(x: -center.x, y: -center.y)
            path.addPath(petal.applying(transform))
        }
        return path
    }
}

struct GardenBudShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 12
        let sy = rect.height / 16
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        var path = Path()
        path.move(to: point(6, 1))
        path.addCurve(to: point(6, 14), control1: point(10, 5), control2: point(10.5, 10))
        path.addCurve(to: point(6, 1), control1: point(1.5, 10), control2: point(2, 5))
        path.closeSubpath()
        return path
    }
}

// MARK: - Legend

/// How to read the calendar: petals are meals, colour is what led the day.
struct GardenDeckLegend: View {
    private struct Item: Identifiable {
        enum Mark { case petals, bud, dot(Color) }
        let title: String
        let mark: Mark
        var id: String { title }
    }

    private let items: [Item] = [
        Item(title: "One petal per meal", mark: .petals),
        Item(title: "A bud: one meal", mark: .bud),
        Item(title: "Protein", mark: .dot(InsightsDeckPalette.highlight)),
        Item(title: "Carbs", mark: .dot(InsightsDeckPalette.summaryButter)),
        Item(title: "Fat", mark: .dot(InsightsDeckPalette.macrosPeriwinkle)),
        Item(title: "Coral heart: over goal", mark: .dot(InsightsDeckPalette.gardenOverGoal)),
        Item(title: "Seed: a rest day", mark: .dot(InsightsDeckPalette.ink.opacity(0.35)))
    ]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 9) {
            ForEach(items) { item in
                HStack(spacing: 7) {
                    mark(item.mark)
                        .frame(width: 16, height: 16)
                        .accessibilityHidden(true)
                    Text(item.title)
                        .font(.rafeSans(12, .medium))
                        .foregroundStyle(InsightsDeckPalette.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder
    private func mark(_ mark: Item.Mark) -> some View {
        switch mark {
        case .petals:
            GardenBloomShape(petalCount: 5)
                .fill(InsightsDeckPalette.summaryButter)
        case .bud:
            GardenBudShape()
                .fill(InsightsDeckPalette.highlight)
                .frame(width: 9, height: 13)
        case .dot(let color):
            Circle().fill(color).frame(width: 10, height: 10)
        }
    }
}
