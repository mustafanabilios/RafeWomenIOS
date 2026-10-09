//
//  ActivityLevel.swift
//  RafeWomen
//
//  Daily activity levels used by the nutrition calculator.
//

import Foundation

enum ActivityLevel: String, Codable, CaseIterable, Identifiable {
    case sedentary
    case lightlyActive
    case moderatelyActive
    case veryActive

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sedentary: return "Mostly resting"
        case .lightlyActive: return "Lightly active"
        case .moderatelyActive: return "Moderately active"
        case .veryActive: return "Very active"
        }
    }

    var description: String {
        switch self {
        case .sedentary: return "Mostly sitting; little planned movement."
        case .lightlyActive: return "Some walking or light movement most days."
        case .moderatelyActive: return "Regular movement or exercise most days."
        case .veryActive: return "Intense training or a physically demanding day."
        }
    }

    /// Multiplier applied to resting energy. Conservative values,
    /// kept in one place so future formula versions can revise them.
    var factor: Double {
        switch self {
        case .sedentary: return 1.2
        case .lightlyActive: return 1.375
        case .moderatelyActive: return 1.55
        case .veryActive: return 1.725
        }
    }
}
