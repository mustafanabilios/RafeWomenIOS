import SwiftUI

private enum BouquetRitual {
    private static let key = "rafe.bouquet.lastTiedWeek"

    private static var currentWeekKey: String {
        let calendar = Calendar(identifier: .iso8601)
        let parts = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: .now)
        return "\(parts.yearForWeekOfYear ?? 0)-\(parts.weekOfYear ?? 0)"
    }

    static func hasTiedThisWeek() -> Bool {
        UserDefaults.standard.string(forKey: key) == currentWeekKey
    }

    static func markTied() {
        UserDefaults.standard.set(currentWeekKey, forKey: key)
    }
}

struct BouquetShelf: View {
    let weekStems: [Bool]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tied = false

    private var normalizedStems: [Bool] {
        Array((weekStems + Array(repeating: false, count: 7)).prefix(7))
    }
    private var allTied: Bool { normalizedStems.allSatisfy { $0 } }
    private var gathered: Int { normalizedStems.filter { $0 }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("This week’s bouquet")
                .font(.system(size: 16, weight: .bold, design: .serif))
                .foregroundStyle(Theme.textPrimary)

            HStack(alignment: .bottom, spacing: 14) {
                pastBouquet(opacity: 0.85)
                pastBouquet(opacity: 0.6)
                pastBouquet(opacity: 0.38)
                Rectangle()
                    .fill(Theme.track)
                    .frame(width: 1, height: 34)
                    .padding(.horizontal, 2)

                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(0..<7, id: \.self) { index in
                        Capsule()
                            .fill(normalizedStems[index]
                                  ? (index.isMultiple(of: 2) ? Theme.accent : Theme.aquaMist)
                                  : Theme.track)
                            .frame(width: 6, height: normalizedStems[index]
                                   ? CGFloat(26 + (index * 7) % 14)
                                   : 13)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("\(gathered) of 7 days with meals logged this week")
            }
            .frame(height: 46)

            ZStack {
                Text(allTied
                     ? "Tied with a petal ribbon — a full bloom week."
                     : "\(gathered) of 7 stems gathered · Sunday ties the bouquet")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)

                if allTied {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .trim(from: 0, to: tied ? 1 : 0)
                        .stroke(Theme.petal, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .frame(width: 70, height: 12)
                        .opacity(0.9)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .strokeBorder(Theme.hairline, lineWidth: 1))
        .onAppear(perform: prepareRibbon)
        .onChange(of: allTied) { _, value in
            if value { prepareRibbon() }
        }
    }

    private func prepareRibbon() {
        guard allTied else { return }
        guard !BouquetRitual.hasTiedThisWeek() else {
            tied = true
            return
        }
        BouquetRitual.markTied()
        if reduceMotion {
            tied = true
        } else {
            withAnimation(MeadowMotion.slow.delay(0.3)) { tied = true }
        }
    }

    private func pastBouquet(opacity: Double) -> some View {
        VStack(spacing: 2) {
            ZStack {
                Circle().fill(Theme.accent).frame(width: 10, height: 10).offset(y: -8)
                Circle().fill(Theme.aquaMist).frame(width: 8, height: 8).offset(x: -7, y: -2)
                Circle().fill(Theme.petal).frame(width: 8, height: 8).offset(x: 7, y: -2)
            }
            Capsule().fill(Theme.accent).frame(width: 2, height: 14)
            Capsule().fill(Theme.petal).frame(width: 12, height: 3)
        }
        .opacity(opacity)
        .accessibilityHidden(true)
    }
}
