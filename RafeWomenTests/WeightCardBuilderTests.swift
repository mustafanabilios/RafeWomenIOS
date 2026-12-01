import Foundation
import Testing
@testable import RafeWomen

private var weightTestCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
    return calendar
}

private func weightTestDate(_ year: Int, _ month: Int, _ day: Int, in calendar: Calendar) throws -> Date {
    try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)))
}

private func weightRecords(
    count: Int,
    endingAt now: Date,
    calendar: Calendar,
    value: (Int) -> Double = { _ in 70 }
) -> [WeightRecord] {
    (0..<count).compactMap { index in
        guard let date = calendar.date(byAdding: .day, value: index - (count - 1), to: now) else { return nil }
        return WeightRecord(id: UUID(), date: date, kg: value(index))
    }
}

private func readyWeightModel(from state: CardState<WeightCardModel>) -> WeightCardModel? {
    if case .ready(let model) = state { return model }
    return nil
}

struct WeightCardBuilderTests {

    @Test func fewerThanTwoValidEntriesIsAnEmptyState() throws {
        let calendar = weightTestCalendar
        let now = try weightTestDate(2025, 5, 20, in: calendar)
        let entries = [WeightRecord(date: now, kg: 70)]

        let state = WeightCardBuilder.build(entries: entries, stage: .normal, now: now, calendar: calendar)

        guard case .empty(let reason) = state else {
            Issue.record("expected the Weight card to remain empty below its minimum")
            return
        }
        #expect(reason.nextStep.contains("Log a weight check-in"))
    }

