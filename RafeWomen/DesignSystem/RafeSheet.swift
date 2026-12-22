//
//  RafeSheet.swift
//  RafeWomen
//
//  THE RAFE POPUP RULE
//  -------------------
//  Every popup, modal, prompt, permission explainer, info card, error
//  message and celebration in Rafe is a BOTTOM SHEET built from this file:
//
//  • present it with `.rafeSheet(isPresented:…)` or `.rafeSheet(item:…)`
//  • lay it out with `RafeSheetCard` (grabber, optional icon, optional
//    eyebrow, title, body slot, primary + optional secondary button), or
//    with `RafeSheetChrome` when the layout is fully custom.
//
//  NOT allowed for new UI: a centered card over a dimmed scrim (ZStack +
//  scrim + card in the middle), a `.fullScreenCover` used to show a card,
//  and `.alert` for anything that is not a system-destructive confirmation.
//  The only exceptions are full-screen flows (onboarding, paywall,
//  ceremonies/stories), tiny auto-dismissing toasts, loading HUDs and
//  `.confirmationDialog` for destructive confirmations.
//
//  The look is the reference "Daily target" sheet (`ClinicianSheet` in
//  You/YouSheets.swift, laid out by `SheetGrammar`): a 44×5 `rafeTrack`
//  grabber, a 26 pt SF Symbol mark, a serif italic title, the `rafeSurf`
//  surface and a capsule `rafeBrand` primary button. Only theme tokens are
//  used, so light, dark and every Rafe theme work without extra code.
//
//  Performance: no timers, no continuous rendering, no implicit
//  `.animation` here. The only motion is the system sheet presentation.
//

import SwiftUI
import UIKit

// MARK: - Metrics (taken from SheetGrammar, the reference)

enum RafeSheetMetrics {
    static let grabberWidth: CGFloat = 44
    static let grabberHeight: CGFloat = 5
    static let grabberTop: CGFloat = 12
    static let markHeight: CGFloat = 56
    static let markTop: CGFloat = 10
    static let surfaceRadius: CGFloat = 32
    static let titleHorizontal: CGFloat = 24
    static let bodyHorizontal: CGFloat = 22
    static let bodyTop: CGFloat = 14
    static let bottom: CGFloat = 26
}

// MARK: - Pieces shared with SheetGrammar

/// The short handle at the top of every Rafe sheet.
struct RafeSheetGrabber: View {
    var body: some View {
        Capsule()
            .fill(Color.rafeTrack)
            .frame(width: RafeSheetMetrics.grabberWidth, height: RafeSheetMetrics.grabberHeight)
            .padding(.top, RafeSheetMetrics.grabberTop)
            .accessibilityHidden(true)
    }
}

/// The serif italic question/title used by every Rafe sheet.
struct RafeSheetTitle: View {
    let text: Text

    init(_ text: Text) { self.text = text }
    init(verbatim string: String) { self.text = Text(verbatim: string) }

    var body: some View {
        text
            .font(.themeSerif(size: 19, weight: .semibold).italic())
            .foregroundStyle(Color.rafeStroke)
            .multilineTextAlignment(.center)
            .padding(.horizontal, RafeSheetMetrics.titleHorizontal)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The 26 pt symbol mark of the reference sheet (the stethoscope).
struct RafeSheetSymbol: View {
    let systemName: String
    var tint: Color = .rafeBrand

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 26, weight: .semibold))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .frame(height: RafeSheetMetrics.markHeight)
            .accessibilityHidden(true)
    }
}

/// Supporting copy under the title.
struct RafeSheetMessage: View {
    let text: Text

    init(_ text: Text) { self.text = text }

    var body: some View {
        text
            .font(.themeSans(size: 13.5, weight: .medium))
            .foregroundStyle(Color.rafeSub)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }
}

extension View {
    /// The sheet surface: the same rounded `rafeSurf` fill SheetGrammar draws.
    func rafeSheetSurface() -> some View {
        background(
            RoundedRectangle(cornerRadius: RafeSheetMetrics.surfaceRadius, style: .continuous)
                .fill(Color.rafeSurf)
        )
    }
}

// MARK: - Buttons (the reference "Honor it" / "Tear it" capsules)

struct RafeSheetPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.themeSans(size: 14, weight: .semibold))
            .foregroundStyle(Color.rafeOnBrand)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.rafeBrand))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct RafeSheetSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.themeSans(size: 14, weight: .semibold))
            .foregroundStyle(configuration.role == .destructive ? Color.rafeBerry : Color.rafeStroke)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.rafeOat))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

// MARK: - Close button (only for sheets that already had an X)

struct RafeSheetCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.rafeSub)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.rafeOat))
                .contentShape(Circle())
        }
        .buttonStyle(.rafePress)
        .frame(minWidth: 44, minHeight: 44)
        .accessibilityLabel(Text("Close"))
    }
}

// MARK: - Chrome (grabber + surface, for fully custom layouts)

struct RafeSheetChrome<Content: View>: View {
    private let showsGrabber: Bool
    private let content: Content

