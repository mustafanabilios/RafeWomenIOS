//
//  CardState.swift
//  RafeWomen
//
//  Every card is always in exactly one of these states (RULES A4). The
//  model is pure: no dates, no views, no singletons.
//

import Foundation

/// Why a card has nothing to show yet, in the app's own voice.
struct EmptyReason: Equatable {
    let title: String
    let message: String
    /// What she can do next. An invitation, never a scold.
    let nextStep: String
}

/// A card she cannot open yet. The deck marks it here; P8 draws the
/// dedicated locked presentation.
struct LockedReason: Equatable {
    let title: String
    let message: String
}

enum CardState<Model: Equatable>: Equatable {
    case loading
    case empty(EmptyReason)
    case locked(LockedReason)
    case ready(Model)
    case failed

    var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }

    var isLocked: Bool {
        if case .locked = self { return true }
        return false
    }

    var readyModel: Model? {
        if case .ready(let model) = self { return model }
        return nil
    }

    /// Carries the state across to another model type without touching the
    /// three non-ready cases.
    func map<Mapped: Equatable>(_ transform: (Model) -> Mapped) -> CardState<Mapped> {
        switch self {
        case .loading: .loading
        case .empty(let reason): .empty(reason)
        case .locked(let reason): .locked(reason)
        case .ready(let model): .ready(transform(model))
        case .failed: .failed
        }
    }
}
