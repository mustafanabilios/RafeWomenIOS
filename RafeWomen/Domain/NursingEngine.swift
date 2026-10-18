//
//  NursingEngine.swift
//  RafeWomen
//
//  Pure nursing calculations: baby's age in days and weeks, gentle
//  progress toward the six-month mark, subtitle copy and milestones.
//  No clinical claims — everything is a typical average.
//

import Foundation

struct NursingMilestone: Equatable {
    var name: String
    var ageDays: Int
    var isReached: Bool
}

struct NursingSnapshot {
    var ageDays: Int
    var ageWeeks: Int
    /// 0...1 progress toward the gentle six-month window.
    var progress: Double
    var subtitle: String
    var milestones: [NursingMilestone]
}

enum NursingEngine {

    /// Formats a birth date the way the subtitle shows it ("Jul 21").
    static func birthDateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        formatter.locale = .current
        return formatter.string(from: date)
    }

    /// Builds the nursing snapshot for a birth date.
    ///
    /// - Parameters:
    ///   - now: the "today" anchor; always injected so this is testable.
    ///   - calendar: calendar used for all day arithmetic.
    ///   - birthDate: the baby's date of birth.
    static func snapshot(
        now: Date,
        calendar: Calendar = .current,
        birthDate: Date
    ) -> NursingSnapshot {
        let startToday = calendar.startOfDay(for: now)
        let startBirth = calendar.startOfDay(for: birthDate)
        let ageDays = max(calendar.dateComponents([.day], from: startBirth, to: startToday).day ?? 0, 0)
        let ageWeeks = Int((Double(ageDays) / 7.0).rounded(.down))
        let window = Double(LifeStageClinicalConfig.Nursing.progressWeekWindow)
        let progress = min(Double(ageWeeks) / window, 1)

        let bornDate = birthDateString(birthDate)
        let subtitle: String
        if ageDays < 56 {
            subtitle = "Born \(bornDate) · \(ageDays) days old"
        } else {
            let months = Int((Double(ageDays) / 30.44).rounded())
            subtitle = "Born \(bornDate) · about \(months) months"
        }

        let milestones = LifeStageClinicalConfig.Nursing.milestones.map { milestone in
            NursingMilestone(name: milestone.name, ageDays: milestone.ageDays, isReached: ageDays >= milestone.ageDays)
        }

        return NursingSnapshot(
            ageDays: ageDays,
            ageWeeks: ageWeeks,
            progress: progress,
            subtitle: subtitle,
            milestones: milestones
        )
    }
}
