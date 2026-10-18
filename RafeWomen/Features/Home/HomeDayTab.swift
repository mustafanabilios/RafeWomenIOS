//
//  HomeDayTab.swift
//  RafeWomen
//
//  The three Home day tabs. The third slot resolves from the user's
//  life stage: "2 days ago" in the normal stage, otherwise the
//  life-stage mini-app tab (Cycle / Pregnancy / Nursing).
//

import Foundation

/// Which day tab slot is selected. Backed by the shell's existing
/// day-offset state (0/1/2), so nothing about tab ownership changes.
enum HomeDayTab {
    case today, yesterday, third

    init(dayOffset: Int) {
        self = dayOffset == 0 ? .today : dayOffset == 1 ? .yesterday : .third
    }

    var dayOffset: Int {
        switch self {
        case .today: return 0
        case .yesterday: return 1
        case .third: return 2
        }
    }
}

/// What selecting a tab opens.
enum HomeDayTabTarget: Equatable {
    /// A calendar day the rest of the dashboard shows.
    case date(Date)
    /// The life-stage mini-app card.
    case lifeStage
}

struct HomeDayTabOption: Identifiable, Equatable {
    let tab: HomeDayTab
    let dayOffset: Int
    let title: String
    let iconName: String?
    let target: HomeDayTabTarget
    let isLifeStage: Bool

    var id: Int { dayOffset }

    /// VoiceOver label. The life-stage tab announces what it opens.
    var accessibilityLabel: String {
        isLifeStage ? "\(title), life stage card" : title
    }
}

extension HomePresenter {

    /// The three tabs for the given stage and "now". Leading/trailing
    /// order is Today, Yesterday, then the stage-resolved third slot.
    static func dayTabOptions(
        for stage: LifeStage,
        now: Date,
        calendar: Calendar = .current
    ) -> [HomeDayTabOption] {
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)
        let twoDaysAgo = calendar.date(byAdding: .day, value: -2, to: today)

        let base: [HomeDayTabOption] = [
            HomeDayTabOption(
                tab: .today, dayOffset: 0, title: "Today",
                iconName: nil, target: .date(today), isLifeStage: false
            ),
            HomeDayTabOption(
                tab: .yesterday, dayOffset: 1, title: "Yesterday",
                iconName: nil, target: .date(yesterday ?? today), isLifeStage: false
            )
        ]

        let third: HomeDayTabOption
        switch stage {
        case .normal:
            third = HomeDayTabOption(
                tab: .third, dayOffset: 2, title: "2 days ago",
                iconName: nil, target: .date(twoDaysAgo ?? today), isLifeStage: false
            )
        case .cycle:
            third = HomeDayTabOption(
                tab: .third, dayOffset: 2, title: "Cycle",
                iconName: "arrow.2.circlepath", target: .lifeStage, isLifeStage: true
            )
        case .pregnant:
            third = HomeDayTabOption(
                tab: .third, dayOffset: 2, title: "Pregnancy",
                iconName: "heart", target: .lifeStage, isLifeStage: true
            )
        case .breastfeeding:
            third = HomeDayTabOption(
                tab: .third, dayOffset: 2, title: "Nursing",
                iconName: "leaf", target: .lifeStage, isLifeStage: true
            )
        }
        return base + [third]
    }
}