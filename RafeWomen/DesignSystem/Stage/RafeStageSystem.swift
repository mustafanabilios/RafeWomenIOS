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
///  - With two pages, the sheet asks for the trailing side, so the page she
///    was on stays in view beside it. The system may still choose another
///    place (iPad often centres it), so no screen may rely on where it lands.
///  - Inside the sheet the stage is always one page.
private struct RafeSheetSide: ViewModifier {
    @Environment(\.rafeStage) private var stage

    func body(content: Content) -> some View {
        if #available(iOS 27.0, *) {
            content
                .environment(\.rafeStage, stage.insideSheet)
                .presentationPlacement(stage.hasRoomForTwo ? .trailing : .automatic)
        } else {
            content
                .environment(\.rafeStage, stage.insideSheet)
        }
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
