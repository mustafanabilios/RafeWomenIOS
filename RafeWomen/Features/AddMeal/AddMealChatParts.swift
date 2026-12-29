//
//  AddMealChatParts.swift
//  RafeWomen
//
//  The pieces of Add meal's layout B (the A/B test): the box at the bottom
//  like a chat, her words as a message, Rafe's reply while it reads them,
//  and the answer card that logs in one tap. Rafe's soul stays in it: the
//  day's flower (one petal per meal), Rafe's voice in serif italics, the
//  meadow under the conversation and a note that knows her season.
//

import SwiftData
import SwiftUI

// MARK: - The day's flower

/// The day's flower in words. One petal is one meal, as in the Garden.
enum AddMealGarden {
    /// Meals logged on that day so far (saved meals in the pantry don't count).
    static func petals(on day: Date, in context: ModelContext, calendar: Calendar = .current) -> Int {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return 0 }
        let descriptor = FetchDescriptor<Meal>(predicate: #Predicate<Meal> {
            $0.isPantryTemplate == false && $0.createdAt >= start && $0.createdAt < end
        })
        return (try? context.fetchCount(descriptor)) ?? 0
    }

    private static func dayWord(_ isToday: Bool) -> String { isToday ? "today’s" : "that day’s" }

    /// Above the question, before she logs.
    static func waitingLine(petals: Int, isToday: Bool) -> String {
        let flower = "\(dayWord(isToday)) flower"
        switch petals {
        case ..<1: return "\(flower) is waiting for its first petal"
        case 1: return "\(flower) is a bud so far"
        case 2...5: return "\(flower) has \(petals) petals so far"
        default: return "\(flower) is in full bloom"
        }
    }

    /// On the answer card: what logging this plate does to the flower.
    static func opensLine(petalsBefore: Int, isToday: Bool) -> String {
        let next = petalsBefore + 1
        switch next {
        case 1: return "this plate opens \(dayWord(isToday)) first petal"
        case 2...6: return "this plate adds petal \(next) to \(dayWord(isToday)) flower"
        default: return "\(dayWord(isToday)) flower is in full bloom — this plate still counts"
        }
    }

    /// The moment after logging, in the Garden's own words.
    static func bloomLine(petals: Int) -> String {
        petals <= 1 ? "a bud — the garden remembers." : "a \(min(petals, 6))-petal bloom — the garden remembers."
    }
}

/// The day's flower as a mark: a sprout before the first meal, a bud for one,
/// a rosette for more (the Garden's own shapes).
struct AddMealFlowerMark: View {
    let petals: Int
    var size: CGFloat = 22

