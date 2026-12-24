//
//  SummaryCardSheet.swift
//  RafeWomen
//
//  A glance across the four cards, with each tile retaining its own state.
//

import SwiftUI

struct SummaryCardSheet: View {
    let model: SummaryCardModel
    let onSelectTile: (SummaryTileModel) -> Void

    @Environment(\.locale) private var locale
    @AppStorage(WeightNumberVisibility.key) private var hideWeightNumbers = false

    @State private var showsLearned = false

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(model.tiles) { tile in
                    tileButton(tile)
                }
            }

            gentleNote

            learnedRow

            Text("Information, never a grade.")
                .font(.rafeSans(12, .medium))
                .foregroundStyle(InsightsDeckPalette.inkSoft)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 1)
                .accessibilityLabel(Text("Information, never a grade."))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .rafePageSheet(isPresented: $showsLearned) {
            LearnedSheet()
                .rafeCenteredContent()
                .presentationDetents([.large])
                .presentationBackground(Theme.background)
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.kicker)
                .font(.rafeSans(11.5, .bold))
                .tracking(1.84)
                .foregroundStyle(InsightsDeckPalette.summaryButter)
            Text(model.headline)
                .font(.rafeSerif(22, .regular).italic())
                .foregroundStyle(InsightsDeckPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.top, 16)
    }

    private func tileButton(_ tile: SummaryTileModel) -> some View {
        Button {
            onSelectTile(tile)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    Text(tile.label)
                        .font(.rafeSans(11.5, .bold))
                        .tracking(1.38)
                        .foregroundStyle(accent(for: tile.card))
                    Spacer(minLength: 0)
                    if tile.status == .locked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(InsightsDeckPalette.inkSoft)
                            .accessibilityHidden(true)
                    }
                }

                Text(tile.displayValue(
                    hideWeightNumbers: hideWeightNumbers,
                    unit: .preferred,
                    locale: locale
                ))
                    .font(.rafeSerif(30, .semibold))
                    .foregroundStyle(InsightsDeckPalette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .padding(.top, 6)

                if let detail = tile.detail {
                    Text(detail)
                        .font(.rafeSans(12.5, .medium))
                        .foregroundStyle(InsightsDeckPalette.inkSoft)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }

                Spacer(minLength: 8)
                if tile.card != .weight || !hideWeightNumbers {
                    tileVisual(tile.visual)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(accent(for: tile.card).opacity(tile.status == .locked ? 0.045 : 0.10))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(accent(for: tile.card).opacity(0.32), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(tile.status == .loading)
        .accessibilityLabel(Text(accessibilityLabel(for: tile)))
        .accessibilityHint(Text(tile.status == .locked ? "Shows Rafe Pro options" : "Opens the card"))
    }

    @ViewBuilder
    private func tileVisual(_ visual: SummaryTileVisual) -> some View {
        switch visual {
        case .none:
            Color.clear.frame(height: 14)
        case .gardenDots(let states):
            HStack(spacing: 5) {
                ForEach(Array(states.enumerated()), id: \.offset) { _, state in
                    Circle()
                        .fill(gardenDotColor(state))
                        .frame(width: 14, height: 14)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityHidden(true)
        case .macroBars(let widths):
            VStack(spacing: 5) {
                ForEach(Array(widths.enumerated()), id: \.offset) { index, width in
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(InsightsDeckPalette.ink.opacity(0.10))
                            Capsule()
                                .fill(macroColor(at: index))
                                .frame(width: geometry.size.width * CGFloat(min(max(width ?? 0, 0), 100) / 100))
                        }
                    }
                    .frame(height: 6)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
        case .weightSparkline(let values):
            if values.count > 1 {
                SummarySparkline(values: values)
                    .stroke(
                        InsightsDeckPalette.weightPetal,
                        style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: 120, height: 30)
                    .accessibilityHidden(true)
            } else {
                Color.clear.frame(height: 30)
            }
        case .cycleRing(let progress):
            ZStack {
                Circle()
                    .stroke(InsightsDeckPalette.ink.opacity(0.14), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: CGFloat(min(max(progress, 0), 1)))
                    .stroke(InsightsDeckPalette.rhythmAqua, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 34, height: 34)
            .accessibilityHidden(true)
        }
    }

    /// What Rafe has learned from her diary, with the way in.
    @ViewBuilder
    private var learnedRow: some View {
        let count = HabitMemory.shared.snapshot.learned.count
        if count > 0 {
            Button { showsLearned = true } label: {
                HStack(spacing: 14) {
                    AfterLogFlower(petals: 5, size: 38)
                    Text(count == 1 ? "Rafe learned one of your meals" : "Rafe learned \(count) of your meals")
                        .font(.rafeSerif(18, .semibold))
                        .foregroundStyle(InsightsDeckPalette.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(InsightsDeckPalette.inkSoft)
                        .accessibilityHidden(true)
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(InsightsDeckPalette.gardenPetal.opacity(0.16))
                )
                .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .buttonStyle(.rafePress)
        }
    }

    private var gentleNote: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("One gentle thing").lineLimit(1).minimumScaleFactor(0.8)
                .font(.rafeSans(11.5, .bold))
                .foregroundStyle(InsightsDeckPalette.nightPine)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(InsightsDeckPalette.summaryButter, in: Capsule())
            Text(model.gentleTitle)
                .font(.rafeSerif(20, .semibold))
                .foregroundStyle(InsightsDeckPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            Text(model.gentleBody)
                .font(.rafeSans(14, .regular))
                .foregroundStyle(InsightsDeckPalette.inkSoft)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(InsightsDeckPalette.summaryButter.opacity(0.10))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(InsightsDeckPalette.summaryButter.opacity(0.30), lineWidth: 1)
        }
    }

    private func accent(for card: InsightsCardID) -> Color {
        switch card {
        case .summary: InsightsDeckPalette.summaryButter
        case .garden: InsightsDeckPalette.highlight
        case .macros: InsightsDeckPalette.macrosPeriwinkle
        case .weight: InsightsDeckPalette.weightPetal
        case .rhythm: InsightsDeckPalette.rhythmAqua
        }
    }

    private func gardenDotColor(_ state: SummaryGardenDotState) -> Color {
        switch state {
        case .bloom: InsightsDeckPalette.highlight
        case .light: InsightsDeckPalette.summaryButter
        case .rest: InsightsDeckPalette.ink.opacity(0.16)
        case .unavailable: InsightsDeckPalette.ink.opacity(0.08)
        }
    }

    private func macroColor(at index: Int) -> Color {
        switch index {
        case 0: InsightsDeckPalette.macrosPeriwinkle
        case 1: InsightsDeckPalette.macrosAqua
        default: InsightsDeckPalette.macrosMoss
        }
    }

    private func accessibilityLabel(for tile: SummaryTileModel) -> String {
        let value = tile.displayValue(
            hideWeightNumbers: hideWeightNumbers,
            unit: .preferred,
            locale: locale
        )
        return tile.status == .locked
            ? "\(tile.card.title), locked, \(value)"
            : "\(tile.card.title), \(value)"
    }
}

private struct SummarySparkline: Shape {
    let values: [Double]

    func path(in rect: CGRect) -> Path {
        let safeValues = values.filter(\.isFinite)
        guard safeValues.count > 1,
              let minimum = safeValues.min(),
              let maximum = safeValues.max() else { return Path() }
        let span = max(maximum - minimum, 0.0001)
        let points = safeValues.enumerated().map { index, value in
            CGPoint(
                x: rect.minX + rect.width * CGFloat(index) / CGFloat(safeValues.count - 1),
                y: rect.maxY - rect.height * CGFloat((value - minimum) / span)
            )
        }
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        return path
    }
}
