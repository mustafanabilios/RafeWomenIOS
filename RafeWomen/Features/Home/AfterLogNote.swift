//
//  AfterLogNote.swift
//  RafeWomen
//
//  What Home says after a meal is logged: the day's flower opens a petal
//  and one short true line about that plate. One moment, then done; it
//  never suggests a next step, and it never comments on eating less.
//

import SwiftData
import SwiftUI

// MARK: - The words

struct AfterLogFacts: Equatable {
    var petals = 1
    var protein: Double = 0
    var fiber: Double?
    /// This plate has the most protein of today's (only with two or more).
    var leadsProteinToday = false
    var title = ""
    /// Times this meal has been logged, this one included.
    var timesLogged = 1
    /// True on the second day she logs it: from now on Home can offer it.
    var justLearned = false
    /// Days with this slot logged in the last seven, today included.
    var slotDaysThisWeek = 1
    var slot: MealType = .breakfast
    var stageLine: String?
}

enum AfterLogNotes {
    struct Line: Equatable {
        let id: String
        let text: String
    }

    /// The flower's own sentence.
    static func flowerLine(petals: Int) -> String {
        switch petals {
        case ..<2: "a bud — today’s flower is here."
        case 2: "a second petal, just opened."
        case 3: "a third petal, just opened."
        case 4: "a fourth petal, just opened."
        case 5: "a fifth petal, just opened."
        case 6: "today’s flower is in full bloom."
        default: "still in full bloom."
        }
    }

    /// Shorter, for the row that also carries Undo.
    static func rowLine(petals: Int) -> String {
        petals <= 1 ? "that’s today’s flower, already growing." : flowerLine(petals: petals)
    }

    /// Everything true about this plate, the most particular first.
    static func lines(for facts: AfterLogFacts) -> [Line] {
        var lines: [Line] = []
        let protein = Int(facts.protein.rounded())
        if [3, 5, 10, 20, 50].contains(facts.timesLogged), !facts.title.isEmpty {
            lines.append(Line(id: "times", text: "That’s \(facts.timesLogged) times for \(facts.title). Rafe knows it by heart."))
        }
        if let stage = facts.stageLine { lines.append(Line(id: "stage", text: stage)) }
        if facts.leadsProteinToday, protein >= 15 {
            lines.append(Line(id: "protein.top", text: "This plate brought \(protein) g of protein, the most of your meals today."))
        }
        if let fiber = facts.fiber, fiber >= 5 {
            lines.append(Line(id: "fiber", text: "About \(Int(fiber.rounded())) g of fiber in this one."))
        }
        if facts.slotDaysThisWeek >= 5, facts.slot != .snack {
            lines.append(Line(id: "steady", text: "\(facts.slot.title) on \(facts.slotDaysThisWeek) of the last 7 days. It’s your steady one."))
        }
        if facts.justLearned, !facts.title.isEmpty {
            lines.append(Line(id: "learned", text: "Rafe just learned \(facts.title). Next time it can be one tap."))
        }
        if facts.petals == 1 {
            lines.append(Line(id: "first.enough", text: "One meal is all today’s flower needs. Anything more adds a petal."))
            lines.append(Line(id: "first.color", text: "This plate gave today its first color."))
            lines.append(Line(id: "first.done", text: "Today has its flower now, whatever comes next."))
        }
        if protein >= 20, !facts.leadsProteinToday {
            lines.append(Line(id: "protein", text: "\(protein) g of protein in this plate."))
        }
        if facts.timesLogged == 1 {
            lines.append(Line(id: "new", text: "A new one for Rafe. Log it again someday and it’s learned."))
        }
        if facts.petals >= 2 {
            lines.append(Line(id: "more.garden", text: "It’s in the garden with the others."))
            lines.append(Line(id: "more.color", text: "Every plate shifts the flower’s color a little."))
        }
        return lines
    }

    /// The first one she hasn't read lately, else the one read longest ago.
    static func pick(for facts: AfterLogFacts, recent: [String]) -> Line? {
        let options = lines(for: facts)
        if let fresh = options.first(where: { !recent.contains($0.id) }) { return fresh }
        return options.min { (recent.lastIndex(of: $0.id) ?? -1) < (recent.lastIndex(of: $1.id) ?? -1) }
    }

    private static let recentKey = "rafe.afterLog.recent"

