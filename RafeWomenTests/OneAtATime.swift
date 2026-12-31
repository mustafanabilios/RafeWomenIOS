//
//  OneAtATime.swift
//  RafeWomen
//
//  Tests run side by side, but there is one weekly count of analyses, one
//  allowance and one consent in the whole app. The suites that change them
//  live in here and take turns; otherwise one of them counts what another
//  one spent.
//

import Testing

@Suite(.serialized)
enum OneAtATime {}
