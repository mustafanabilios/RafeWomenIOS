import Testing
@testable import RafeWomen

struct AppIconFeatureTests {
    @Test func alternateNamesRoundTripToEveryOptionAndNilMeansMeadow() {
        #expect(AppIconOption.from(alternate: nil) == .meadow)
        for option in AppIconOption.allCases {
            #expect(AppIconOption.from(alternate: option.alternateName) == option)
        }
        #expect(AppIconOption.from(alternate: "unknown-icon") == .meadow)
    }

    @Test func bundleImageNamesAndAlternateNamesStayAligned() {
        #expect(AppIconOption.meadow.bundleImage == "AppIcon-Meadow")
        #expect(AppIconOption.pearl.bundleImage == "AppIcon-Pearl")
        #expect(AppIconOption.velvet.bundleImage == "AppIcon-Velvet")
        #expect(AppIconOption.onyx.bundleImage == "AppIcon-Onyx")
        #expect(AppIconOption.meadow.alternateName == nil)

        for option in AppIconOption.allCases where option != .meadow {
            #expect(option.alternateName == option.bundleImage)
        }
    }

    @Test func onlyVelvetAndOnyxAreDarkOptions() {
        #expect(!AppIconOption.meadow.isDark)
        #expect(!AppIconOption.pearl.isDark)
        #expect(AppIconOption.velvet.isDark)
        #expect(AppIconOption.onyx.isDark)
    }
}
