import SwiftUI

/// The Meadow motion language. Ambient = felt, not seen.
enum MeadowMotion {
    // Ambient
    static let breezeAmplitude: Double = 1.8          // degrees
    static let breezePeriod: Double = 5.5             // seconds
    static let breatheScale: CGFloat = 1.02
    static let breathePeriod: Double = 5.2
    static let gustInterval: ClosedRange<Double> = 9...14
    static let gustDelayPerIndex: Double = 0.06       // wave travels by ring angle
    static let glintCheckEvery: Double = 3.0
    static let tidePulsePeriod: Double = 5.0
    static let duskDelay: Double = 9.0
    static let fireflyDelay: Double = 2.0
    static let parallaxFactor: CGFloat = 0.06
    static let butterflyFlight: Double = 2.2
    static let butterflyRest: Double = 2.4
    static let butterflyDeparture: Double = 1.6
    static let butterflyWingBeat: Double = 0.25
    static let breezeAnimation = Animation.easeInOut(duration: breezePeriod / 2)
    static let breatheAnimation = Animation.easeInOut(duration: breathePeriod / 2)
    static let tideAnimation = Animation.easeInOut(duration: tidePulsePeriod / 2)
    static let butterflyFlightAnimation = Animation.easeInOut(duration: butterflyFlight)
    static let butterflyDepartureAnimation = Animation.easeInOut(duration: butterflyDeparture)
    static let butterflyWingAnimation = Animation.easeInOut(duration: butterflyWingBeat).repeatForever(autoreverses: true)
    // Reactive
    static let tapSquash: CGFloat = 0.92
    static let holdDelay: Double = 0.32
    static let dewStagger: Double = 0.04
    // Ceremonial
    static let bloomCrack: Double = 0.30
    static let bloomStem: Double = 0.50
    static let bloomPetalStagger: Double = 0.09
    static let bloomWash: Double = 0.80
    static let bloomTotal: Double = 2.2
    // Curves
    static let spring = Animation.spring(response: 0.30, dampingFraction: 0.85)
    static let grow = Animation.spring(response: 0.55, dampingFraction: 0.72)
    static let slow = Animation.easeInOut(duration: 1.2)
}
