//
//  RafeTurn.swift
//  RafeWomenUITests
//
//  Not a test of Rafe. The cloud check runs it to lay an iPad on its side
//  before the wide pictures, because no command turns a simulator.
//

import XCTest

final class RafeTurn: XCTestCase {
    @MainActor
    func testOntoItsSide() {
        XCUIDevice.shared.orientation = .landscapeLeft
        RunLoop.current.run(until: Date().addingTimeInterval(2))
    }
}
