//
//  Insight.swift
//  RafeWomen
//
//  A calm, local observation about the user's nutrition. Insights are
//  generated on-device from the meal log and are always framed as
//  educational, never as medical guidance.
//

import Foundation

struct Insight: Identifiable, Equatable, Sendable {
    enum Category: String, Codable, Sendable {
        case stage
        case pattern
        case encouragement
        case safety
    }

    var id: UUID = UUID()
    var date: Date = .now
    var category: Category
    var title: String
    var message: String

    init(
        id: UUID = UUID(),
        date: Date = .now,
        category: Category,
        title: String,
        message: String
    ) {
        self.id = id
        self.date = date
        self.category = category
        self.title = title
        self.message = message
    }
}
