//
//  RafeStageTests.swift
//  RafeWomenTests
//
//  The rooms Rafe has to fit, with the sizes measured on each device. If a
//  change to RafeStage moves one of these, a real screen moves with it.
//

import SwiftUI
import Testing
@testable import RafeWomen

struct RafeStageTests {

    private func stage(
        _ width: CGFloat, _ height: CGFloat,
        top: CGFloat = 0, leading: CGFloat = 0, bottom: CGFloat = 0, trailing: CGFloat = 0
    ) -> RafeStage {
        RafeStage(
            window: CGSize(width: width, height: height),
            insets: EdgeInsets(top: top, leading: leading, bottom: bottom, trailing: trailing)
        )
    }

    private var iPhone: RafeStage { stage(402, 874, top: 62, bottom: 34) }
    private var duoClosed: RafeStage { stage(466, 678, bottom: 34, trailing: 84) }
    private var duoOpen: RafeStage { stage(951, 669, bottom: 34, trailing: 84) }
    private var duoUpright: RafeStage { stage(669, 951, top: 82, bottom: 34) }
    private var iPad13Portrait: RafeStage { stage(1032, 1376, top: 24, bottom: 20) }
    private var iPad11Portrait: RafeStage { stage(834, 1210, top: 24, bottom: 20) }
    private var iPad11Landscape: RafeStage { stage(1210, 834, top: 24, bottom: 20) }
    private var iPadMiniPortrait: RafeStage { stage(744, 1133, top: 24, bottom: 20) }
    private var iPadMiniLandscape: RafeStage { stage(1133, 744, top: 24, bottom: 20) }

    @Test func everyIPhoneKeepsOnePageAndTheBottomBar() {
        for size in [(375, 667), (375, 812), (402, 874), (420, 912), (440, 956)] {
            let phone = stage(CGFloat(size.0), CGFloat(size.1), top: 59, bottom: 34)
            #expect(!phone.isBook)
            #expect(!phone.usesRail)
            #expect(phone.railReserve == 0)
            #expect(phone.bottomClearance(160) == 160)
            #expect(phone.topClearance == 0)
        }
    }

    @Test func theClosedDuoIsOnePageWithTheBarInItsColumn() {
        #expect(!duoClosed.isBook)
        #expect(duoClosed.usesRail == RafeStage.railOnClosedDuo)
        #expect(duoClosed.railSide == .trailing)
        #expect(duoClosed.railColumnWidth == 84)
        #expect(duoClosed.railReserve == 0)
    }

    @Test func theOpenDuoIsABookThatSplitsOnTheFold() {
        #expect(duoOpen.isBook)
        #expect(duoOpen.usesRail)
        #expect(duoOpen.firstPageWidth(besideRail: true) == 475.5)
        #expect(duoOpen.firstPageWidth(besideRail: false) == 475.5)
        #expect(duoOpen.railReserve == 0)
        // A sheet starts past the fold, with the system's margin on the edge.
        #expect(duoOpen.sheetPageWidth == 459.5)
        #expect(951 - 8 - (duoOpen.sheetPageWidth ?? 0) > 475.5)
        #expect(duoClosed.sheetPageWidth == nil)
        #expect(iPhone.sheetPageWidth == nil)
        #expect(duoOpen.isShort)
        #expect(duoClosed.isShort)
        #expect(!iPhone.isShort)
        #expect(!iPad13Portrait.isShort)
        // Tighter on the Duo's screens, in a sheet too, and nowhere else.
        #expect(duoOpen.insideSheet.sectionGap == 16)
        #expect(duoClosed.insideSheet.sectionGap == 16)
        #expect(iPhone.insideSheet.sectionGap == 24)
        #expect(stage(375, 667, top: 20).insideSheet.sectionGap == 16)
        #expect(iPad13Portrait.insideSheet.sectionGap == 24)
        #expect(iPad13Portrait.isVeryTall)
        #expect(!iPhone.isVeryTall)
        #expect(duoOpen.topClearance > 0)
    }

    @Test func theOpenDuoHeldUprightIsOnePage() {
        #expect(!duoUpright.isBook)
        #expect(!duoUpright.usesRail)
    }

