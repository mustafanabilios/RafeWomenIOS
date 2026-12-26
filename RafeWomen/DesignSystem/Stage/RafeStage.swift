//
//  RafeStage.swift
//  RafeWomen
//
//  The room Rafe has on screen right now. One value, measured once at the
//  root, that every screen reads instead of asking which device it is on.
//
//  Two shapes only:
//   - One page: every iPhone, a closed iPhone Duo, an open Duo held
//     upright, an iPad mini held upright, a narrow iPad window.
//   - A book (two pages side by side): an open Duo, an 11 or 13 inch iPad,
//     an iPad mini on its side.
//
//  The rule for screens is in AGENTS.md. In short: the first page is the
//  phone screen. The second page is what she would have had to scroll or
//  tap for. Nothing exists only on the second page.
//

import SwiftUI

struct RafeStage: Equatable, Sendable {

    /// The whole window, edge to edge. Zero until the root has measured it.
    var window: CGSize = .zero
    /// The window's own safe area. Never the keyboard.
    var insets = EdgeInsets()
    /// Off when the book layout has been switched off remotely.
    var allowsBook = true
    /// Inside a sheet, where the window's width says nothing about the
    /// sheet's own. A sheet is always one page.
    var isInsideSheet = false

    // MARK: The numbers

    /// The narrowest a page may be before two of them stop being readable.
    static let minimumPageWidth: CGFloat = 340
    /// A short window keeps one page, whatever its width.
    static let minimumBookHeight: CGFloat = 480
    /// iPhone Duo keeps a column of about 84 points on one side for the
    /// status bar and camera. A side inset this wide is that column.
    static let systemColumnMinimum: CGFloat = 60
    /// The room Rafe keeps for its own side bar where the system keeps none.
    static let ownRailWidth: CGFloat = 96
    /// The status bar and camera sit at the top of the Duo's column.
    static let systemColumnTop: CGFloat = 152
    /// Text never runs wider than this inside a page.
    static let pageContentWidth: CGFloat = 560
    /// The closed Duo keeps the same side column as the open one, so the
    /// tabs and the + button stay under the same thumb when it unfolds.
    /// False puts the bottom bar back on the closed Duo.
    static let railOnClosedDuo = true

    enum Side: Equatable, Sendable {
        case leading, trailing
    }

    // MARK: What it means

    /// The side the system keeps for its status bar and camera, if any.
    var systemColumn: Side? {
        if insets.trailing >= Self.systemColumnMinimum { return .trailing }
        if insets.leading >= Self.systemColumnMinimum { return .leading }
        return nil
    }

    /// Two pages side by side.
    var isBook: Bool { hasRoomForTwo && !isInsideSheet }

    /// The window has room for two pages, even if this view is in a sheet.
    var hasRoomForTwo: Bool {
        guard allowsBook, window.height >= Self.minimumBookHeight else { return false }
        let rail = systemColumn == nil ? Self.ownRailWidth : 0
        let usable = window.width - insets.leading - insets.trailing - rail
        return usable / 2 >= Self.minimumPageWidth
    }

    /// Tabs and + on the side. Otherwise they are the bottom bar.
    var usesRail: Bool {
        guard allowsBook, !isInsideSheet else { return false }
        return isBook || (systemColumn != nil && Self.railOnClosedDuo)
    }

    var railSide: Side { systemColumn ?? .trailing }

    /// How wide the side bar's column is, measured from the window's edge.
    var railColumnWidth: CGFloat {
        switch systemColumn {
        case .trailing?: return insets.trailing
        case .leading?: return insets.leading
        case nil: return Self.ownRailWidth
        }
    }

    /// The room pages inside the shell give up for the side bar. The Duo's
    /// column is already outside the safe area, so there it is nothing.
    var railReserve: CGFloat {
        usesRail && systemColumn == nil ? Self.ownRailWidth : 0
    }

    /// How wide the shell may be. A window only a little wider than one page
    /// (an open Duo or an iPad mini held upright) is filled to its edges: the
    /// words keep their 600 points, the sky behind them does not stop short.
    var shellWidth: CGFloat { isBook || window.width < 800 ? .infinity : 600 }

    /// Keeps the side bar below the Duo's status bar and camera.
    var railTopClearance: CGFloat {
        systemColumn == nil ? 24 : Self.systemColumnTop
    }

    /// How wide the first page is, measured from the safe area's edge. On
    /// the Duo it ends at the fold, the middle of the window, so nothing
    /// ever crosses it. Elsewhere the two pages are equal. Nil on one page.
    ///
    /// - Parameter besideRail: true for the three tabs, which share the
    ///   width with Rafe's side bar; false for anything that covers it.
    func firstPageWidth(besideRail: Bool) -> CGFloat? {
        guard isBook else { return nil }
        if systemColumn != nil { return window.width / 2 - insets.leading }
        let rail = besideRail ? railReserve : 0
        return (window.width - insets.leading - insets.trailing - rail) / 2
    }

    /// How wide a sheet is when it takes the second page: from the fold to
    /// the window's edge, side bar included, less the system's margins.
    /// Nil on one page, where a sheet keeps the width it always had.
    var sheetPageWidth: CGFloat? {
        guard hasRoomForTwo else { return nil }
        var page = self
        page.isInsideSheet = false
        guard let first = page.firstPageWidth(besideRail: true) else { return nil }
        return min(window.width - insets.leading - first - 16, 620)
    }

    /// The space a scrolling page leaves under its last card: enough to
    /// clear the floating bottom bar, or a small margin beside the side bar.
    func bottomClearance(_ underBar: CGFloat) -> CGFloat {
        usesRail ? min(underBar, 40) : underBar
    }

