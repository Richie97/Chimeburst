import ChimeRules
import Combine
import Foundation

/// Runs the rules and passes what happens on to the sound, the haptics and the screen.
@MainActor
final class Game: ObservableObject {
    enum Screen: Equatable { case welcome, playing, won, lost }

    @Published private(set) var screen = Screen.welcome
    @Published private(set) var count = 0
    @Published private(set) var claps = 0
    @Published private(set) var message = ""
    @Published private(set) var messageID = 0
    @Published var isMuted: Bool {
        didSet {
            UserDefaults.standard.set(isMuted, forKey: "isMuted")
            sound.isMuted = isMuted
        }
    }

    /// False while the app is in the background.
    var isActive = true {
        didSet {
            guard isActive != oldValue else { return }
            if isActive {
                sound.resume()
                haptics.start()
            } else {
                finger = nil
                sound.pause()
                haptics.stop()
            }
        }
    }

    let level = Level.first
    private(set) var simulation: Simulation
    /// Where the finger is pointing, for the marker outside the ring.
    private(set) var finger: Float?
    /// Time not yet used up by a full step. Drawing uses it to place beads between steps.
    private(set) var leftover: Float = 0

    private let sound = SoundEngine()
    private let haptics = HapticEngine()
    private var cardDelay: Float?
    private var demoWait: Float = 0

    init() {
        simulation = Simulation(level: .first, seed: 9)
        isMuted = UserDefaults.standard.bool(forKey: "isMuted")
        sound.isMuted = isMuted
    }

    var used: Int { simulation.used }
    var biggest: Int { simulation.biggest }

    func play() {
        sound.start()
        haptics.start()
        simulation = Simulation(level: level, seed: UInt64.random(in: 0...UInt64.max))
        finger = nil
        leftover = 0
        cardDelay = nil
        count = simulation.count
        claps = simulation.claps
        screen = .playing
        show("Touch where the arms should clap")
    }

    func press(at angle: Float) {
        guard screen == .playing else { return }
        if simulation.press(at: angle) { finger = angle }
    }

    func steer(to angle: Float) {
        guard screen == .playing, finger != nil else { return }
        simulation.steer(to: angle)
        finger = angle
    }

    /// Called once for every frame.
    func advance(by seconds: Float) {
        guard isActive else { return }
        if screen == .welcome { demonstrate(seconds) }
        leftover += min(seconds, 0.05)
        while leftover >= Simulation.stepLength {
            leftover -= Simulation.stepLength
            for event in simulation.step() { handle(event) }
        }
        let fill = simulation.state == .won ? 1 : simulation.pressure
        let isPlaying = screen == .playing && (simulation.state == .playing || simulation.state == .full)
        sound.setFill(fill, isPlaying: isPlaying)
        if screen == .playing {
            haptics.setClosing(simulation.closing, fill: fill)
            if count != simulation.count { count = simulation.count }
            if let delay = cardDelay {
                cardDelay = delay - seconds
                if delay <= seconds {
                    cardDelay = nil
                    message = ""
                    screen = simulation.state == .won ? .won : .lost
                }
            }
        }
    }

    private func handle(_ event: GameEvent) {
        guard screen != .welcome else { return }
        sound.play(event, fill: simulation.pressure)
        haptics.play(event)
        switch event {
        case .clap(let clap):
            finger = nil
            claps = simulation.claps
            if clap.jammed {
                show("Jammed")
            } else if clap.caught == 0 {
                show("Missed")
            } else if clap.inArc {
                show(clap.streak > 1 ? "Gold × \(clap.streak)" : "Gold")
            } else {
                message = ""
            }
        case .burst:
            cardDelay = 2.2
        case .lost:
            cardDelay = 0.5
        case .swing, .tick, .full:
            break
        }
    }

    private func show(_ text: String) {
        message = text
        messageID += 1
    }

    /// Before the first round the game plays itself, silently.
    private func demonstrate(_ seconds: Float) {
        demoWait += seconds
        let isOver = simulation.state == .won || simulation.state == .lost
        if isOver && demoWait > 3.4 {
            demoWait = 0
            simulation = Simulation(level: level, seed: UInt64.random(in: 0...UInt64.max))
        } else if simulation.state == .playing && simulation.phase != .closing && demoWait > 1.3 && simulation.claps > 0 {
            demoWait = 0
            simulation.press(at: thickestAngle())
        }
    }

    private func thickestAngle() -> Float {
        var best: Float = -1
        var answer: Float = 0
        for k in 0..<24 {
            let angle = Float(k) / 24 * fullTurn
            var score = Float.random(in: 0..<2)
            for i in 0..<simulation.total {
                let bead = simulation.beads[i]
                let away = abs(wrapped(atan2(bead.y, bead.x) - angle))
                if bead.isStone {
                    if away < 0.5 { score -= 1000 }
                } else {
                    score += away < 0.6 ? 1 : away < 2 ? 0.5 : 0.1
                }
            }
            if score > best {
                best = score
                answer = angle
            }
        }
        return answer
    }
}
