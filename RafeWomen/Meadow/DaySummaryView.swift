import SwiftUI

struct DaySummaryView: View {
    let day: MeadowDay
    let meals: [Meal]
    let targetCalories: Int
    let onBack: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appearedMealIDs: Set<UUID> = []

    private var orderedMeals: [Meal] {
        meals.sorted { $0.createdAt < $1.createdAt }
    }

    private var targetPercentage: Int {
        guard targetCalories > 0 else { return 0 }
        let percentage = Int((Double(day.kcal) / Double(targetCalories) * 100).rounded())
        return min(max(percentage, 0), 999)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.meadowInk)
                            .frame(width: 40, height: 40)
                            .background(Theme.meadowOat, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back to your meadow")

                    Text(day.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                        .font(.themeSerif(size: 28, weight: .heavy))
                        .foregroundStyle(Theme.meadowInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    if !orderedMeals.isEmpty, ThemeStore.shared.selectedThemeID == .velvetVerdigris {
                        VelvetWaxSeal(size: 26)
                    }
                    Spacer(minLength: 0)
                }

                Text("a \(day.petals)-petal bloom — the garden remembers.")
                    .font(.themeSerif(size: 13, weight: .regular).italic())
                    .foregroundStyle(Theme.meadowSub)
                    .padding(.top, 10)
                    .padding(.bottom, 20)

                heroCard

                SectionDivider(variant: .summary)
                    .padding(.vertical, 18)

                Text("That day's plates")
                    .font(.themeSerif(size: 17, weight: .bold))
                    .foregroundStyle(Theme.meadowInk)
                    .padding(.top, 24)
                    .padding(.bottom, 12)

                VStack(spacing: 10) {
                    ForEach(Array(orderedMeals.enumerated()), id: \.element.id) { index, meal in
                        mealCard(meal)
                            .scaleEffect(appearedMealIDs.contains(meal.id) ? 1 : 0.88, anchor: .bottom)
                            .offset(y: appearedMealIDs.contains(meal.id) ? 0 : 12)
                            .opacity(appearedMealIDs.contains(meal.id) ? 1 : 0)
                            .animation(
                                reduceMotion ? nil : mealAnimation.delay(Double(index) * 0.06),
                                value: appearedMealIDs.contains(meal.id)
                            )
                    }
                }

                Text("Every plate that day watered your garden. 🌼")
                    .font(.themeSerif(size: 13, weight: .regular).italic())
                    .foregroundStyle(Theme.meadowSub)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 18)
                    .background(Theme.meadowOat, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .padding(.top, 18)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.meadowLinen.ignoresSafeArea())
        .onAppear(perform: revealMeals)
    }

    private var heroCard: some View {
        VStack(spacing: 16) {
            HStack {
                Spacer(minLength: 0)
                Text(day.isOver ? "wide bloom 🌼" : "full bloom 🌼")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.meadowMint)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Theme.meadowMintSoft, in: Capsule())
            }

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(day.kcal.formatted(.number.locale(Locale(identifier: "en_US"))))
                        .font(.system(size: 40, weight: .heavy, design: .serif))
                        .foregroundStyle(Theme.meadowInk)
                        .monospacedDigit()
                    Text("kcal")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.meadowSub)
                }
                Spacer()
                calorieRing
            }

            HStack(spacing: 8) {
                macroPill("Protein", grams: day.proteinGrams, color: Theme.meadowMint)
                macroPill("Carbohydrates", grams: day.carbohydrateGrams, color: Theme.meadowButter)
                macroPill("Fat", grams: day.fatGrams, color: Theme.meadowLilac)
            }
        }
        .padding(18)
        .background(Theme.meadowOat, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var calorieRing: some View {
        let share = targetCalories > 0
            ? min(max(Double(day.kcal) / Double(targetCalories), 0), 1)
            : 0
        return ZStack {
            Circle()
                .stroke(Theme.meadowTrack, lineWidth: 6)
            Circle()
                .trim(from: 0, to: share)
                .stroke(day.isOver ? Theme.overGoal : Theme.meadowMint,
                        style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(targetPercentage)%")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.meadowInk)
                    .monospacedDigit()
                Text("of target")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(Theme.meadowSub)
            }
            .accessibilityHidden(true)
        }
        .frame(width: 64, height: 64)
        .accessibilityLabel("\(targetPercentage)% of target")
    }

    private func macroPill(_ name: String, grams: Double, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text("\(Int(grams.rounded())) g")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.meadowInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 7)
        .padding(.vertical, 10)
        .background(Theme.meadowSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(Int(grams.rounded())) grams")
    }

    private func mealCard(_ meal: Meal) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon(for: meal.mealType))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.meadowMint)
                .frame(width: 38, height: 38)
                .background(Theme.meadowMintSoft, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(meal.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.meadowInk)
                    .lineLimit(1)
                Text(itemLine(for: meal))
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(Theme.meadowSub)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("\(Int(meal.calories.rounded()).formatted(.number.locale(Locale(identifier: "en_US")))) kcal")
                .font(.themeSerif(size: 15, weight: .bold))
                .foregroundStyle(Theme.meadowInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(14)
        .background(Theme.meadowSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func itemLine(for meal: Meal) -> String {
        let note = meal.notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return [meal.mealType.title, note].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func icon(for type: MealType) -> String {
        switch type {
        case .breakfast: return "sun.low"
        case .lunch: return "sun.max"
        case .dinner: return "moon"
        case .snack: return "leaf"
        }
    }

    private var mealAnimation: Animation {
        .timingCurve(0.34, 1.3, 0.64, 1, duration: 0.55)
    }

    private func revealMeals() {
        let ids = orderedMeals.map(\.id)
        guard !reduceMotion else {
            appearedMealIDs = Set(ids)
            return
        }
        for (index, id) in ids.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.06) {
                withAnimation(mealAnimation) {
                    _ = appearedMealIDs.insert(id)
                }
            }
        }
    }
}
