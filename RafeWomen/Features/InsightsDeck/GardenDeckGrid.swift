//
//  GardenDeckGrid.swift
//  RafeWomen
//
//  The Garden calendar is a seven-column, 60-date view. A limited window
//  keeps older dates as locked date-only cells, never as hidden meal data.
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
                        .font(.rafeSans(11.5, .bold))
                        .foregroundStyle(InsightsDeckPalette.softSage)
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
                .frame(height: 46)
                .accessibilityHidden(true)
        case .locked(let date):
            Image(systemName: "lock.fill")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(InsightsDeckPalette.cream.opacity(0.22))
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .accessibilityLabel(Text("\(date.formatted(date: .complete, time: .omitted)), locked in Rafe Pro"))
        case .day(let index, let day):
            dayCell(day, index: index)
        }
    }

    private func dayCell(_ day: GardenDay, index: Int) -> some View {
        let isSelected = selectedIndex == index
        return Button {
            onSelect(index)
        } label: {
            GardenDayFlower(day: day)
                .frame(width: 30, height: 30)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(InsightsDeckPalette.mintGlow.opacity(0.14))
                    }
                }
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .strokeBorder(InsightsDeckPalette.mintGlow, lineWidth: 1.5)
                    } else if calendarDayIsToday(day.date) {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .strokeBorder(InsightsDeckPalette.gardenMoon.opacity(0.6), lineWidth: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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

private struct GardenDayFlower: View {
    let day: GardenDay

    var body: some View {
        Group {
            if day.summary.mealCount >= 2 {
                GardenBloomShape(petalCount: min(max(day.summary.mealCount + 2, 4), 6))
                    .fill(day.flowerColor)
                    .overlay {
                        GardenBloomShape(petalCount: min(max(day.summary.mealCount + 2, 4), 6))
                            .stroke(InsightsDeckPalette.gardenNightInk.opacity(0.35), lineWidth: 0.5)
                    }
                    .overlay {
                        Circle()
                            .fill(day.isOverGoal ? InsightsDeckPalette.gardenOverGoal : InsightsDeckPalette.gardenPetal)
                            .frame(width: 5.4, height: 5.4)
                    }
            } else if day.summary.mealCount == 1 {
                GardenBudShape()
                    .fill(InsightsDeckPalette.mintGlow)
                    .overlay(GardenBudShape().stroke(InsightsDeckPalette.gardenNightInk.opacity(0.35), lineWidth: 0.5))
                    .frame(width: 11, height: 15)
            } else {
                Circle()
                    .fill(InsightsDeckPalette.cream.opacity(0.30))
                    .frame(width: 6, height: 6)
            }
        }
        .frame(width: day.flowerSize, height: day.flowerSize)
        .accessibilityHidden(true)
    }
}

private struct GardenBloomShape: Shape {
    let petalCount: Int

    func path(in rect: CGRect) -> Path {
        let count = min(max(petalCount, 4), 6)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let petalRect = CGRect(x: center.x - 4.4, y: center.y - 11, width: 8.8, height: 11.2)
        var path = Path()
        for petal in 0..<count {
            let ellipse = Path(ellipseIn: petalRect)
            let angle = CGFloat(petal) * 2 * .pi / CGFloat(count)
            let transform = CGAffineTransform(translationX: -center.x, y: -center.y)
                .rotated(by: angle)
                .translatedBy(x: center.x, y: center.y)
            path.addPath(ellipse.applying(transform))
        }
        return path
    }
}

private struct GardenBudShape: Shape {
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
