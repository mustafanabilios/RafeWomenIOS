//
//  RafeRehearsal.swift
//  RafeWomen
//
//  Debug builds only. Opens Rafe on a chosen screen with an invented
//  woman's six weeks of meals, water and weight, so the cloud check can
//  photograph every screen on an iPhone, an iPhone Duo and an iPad:
//
//      simctl launch booted com.mustafanabil.rafe -rafeRehearsal -rafeScreen home
//
//  Nothing here is in the App Store build, and nothing is saved: the diary
//  lives in memory. No real person's data is used.
//

#if DEBUG
import Foundation
import SwiftData
import SwiftUI
import UIKit

enum RafeRehearsal {
    static let isOn = CommandLine.arguments.contains("-rafeRehearsal")

    enum Screen: String, CaseIterable {
        case onboarding, season, aboutYou, naming, yourDays, yourTarget, planSeed, planReveal
        case home, stage, water, history, target, add, typing, photo, scanned, unknownCode, labelAim, labelRead, packWords, review, adjust, rough, saving
        case insights, garden, macros, weight, rhythm
        case you, logWeight, levels, plans, resting

        /// Before she has a profile.
        var isStart: Bool {
            switch self {
            case .onboarding, .season, .aboutYou, .naming, .yourDays, .yourTarget, .planSeed, .planReveal: true
            default: false
            }
        }
    }

    static let screen: Screen? = {
        guard isOn else { return nil }
        return value(after: "-rafeScreen").flatMap(Screen.init(rawValue:)) ?? .home
    }()