    @Test func builderKeepsRealEntriesAndPreparesEveryExistingRange() throws {
        let calendar = weightTestCalendar
        let now = try weightTestDate(2025, 5, 20, in: calendar)
        let entries = weightRecords(count: 40, endingAt: now, calendar: calendar) { Double(80 - $0) / 1.2 }

        let model = try #require(readyWeightModel(from: WeightCardBuilder.build(
            entries: entries,
            stage: .cycle,
            now: now,
            goalKilograms: 65,
            calendar: calendar
        )))

        #expect(model.entryCount == 40)
        #expect(model.goalKilograms == 65)
        #expect(model.sixtyDayTrend.recordCount == 40)
        #expect(model.sixtyDayTrend.chartEntries.count <= WeightCardBuilder.maximumChartPoints)
        #expect(model.milestones.count == 4)
        #expect(model.range(.week).recordCount == 8)
        #expect(model.range(.month).recordCount == 31)
        #expect(model.range(.quarter).recordCount == 40)
        #expect(model.range(.all).recordCount == 40)
        #expect(model.range(.month).chartEntries.count <= WeightCardBuilder.maximumChartPoints)
        #expect(model.range(.month).latestEntry?.id == entries.last?.id)
    }

    @Test func sixtyDayTrendAndDirectionUseOnlyTheSuppliedMeasurements() throws {
        let calendar = weightTestCalendar
        let now = try weightTestDate(2025, 5, 20, in: calendar)
        let entries = weightRecords(count: 70, endingAt: now, calendar: calendar) { 80 - Double($0) * 0.2 }

        let model = try #require(readyWeightModel(from: WeightCardBuilder.build(
            entries: entries,
            stage: .normal,
            now: now,
            goalKilograms: 68,
            calendar: calendar
        )))

        #expect(model.sixtyDayTrend.recordCount == 60)
        #expect(model.sixtyDayTrend.firstEntry?.id == entries[10].id)
        #expect(model.sixtyDayTrend.latestEntry?.id == entries.last?.id)
        #expect(model.directionProgress == 1)
        #expect(model.recentChangeKilograms == -6)
        #expect(model.directionPoints.count <= WeightCardBuilder.maximumChartPoints)
        #expect(model.directionPoints.first?.record.id == entries.first?.id)
        #expect(model.milestones.first?.achieved == true)
    }

    @Test func anOldButValidRecordHasAnEmptySixtyDayTrend() throws {
        let calendar = weightTestCalendar
        let now = try weightTestDate(2025, 5, 20, in: calendar)
        let oldLatest = try #require(calendar.date(byAdding: .day, value: -61, to: now))
        let entries = weightRecords(count: 2, endingAt: oldLatest, calendar: calendar)

        let model = try #require(readyWeightModel(from: WeightCardBuilder.build(
            entries: entries,
            stage: .normal,
            now: now,
            calendar: calendar
        )))

        #expect(model.entryCount == 2)
        #expect(model.sixtyDayTrend.recordCount == 0)
        #expect(model.sixtyDayTrend.chartEntries.isEmpty)
    }

    @Test func missingGoalDoesNotCreateDirectionMeasurements() throws {
        let calendar = weightTestCalendar
        let now = try weightTestDate(2025, 5, 20, in: calendar)
        let entries = weightRecords(count: 3, endingAt: now, calendar: calendar)

        let model = try #require(readyWeightModel(from: WeightCardBuilder.build(
            entries: entries,
            stage: .normal,
            now: now,
            calendar: calendar
        )))

        #expect(model.goalKilograms == nil)
        #expect(model.directionProgress == nil)
        #expect(model.directionPoints.isEmpty)
        #expect(model.milestones.last?.detail == "Set a direction that feels right for you")
    }

    @Test func futureAndInvalidRecordsAreNotIncluded() throws {
        let calendar = weightTestCalendar
        let now = try weightTestDate(2025, 5, 20, in: calendar)
        let prior = try #require(calendar.date(byAdding: .day, value: -1, to: now))
        let future = try #require(calendar.date(byAdding: .day, value: 1, to: now))
        let entries = [
            WeightRecord(date: prior, kg: 70),
            WeightRecord(date: now, kg: 71),
            WeightRecord(date: future, kg: 72),
            WeightRecord(date: prior, kg: .nan)
        ]

        let model = try #require(readyWeightModel(from: WeightCardBuilder.build(
            entries: entries,
            stage: .normal,
            now: now,
            calendar: calendar
        )))

        #expect(model.entryCount == 2)
        #expect(model.range(.all).latestEntry?.kg == 71)
    }

    @Test func downsamplingPreservesEndpointsAndLocalExtremesInOrder() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let entries = (0..<121).map { index in
            let kilograms = index == 50 ? 95 : (index == 82 ? 55 : 70 + Double(index % 7) / 10)
            return WeightRecord(
                id: UUID(),
                date: start.addingTimeInterval(Double(index) * 86_400),
                kg: kilograms
            )
        }

        let points = WeightCardBuilder.downsample(entries, maximumPoints: 40)

        #expect(points.count <= 40)
        #expect(points.first?.id == entries.first?.id)
        #expect(points.last?.id == entries.last?.id)
        guard entries.indices.contains(50), entries.indices.contains(82) else {
            Issue.record("the downsampling fixture is missing its extrema")
            return
        }
        #expect(points.contains { $0.id == entries[50].id })
        #expect(points.contains { $0.id == entries[82].id })
        #expect(zip(points, points.dropFirst()).allSatisfy { pair in pair.0.date <= pair.1.date })
    }

    @Test func paceUsesRegressionAndGuardsInsufficientOrSameDayData() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let entries = (0..<8).map { index in
            WeightRecord(
                date: start.addingTimeInterval(Double(index) * 86_400),
                kg: 72 - Double(index) * 0.1
            )
        }
        let sameDay = entries.map { WeightRecord(date: start, kg: $0.kg) }
        let pace = WeightPace.kilogramsPerWeek(for: entries)

        #expect(pace != nil)
        #expect(abs((pace ?? 0) - (-0.7)) < 0.0001)
        #expect(WeightPace.kilogramsPerWeek(for: Array(entries.prefix(2))) == nil)
        #expect(WeightPace.kilogramsPerWeek(for: sameDay) == nil)
        #expect(WeightDisplayUnit.pounds.formatted(kilograms: 68.0389, locale: Locale(identifier: "en_US")) == "150.0 lb")
    }

    @Test func pregnancyAndBreastfeedingCopyAvoidsPaceAndSuppressesPaceValues() throws {
        let calendar = weightTestCalendar
        let now = try weightTestDate(2025, 5, 20, in: calendar)
        let entries = weightRecords(count: 8, endingAt: now, calendar: calendar) { 70 - Double($0) / 20 }

        for stage in [LifeStage.pregnant, .breastfeeding] {
            let model = try #require(readyWeightModel(from: WeightCardBuilder.build(
                entries: entries,
                stage: stage,
                now: now,
                calendar: calendar
            )))
            let copy = "\(model.copy.headline) \(model.copy.supportingLine)".lowercased()

            #expect(!copy.contains("weight loss"))
            #expect(!copy.contains("lose weight"))
            #expect(model.paceText(for: .all, hidden: false) == nil)
            #expect(model.directionProgress == nil)
            #expect(model.directionPoints.isEmpty)
        }
    }

    @Test func savedDirectionIsNotMarkedReachedDuringPregnancyOrBreastfeeding() throws {
        let calendar = weightTestCalendar
        let now = try weightTestDate(2025, 5, 20, in: calendar)
        let entries = weightRecords(count: 8, endingAt: now, calendar: calendar)

        for stage in [LifeStage.pregnant, .breastfeeding] {
            let model = try #require(readyWeightModel(from: WeightCardBuilder.build(
                entries: entries,
                stage: stage,
                now: now,
                goalKilograms: 70,
                calendar: calendar
            )))
            let goalMilestone = try #require(model.milestones.last)

            #expect(model.goalKilograms == 70)
            #expect(goalMilestone.detail == "Saved direction")
            #expect(!goalMilestone.achieved)
            #expect(model.directionProgress == nil)
        }
    }

    @Test func weightVisibilityUsesTheInsightsPreferenceKey() {
        #expect(WeightNumberVisibility.key == "rafe.insights.hideWeightNumbers")
    }

    @Test func hiddenWeightNumbersAreRedactedWithoutHidingUnrelatedSummaryStats() throws {
        let calendar = weightTestCalendar
        let now = try weightTestDate(2025, 5, 20, in: calendar)
        let entries = weightRecords(count: 8, endingAt: now, calendar: calendar) { 70 - Double($0) / 20 }
        let model = try #require(readyWeightModel(from: WeightCardBuilder.build(
            entries: entries,
            stage: .normal,
            now: now,
            calendar: calendar
        )))

        #expect(model.latestWeightText(for: .all, hidden: true, unit: .kilograms) == "Hidden")
        #expect(model.paceText(for: .all, hidden: true, unit: .kilograms) == "Hidden")
        #expect(WeightNumberVisibility.display("68.4 kg", label: "Latest note", hidden: true) == "Hidden")
        #expect(WeightNumberVisibility.display("1,860 kcal", label: "Average day", hidden: true) == "1,860 kcal")
        #expect(WeightNumberVisibility.display("68.4 kg", label: "Latest note", hidden: false) == "68.4 kg")
    }
}
