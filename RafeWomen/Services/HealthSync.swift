//
//  HealthSync.swift
//  RafeWomen
//
//  Apple Health bridge for the life-stage cards. The cycle version is
//  the finished implementation: it reads menstrual-flow history and
//  maps runs of consecutive flow days to PeriodLog start dates; outbound
//  writes contain only an unspecified period-start marker. The
//  pregnancy and nursing versions are protocol-shaped stubs behind the
//  feature flag until they ship as full syncs.
//
//  Privacy: Health data is read and written only for the user's own
//  cards on this device. Nothing here touches analytics or the network.
//

import Foundation
import HealthKit

protocol HealthSyncing {
    /// Asks the system permission prompt. True when access was granted.
    func requestAuthorization() async -> Bool

    /// Period starts already recorded in Health: the first day of every
    /// run of consecutive days that carry a menstrual flow sample.
    func readPeriodStarts() async -> [Date]

    /// Writes only an unspecified start marker for a logged period.
    func writePeriod(start: Date, days: Int) async throws

    /// Called when the toggle is switched off. Writes simply stop;
    /// existing samples stay in the user's Health data.
    func stopWriting()
}

// MARK: - Cycle implementation (the finished sync)

/// Reads and writes menstrual flow. A period is a run of consecutive
/// days with flow; its earliest day is the period start.
struct CycleHealthSync: HealthSyncing {

    private let store = HKHealthStore()
    private let calendar = Calendar.current

    private var flowType: HKCategoryType {
        HKObjectType.categoryType(forIdentifier: .menstrualFlow)!
    }

    func requestAuthorization() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        do {
            try await store.requestAuthorization(toShare: [flowType], read: [flowType])
            return true
        } catch {
            return false
        }
    }

    func stopWriting() {
        // Nothing to withdraw: future writes are gated by the toggle.
    }

    /// Fetches recent menstrual flow samples and groups them into runs
    /// of consecutive days; the first day of each run is a period start.
    func readPeriodStarts() async -> [Date] {
        let samples: [HKCategorySample] = await withCheckedContinuation { continuation in
            var resumed = false
            store.execute(HKSampleQuery(
                sampleType: flowType,
                predicate: HKQuery.predicateForSamples(withStart: Date.distantPast, end: Date.now, options: []),
                limit: 2000,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
            ) { _, results, _ in
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: (results as? [HKCategorySample]) ?? [])
            })
        }
        return Self.periodStarts(from: samples, calendar: calendar)
    }

    /// Pure mapping used by the read path; unit-testable without Health.
    static func periodStarts(from samples: [HKCategorySample], calendar: Calendar) -> [Date] {
        let days = samples
            // Flow values: 0 unspecified, 1 none, 2 light, 3 medium, 4 heavy.
            // Days that carry real flow are 2-4; "none" is not flow.
            .filter { (2...4).contains(Int($0.value)) }
            .map { calendar.startOfDay(for: $0.startDate) }
        var unique = Array(Set(days)).sorted()
        var starts: [Date] = []
        var previousDay: Date?
        for day in unique {
            let isConsecutive = previousDay.map {
                calendar.dateComponents([.day], from: $0, to: day).day == 1
            } ?? false
            if !isConsecutive { starts.append(day) }
            previousDay = day
        }
        return starts
    }

    /// Writes only a start marker for the logged period; flow and duration
    /// are left unspecified because Rafe does not collect those details.
    func writePeriod(start: Date, days: Int) async throws {
        let startDay = calendar.startOfDay(for: start)
        let sample = HKCategorySample(
            type: flowType,
            value: HKCategoryValueMenstrualFlow.unspecified.rawValue,
            start: startDay,
            end: startDay,
            metadata: [HKMetadataKeyMenstrualCycleStart: true]
        )
        try await store.save(sample)
    }
}

// MARK: - Stubs behind the feature flag (not shipped as half syncs)

struct PregnancyHealthSyncStub: HealthSyncing {
    func requestAuthorization() async -> Bool { false }
    func readPeriodStarts() async -> [Date] { [] }
    func writePeriod(start: Date, days: Int) async throws {}
    func stopWriting() {}
}

struct NursingHealthSyncStub: HealthSyncing {
    func requestAuthorization() async -> Bool { false }
    func readPeriodStarts() async -> [Date] { [] }
    func writePeriod(start: Date, days: Int) async throws {}
    func stopWriting() {}
}
