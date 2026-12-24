//
//  RafeRun.swift
//  RafeWomen
//
//  Is this the cloud check opening Rafe to photograph it? Always false in
//  the App Store build.
//

enum RafeRun {
    static var isRehearsal: Bool {
        #if DEBUG
        return RafeRehearsal.isOn
        #else
        return false
        #endif
    }
}