    /// The Duo has no inset at the top of either screen, so a page there adds
    /// the few points of air a phone gets from its status bar.
    var topClearance: CGFloat {
        window.width > 0 && insets.top < 20 ? 16 : 0
    }

    /// The tallest a sheet's card may be before it opens as a full sheet.
    /// Nil before the first measurement.
    var sheetHeightLimit: CGFloat? {
        window.height > 0 ? window.height * 0.9 : nil
    }

    /// Half a screen, as tall as it is on an iPhone. Half of the Duo's short
    /// screen would cut the sheet's buttons off, so there it is given the
    /// same points instead of the same share.
    var halfSheet: PresentationDetent {
        guard isShort else { return .medium }
        return .height(min(Self.halfSheetHeight, window.height * 0.86))
    }
    static let shortWindow: CGFloat = 760

    /// The Duo's two screens, held like a phone or a book, and the iPhone SE.
    /// Pages that must be answered draw a little tighter here, so the
    /// question is never below the bottom edge.
    var isShort: Bool { window.height > 0 && window.height < Self.shortWindow }

    /// The space between the sections of a long page: a little less on the
    /// Duo's two short screens, so the answer she came for (the total under
    /// her foods) is not cut in half by the bottom edge. Every other screen
    /// keeps the usual space.
    var sectionGap: CGFloat { isShort && systemColumn != nil ? RafeSpacing.m : RafeSpacing.l }

    /// Taller than any iPhone: an iPad. A question and its button stay
    /// together in the middle instead of at two ends of the screen.
    var isVeryTall: Bool { window.height > 1000 }
    static let halfSheetHeight: CGFloat = 440

    /// The same room, seen from inside a sheet: always one page, no side bar.
    var insideSheet: RafeStage {
        var copy = self
        copy.isInsideSheet = true
        return copy
    }

    /// Rounded, so a hair of layout noise never redraws the app.
    static func measured(size: CGSize, insets: EdgeInsets, allowsBook: Bool) -> RafeStage {
        RafeStage(
            window: CGSize(
                width: (size.width + insets.leading + insets.trailing).rounded(),
                height: (size.height + insets.top + insets.bottom).rounded()
            ),
            insets: EdgeInsets(
                top: insets.top.rounded(),
                leading: insets.leading.rounded(),
                bottom: insets.bottom.rounded(),
                trailing: insets.trailing.rounded()
            ),
            allowsBook: allowsBook
        )
    }
}

// MARK: - The off switch

/// If a new system version ever breaks the two-page layout, turning on this
/// PostHog flag puts everyone on one page from their next opening, with no
/// App Store update. It wears off by itself a few days after the flag is
/// turned off, so nobody can get stuck on it.
enum RafeStageSwitch {
    static let flag = "book-layout-off"
    static let key = "rafe.stage.bookOffSeen"
    static let lasts: TimeInterval = 3 * 24 * 60 * 60

    static func allowsBook(defaults: UserDefaults = .standard, now: Date = .now) -> Bool {
        let seen = defaults.double(forKey: key)
        guard seen > 0 else { return true }
        return now.timeIntervalSince1970 - seen > lasts
    }

    /// Notes the flag once it has had time to arrive, for the next opening.
    @MainActor
    static func refresh() async {
        try? await Task.sleep(for: .seconds(8))
        guard !Task.isCancelled, let isOff = RafeAnalytics.switchValue(flag) else { return }
        UserDefaults.standard.set(isOff ? Date.now.timeIntervalSince1970 : 0, forKey: key)
    }
}

// MARK: - Environment

private struct RafeStageKey: EnvironmentKey {
    static let defaultValue = RafeStage()
}

extension EnvironmentValues {
    /// The room on screen: one page or a book, and where the side bar goes.
    var rafeStage: RafeStage {
        get { self[RafeStageKey.self] }
        set { self[RafeStageKey.self] = newValue }
    }
}

/// Measures the window and hands it to everything inside, sheets included.
private struct RafeStageRoot: ViewModifier {
    @State private var stage = RafeStage()
    /// Fixed for the run, so the layout never flips under her.
    @State private var allowsBook = RafeStageSwitch.allowsBook()

    func body(content: Content) -> some View {
        let allowsBook = self.allowsBook
        ZStack {
            // Beside the content, not behind it: a background would take the
            // size of a page that is too tall, and the room is the window.
            Color.clear
                .onGeometryChange(for: RafeStage.self) { proxy in
                    RafeStage.measured(
                        size: proxy.size,
                        insets: proxy.safeAreaInsets,
                        allowsBook: allowsBook
                    )
                } action: { next in
                    if next != stage { stage = next }
                }
                .ignoresSafeArea(.keyboard)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            content
                .environment(\.rafeStage, stage)
        }
        .task { await RafeStageSwitch.refresh() }
    }
}

extension View {
    /// Once, on the outside of the app's root view.
    func rafeStageRoot() -> some View {
        modifier(RafeStageRoot())
    }
}

/// A sheet that opens at half height.
private struct RafeHalfSheet: ViewModifier {
    @Environment(\.rafeStage) private var stage
    let canGrow: Bool

    func body(content: Content) -> some View {
        content.presentationDetents(canGrow ? [stage.halfSheet, .large] : [stage.halfSheet])
    }
}

extension View {
    /// Use this and not `.medium`, which is half of whatever screen it is on.
    func rafeHalfSheet(canGrow: Bool = false) -> some View {
        modifier(RafeHalfSheet(canGrow: canGrow))
    }
}