    init(showsGrabber: Bool = true, @ViewBuilder content: () -> Content) {
        self.showsGrabber = showsGrabber
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            if showsGrabber { RafeSheetGrabber() }
            content
                .padding(.top, RafeSheetMetrics.bodyTop)
                .padding(.horizontal, RafeSheetMetrics.bodyHorizontal)
        }
        .padding(.bottom, RafeSheetMetrics.bottom)
        .frame(maxWidth: .infinity)
        .rafeSheetSurface()
    }
}

// MARK: - Card scaffold

/// The standard Rafe sheet layout. Use it for every new popup.
/// `content` is required; `icon`, `eyebrow`, `onClose` and `actions` are
/// optional. Pass `icon:` inside the parentheses, then the body as the
/// trailing closure, then `actions:`.
///
///     .rafeSheet(isPresented: $show) {
///         RafeSheetCard(title: Text("…"), icon: { RafeSheetSymbol(systemName: "bell") }) {
///             RafeSheetMessage(Text("…"))
///         } actions: {
///             Button("Allow") { … }.buttonStyle(RafeSheetPrimaryButtonStyle())
///             Button("Not now") { … }.buttonStyle(RafeSheetSecondaryButtonStyle())
///         }
///     }
struct RafeSheetCard<Icon: View, Content: View, Actions: View>: View {
    private let eyebrow: Text?
    private let title: Text
    private let onClose: (() -> Void)?
    private let icon: Icon
    private let content: Content
    private let actions: Actions

    init(
        eyebrow: Text? = nil,
        title: Text,
        onClose: (() -> Void)? = nil,
        @ViewBuilder icon: () -> Icon = { EmptyView() },
        @ViewBuilder content: () -> Content,
        @ViewBuilder actions: () -> Actions = { EmptyView() }
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.onClose = onClose
        self.icon = icon()
        self.content = content()
        self.actions = actions()
    }

    var body: some View {
        VStack(spacing: 0) {
            RafeSheetGrabber()
            if Icon.self != EmptyView.self {
                icon.padding(.top, RafeSheetMetrics.markTop)
            }
            if let eyebrow {
                eyebrow
                    .font(.themeSans(.caption, weight: .semibold))
                    .tracking(2.2)
                    .textCase(.uppercase)
                    .foregroundStyle(Color.rafeBrand)
                    .padding(.top, 14)
            }
            RafeSheetTitle(title)
                .padding(.top, Icon.self == EmptyView.self && eyebrow == nil ? 18 : 4)
            if Content.self != EmptyView.self {
                content
                    .padding(.top, RafeSheetMetrics.bodyTop)
                    .padding(.horizontal, RafeSheetMetrics.bodyHorizontal)
            }
            if Actions.self != EmptyView.self {
                VStack(spacing: 8) { actions }
                    .padding(.top, 18)
                    .padding(.horizontal, RafeSheetMetrics.bodyHorizontal)
            }
        }
        .padding(.bottom, RafeSheetMetrics.bottom)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topTrailing) {
            if let onClose {
                RafeSheetCloseButton(action: onClose)
                    .padding(.top, 8)
                    .padding(.trailing, 10)
            }
        }
        .rafeSheetSurface()
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Presentation

/// Sizes the sheet to its content (like CardEditor), scrolls when the
/// content is taller than the screen (large Dynamic Type), and applies the
/// shared presentation chrome.
private struct RafeSheetPresentation: ViewModifier {
    let allowsSwipeDismiss: Bool
    @State private var contentHeight: CGFloat = 0
    @State private var bottomInset: CGFloat = 0

    func body(content: Content) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    guard height > 1 else { return }
                    contentHeight = height
                }
        }
        .scrollBounceBehavior(.basedOnSize)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
        .rafeCenteredContent()
        .presentationDetents([detent])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Color.rafeSurf)
        .interactiveDismissDisabled(!allowsSwipeDismiss)
    }

    private var detent: PresentationDetent {
        guard contentHeight > 0 else { return .medium }
        let needed = contentHeight + bottomInset
        return needed > Self.windowHeight * 0.9 ? .large : .height(needed)
    }

    private static var windowHeight: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.screen.bounds.height ?? .greatestFiniteMagnitude
    }
}

extension View {
    /// Presents `content` as a Rafe bottom sheet. `onDismiss` runs after the
    /// sheet has fully gone, so chained presentations go there.
    func rafeSheet<SheetContent: View>(
        isPresented: Binding<Bool>,
        allowsSwipeDismiss: Bool = true,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> SheetContent
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content().modifier(RafeSheetPresentation(allowsSwipeDismiss: allowsSwipeDismiss))
        }
    }

    /// Item-driven variant; the last item stays on screen while the sheet
    /// slides away.
    func rafeSheet<Item: Identifiable, SheetContent: View>(
        item: Binding<Item?>,
        allowsSwipeDismiss: Bool = true,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> SheetContent
    ) -> some View {
        sheet(item: item, onDismiss: onDismiss) { value in
            content(value).modifier(RafeSheetPresentation(allowsSwipeDismiss: allowsSwipeDismiss))
        }
    }
}