    static func next(for facts: AfterLogFacts, defaults: UserDefaults = .standard) -> String? {
        var recent = defaults.stringArray(forKey: recentKey) ?? []
        guard let line = pick(for: facts, recent: recent) else { return nil }
        recent.append(line.id)
        defaults.set(Array(recent.suffix(6)), forKey: recentKey)
        return line.text
    }

    /// Reads what is true about a meal that was just saved.
    @MainActor
    static func facts(
        for meal: Meal, today: [Meal], habits: HabitSnapshot,
        stage: RafeOnboardingData.Stage?, context: ModelContext
    ) -> AfterLogFacts {
        var facts = AfterLogFacts()
        let others = today.filter { $0.id != meal.id }
        facts.petals = others.count + 1
        facts.protein = meal.proteinGrams
        facts.fiber = meal.fiberGrams
        facts.leadsProteinToday = !others.isEmpty && others.allSatisfy { $0.proteinGrams < meal.proteinGrams }
        facts.title = meal.title
        facts.slot = meal.mealType
        let key = RootNorm.key(meal.title)
        let since = Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: .now)) ?? .now
        let year = Calendar.current.date(byAdding: .day, value: -365, to: .now) ?? .distantPast
        let title = meal.title
        let same = FetchDescriptor<Meal>(predicate: #Predicate<Meal> {
            $0.isPantryTemplate == false && $0.createdAt >= year && $0.title == title
        })
        // The habits were counted before this meal; the diary is exact.
        let sameMeals = (try? context.fetch(same)) ?? []
        let known = habits.learned.first { $0.key == key }?.count ?? 0
        facts.timesLogged = max(sameMeals.count, known > 0 ? known + 1 : 1)
        facts.justLearned = known == 0
            && Set(sameMeals.map { Calendar.current.startOfDay(for: $0.createdAt) }).count == 2
        let week = FetchDescriptor<Meal>(predicate: #Predicate<Meal> {
            $0.isPantryTemplate == false && $0.createdAt >= since
        })
        let slotMeals = ((try? context.fetch(week)) ?? []).filter { $0.mealType == meal.mealType }
        facts.slotDaysThisWeek = Set(slotMeals.map { Calendar.current.startOfDay(for: $0.createdAt) }).count
        facts.stageLine = AddMealStageNote.line(stage: stage, context: context)
        return facts
    }
}

// MARK: - The flower, one petal at a time

/// The Garden's rosette drawn petal by petal, so the newest one can open.
struct AfterLogFlower: View {
    let petals: Int
    var size: CGFloat = 52
    /// 0 = the newest petal is still closed.
    var opening: CGFloat = 1

    private var count: Int { min(max(petals, 1), 6) }

    var body: some View {
        ZStack {
            if count == 1 {
                GardenBudShape()
                    .fill(Theme.accentRose)
                    .frame(width: size * 0.6, height: size * 0.82)
                    .scaleEffect(max(opening, 0.01), anchor: .bottom)
            } else {
                ForEach(0..<count, id: \.self) { index in
                    petal(index)
                }
                Circle()
                    .fill(Theme.butter)
                    .frame(width: size * 0.26, height: size * 0.26)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func petal(_ index: Int) -> some View {
        let radius = size / 2
        let isNewest = index == count - 1
        let height = radius * 1.05
        let degrees: Double = count == 2
            ? (index == 0 ? -33.2 : 33.2)
            : Double(index) * 360 / Double(count)
        return Ellipse()
            .fill(isNewest ? Theme.accentRose.mix(with: .white, by: 0.34) : Theme.accentRose)
            .frame(width: radius * (count <= 3 ? 0.86 : 0.74), height: height)
            .scaleEffect(isNewest ? max(opening, 0.01) : 1, anchor: .bottom)
            .offset(y: -(radius - height / 2))
            .rotationEffect(.degrees(degrees))
    }
}

// MARK: - On Home

struct AfterLogMoment: Equatable, Identifiable {
    let mealID: UUID
    let petals: Int
    let note: String?
    var id: UUID { mealID }
}

/// Sits under the day's summary after a meal logged from Add meal or Talk,
/// and leaves when she closes it or puts Rafe away.
struct AfterLogCard: View {
    let moment: AfterLogMoment
    let onClose: () -> Void

    @Environment(\.rafeIsCovered) private var isCovered
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var opening: CGFloat = 0

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            AfterLogFlower(petals: moment.petals, size: 50, opening: reduceMotion ? 1 : opening)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text(AfterLogNotes.flowerLine(petals: moment.petals))
                    .font(.themeSerif(size: 17, weight: .medium, italic: true))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let note = moment.note {
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary.opacity(0.7))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .padding(.trailing, -8)
            .padding(.top, -8)
            .accessibilityLabel(Text("Close"))
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius, style: .continuous)
                .fill(Theme.petal.opacity(0.36))
        )
        .task(id: isCovered) {
            guard !isCovered, opening == 0 else { return }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.7, dampingFraction: 0.68)) { opening = 1 }
        }
    }
}

