//
//  NutritionGoal.swift
//  RafeWomen
//
//  High-level nutrition goals. Calorie adjustments for goals are owned
//  by the calculator, not by this descriptor.
//

import Foundation

enum NutritionGoal: String, Codable, CaseIterable, Identifiable {
    case loseWeight
    case maintainHealth
    case gainMuscle

    var id: String { rawValue }

    var title: String {
        switch self {
        case .loseWeight: return "Lose weight"
        case .maintainHealth: return "Maintain health"
        case .gainMuscle: return "Build strength"
        }
    }

    var description: String {
        switch self {
        case .loseWeight: return "A gentle, sustainable pace — never aggressive."
        case .maintainHealth: return "Support your energy and keep things steady."
        case .gainMuscle: return "Fuel training and gradual, healthy gain."
        }
    }
}