    @Test func twoAppsSideBySideOnADuoAreOnePageEach() {
        let left = stage(475, 669, leading: 84)
        let right = stage(475, 669, trailing: 84)
        #expect(!left.isBook && !right.isBook)
        #expect(left.railSide == .leading)
        #expect(right.railSide == .trailing)
    }

    @Test func iPadIsABookWhereTwoPagesFit() {
        for pad in [iPad13Portrait, iPad11Portrait, iPad11Landscape, iPadMiniLandscape] {
            #expect(pad.isBook)
            #expect(pad.usesRail)
            #expect(pad.railReserve == RafeStage.ownRailWidth)
            let page = pad.firstPageWidth(besideRail: true) ?? 0
            #expect(page >= RafeStage.minimumPageWidth)
            #expect(page * 2 + RafeStage.ownRailWidth == pad.window.width)
        }
        #expect(!iPadMiniPortrait.isBook)
        #expect(!iPadMiniPortrait.usesRail)
    }

    @Test func aShortWindowNeverSplits() {
        #expect(!stage(1200, 420).isBook)
    }

    @Test func aSheetIsAlwaysOnePage() {
        let sheet = duoOpen.insideSheet
        #expect(!sheet.isBook)
        #expect(!sheet.usesRail)
        #expect(sheet.hasRoomForTwo)
        #expect(sheet.firstPageWidth(besideRail: false) == nil)
    }

    @Test func theOffSwitchPutsEveryoneOnOnePage() {
        var off = duoOpen
        off.allowsBook = false
        #expect(!off.isBook)
        #expect(!off.usesRail)
        #expect(!off.hasRoomForTwo)
    }

    @Test func theOffSwitchWearsOffByItself() throws {
        let defaults = try #require(UserDefaults(suiteName: "RafeStageTests.\(UUID().uuidString)"))
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(RafeStageSwitch.allowsBook(defaults: defaults, now: now))
        defaults.set(now.timeIntervalSince1970, forKey: RafeStageSwitch.key)
        #expect(!RafeStageSwitch.allowsBook(defaults: defaults, now: now.addingTimeInterval(3600)))
        #expect(RafeStageSwitch.allowsBook(defaults: defaults, now: now.addingTimeInterval(4 * 86_400)))
    }

