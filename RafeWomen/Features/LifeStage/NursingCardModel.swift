//
//  NursingCardModel.swift
//  RafeWomen
//
//  View model for the nursing mini-app card. Reads the baby's age
//  through NursingEngine, the daily water glasses through the shared
//  WaterRepository (one glass = the configured millilitres), and the
//  water goal from the nursing settings the card menu edits.
//

import Foundation
import Observation

@Observable
final class NursingCardViewModel: @unchecked Sendable {

    let repository: LifeStageRepository
    private let waterRepository: WaterRepository?
    let calendar: Calendar
    private(set) var now: Date

    private(set) var snapshot: NursingSnapshot?
    private(set) var birthDate: Date?
    private(set) var waterGoalGlasses = 8
    private(set) var glassesLogged = 0
    private(set) var waterFeedbackCounter = 0
init(
        repository: LifeStageRepository,
        waterRepository: WaterRepository? = nil,
        calendar: Calendar = .current,
        now: Date = .now
    ) {
        self.repository = repository
        self.waterRepository = waterRepository
        self.calendar = calendar
        self.now = now
        refresh()
    }

    func refresh() {
        let settings = repository.nursingSettings()
        waterGoalGlasses = settings.waterGoalGlasses
        birthDate = settings.babyBirthDate
        if let birth = settings.babyBirthDate {
            snapshot = NursingEngine.snapshot(now: now, calendar: calendar, birthDate: birth)
        } else {
            snapshot = nil
        }
        if let waterRepository {
            glassesLogged = Int((waterRepository.totalMilliliters(on: now)
                / LifeStageClinicalConfig.Nursing.waterGlassMilliliters).rounded(.down))
        }
    }

    func updateNow(_ newNow: Date) {
        now = newNow
        refresh()
    }
// MARK: - Water actions

    var hasBirthDate: Bool { birthDate != nil }

    /// Glasses logged today, capped at the goal for display.
    var displayedGlasses: Int { min(glassesLogged, waterGoalGlasses) }
    var canAddGlass: Bool { glassesLogged < waterGoalGlasses }
    var glassesValue: String { "\(displayedGlasses) of \(waterGoalGlasses) glasses" }

    func addGlass() {
        guard canAddGlass, let waterRepository else { return }
        try? waterRepository.add(LifeStageClinicalConfig.Nursing.waterGlassMilliliters, on: now)
        refresh()
        waterFeedbackCounter += 1
        // Lets the card shell refresh the water reminder window (the
        // "skip if the goal is already reached" rule).
        NotificationCenter.default.post(name: .lifeStageDataDidChange, object: nil)
    }

    /// Removes the day's most recent hydration entry, the same undo the
    /// hydration card on Home offers.
    func removeGlass() {
        guard let waterRepository else { return }
        try? waterRepository.deleteLatest(on: now)
        refresh()
        NotificationCenter.default.post(name: .lifeStageDataDidChange, object: nil)
    }

    /// VoiceOver announcement after adding a glass.
    var addAnnouncement: String { glassesValue }
// MARK: - Presentation

    var ageWeeks: Int { snapshot?.ageWeeks ?? 0 }
    var progress: Double { snapshot?.progress ?? 0 }
    var subtitle: String? { snapshot?.subtitle }
    var calorieNoteTitle: String { LifeStageClinicalConfig.Nursing.calorieNoteTitle }
    var calorieNoteSub: String { LifeStageClinicalConfig.Nursing.calorieNoteSub }
    var focusChips: [String] { LifeStageClinicalConfig.Nursing.focusChips }
    var milestoneLabels: [String] { LifeStageClinicalConfig.Nursing.milestones.map(\.name) }

    var ageAccessibilityLabel: String {
        guard let snapshot else { return "No birth date added yet" }
        let window = LifeStageClinicalConfig.Nursing.progressWeekWindow
        if snapshot.ageWeeks < window {
            return "Baby is \(snapshot.ageWeeks) weeks old, within the first six months"
        }
        return "Baby is \(snapshot.ageWeeks) weeks old, past the first six months"
    }
}