    var body: some View {
        Group {
            if petals <= 0 {
                Image(systemName: "leaf")
                    .font(.system(size: size * 0.62, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            } else if petals == 1 {
                GardenBudShape()
                    .fill(Theme.accentRose)
                    .frame(width: size * 0.6, height: size * 0.82)
            } else {
                GardenBloomShape(petalCount: min(petals, 6))
                    .fill(Theme.accentRose)
                    .overlay {
                        Circle()
                            .fill(Theme.butter)
                            .frame(width: size * 0.26, height: size * 0.26)
                    }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Her season

/// One calm line for the answer card from her life stage, using the same
/// clinical config as the rest of the app. Nil when there is nothing to say.
enum AddMealStageNote {
    static func line(stage: RafeOnboardingData.Stage?, context: ModelContext, now: Date = .now) -> String? {
        switch stage {
        case .cycle:
            let repository = PersistentLifeStageRepository(modelContext: context)
            let snapshot = CycleEngine.snapshot(
                now: now,
                logs: repository.periodLogs(),
                settings: repository.cycleSettings()
            )
            guard let phase = snapshot.phase,
                  let name = LifeStageClinicalConfig.Cycle.phaseDisplayName[phase],
                  let shift = LifeStageClinicalConfig.Cycle.calorieShift[phase] else { return nil }
            if phase == .luteal {
                return "\(name) days: your body may use \(shift.value.replacingOccurrences(of: "+", with: "")) more. Your goal stays the same."
            }
            return "\(name) days: \(shift.note)"
        case .pregnant:
            let repository = PersistentLifeStageRepository(modelContext: context)
            guard let due = repository.pregnancySettings().dueDate else { return nil }
            let snapshot = PregnancyEngine.snapshot(now: now, dueDate: due)
            let extra = LifeStageClinicalConfig.Calories.pregnancyAdditionalCalories(for: snapshot.trimester)
            return extra > 0
                ? "Week \(snapshot.week): your body needs about \(extra) kcal more a day. This counts toward it."
                : "Week \(snapshot.week): no extra calories needed yet. Small, steady meals help."
        case .breast:
            return "Nursing uses about \(LifeStageClinicalConfig.Calories.nursingAdditionalCalories) kcal more a day. Eat to your hunger."
        default:
            return nil
        }
    }
}

// MARK: - Conversation

/// Her words, as a sent message.
struct AddMealMessageBubble: View {
    let text: String
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
            }
            Text(text)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.onPrimary)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            UnevenRoundedRectangle(
                topLeadingRadius: 22, bottomLeadingRadius: 22,
                bottomTrailingRadius: 6, topTrailingRadius: 22,
                style: .continuous
            )
            .fill(Theme.primaryFill)
        )
        .frame(maxWidth: 300, alignment: .trailing)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("You: \(text)"))
    }
}

/// Rafe's reply while it reads her words: the app's own progress lines,
/// and the foods it is picking out.
struct AddMealThinkingBubble: View {
    let line: String
    let foods: [String]
    var reduceMotion = false
    @State private var pulse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.brandTint))
                    .opacity(pulse ? 1 : 0.55)
                Text(line)
                    .font(.themeSerif(size: 16, weight: .medium, italic: true))
                    .foregroundStyle(Theme.accent)
                    .contentTransition(.opacity)
                    .animation(.smooth(duration: 0.3), value: line)
            }
            if !foods.isEmpty {
                FlowChips(words: foods)
            }
            VStack(alignment: .leading, spacing: 8) {
                Capsule().fill(Theme.surfaceInset).frame(width: 180, height: 9)
                Capsule().fill(Theme.surfaceInset).frame(width: 120, height: 9)
            }
            .opacity(pulse ? 1 : 0.5)
        }
        .padding(16)
        .frame(maxWidth: 320, alignment: .leading)
        .background(
            UnevenRoundedRectangle(
                topLeadingRadius: 22, bottomLeadingRadius: 6,
                bottomTrailingRadius: 22, topTrailingRadius: 22,
                style: .continuous
            )
            .fill(Theme.surface)
            .overlay(
                UnevenRoundedRectangle(
                    topLeadingRadius: 22, bottomLeadingRadius: 6,
                    bottomTrailingRadius: 22, topTrailingRadius: 22,
                    style: .continuous
                )
                .stroke(Theme.hairline, lineWidth: 1)
            )
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            guard !reduceMotion else { pulse = true; return }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Rafe is estimating your meal"))
    }

    /// Food words as soft chips, wrapping.
    private struct FlowChips: View {
        let words: [String]
        var body: some View {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { chips }
                VStack(alignment: .leading, spacing: 6) { chips }
            }
        }
        @ViewBuilder private var chips: some View {
            ForEach(Array(words.prefix(4).enumerated()), id: \.offset) { _, word in
                Text(word)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Capsule().fill(Theme.surfaceInset))
            }
        }
    }
}

