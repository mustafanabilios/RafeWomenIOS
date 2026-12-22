import Foundation
import Testing
@testable import RafeWomen

/// Her habits, the notes on the lock screen, the line after a meal and the
/// garden's visitors: all pure, so each rule is checked on plain values.
struct HabitNotesTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Gaza")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    private func meal(_ title: String, _ slot: MealType, _ date: Date, kcal: Double = 320) -> HabitSource {
        HabitSource(id: UUID(), title: title, slot: slot, date: date, kcal: kcal)
    }

    // MARK: Habits

    @Test func usualNeedsTwoDaysAndForgetsOnRequest() {
        let now = date(20, 9)
        let sameDay = [meal("Labneh", .breakfast, date(19, 8)), meal("Labneh", .breakfast, date(19, 10))]
        #expect(HabitBuilder.build(from: sameDay, now: now, calendar: calendar).usual(for: .breakfast) == nil)

        let twoDays = sameDay + [meal("labneh ", .breakfast, date(18, 8))]
        let snapshot = HabitBuilder.build(from: twoDays, now: now, calendar: calendar)
        #expect(snapshot.usual(for: .breakfast)?.key == "labneh")
        #expect(snapshot.learned.count == 1)
        #expect(snapshot.usual(for: .lunch) == nil)

        let forgotten = HabitBuilder.build(from: twoDays, forgotten: ["labneh"], now: now, calendar: calendar)
        #expect(forgotten.usual(for: .breakfast) == nil)
        #expect(forgotten.learned.isEmpty)
        // Forgetting a meal never touches the diary's days.
        #expect(forgotten.days.count == 2)
    }

    @Test func usualCopiesTheLatestPlate() {
        let latest = meal("Soup", .dinner, date(19, 19), kcal: 280)
        let snapshot = HabitBuilder.build(
            from: [meal("Soup", .dinner, date(12, 19), kcal: 400), latest], now: date(20, 9), calendar: calendar
        )
        #expect(snapshot.usual(for: .dinner)?.kcal == 280)
        #expect(snapshot.usual(for: .dinner)?.latestMealID == latest.id)
    }

    @Test func mealTimesComeFromThreeDaysOrMore() {
        let two = (18...19).map { meal("Eggs", .breakfast, date($0, 8, 30)) }
        #expect(HabitBuilder.build(from: two, now: date(20, 9), calendar: calendar).minute(for: .breakfast) == nil)
        let three = (17...19).map { meal("Eggs", .breakfast, date($0, 8, 30)) }
        #expect(HabitBuilder.build(from: three, now: date(20, 9), calendar: calendar).minute(for: .breakfast) == 510)
    }

    // MARK: Notes

    private func notes(loggedThrough day: Int, meals: Int = 2) -> RafeNoteInput {
        var input = RafeNoteInput()
        input.habits.days = (1...day).reversed().map { HabitDay(day: calendar.startOfDay(for: date($0, 1)), meals: meals) }
        input.habits.slotMinutes = ["breakfast": 510, "lunch": 795, "dinner": 1180]
        return input
    }

    @Test func quietOnceSheHasLogged() {
        let plans = RafeNotePlanner.plan(notes(loggedThrough: 10), now: date(10, 9), calendar: calendar)
        #expect(!plans.contains { calendar.isDate($0.fireAt, inSameDayAs: date(10, 9)) })
        #expect(!plans.isEmpty)
    }

    @Test func oneADayAtMostAndNeverAtNight() {
        for day in 2...20 {
            let plans = RafeNotePlanner.plan(notes(loggedThrough: day - 1), now: date(day, 6), calendar: calendar)
            let days = plans.map { calendar.startOfDay(for: $0.fireAt) }
            #expect(Set(days).count == days.count)
            for plan in plans {
                let hour = calendar.component(.hour, from: plan.fireAt)
                #expect((7...21).contains(hour))
            }
        }
    }

    /// Thirty days in a row, logging every evening: the words don't repeat
    /// within ten days and the time keeps moving.
    @Test func wordsAndTimesKeepChanging() {
        var records: [RafeNoteRecord] = []
        var seen: [(day: Int, line: String, minute: Int)] = []
        for day in 1..<30 {
            var input = notes(loggedThrough: day)
            input.records = records
            guard let next = RafeNotePlanner.plan(input, now: date(day, 21), calendar: calendar).first else { continue }
            records.append(RafeNoteRecord(line: next.line, date: next.fireAt))
            let time = calendar.dateComponents([.hour, .minute], from: next.fireAt)
            seen.append((day, next.line, (time.hour ?? 0) * 60 + (time.minute ?? 0)))
        }
        #expect(seen.count >= 28)
        for (index, note) in seen.enumerated() {
            let lately = seen[max(0, index - 10)..<index]
            #expect(!lately.contains { $0.line == note.line })
        }
        #expect(Set(seen.map(\.minute)).count >= 12)
    }

    @Test func notesGrowRarerAndStop() {
        let plans = RafeNotePlanner.plan(notes(loggedThrough: 1), now: date(2, 6), calendar: calendar)
        #expect(plans.count <= RafeNotePlanner.offsets.count)
        let last = plans.map(\.fireAt).max() ?? .distantPast
        #expect(last < date(17, 0))
    }

    @Test func awayMeansWelcomeWordsOnly() {
        var context = RafeNoteContext()
        context.restDays = 6
        let lines = RafeNoteBook.lines(for: context)
        #expect(lines.allSatisfy { $0.id.hasPrefix("back.") })
    }

    @Test func busyDaysAreLeftAlone() {
        var input = notes(loggedThrough: 9)
        let busy = calendar.startOfDay(for: date(10, 12))
        input.busyDays = [busy]
        let plans = RafeNotePlanner.plan(input, now: date(9, 21), calendar: calendar)
        #expect(!plans.contains { calendar.startOfDay(for: $0.fireAt) == busy })
    }

    @Test func herOwnTimesAreKeptExactly() {
        var input = notes(loggedThrough: 5)
        input.morningNotes = false
        input.ownTimes = [14 * 60, 20 * 60 + 30]
        for plan in RafeNotePlanner.plan(input, now: date(5, 22), calendar: calendar) {
            let time = calendar.dateComponents([.hour, .minute], from: plan.fireAt)
            #expect(input.ownTimes.contains((time.hour ?? 0) * 60 + (time.minute ?? 0)))
        }
    }

    /// Nothing on the lock screen may give her season or her plate away, or
    /// push. Every line is read in every season and slot.
    @Test func wordsStayDiscreetAndKind() {
        let banned = [
            "period", "cycle", "luteal", "ovulat", "pregnan", "trimester", "baby", "nursing", "breastfe",
            "craving", "calorie", "kcal", "weight", "diet", "guilt", "streak", "missed", "forgot", "don’t lose"
        ]
        let seasons: [RafeNoteSeason] = [.everyday, .period, .steady, .luteal, .pregnant, .nursing]
        for line in RafeNoteBook.all {
            for season in seasons {
                for slot in [MealType.breakfast, .lunch, .dinner] {
                    var context = RafeNoteContext()
                    context.season = season
                    context.slot = slot
                    context.petalsYesterday = 3
                    context.visitorYesterday = .bee
                    let text = (line.title(context) + " " + line.body(context)).lowercased()
                    for word in banned { #expect(!text.contains(word), "\(line.id): \(word)") }
                }
            }
        }
        #expect(Set(RafeNoteBook.all.map(\.id)).count == RafeNoteBook.all.count)
    }

    @Test func herSeasonChoosesTheWords() {
        var context = RafeNoteContext()
        context.season = .luteal
        let line = RafeNotePlanner.choose(for: context, on: date(5, 13), records: [], calendar: calendar)
        #expect(line?.id.hasPrefix("season.") == true)
        context.season = .everyday
        #expect(!RafeNoteBook.lines(for: context).contains { $0.id.hasPrefix("season.") })
    }

    // MARK: After a meal

    @Test func afterLogNotesAreTrueAndVaried() {
        var facts = AfterLogFacts()
        facts.petals = 1
        let first = AfterLogNotes.pick(for: facts, recent: [])
        #expect(first?.id == "first.enough")
        #expect(AfterLogNotes.pick(for: facts, recent: ["first.enough"])?.id != "first.enough")
        // Nothing is said about protein or fiber that isn't there.
        #expect(!AfterLogNotes.lines(for: facts).contains { $0.id.hasPrefix("protein") || $0.id == "fiber" })
        facts.petals = 3
        facts.protein = 34
        facts.leadsProteinToday = true
        #expect(AfterLogNotes.lines(for: facts).contains { $0.text.contains("34 g of protein") })
    }

    // MARK: Visitors

    @Test func visitorsNeedALoggedDayAndDontChange() {
        let since = calendar.startOfDay(for: date(1, 0))
        let days = (2...28).map { calendar.startOfDay(for: date($0, 0)) }
        func visitor(_ day: Date) -> GardenVisitor? {
            GardenVisitors.visitor(on: day, loggedDays: days, since: since, seed: 4242, calendar: calendar)
        }
        #expect(visitor(days[0]) == .butterfly)
        #expect(visitor(calendar.startOfDay(for: date(1, 0))) == nil)
        let first = days.map(visitor)
        #expect(first == days.map(visitor))
        let came = first.compactMap { $0 }.count
        #expect(came > 2 && came < 20)
        #expect(GardenVisitors.visitor(on: days[0], loggedDays: days, since: nil, seed: 1, calendar: calendar) == nil)
    }
}
