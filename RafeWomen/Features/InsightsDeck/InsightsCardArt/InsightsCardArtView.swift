//
//  InsightsCardArtView.swift
//  RafeWomen
//
//  Draws one poster. Every card is the same shape: a fixed canvas, the
//  static ground rasterised once with drawingGroup, and one small
//  AmbientClock leaf for the few moving things. The deck passes the two
//  parallax offsets and, for the Garden, the real bloom colours; the art
//  never reads theme or state itself.
//

import SwiftUI

struct InsightsCardArtView: View {
    let card: InsightsCardID
    let isActive: Bool
    let backOffset: CGFloat
    let frontOffset: CGFloat
    /// Garden only: one flower per tended day, in her own bloom colours.
    var gardenTendedDays: Int = 7
    var gardenColours: [Color] = []
    /// Garden only: today's visitor, if one came.
    var gardenVisitor: GardenVisitor?
    /// Macros only: the three orbs, protein / carbs / fat.
    var macroOrbScales: [Double] = [1, 1, 1]
    /// Weight only: real, bounded points from WeightStore.
    var weightTrendPoints: [WeightRecord] = []
    /// Rhythm only: the active life stage and its engine-backed markers.
    var rhythmArtStyle: RhythmCardArtStyle = .normal

    var body: some View {
        switch card {
        case .summary:
            SummaryCardArt(isActive: isActive, backOffset: backOffset, frontOffset: frontOffset)
        case .garden:
            GardenCardArt(
                isActive: isActive,
                backOffset: backOffset,
                frontOffset: frontOffset,
                tendedDays: gardenTendedDays,
                colours: gardenColours,
                visitor: gardenVisitor
            )
        case .macros:
            MacrosCardArt(
                isActive: isActive,
                backOffset: backOffset,
                frontOffset: frontOffset,
                orbScales: macroOrbScales
            )
        case .weight:
            WeightCardArt(
                isActive: isActive,
                backOffset: backOffset,
                frontOffset: frontOffset,
                trendPoints: weightTrendPoints
            )
        case .rhythm:
            RhythmCardArt(
                isActive: isActive,
                backOffset: backOffset,
                frontOffset: frontOffset,
                style: rhythmArtStyle
            )
        }
    }
}
