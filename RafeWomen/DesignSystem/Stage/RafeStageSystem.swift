//
//  RafeStageSystem.swift
//  RafeWomen
//
//  Every system call that only exists on iOS 27 or later lives in this one
//  file, behind an availability check. If a new Xcode changes one of them,
//  this is the only place to look.
//

import SwiftUI

/// Tells a sheet about the room it opens in.
///
///  - With two pages, the sheet asks for the trailing side and for the width
///    of that page. Left alone it is about 560 points wide and lies across
///    the fold. The system may still choose another place, so no screen may
///    rely on where it lands.
///  - Inside the sheet the stage is always one page.
///  - A heavy sheet can open before SwiftUI has passed its width on, and
///    then lies across the fold at 653 points. Seen on the plans page, the
///    first time it opens after installing: the controller had been told
///    nothing at all. Telling SwiftUI again changes nothing, so the sheet
///    watches its own width and tells the controller itself.
private struct RafeSheetSide: ViewModifier {
    @Environment(\.rafeStage) private var stage
    @State private var width: CGFloat = 0
    @State private var askedAgain = 0

    private var isTooWide: Bool {
        guard let page = stage.sheetPageWidth else { return false }
        return width > page + 24
    }

    func body(content: Content) -> some View {
        if #available(iOS 27.0, *) {
            content
                .environment(\.rafeStage, stage.insideSheet)
                .presentationPlacement(stage.hasRoomForTwo ? .trailing : .automatic)
                .presentationSizing(RafePageSizing(
                    width: stage.sheetPageWidth,
                    tallest: stage.window.height,
                    fillsHeight: stage.systemColumn != nil
                ))
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing
                } action: { width = $0 }
                .background {
                    RafeSheetWidthKeeper(
                        size: CGSize(width: stage.sheetPageWidth ?? 0, height: stage.window.height),
                        attempt: askedAgain
                    )
                    .accessibilityHidden(true)
                }
                .task(id: isTooWide ? askedAgain : -1) {
                    guard isTooWide, askedAgain < 4 else { return }
                    // Longer than the sheet takes to settle.
                    try? await Task.sleep(for: .milliseconds(300))
                    guard !Task.isCancelled, isTooWide else { return }
                    askedAgain += 1
                }
                #if DEBUG
                .onChange(of: [width, CGFloat(askedAgain)], initial: true) {
                    RafeRehearsal.sheet = (Int(width), askedAgain, isTooWide)
                }
                #endif
        } else {
            content
                .environment(\.rafeStage, stage.insideSheet)
        }
    }
}

/// Gives the sheet around it the width of its page, once per attempt.
private struct RafeSheetWidthKeeper: UIViewRepresentable {
    let size: CGSize
    let attempt: Int

    final class Memory { var attempt = 0 }

    func makeCoordinator() -> Memory { Memory() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        guard attempt > context.coordinator.attempt, size.width > 0 else { return }
        context.coordinator.attempt = attempt
        let size = size
        // Not in the middle of SwiftUI's own update.
        DispatchQueue.main.async { Self.keep(size, around: view) }
    }

    private static func keep(_ size: CGSize, around view: UIView) {
        var next: UIResponder? = view
        while let responder = next, !(responder is UIViewController) { next = responder.next }
        guard var controller = next as? UIViewController else { return }
        while let parent = controller.parent { controller = parent }
        guard let sheet = controller.sheetPresentationController else { return }
        #if DEBUG
        RafeRehearsal.sheetTrouble.append(
            "wanted \(Int(controller.preferredContentSize.width))x\(Int(controller.preferredContentSize.height))"
                + " follows \(sheet.widthFollowsPreferredContentSizeWhenEdgeAttached)"
                + " was \(Int(controller.view.bounds.width))"
        )
        #endif
        sheet.animateChanges {
            sheet.widthFollowsPreferredContentSizeWhenEdgeAttached = true
            controller.preferredContentSize = size
        }
    }
}

/// As wide as one page.
///
/// The height must be said too. Without one, a full-height sheet shrinks to
/// its smallest content: Add meal came out as a title and a button. On an
/// iPhone Duo it is the whole screen, and a sheet with a detent still stops
/// at it. On an iPad it is the system's usual form.
private struct RafePageSizing: PresentationSizing {
    /// Nil leaves the size alone, on every one-page window.
    let width: CGFloat?
    let tallest: CGFloat
    let fillsHeight: Bool

    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        let automatic: AutomaticPresentationSizing = .automatic
        var size = automatic.proposedSize(for: root, context: context)
        guard let width else { return size }
        size.width = width
        size.height = fillsHeight ? tallest : (size.height ?? min(tallest * 0.8, 840))
        return size
    }
}

/// On an open iPhone Duo the sheet covers one page only. The other one stays
/// bright instead of dimming, because it has something to say.
private struct RafePageInView: ViewModifier {
    @Environment(\.rafeStage) private var stage

    func body(content: Content) -> some View {
        content.presentationBackgroundInteraction(
            stage.hasRoomForTwo && stage.systemColumn != nil ? .enabled : .automatic
        )
    }
}

extension View {
    /// For a sheet whose page behind it keeps answering (Add meal and Home).
    func rafeKeepsPageInView() -> some View {
        modifier(RafePageInView())
    }

    /// Every sheet in the app goes through here or through `rafeSheet`,
    /// never through SwiftUI's own `sheet`, so all of them open in the right
    /// place on an iPhone Duo and on iPad.
    func rafePageSheet<SheetContent: View>(
        isPresented: Binding<Bool>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> SheetContent
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content().modifier(RafeSheetSide())
        }
    }

    /// The item-driven version.
    func rafePageSheet<Item: Identifiable, SheetContent: View>(
        item: Binding<Item?>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> SheetContent
    ) -> some View {
        sheet(item: item, onDismiss: onDismiss) { value in
            content(value).modifier(RafeSheetSide())
        }
    }
}
