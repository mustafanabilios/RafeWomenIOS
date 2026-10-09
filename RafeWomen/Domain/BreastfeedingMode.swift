//
//  BreastfeedingMode.swift
//  RafeWomen
//
//  How the baby is currently fed. The calculator uses this to pick a
//  conservative additional-energy adjustment; clinicians may override
//  the whole target instead.
//

import Foundation

enum BreastfeedingMode: String, Codable, CaseIterable, Identifiable {
    case exclusive
    case combination
    case supplementing

    var id: String { rawValue }

    var title: String {
        switch self {
        case .exclusive: return "Exclusively breastfeeding"
        case .combination: return "Combination feeding"
        case .supplementing: return "Mostly formula or expressed milk"
        }
    }

    var description: String {
        switch self {
        case .exclusive: return "Feeding at the breast or with expressed milk only."
        case .combination: return "A mix of breastfeeding and formula."
        case .supplementing: return "Mostly formula, with some breastfeeding."
        }
    }
}
