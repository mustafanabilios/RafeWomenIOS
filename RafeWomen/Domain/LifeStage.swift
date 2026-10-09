//
//  LifeStage.swift
//  RafeWomen
//
//  The four life stages Rafe Women supports. Stage-specific copy and
//  styling always come from this descriptor, never from unrelated views.
//

import SwiftUI

enum LifeStage: String, Codable, CaseIterable, Identifiable {
    case normal
    case cycle
    case pregnant
    case breastfeeding

    var id: String { rawValue }

    var title: String {
        switch self {
        case .normal: return "Normal"
        case .cycle: return "Cycle"
        case .pregnant: return "Pregnant"
        case .breastfeeding: return "Breastfeeding"
        }
    }

    var shortDescription: String {
        switch self {
        case .normal:
            return "Balanced everyday nutrition based on your body, activity and goal."
        case .cycle:
            return "Nutrition with cycle context, so appetite and energy patterns make sense."
        case .pregnant:
            return "Gentle, conservative support through pregnancy — never an aggressive target."
        case .breastfeeding:
            return "Nourishing support while you feed your baby, tuned to how you feed."
        }
    }

    var iconName: String {
        switch self {
        case .normal: return "leaf"
        case .cycle: return "moon"
        case .pregnant: return "figure.and.child.holdinghands"
        case .breastfeeding: return "drop"
        }
    }

    /// Contextual accent for the stage; drawn from the shared palette
    /// so light and dark mode both stay coherent.
    var accentColor: Color {
        switch self {
        case .normal: return RafeColor.sage
        case .cycle: return RafeColor.plumSoft
        case .pregnant: return RafeColor.coral
        case .breastfeeding: return RafeColor.sage
        }
    }

    /// Soft wash paired with `accentColor` for tinted icon chips.
    var accentSoftColor: Color {
        switch self {
        case .normal: return RafeColor.sageSoft
        case .cycle: return RafeColor.plumSoft
        case .pregnant: return RafeColor.coralSoft
        case .breastfeeding: return RafeColor.sageSoft
        }
    }

    var accessibilityDescription: String {
        switch self {
        case .normal:
            return "Normal life stage: standard nutrition and calorie experience based on body data, activity and goal."
        case .cycle:
            return "Cycle life stage: nutrition experience with cycle context, appetite and energy patterns."
        case .pregnant:
            return "Pregnant life stage: conservative nutrition support during pregnancy, with no weight-loss goal."
        case .breastfeeding:
            return "Breastfeeding life stage: conservative nutrition support while feeding your baby."
        }
    }
}
