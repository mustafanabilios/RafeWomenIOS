import AppIntents
import SwiftUI
import WidgetKit

private enum RafeControlTint {
    static let pine = Color(red: 0x8F / 255, green: 0xD6 / 255, blue: 0xBA / 255)
    static let petal = Color(red: 0xE8 / 255, green: 0xA3 / 255, blue: 0xAE / 255)
}

struct RafeWaterValueProvider: ControlValueProvider {
    var previewValue: Int { 750 }
    func currentValue() async throws -> Int { RafeControlStore.currentWaterToday() }
}

private func rafeWaterLine(_ ml: Int) -> String { "\(ml) / \(RafeControlStore.waterGoal()) ml" }

struct RafeWater250Control: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: RafeControlKind.water250,
                                   provider: RafeWaterValueProvider()) { ml in
            ControlWidgetButton(action: RafeAddWaterIntent(milliliters: 250)) {
                Label("Rafe · +250 ml", systemImage: "waterbottle")
                Text(rafeWaterLine(ml))
            }
            .tint(RafeControlTint.pine)
        }
        .displayName("+250 ml water")
        .description("Adds 250 ml to today's water in Rafe. The app stays closed.")
    }
}

struct RafeWater500Control: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: RafeControlKind.water500,
                                   provider: RafeWaterValueProvider()) { ml in
            ControlWidgetButton(action: RafeAddWaterIntent(milliliters: 500)) {
                Label("Rafe · +500 ml", systemImage: "waterbottle.fill")
                Text(rafeWaterLine(ml))
            }
            .tint(RafeControlTint.pine)
        }
        .displayName("+500 ml water")
        .description("Adds 500 ml to today's water in Rafe. The app stays closed.")
    }
}

struct RafeAddMealControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: RafeControlKind.addMeal) {
            ControlWidgetButton(action: RafeOpenScreenIntent(.addMeal)) {
                Label("Rafe · Add meal", systemImage: "fork.knife")
            }
            .tint(RafeControlTint.pine)
        }
        .displayName("Add meal")
        .description("Opens Rafe straight on Add meal.")
    }
}

struct RafeCameraMealControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: RafeControlKind.cameraMeal) {
            ControlWidgetButton(action: RafeOpenScreenIntent(.cameraMeal)) {
                Label("Rafe · Snap meal", systemImage: "camera.viewfinder")
            }
            .tint(RafeControlTint.petal)
        }
        .displayName("Add meal by camera")
        .description("Opens Rafe's meal camera, ready to shoot.")
    }
}

struct RafeLogWeightControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: RafeControlKind.logWeight) {
            ControlWidgetButton(action: RafeOpenScreenIntent(.logWeight)) {
                Label("Rafe · Log weight", systemImage: "scalemass.fill")
            }
            .tint(RafeControlTint.petal)
        }
        .displayName("Log weight")
        .description("Opens Rafe straight on Log weight.")
    }
}

struct RafeTalkToLogControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: RafeControlKind.talkToLog) {
            ControlWidgetButton(action: RafeOpenScreenIntent(.talkToLog)) {
                Label("Rafe · Talk to log", systemImage: "waveform")
            }
            .tint(RafeControlTint.pine)
        }
        .displayName("Talk to log")
        .description("Opens Rafe ready to listen to your meal.")
    }
}