    @Test func measuringAddsTheInsetsBackAndRounds() {
        let measured = RafeStage.measured(
            size: CGSize(width: 866.98, height: 634.6),
            insets: EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84.02),
            allowsBook: true
        )
        #expect(measured.window == CGSize(width: 951, height: 669))
        #expect(measured.insets.trailing == 84)
        #expect(measured.isBook)
    }

    @Test func theLeavesGrowOnlyWhenADuoOpens() {
        #expect(RafeUnfoldLeaves.plays(from: duoClosed, to: duoOpen))
        #expect(!RafeUnfoldLeaves.plays(from: RafeStage(), to: duoOpen))
        #expect(!RafeUnfoldLeaves.plays(from: duoOpen, to: duoClosed))
        #expect(!RafeUnfoldLeaves.plays(from: iPadMiniPortrait, to: iPadMiniLandscape))
    }

    /// The closed Insights card sits between the header and the dots on every
    /// page, with nothing behind the title and nothing cut off.
    @Test func theInsightsCardFitsEveryPage() {
        let pages: [(CGFloat, CGFloat, Bool)] = [
            (382, 644, true), (475.5, 635, true), (669, 835, false),
            (557, 790, true), (369, 1166, true), (468, 1332, true), (375, 647, false),
        ]
        for (width, height, bottomIsFree) in pages {
            let deck = DeckMetrics(canvas: CGSize(width: width, height: height), bottomIsFree: bottomIsFree)
            let drawn = deck.posterSize.height * deck.closedCardScale
            #expect(deck.cardCenter.y - drawn / 2 >= DeckMetrics.headerBottom - 1)
            #expect(deck.cardCenter.y + drawn / 2 <= height)
            #expect(deck.cardWidth <= width)
            #expect(deck.dotsTop < height)
            // Every one of these cards has to fit, so it stops under both of
            // the header's lines (the title and the sentence below it).
            #expect(deck.cardCenter.y - drawn / 2 >= DeckMetrics.headerClearance - 1)
        }
    }

    /// An ordinary iPhone keeps the card exactly where and as big as it was.
    @Test func theInsightsCardIsUnchangedOnAnOrdinaryPhone() {
        for (width, height) in [(402.0, 778.0), (390.0, 763.0), (430.0, 839.0), (375.0, 728.0)] {
            let deck = DeckMetrics(canvas: CGSize(width: width, height: height))
            #expect(deck.fit == 1)
            #expect(abs(deck.cardCenter.y - height * 0.4645) < 0.01)
        }
    }

    @Test func aWindowALittleWiderThanAPageIsFilledToItsEdges() {
        #expect(duoUpright.shellWidth == .infinity)
        #expect(duoOpen.shellWidth == .infinity)
        #expect(iPadMiniPortrait.shellWidth == .infinity)
        let bookOff = RafeStage(window: CGSize(width: 1032, height: 1376), allowsBook: false)
        #expect(bookOff.shellWidth == 600)
    }

    /// The start says the same phase as Home. It used to say luteal every day.
    @Test func theStartNamesTheRightPhase() {
        let data = RafeOnboardingData()
        for (day, name) in [(2, "Menstrual"), (9, "Follicular"), (15, "Mid-cycle"), (24, "Luteal")] {
            data.cycleStart = Calendar.current.date(byAdding: .day, value: 1 - day, to: .now)
            #expect(data.estimatedCycleDay == day)
            #expect(data.estimatedCyclePhaseName == name)
        }
        data.cycleStart = nil
        #expect(data.estimatedCyclePhaseName == nil)
    }

    /// With the keyboard up there is little room left. A page that asked for
    /// more was centered over it, and its title slid out at the top.
    @MainActor
    @Test func addMealNeverAsksForMoreThanTheRoomAboveTheKeyboard() {
        let keyboard = KeyboardMetrics.shared
        keyboard.height = 300
        defer { keyboard.height = 0 }
        let page = RafeSheetScaffold {
            Color.clear.frame(height: 100)
        } card: {
            Color.clear.frame(height: 400)
        } actions: {
            Color.clear.frame(height: 60)
        }
        let room = CGSize(width: 375, height: 360)
        let asked = UIHostingController(rootView: page).sizeThatFits(in: room)
        #expect(asked.height <= room.height + 0.5)
    }

    @Test func nothingIsAssumedBeforeTheFirstMeasurement() {
        let empty = RafeStage()
        #expect(!empty.isBook)
        #expect(!empty.usesRail)
        #expect(empty.sheetHeightLimit == nil)
        #expect(empty.topClearance == 0)
    }

    /// The petal starts beside Save and ends exactly on the plant.
    @Test func thePetalLandsOnThePlant() {
        let from = CGPoint(x: 535, y: 548), plant = CGPoint(x: 90, y: 260)
        #expect(RafePetalFlight.position(at: 0, from: from, to: plant) == from)
        #expect(RafePetalFlight.position(at: 1, from: from, to: plant) == plant)
        #expect(RafePetalFlight.position(at: 0.5, from: from, to: plant).y < from.y)
    }

    /// The day with a plate in it: the review wins over the answer card, and
    /// a saved plate is never counted twice.
    @MainActor
    @Test func theDayAnswersWhileAMealIsReviewed() {
        let glimpse = MealGlimpse()
        #expect(glimpse.totals == nil)

        var plate = MealDraft(source: .text)
        plate.calories = 400
        plate.proteinGrams = 20
        glimpse.show(plate, from: .answer)
        #expect(glimpse.totals?.calories == 400)

        plate.calories = 600
        glimpse.show(plate, from: .review)
        #expect(glimpse.totals?.calories == 600)
        glimpse.show(nil, from: .review)
        #expect(glimpse.totals?.calories == 400)

        glimpse.land()
        #expect(glimpse.totals == nil)
        #expect(glimpse.landings == 1)
        glimpse.land()
        #expect(glimpse.landings == 1)

        let day = HomeDayTotals(calories: 900, proteinGrams: 40)
        #expect(day.adding(HomeDayTotals(calories: 400, proteinGrams: 20)) == HomeDayTotals(calories: 1300, proteinGrams: 60))
    }
}
