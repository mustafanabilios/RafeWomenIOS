import Foundation
enum FeatureFlags {
    /// Apple Health sync for the life-stage cards. Part 7 wires the
    /// real transport; until then the menu item stays hidden.
    static let healthSyncEnabled = false
}