//
//  HomeWinterSky.swift
//  RafeWomen
//
//  The top of Home in winter: a touch cooler light behind the greeting, and
//  the first snow of the day. It sits behind the content, so the greeting,
//  the stage pill and the day tabs always draw over it, untouched. The snow
//  falls once a day for about three seconds, then rests there all day.
//

import SwiftUI

struct HomeWinterSky: View {
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(WinterTouch.homeSnowDayKey) private var lastSnowDay: Double = 0
    @State private var play = false

    private static let flakes = SnowField.flakes(count: 40, seed: 11, yRange: 0.10...0.90)

    private var frost: Color {
        colorScheme == .dark
            ? Color(red: 0.62, green: 0.74, blue: 0.80).opacity(0.10)
            : Color(red: 0.80, green: 0.88, blue: 0.92).opacity(0.55)
    }

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [frost, frost.opacity(0)], startPoint: .top, endPoint: .bottom)
            SnowfallLayer(
                flakes: Self.flakes,
                play: play,
                shadowed: colorScheme == .light,
                fallDistance: 0.18
            )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            let today = WinterTouch.dayStamp()
            guard lastSnowDay != today else { return }
            lastSnowDay = today
            play = true
        }
    }
}

#Preview("Home winter sky") {
    HomeWinterSky()
        .frame(height: 250)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color(red: 0.95, green: 0.93, blue: 0.90))
        .ignoresSafeArea()
}