/// The answer: the meal, its total and macros, each item, her season's
/// note, the petal it opens, and two ways on.
struct AddMealAnswerCard: View {
    let draft: MealDraft
    let stageNote: String?
    let petalsBefore: Int
    let isToday: Bool
    var onEdit: () -> Void
    var onLog: () -> Void
    /// Set with a rough guess: her words once more.
    var onAskAgain: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(draft.title.isEmpty ? "Your meal" : draft.title)
                    .font(.themeSerif(size: 21, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(draft.isRoughGuess ? "a rough guess" : "Rafe’s estimate")
                    .font(.themeSerif(size: 13, weight: .medium, italic: true))
                    .foregroundStyle(Theme.textSecondary)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(Int(draft.calories.rounded()))")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                Text("kcal")
                    .font(.headline)
                    .foregroundStyle(Theme.textSecondary)
            }
            .accessibilityElement(children: .combine)

            HStack(spacing: 8) {
                macro("Protein", draft.proteinGrams)
                macro("Carbs", draft.carbohydrateGrams)
                macro("Fat", draft.fatGrams)
            }

            if !draft.items.isEmpty {
                VStack(spacing: 0) {
                    ForEach(draft.items.prefix(6)) { item in
                        HStack(spacing: 10) {
                            Text(item.name)
                                .font(.subheadline)
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(2)
                            Spacer(minLength: 8)
                            if let portion = item.portionDescription, !portion.isEmpty {
                                Text(portion)
                                    .font(.footnote)
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }
                            Text("\(Int(item.calories.rounded()))")
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.textPrimary)
                                .frame(minWidth: 40, alignment: .trailing)
                        }
                        .frame(minHeight: 38)
                        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
                        .accessibilityElement(children: .combine)
                    }
                }
            }

            if draft.isRoughGuess {
                HStack(spacing: 10) {
                    Text("Rafe couldn't reach its analyst, so this is counted from its own short food list.")
                        .font(.footnote)
                        .foregroundStyle(Theme.onPetal)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let onAskAgain {
                        Button("Try again", action: onAskAgain)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.petal.opacity(0.45)))
            }

            if let stageNote {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "moon")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.onPetal)
                        .padding(.top, 1)
                    Text(stageNote)
                        .font(.footnote)
                        .foregroundStyle(Theme.onPetal)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.petal.opacity(0.45)))
                .accessibilityElement(children: .combine)
            }

            HStack(spacing: 10) {
                AddMealFlowerMark(petals: petalsBefore + 1, size: 30)
                Text(AddMealGarden.opensLine(petalsBefore: petalsBefore, isToday: isToday))
                    .font(.themeSerif(size: 14.5, weight: .medium, italic: true))
                    .foregroundStyle(Theme.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)

            HStack(spacing: 10) {
                Button(action: onEdit) {
                    Text("Edit details").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Capsule().stroke(Theme.hairline, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.rafePress)
                Button(action: onLog) {
                    Text("Log \(draft.mealType.title.lowercased())")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.onPrimary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Capsule().fill(Theme.primaryFill))
                        .contentShape(Capsule())
                }
                .buttonStyle(.rafePress)
            }
        }
        .padding(16)
        .background(
            UnevenRoundedRectangle(
                topLeadingRadius: 24, bottomLeadingRadius: 8,
                bottomTrailingRadius: 24, topTrailingRadius: 24,
                style: .continuous
            )
            .fill(Theme.surface)
            .shadow(color: Theme.shadow, radius: 18, y: 8)
        )
    }

    private func macro(_ label: String, _ grams: Double) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            Text("\(Int(grams.rounded())) g")
                .font(.callout.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.background))
        .accessibilityElement(children: .combine)
    }
}

