import ChimeRules
import CoreHaptics

/// The feel of the game: a hum that builds as the arms close, a knock for each clap, and a long roll for the burst.
@MainActor
final class HapticEngine {
    private let isSupported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private var engine: CHHapticEngine?
    private var hum: CHHapticAdvancedPatternPlayer?
    private var isHumming = false
    private var isStopped = false

    func start() {
        guard isSupported else { return }
        do {
            if engine == nil {
                let engine = try CHHapticEngine()
                engine.playsHapticsOnly = true
                engine.resetHandler = { @Sendable [weak self] in
                    Task { @MainActor [weak self] in self?.restart() }
                }
                engine.stoppedHandler = { @Sendable [weak self] _ in
                    Task { @MainActor [weak self] in self?.isStopped = true }
                }
                self.engine = engine
            }
            try engine?.start()
            isStopped = false
            if hum == nil { hum = try makeHum() }
        } catch {
            engine = nil
            hum = nil
        }
    }

    func stop() {
        endHum()
        engine?.stop(completionHandler: nil)
    }

    /// The system dropped the engine, for example after a call. Players from before no longer work.
    private func restart() {
        hum = nil
        isHumming = false
        start()
    }

    private func makeHum() throws -> CHHapticAdvancedPatternPlayer? {
        let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3),
        ], relativeTime: 0, duration: 30)
        return try engine?.makeAdvancedPlayer(with: CHHapticPattern(events: [event], parameters: []))
    }

    /// Called every frame. `closing` runs from 0 to 1 while the arms swing shut.
    func setClosing(_ closing: Float, fill: Float) {
        guard let hum else { return }
        guard closing > 0 else {
            endHum()
            return
        }
        let strength = closing * closing * (0.25 + 0.35 * fill)
        let parameters = [
            CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: strength, relativeTime: 0),
            CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: closing * 0.4, relativeTime: 0),
        ]
        if !isHumming {
            isHumming = true
            try? hum.start(atTime: CHHapticTimeImmediate)
        }
        try? hum.sendParameters(parameters, atTime: CHHapticTimeImmediate)
    }

    private func endHum() {
        guard isHumming else { return }
        isHumming = false
        try? hum?.stop(atTime: CHHapticTimeImmediate)
    }

    func play(_ event: GameEvent) {
        switch event {
        case .clap(let clap):
            endHum()
            if clap.jammed {
                play([knock(at: 0, strength: 0.7, sharpness: 0.1), knock(at: 0.07, strength: 0.5, sharpness: 0.1)])
            } else {
                // Bigger catches knock harder and shake for longer.
                let size = min(1, log2(1 + Float(clap.caught)) / 8)
                var events = [knock(at: 0, strength: 0.45 + 0.55 * size, sharpness: clap.inArc ? 0.9 : 0.55)]
                if clap.caught > 0 { events.append(shake(at: 0.02, for: 0.08 + 0.2 * Double(size), strength: 0.3 + 0.4 * size, sharpness: 0.25)) }
                if clap.inArc { events.append(knock(at: 0.09, strength: 0.5, sharpness: 1)) }
                for gift in clap.gifts { events += feel(of: gift) }
                play(events)
            }
        case .shell:
            play([knock(at: 0, strength: 1, sharpness: 0.5), shake(at: 0, for: 0.35, strength: 0.8, sharpness: 0.2)])
        case .full:
            play((0..<6).map { knock(at: Double($0) * 0.085, strength: 0.4 + 0.1 * Float($0), sharpness: 0.7) })
        case .burst:
            var events = [knock(at: 0, strength: 1, sharpness: 0.3), shake(at: 0, for: 0.45, strength: 1, sharpness: 0.1), shake(at: 0.45, for: 0.5, strength: 0.4, sharpness: 0.1)]
            events += (0..<8).map { knock(at: 0.3 + Double($0) * 0.09, strength: 0.6 - 0.06 * Float($0), sharpness: 0.8) }
            play(events)
        case .lost:
            play([shake(at: 0, for: 0.3, strength: 0.35, sharpness: 0.05)])
        case .leak:
            play([knock(at: 0, strength: 0.25, sharpness: 0.2)])
        case .swing, .tick, .gift:
            break
        }
    }

    /// What a special bead adds to the clap that opens it.
    private func feel(of gift: Gift) -> [CHHapticEvent] {
        switch gift {
        case .spare: [knock(at: 0.16, strength: 0.6, sharpness: 0.8), knock(at: 0.26, strength: 0.8, sharpness: 0.9)]
        case .comet, .spark: (0..<7).map { knock(at: 0.12 + Double($0) * 0.05, strength: 0.65 - 0.07 * Float($0), sharpness: 1) }
        case .prism: [shake(at: 0.05, for: 0.3, strength: 0.7, sharpness: 0.8)]
        case .magnet: [shake(at: 0.08, for: 0.6, strength: 0.4, sharpness: 0.05)]
        case .breaker: [knock(at: 0.05, strength: 1, sharpness: 0.1), shake(at: 0.05, for: 0.25, strength: 0.9, sharpness: 0.3)]
        case .twin: [knock(at: 0.16, strength: 0.7, sharpness: 0.5)]
        }
    }

    /// The last seconds of a rush.
    func countDown(_ seconds: Int) {
        play([knock(at: 0, strength: seconds == 0 ? 0.9 : 0.5, sharpness: 0.6)])
    }

    private func knock(at time: TimeInterval, strength: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: strength),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time)
    }

    private func shake(at time: TimeInterval, for seconds: TimeInterval, strength: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: strength),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time, duration: seconds)
    }

    private func play(_ events: [CHHapticEvent]) {
        if isStopped { start() } // the system stops the engine when something else needs it
        guard let engine, let pattern = try? CHHapticPattern(events: events, parameters: []) else { return }
        try? engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
    }
}
