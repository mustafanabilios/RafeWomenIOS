import SwiftUI

struct MealTimelineRow: View {
    let meal: SixtyDaysMealEntry
    let index: Int
    let isLast: Bool
    var onTap: () -> Void
    var onAdjustPortion: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        Group {
            if let onAdjustPortion {
                deckRow(onAdjustPortion: onAdjustPortion)
            } else {
                legacyRow
            }
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: reduceMotion || appeared ? 0 : 12)
        .onAppear {
            let animation = reduceMotion
                ? Animation.easeInOut(duration: 0.2)
                : Animation.easeOut(duration: 0.5).delay(0.08 + Double(index) * 0.07)
            withAnimation(animation) { appeared = true }
        }
    }

    private var legacyRow: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 8) {
                Text(meal.createdAt.formatted(date: .omitted, time: .shortened))
                    .font(.rafeSans(10, .medium).monospacedDigit())
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 58, alignment: .leading)
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)
                    .padding(.top, 1)

                timelineRail
                    .frame(width: 10)
                    .frame(minHeight: 58)

                VStack(alignment: .leading, spacing: 3) {
                    Text(meal.title)
                        .font(.rafeSans(12, .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(.rafeSans(9.5, .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text("\(meal.calories.formatted(.number.locale(Locale.current))) kcal")
                    .font(.rafeSans(10, .semibold).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.top, 1)
            }
            .frame(minHeight: 58, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.rafePress)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint("Opens this meal for editing")
        .accessibilityIdentifier("mealTimelineRow-\(meal.id.uuidString)")
    }

    private func deckRow(onAdjustPortion: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(meal.createdAt.formatted(date: .omitted, time: .shortened))
                .font(.rafeSans(10, .medium).monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 58, alignment: .leading)
                .minimumScaleFactor(0.75)
                .lineLimit(1)
                .padding(.top, 1)

            timelineRail
                .frame(width: 10)
                .frame(minHeight: 58)

            VStack(alignment: .leading, spacing: 3) {
                Text(meal.title)
                    .font(.rafeSans(12, .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(accessibilityLabel)
                    .accessibilityHint("Opens this meal for editing")
                    .accessibilityAction { onTap() }

                HStack(alignment: .top, spacing: 5) {
                    PortionBadge(
                        multiplier: meal.servingMultiplier,
                        gramsPerServing: meal.gramsPerServing,
                        onTap: onAdjustPortion,
                        font: .rafeSans(9.5, .medium)
                    )
                    Text(subtitle)
                        .font(.rafeSans(9.5, .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("\(meal.calories.formatted(.number.locale(Locale.current))) kcal")
                .font(.rafeSans(10, .semibold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.top, 1)
        }
        .frame(minHeight: 58, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mealTimelineRow-\(meal.id.uuidString)")
    }

    private var timelineRail: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                if !isLast {
                    Rectangle()
                        .fill(Theme.hairline)
                        .frame(width: 1)
                        .frame(height: geometry.size.height)
                }
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().strokeBorder(Theme.surface, lineWidth: 3))
                    .zIndex(1)
            }
            .frame(width: 10, height: geometry.size.height, alignment: .top)
        }
    }

    private var subtitle: String {
        guard let macros = meal.macros else { return meal.slot.title }
        return "\(meal.slot.title) · P \(Int(macros.protein.rounded()))g · C \(Int(macros.carbs.rounded()))g · F \(Int(macros.fat.rounded()))g"
    }

    private var accessibilityLabel: String {
        "\(meal.title), \(meal.slot.title), \(meal.createdAt.formatted(date: .omitted, time: .shortened)), \(meal.calories) kilocalories"
    }
}