/// The Home meadow, low under the conversation: hills and a few flowers.
/// Drawn once; nothing moves.
struct AddMealMeadowBand: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            var back = Path()
            back.move(to: CGPoint(x: 0, y: h * 0.42))
            back.addCurve(to: CGPoint(x: w * 0.52, y: h * 0.36),
                          control1: CGPoint(x: w * 0.18, y: h * 0.22),
                          control2: CGPoint(x: w * 0.34, y: h * 0.30))
            back.addCurve(to: CGPoint(x: w, y: h * 0.28),
                          control1: CGPoint(x: w * 0.70, y: h * 0.42),
                          control2: CGPoint(x: w * 0.84, y: h * 0.20))
            back.addLine(to: CGPoint(x: w, y: h))
            back.addLine(to: CGPoint(x: 0, y: h))
            back.closeSubpath()
            context.fill(back, with: .color(Theme.accent.opacity(0.10)))

            let flowers: [(CGFloat, CGFloat)] = [(0.11, 0.33), (0.30, 0.27), (0.47, 0.35), (0.67, 0.37), (0.87, 0.24)]
            for (fx, fy) in flowers {
                let x = fx * w
                let y = fy * h
                var stem = Path()
                stem.move(to: CGPoint(x: x, y: y + 3))
                stem.addLine(to: CGPoint(x: x, y: y + 13))
                context.stroke(stem, with: .color(Theme.accent.opacity(0.35)), lineWidth: 1.4)
                context.fill(Path(ellipseIn: CGRect(x: x - 3.8, y: y - 3.8, width: 7.6, height: 7.6)),
                             with: .color(Theme.accentRose))
                context.fill(Path(ellipseIn: CGRect(x: x - 1.3, y: y - 1.3, width: 2.6, height: 2.6)),
                             with: .color(Theme.butter))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The moment after logging: the day's flower opens a petal.
struct AddMealBloomMoment: View {
    let petals: Int
    let summary: String
    var reduceMotion = false
    @State private var shown = false

    var body: some View {
        VStack(spacing: 14) {
            AddMealFlowerMark(petals: petals, size: 96)
                .scaleEffect(shown ? 1 : 0.4)
                .rotationEffect(.degrees(shown ? 0 : -30))
                .opacity(shown ? 1 : 0)
            Text(AddMealGarden.bloomLine(petals: petals))
                .font(.themeSerif(size: 22, weight: .medium, italic: true))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
            Text(summary)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.opacity(0.95).ignoresSafeArea())
        .onAppear {
            if reduceMotion { shown = true } else {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) { shown = true }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The box at the bottom: + for the other ways in, her words, and the
/// arrow that analyzes (a stop square while it runs).
struct AddMealChatComposer: View {
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    let placeholder: String
    let canSend: Bool
    let isAnalyzing: Bool
    var onCamera: () -> Void
    var onBarcode: () -> Void
    var onTalk: () -> Void
    var onSavedMeals: () -> Void
    var onManual: () -> Void
    var onSend: () -> Void
    var onStop: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            Menu {
                Button(action: onCamera) {
                    Label("Camera", systemImage: "camera")
                    Text("Show Rafe your plate")
                }
                Button(action: onBarcode) {
                    Label("Barcode", systemImage: "barcode.viewfinder")
                    Text("Scan a packet")
                }
                Button(action: onTalk) {
                    Label("Talk", systemImage: "waveform")
                    Text("Tell Rafe what you ate")
                }
                Divider()
                Button(action: onSavedMeals) {
                    Label("Saved meals", systemImage: "bookmark")
                    Text("Your usual plates")
                }
                Button(action: onManual) {
                    Label("Enter it myself", systemImage: "square.and.pencil")
                    Text("Your numbers, your way")
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.surfaceInset))
                    .contentShape(Circle())
            }
            .menuOrder(.fixed)
            .disabled(isAnalyzing)
            .accessibilityLabel(Text("More ways to add"))

            TextField(placeholder, text: $text, axis: .vertical)
                .font(.body)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...5)
                .submitLabel(.send)
                .focused(focus)
                .padding(.vertical, 11)
                .padding(.horizontal, 4)
                .disabled(isAnalyzing)
                .accessibilityLabel(Text("Describe your meal"))

            if isAnalyzing {
                Button(action: onStop) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Theme.onPrimary)
                        .frame(width: 13, height: 13)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Theme.textPrimary))
                        .contentShape(Circle())
                }
                .buttonStyle(.rafePress)
                .accessibilityLabel(Text("Stop"))
            } else {
                Button(action: onSend) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(canSend ? Theme.onPrimary : Theme.textSecondary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(canSend ? Theme.primaryFill : Theme.track))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .animation(.smooth(duration: 0.2), value: canSend)
                .accessibilityLabel(Text("Analyze meal"))
            }
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 14, y: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(focus.wrappedValue ? Theme.accent : Theme.hairline,
                        lineWidth: focus.wrappedValue ? 1.5 : 1)
        )
        .animation(.smooth(duration: 0.2), value: focus.wrappedValue)
    }
}