// MARK: - Her usual

/// The meal she just logged in one tap, while it can still be undone.
struct UsualReceipt: Equatable {
    let mealID: UUID
    let slot: MealType
    let petals: Int
}

/// The strip inside a meal card: her usual with Log, then the bud with Undo.
struct UsualMealRow: View {
    enum Phase: Equatable {
        case offer(UsualMeal)
        case logged(UsualReceipt)
    }

    let phase: Phase
    let onLog: (UsualMeal) -> Void
    let onUndo: (UsualReceipt) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var opening: CGFloat = 0

    var body: some View {
        HStack(spacing: 10) {
            switch phase {
            case .offer(let usual): offer(usual)
            case .logged(let receipt): logged(receipt)
            }
        }
        .padding(.leading, 12)
        .padding([.trailing, .vertical], 8)
        .frame(minHeight: 62)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isLogged ? Theme.petal.opacity(0.4) : Theme.background)
        )
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    private var isLogged: Bool {
        if case .logged = phase { return true }
        return false
    }

    @ViewBuilder
    private func offer(_ usual: UsualMeal) -> some View {
        GardenBloomShape(petalCount: 5)
            .fill(Theme.accentRose)
            .overlay { Circle().fill(Theme.butter).frame(width: 7, height: 7) }
            .frame(width: 26, height: 26)
            .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 1) {
            Text("your usual · \(usual.kcal) kcal")
                .font(.themeSerif(size: 14, weight: .medium, italic: true))
                .foregroundStyle(Theme.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(usual.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        Button { onLog(usual) } label: {
            Text("Log").lineLimit(1).minimumScaleFactor(0.8)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.onPrimary)
                .padding(.horizontal, 20)
                .frame(minHeight: 46)
                .background(Capsule().fill(Theme.primaryFill))
        }
        .buttonStyle(.rafePress)
        .accessibilityLabel(Text("Log \(usual.title)"))
    }

    @ViewBuilder
    private func logged(_ receipt: UsualReceipt) -> some View {
        AfterLogFlower(petals: receipt.petals, size: 34, opening: reduceMotion ? 1 : opening)
            .task(id: receipt.mealID) {
                opening = 0
                withAnimation(.spring(response: 0.7, dampingFraction: 0.68).delay(0.12)) { opening = 1 }
            }
        Text(AfterLogNotes.rowLine(petals: receipt.petals))
            .font(.themeSerif(size: 15.5, weight: .medium, italic: true))
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(3)
            .minimumScaleFactor(0.85)
            .frame(maxWidth: .infinity, alignment: .leading)
        Button { onUndo(receipt) } label: {
            Text("Undo").lineLimit(1).minimumScaleFactor(0.8)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 16)
                .frame(minHeight: 46)
                .overlay(Capsule().stroke(Theme.textPrimary.opacity(0.3), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.rafePress)
    }
}

// MARK: - The one invitation to notes

/// Offered once, after she has two days in the garden. "Not now" is final.
struct RafeNotesInvite: View {
    let onYes: () -> Void
    let onNo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("A small note now and then?")
                .font(.themeSerif(size: 19, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
            Text("One a day at most, in different words each time, around when you eat. Quiet once you’ve logged.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button(action: onYes) {
                    Text("Yes, please").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.onPrimary)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(Theme.primaryFill))
                }
                .buttonStyle(.rafePress)
                Button(action: onNo) {
                    Text("Not now").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.rafePress)
            }
            .padding(.top, 4)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius, style: .continuous)
                .fill(Theme.surface)
        )
    }
}
