import SwiftUI

/// Observable ambient state for the meadow. Reduce Motion keeps every value static
/// and prevents any of the ambient tasks from starting.
@MainActor
final class MeadowLife: ObservableObject {
    @Published private(set) var breeze = false
    @Published private(set) var breathing = false
    @Published private(set) var gusting = false
    @Published private(set) var motionTick = 0
    @Published private(set) var tideBreathing = false
    @Published private(set) var glintCheck = false
    @Published private(set) var dusk = false
    @Published private(set) var fireflies = false
    @Published private(set) var scrollOffset: CGFloat = 0

    private var hasStarted = false
    private var reduceMotion = false
    private var ambientTasks: [Task<Void, Never>] = []

    var showFireflies: Bool { dusk && fireflies && !reduceMotion }
    var fireflyPhase: Double { breeze ? 1 : 0 }

    /// The per-flower sign and view animation delay let the breeze travel around the ring.
    func breezeAngle(index: Int) -> Double {
        guard !reduceMotion else { return 0 }
        let ringPosition = sin(Double(index) * 0.6)
        let breeze = ringPosition * (self.breeze ? 1 : -1)
        let gust = gusting ? ringPosition * 0.45 : 0
        return MeadowMotion.breezeAmplitude * (breeze + gust)
    }

    func breatheScale() -> CGFloat {
        reduceMotion || !breathing ? 1 : MeadowMotion.breatheScale
    }

    func tideScale() -> CGFloat {
        reduceMotion ? 1 : (tideBreathing ? 1.01 : 1)
    }

    func duskTint() -> Color {
        dusk ? Theme.coralClay.opacity(0.08) : .clear
    }

    func parallax(_ y: CGFloat) -> CGFloat {
        reduceMotion ? 0 : y * MeadowMotion.parallaxFactor
    }

    func updateScrollOffset(_ value: CGFloat) {
        scrollOffset = value
    }

    func start(reduceMotion: Bool, onAppear: () -> Void) {
        self.reduceMotion = reduceMotion
        guard !hasStarted else {
            onAppear()
            return
        }
        hasStarted = true
        guard !reduceMotion else {
            onAppear()
            return
        }

        ambientTasks.append(Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(MeadowMotion.breezePeriod / 2))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: MeadowMotion.breezePeriod / 2)) {
                    self.breeze.toggle()
                    self.motionTick &+= 1
                }
            }
        })

        ambientTasks.append(Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(MeadowMotion.breathePeriod / 2))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: MeadowMotion.breathePeriod / 2)) {
                    self.breathing.toggle()
                }
            }
        })

        ambientTasks.append(Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(MeadowMotion.tidePulsePeriod / 2))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: MeadowMotion.tidePulsePeriod / 2)) {
                    self.tideBreathing.toggle()
                }
            }
        })

        ambientTasks.append(Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: .seconds(MeadowMotion.duskDelay))
            guard !Task.isCancelled else { return }
            withAnimation(MeadowMotion.slow) { self.dusk = true }
            try? await Task.sleep(for: .seconds(MeadowMotion.fireflyDelay))
            guard !Task.isCancelled else { return }
            withAnimation(MeadowMotion.slow) { self.fireflies = true }
        })

        ambientTasks.append(Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(MeadowMotion.glintCheckEvery))
                guard !Task.isCancelled else { return }
                withAnimation(MeadowMotion.spring) { self.glintCheck.toggle() }
            }
        })

        ambientTasks.append(Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Double.random(in: MeadowMotion.gustInterval)))
                guard !Task.isCancelled else { return }
                withAnimation(MeadowMotion.spring) {
                    self.gusting = true
                    self.motionTick &+= 1
                }
                let waveDuration = MeadowMotion.gustDelayPerIndex * 28
                try? await Task.sleep(for: .seconds(waveDuration))
                guard !Task.isCancelled else { return }
                withAnimation(MeadowMotion.spring) {
                    self.gusting = false
                    self.motionTick &+= 1
                }
            }
        })

        onAppear()
    }

    func setReduceMotion(_ enabled: Bool) {
        guard enabled != reduceMotion else { return }
        if enabled {
            stop()
            reduceMotion = true
        } else {
            reduceMotion = false
            hasStarted = false
            start(reduceMotion: false, onAppear: {})
        }
    }

    func stop() {
        ambientTasks.forEach { $0.cancel() }
        ambientTasks.removeAll()
        hasStarted = false

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            breeze = false
            breathing = false
            gusting = false
            motionTick = 0
            tideBreathing = false
            glintCheck = false
            dusk = false
            fireflies = false
        }
    }
}
