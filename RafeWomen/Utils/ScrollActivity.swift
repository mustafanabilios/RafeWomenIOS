//
//  ScrollActivity.swift
//  RafeWomen
//
//  Tells decorative motion that the screen under it is being scrolled, so
//  it can hold still for that moment and give every frame to the scroll,
//  the way Apple's own apps do. Nothing changes how anything looks at rest.
//

import SwiftUI

private struct RafeIsScrollingKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var rafeIsScrolling: Bool {
        get { self[RafeIsScrollingKey.self] }
        set { self[RafeIsScrollingKey.self] = newValue }
    }
}

private struct ReportsScrollActivity: ViewModifier {
    @State private var isScrolling = false

    func body(content: Content) -> some View {
        content
            .environment(\.rafeIsScrolling, isScrolling)
            .onScrollPhaseChange { _, phase in
                if phase.isScrolling != isScrolling { isScrolling = phase.isScrolling }
                HitchMeter.shared.isScrolling = phase.isScrolling
            }
    }
}

extension View {
    /// Put on a ScrollView: its content learns when it is moving.
    func reportsScrollActivity() -> some View {
        modifier(ReportsScrollActivity())
    }
}
