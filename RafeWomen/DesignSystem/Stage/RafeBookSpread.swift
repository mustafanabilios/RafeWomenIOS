//
//  RafeBookSpread.swift
//  RafeWomen
//
//  Two pages side by side when there is room, one when there isn't.
//
//      RafeBookSpread {
//          ScrollView {
//              VStack {
//                  summary                        // the phone screen
//                  if !stage.isBook { details }   // still there on one page
//              }
//          }
//      } second: {
//          ScrollView { VStack { details } }
//      }
//
//  The first page is always the same view, so folding or unfolding in the
//  middle of something keeps her place, her scroll position and her typing.
//  Put the screen's background outside the spread, so it reaches every edge.
//

import SwiftUI

struct RafeBookSpread<First: View, Second: View>: View {
    @Environment(\.rafeStage) private var stage

    /// True for the three tabs, which share the width with the side bar.
    private let besideRail: Bool
    private let first: First
    private let second: Second

    init(
        besideRail: Bool = false,
        @ViewBuilder first: () -> First,
        @ViewBuilder second: () -> Second
    ) {
        self.besideRail = besideRail
        self.first = first()
        self.second = second()
    }

    var body: some View {
        HStack(spacing: 0) {
            first
                .frame(maxWidth: stage.isBook ? RafeStage.pageContentWidth : 600)
                .frame(maxWidth: .infinity)
                .frame(width: stage.firstPageWidth(besideRail: besideRail))
            if stage.isBook {
                second
                    .frame(maxWidth: RafeStage.pageContentWidth)
                    .frame(maxWidth: .infinity)
                    .modifier(RafeSecondPageArrival())
                    .transition(.opacity)
            }
        }
        .padding(.trailing, besideRail ? stage.railReserve : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The second page settles into place as the phone opens.
private struct RafeSecondPageArrival: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

    func body(content: Content) -> some View {
        content
            .opacity(arrived ? 1 : 0)
            .offset(y: arrived || reduceMotion ? 0 : 14)
            .onAppear {
                withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .smooth(duration: 0.55).delay(0.08)) {
                    arrived = true
                }
            }
    }
}

// MARK: - Something that opens over the second page

/// Water and her history cover the whole phone. With two pages they cover
/// the second one and leave her day in view. The view stays the same view
/// when the phone folds, so nothing she was doing is lost.
private struct RafeSecondPagePlacement: ViewModifier {
    @Environment(\.rafeStage) private var stage
    let besideRail: Bool

    func body(content: Content) -> some View {
        content
            .background {
                if stage.isBook, besideRail { Color.rafeLinen.rafeUnderTheRail() }
            }
            .padding(.leading, stage.firstPageWidth(besideRail: besideRail) ?? 0)
            .padding(.trailing, stage.isBook && besideRail ? stage.railReserve : 0)
    }
}

/// The paper of a second page: it reaches the top, the bottom and the far
/// edge, behind the side bar, so the page never ends in a line beside it.
private struct RafeUnderTheRail: ViewModifier {
    @Environment(\.rafeStage) private var stage

    func body(content: Content) -> some View {
        content
            .padding(.trailing, -stage.railReserve)
            .ignoresSafeArea(edges: [.vertical, .trailing])
    }
}

/// The outside of a full-screen page that knows how to be a book: the whole
/// width with two pages, the centred column with one. A page that doesn't
/// know keeps `rafeCenteredContent()` and simply stays in the middle.
private struct RafeBookContent: ViewModifier {
    @Environment(\.rafeStage) private var stage

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: stage.isBook ? .infinity : 600)
            .frame(maxWidth: .infinity)
    }
}

extension View {
    func rafeUnderTheRail() -> some View {
        modifier(RafeUnderTheRail())
    }

    func rafeBookContent() -> some View {
        modifier(RafeBookContent())
    }

    func rafeOverSecondPage(besideRail: Bool = true) -> some View {
        modifier(RafeSecondPagePlacement(besideRail: besideRail))
    }
}

// MARK: - The shell's bars

/// Gives the shell its width and its bar: today's centred column with the
/// bar across the bottom, or the whole width with the bar down the side.
struct RafeShellBars<Bar: View>: ViewModifier {
    @Environment(\.rafeStage) private var stage
    private let bar: (Axis) -> Bar

    init(@ViewBuilder bar: @escaping (Axis) -> Bar) {
        self.bar = bar
    }

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !stage.usesRail {
                    bar(.horizontal)
                        .frame(maxWidth: 600)
                        .padding(.bottom, 6)
                }
            }
            .frame(maxWidth: stage.shellWidth)
            .frame(maxWidth: .infinity)
            .overlay {
                if stage.usesRail {
                    RafeRailColumn { bar(.vertical) }
                }
            }
            .overlay { RafeUnfoldLeaves() }
            .overlay { RafePetalFlight() }
    }
}

/// Puts the side bar in the iPhone Duo's own column, below the status bar
/// and camera and within reach of the thumb, or at the edge of an iPad.
struct RafeRailColumn<Bar: View>: View {
    @Environment(\.rafeStage) private var stage
    private let bar: Bar

    init(@ViewBuilder bar: () -> Bar) {
        self.bar = bar()
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: stage.railTopClearance)
            bar
            if stage.systemColumn == nil {
                Spacer(minLength: 24)
            } else {
                Color.clear
                    .frame(width: 1, height: max(stage.insets.bottom, 20))
                    .accessibilityHidden(true)
            }
        }
        .frame(width: stage.railColumnWidth)
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity,
            alignment: stage.railSide == .trailing ? .trailing : .leading
        )
        .ignoresSafeArea(.container, edges: [.horizontal, .bottom])
    }
}