    private static func value(after name: String) -> String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: name), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    /// Subscribed, except where the screen is about not being subscribed.
    static var isPremium: Bool { screen != .plans && screen != .resting }

    // MARK: Before the first frame

    /// Everything the app reads from UserDefaults. Runs before any store is
    /// created.
    static func prepareDefaults() {
        guard isOn else { return }
        let defaults = UserDefaults.standard
        let calendar = Calendar.current
        let cycleStart = calendar.date(byAdding: .day, value: -8, to: calendar.startOfDay(for: .now)) ?? .now
        let snapshot = RafeOnboardingData.Snapshot(
            stage: "cycle", name: "Lina", age: 31, height: 166, weight: 66.4,
            activity: 1, goal: screen == .yourDays ? nil : 0, cycleStart: cycleStart, week: 12,
            babyAge: "0–6 m", feed: "Breast"
        )
        defaults.set(try? JSONEncoder().encode(snapshot), forKey: "rafe.onboarding.v2.snapshot")
        defaults.set(true, forKey: InsightsIntroPolicy.seenKey)
        defaults.set(WhatsNewContent.presentationID, forKey: "rafe.whatsNew.lastSeenCatalogID")
        defaults.set(calendar.date(byAdding: .day, value: -44, to: .now), forKey: "rafe.seed.start")
        // The check stops the app between screens. Water reads that as a crash
        // and switches itself off, so tell it there was none.
        WaterDiagnostics.clearHomeRendered()
        WaterGate.set(true)
        AIConsent.granted = true
        defaults.set(true, forKey: RafeNotes.invitedKey)
        HarvestLogic.markShown()
        HarvestLogic.choice = "free"

        // A gentle month and a half on the scale.
        let entries: [WeightRecord] = (0..<14).compactMap { index in
            guard let date = calendar.date(byAdding: .day, value: -42 + index * 3, to: .now) else { return nil }
            let wave = sin(Double(index) * 1.3) * 0.25
            return WeightRecord(date: date, kg: ((68.6 - Double(index) * 0.17 + wave) * 10).rounded() / 10)
        }
        let journey = WeightHistorySnapshot(entries: entries, goalKilograms: 63)
        defaults.set(try? JSONEncoder().encode(journey), forKey: "rafe.weightJourney.history.v1")
    }

    /// The invented diary, in memory only.
    @MainActor
    static func makeContainer() -> ModelContainer? {
        guard let container = try? ModelContainerFactory.makeInMemory() else { return nil }
        guard screen?.isStart != true else { return container }
        let context = container.mainContext
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let cycleStart = calendar.date(byAdding: .day, value: -8, to: today) ?? today

        context.insert(WomanProfile(
            activeLifeStage: .cycle, age: 31, heightCentimeters: 166,
            currentWeightKilograms: 66.4, cycleLengthDays: 28,
            lastPeriodStartDate: cycleStart, isOnboardingComplete: true,
            hasSeenTargetExplanation: true
        ))
        for cycle in 0..<3 {
            guard let start = calendar.date(byAdding: .day, value: -28 * cycle, to: cycleStart),
                  let end = calendar.date(byAdding: .day, value: 4, to: start) else { continue }
            context.insert(PeriodLog(startDate: start, endDate: end))
        }

        let elapsedToday = Date.now.timeIntervalSince(today)
        for day in 0..<42 {
            // A quiet day now and then, like any real diary.
            guard day == 0 || day % 9 != 5,
                  let date = calendar.date(byAdding: .day, value: -day, to: today) else { continue }
            let slots: [MealType] = [.breakfast, .lunch, .dinner]
            for (slot, dish) in plates(on: day).enumerated() {
                let hour = [8, 13, 19][slot]
                var time = calendar.date(bySettingHour: hour, minute: 10 + day % 40, second: 0, of: date) ?? date
                if day == 0 {
                    // Never in the future, whatever hour the check runs at.
                    guard slot < 2 else { continue }
                    time = min(time, today.addingTimeInterval(elapsedToday * (slot == 0 ? 0.45 : 0.8)))
                }
                context.insert(dish.meal(at: time, type: slots[slot]))
            }
            let sips = day == 0 ? 4 : 5 + day % 3
            for sip in 0..<sips {
                // From breakfast on, a glass every couple of hours.
                let share = Double(sip + 1) / Double(sips + 1)
                let end = day == 0 ? elapsedToday : 21 * 3600
                let start = min(7.5 * 3600, end * 0.4)
                context.insert(WaterLog(
                    amountMilliliters: 250, loggedAt: date.addingTimeInterval(start + (end - start) * share)
                ))
            }
        }
        try? context.save()
        return container
    }

    private struct Dish {
        let title: String
        let kcal: Double, protein: Double, carbs: Double, fat: Double, fibre: Double

        func meal(at date: Date, type: MealType) -> Meal {
            Meal(
                createdAt: date, mealType: type, title: title, calories: kcal,
                proteinGrams: protein, carbohydrateGrams: carbs, fatGrams: fat,
                fiberGrams: fibre, source: .text, analysisStatus: .analyzed
            )
        }
    }

    private static let breakfasts = [
        Dish(title: "Greek yogurt, berries and oats", kcal: 340, protein: 22, carbs: 44, fat: 8, fibre: 7),
        Dish(title: "Two eggs with whole wheat toast", kcal: 360, protein: 20, carbs: 30, fat: 17, fibre: 4),
        Dish(title: "Labneh, cucumber and olives", kcal: 310, protein: 13, carbs: 27, fat: 17, fibre: 4),
    ]
    private static let lunches = [
        Dish(title: "Grilled chicken, rice and salad", kcal: 560, protein: 42, carbs: 58, fat: 16, fibre: 6),
        Dish(title: "Lentil soup with lemon", kcal: 420, protein: 22, carbs: 60, fat: 9, fibre: 15),
        Dish(title: "Salmon with roasted vegetables", kcal: 520, protein: 38, carbs: 28, fat: 27, fibre: 8),
    ]
    private static let dinners = [
        Dish(title: "Chickpea salad with feta", kcal: 430, protein: 18, carbs: 46, fat: 19, fibre: 12),
        Dish(title: "Vegetable omelette", kcal: 380, protein: 24, carbs: 14, fat: 25, fibre: 4),
        Dish(title: "Tomato pasta with tuna", kcal: 510, protein: 30, carbs: 66, fat: 13, fibre: 7),
    ]

    private static func plates(on day: Int) -> [Dish] {
        [breakfasts[day % 3], lunches[(day * 2 + 2) % 3], dinners[(day + 1) % 3]]
    }

    // MARK: On screen

    /// A meal waiting on the review page.
    static var draft: MealDraft {
        let items = [
            FoodItem(name: "Salmon fillet", portionDescription: "150 g", calories: 310, proteinGrams: 31,
                     carbohydrateGrams: 0, fatGrams: 20),
            FoodItem(name: "Roasted vegetables", portionDescription: "1 cup", calories: 120, proteinGrams: 4,
                     carbohydrateGrams: 18, fatGrams: 4, fiberGrams: 6),
            FoodItem(name: "Brown rice", portionDescription: "½ cup, cooked", calories: 110, proteinGrams: 2,
                     carbohydrateGrams: 23, fatGrams: 1, fiberGrams: 2),
        ]
        var draft = MealDraft(source: .text)
        draft.title = "Salmon with roasted vegetables"
        draft.mealType = .dinner
        draft.items = items
        draft.calories = items.reduce(0) { $0 + $1.calories }
        draft.proteinGrams = items.reduce(0) { $0 + $1.proteinGrams }
        draft.carbohydrateGrams = items.reduce(0) { $0 + $1.carbohydrateGrams }
        draft.fatGrams = items.reduce(0) { $0 + $1.fatGrams }
        draft.fiberGrams = 8
        draft.analysisStatus = .analyzed
        return draft
    }

    /// The same plate as she would have photographed it, drawn: a simulator
    /// has no camera, and a real photo would be somebody's.
    static var platePhoto: UIImage {
        let size = CGSize(width: 900, height: 1200)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            func oval(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: UIColor) {
                color.setFill()
                context.cgContext.fillEllipse(in: CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height))
            }
            UIColor(red: 0.45, green: 0.31, blue: 0.21, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.40, green: 0.27, blue: 0.18, alpha: 1).setFill()
            for plank in stride(from: CGFloat(0), to: size.height, by: 240) {
                context.fill(CGRect(x: 0, y: plank, width: size.width, height: 6))
            }
            oval(450, 520, 760, 760, UIColor(white: 0.93, alpha: 1))
            oval(450, 510, 720, 720, UIColor(white: 0.99, alpha: 1))
            oval(450, 510, 540, 540, UIColor(white: 0.96, alpha: 1))
            oval(370, 420, 330, 170, UIColor(red: 0.95, green: 0.55, blue: 0.42, alpha: 1))
            for line in 0..<4 {
                oval(270 + CGFloat(line) * 65, 420, 10, 130, UIColor(red: 0.99, green: 0.74, blue: 0.62, alpha: 1))
            }
            oval(580, 560, 230, 210, UIColor(red: 0.72, green: 0.55, blue: 0.38, alpha: 1))
            for piece in 0..<7 {
                let turn = CGFloat(piece) * 0.9
                oval(360 + cos(turn) * 75, 630 + sin(turn) * 55, 74, 58,
                     piece % 2 == 0 ? UIColor(red: 0.42, green: 0.62, blue: 0.30, alpha: 1)
                                    : UIColor(red: 0.90, green: 0.42, blue: 0.22, alpha: 1))
            }
        }
    }

    /// A drink from the food library, made up: a can, so it is counted in ml.
    static var drink: BarcodeProduct {
        BarcodeProduct(
            gtin: "4006381333931", name: "Sparkling orange", brand: "Sunny", quantity: "330 ml",
            servingSizeDescription: "250 ml", servingQuantityGrams: 250,
            per100g: BarcodeNutrition(kcal: 42, proteinGrams: 0, carbohydrateGrams: 10.6, fatGrams: 0),
            perServing: nil, source: .openFoodFacts, fetchedAt: .now,
            packAmount: 330, packUnit: "ml", servingUnit: "ml"
        )
    }

    /// A label half read, or wholly: a tub of labneh nobody knows, made up.
    static func label(whole: Bool) -> ParsedNutritionLabel {
        ParsedNutritionLabel(basis: .per100g, servingGrams: 30, kcal: 153, protein: 8.2, carbs: 4.5,
                             fat: whole ? 11.4 : nil, addsUp: whole)
    }

    /// The same plate when nobody could be asked.
    static var roughDraft: MealDraft {
        var rough = draft
        rough.isRoughGuess = true
        rough.wordsToAskAgain = "salmon, roasted vegetables and half a cup of brown rice"
        rough.analysisSummary = "Counted from Rafe's own short food list, so check it before you save."
        return rough
    }

    /// The last sheet that opened, as the system really drew it.
    @MainActor static var sheet: (width: Int, askedAgain: Int, isTooWide: Bool)?
    /// What the system had in mind each time a sheet had to be told again.
    @MainActor static var sheetTrouble: [String] = []

    /// Tells the check that the screen is up, and which room Rafe measured:
    /// two pages or one, where the side bar is, how wide a page is.
    @MainActor
    static func note(_ stage: RafeStage, page: CGSize) {
        guard isOn, let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let insets = stage.insets
        let extra = Int(page.height - stage.window.height)
        var words = [
            "screen \(screen?.rawValue ?? "none")",
            "window \(Int(stage.window.width))x\(Int(stage.window.height))",
            "insets top \(Int(insets.top)) leading \(Int(insets.leading)) bottom \(Int(insets.bottom)) trailing \(Int(insets.trailing))",
            stage.isBook ? "two pages, the first \(Int(stage.firstPageWidth(besideRail: true) ?? 0))" : "one page",
            stage.usesRail ? "side bar" : "bottom bar",
        ]
        if extra > 1 { words.append("THE PAGE IS \(extra) POINTS TOO TALL") }
        if let sheet {
            words.append("a sheet \(sheet.width) wide, asked again \(sheet.askedAgain) times")
            words += sheetTrouble
            if sheet.isTooWide { words.append("THE SHEET IS TOO WIDE") }
        }
        try? words.joined(separator: " | ").write(
            to: folder.appendingPathComponent("rehearsal.txt"), atomically: true, encoding: .utf8
        )
    }

    /// Which Insights card to show.
    static var insightsCard: InsightsCardID? {
        switch screen {
        case .garden: return .garden
        case .macros: return .macros
        case .weight: return .weight
        case .rhythm: return .rhythm
        default: return nil
        }
    }
}

/// Waits for the asked screen to open and settle, then says so.
struct RafeRehearsalNote: View {
    @Environment(\.rafeStage) private var stage
    /// The size of the page this stands behind. A page that doesn't fit the
    /// window comes out taller than it.
    @State private var page: CGSize = .zero

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .onGeometryChange(for: CGSize.self) { proxy in
                let insets = proxy.safeAreaInsets
                return CGSize(
                    width: proxy.size.width + insets.leading + insets.trailing,
                    height: proxy.size.height + insets.top + insets.bottom
                )
            } action: { page = $0 }
            .task(id: stage) {
                guard RafeRehearsal.isOn, stage.window != .zero else { return }
                try? await Task.sleep(for: .seconds(6))
                guard !Task.isCancelled else { return }
                RafeRehearsal.note(stage, page: page)
            }
    }
}
#endif
