import Foundation
final class RafeOnboardingData: ObservableObject {
    enum Stage: String, CaseIterable, Identifiable {
        case normal, cycle, pregnant, breast
        var id: String { rawValue }
        var title: String {
            switch self { case .normal: "Normal"; case .cycle: "Cycle"
                          case .pregnant: "Pregnant"; case .breast: "Breastfeeding" }
        }
        var blurb: String {
            switch self { case .normal: "Balanced everyday nutrition."
                          case .cycle: "Nutrition with cycle context."
                          case .pregnant: "Gentle, conservative support."
                          case .breast: "Nourishing support while you feed." }
        }
        var empathy: String {
            switch self {
            case .normal: "Beautiful — balance is a practice, not a perfection."
            case .cycle: "Thank you for trusting me with your rhythm."
            case .pregnant: "Two hearts, one gentle plan. I’ll be careful."
            case .breast: "You feed them; I’ll make sure you’re fed too."
            }
        }
    }
    @Published var stage: Stage? = nil
    @Published var cycleStart: Date? = nil
    @Published var week: Double = 12
    @Published var babyAge: String = "0–6 m"
    @Published var feed: String = "Breast"
    // filled in later phases, kept here as the single source of truth
    @Published var name: String = ""
    @Published var age: Double = 29
    @Published var height: Double = 165
    @Published var weight: Double = 64
    @Published var activity: Int = 0
    @Published var goal: Int? = nil

    /// Live educational energy-target estimate (kcal/day) for the pill.
    /// Conservative Mifflin–St Jeor for women × activity factor, with a
    /// small stage adjustment. Educational only — never medical advice.
    var target: Int {
        let bmr = 10 * weight + 6.25 * height - 5 * age - 161
        let factor = [1.2, 1.375, 1.55, 1.725][min(max(activity, 0), 3)]
        let stageAdjust: Double
        switch stage {
        case .pregnant: stageAdjust = 250
        case .breast:   stageAdjust = 400
        default:        stageAdjust = 0
        }
        return max(1200, Int((bmr * factor + stageAdjust).rounded()))
    }

    var estimatedCycleDay: Int? {
        guard let s = cycleStart,
              let d = Calendar.current.dateComponents([.day], from: s, to: Date()).day
        else { return nil }
        return (d % 28) + 1
    }
    func fruit(for week: Int) -> String {
        let table = [(4,"poppy seed"),(8,"raspberry"),(12,"lime"),(16,"avocado"),
                     (20,"banana"),(24,"ear of corn"),(28,"eggplant"),
                     (32,"butternut squash"),(36,"romaine lettuce"),(40,"small pumpkin")]
        return table.last { week >= $0.0 }?.1 ?? "poppy seed"
    }
}