//
//  ProfileRepository.swift
//  RafeWomen
//
//  Repository layer around SwiftData for profiles. Views never touch
//  the model context directly; they go through repositories so the
//  persistence choice can change without UI changes.
//

import Foundation
import SwiftData

struct ProfileRepository {

    let modelContext: ModelContext

    // MARK: - Fetch

    /// The most recently updated profile, if any. The MVP keeps a
    /// single local profile.
    func fetchActiveProfile() throws -> WomanProfile? {
        var descriptor = FetchDescriptor<WomanProfile>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    func fetchAllProfiles() throws -> [WomanProfile] {
        try modelContext.fetch(FetchDescriptor<WomanProfile>())
    }

    // MARK: - Save / edit

    /// Persists a completed onboarding draft as the active profile.
    @discardableResult
    func saveProfile(from draft: WomanProfileDraft) throws -> WomanProfile {
        let profile = WomanProfile(draft: draft)
        modelContext.insert(profile)
        try modelContext.save()
        return profile
    }

    /// Persists edits to an existing profile and stamps the change time.
    func updateProfile(_ profile: WomanProfile) throws {
        profile.updatedAt = .now
        try modelContext.save()
    }

    // MARK: - Delete

    func delete(_ profile: WomanProfile) throws {
        modelContext.delete(profile)
        try modelContext.save()
    }

    func deleteAllProfiles() throws {
        try modelContext.delete(model: WomanProfile.self)
        try modelContext.save()
    }
}
