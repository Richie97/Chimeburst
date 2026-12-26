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
    /// Rings still to break in this level.
    @Published private(set) var rings = 1
    /// Whole seconds left in a rush.
    @Published private(set) var seconds = 0
    @Published private(set) var notice = Notice()
    /// The level being played, or picked on the first screen.
    @Published private(set) var number: Int
    /// The furthest level reached.
    @Published private(set) var furthest: Int {
        didSet { UserDefaults.standard.set(furthest, forKey: "furthest") }
    }
    /// Levels burst in a row without losing one.
    @Published private(set) var streak = 0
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

    private(set) var level: Level
    private(set) var simulation: Simulation
    /// Where the finger is pointing, for the marker outside the ring.
    private(set) var finger: Float?
    /// Time not yet used up by a full step. Drawing uses it to place beads between steps.
    private(set) var leftover: Float = 0

    private let sound = SoundEngine()
    private let haptics = HapticEngine()
    private var cardDelay: Float?
    /// Seconds the round still waits, while the phone is being folded.
    private var hold: Float = 0
    private var demoWait: Float = 0
    /// Times this level has been lost since it was last won.
    private var losses = 0

    init() {
        let reached = max(1, UserDefaults.standard.integer(forKey: "furthest"))
        furthest = reached
        number = reached
        level = Journey.level(reached)
        simulation = Simulation(level: .demo, seed: 9)
        isMuted = UserDefaults.standard.bool(forKey: "isMuted")
        sound.isMuted = isMuted
    }

    var world: World { World.of(number) }
    var used: Int { simulation.used }
    var biggest: Int { simulation.biggest }
    /// Extra claps for someone who is stuck: one after every second loss, up to three.
    var help: Int { min(3, losses / 2) }

    /// Picks a level on the first screen.
    func pick(_ choice: Int) {
        guard screen == .welcome, (1...furthest).contains(choice) else { return }
        number = choice
        losses = 0
    }

    func showLevels() {
        if screen == .won { number = min(number + 1, furthest) }
        simulation = Simulation(level: .demo, seed: UInt64.random(in: 0...UInt64.max))
        demoWait = 0
        screen = .welcome
    }

    /// Starts the picked level, the next one after a win, or the same one after a loss.
    func play() {
        sound.start()
        haptics.start()
        if screen == .won { number += 1 }
        level = Journey.level(number, help: help)
        simulation = Simulation(level: level, seed: UInt64.random(in: 0...UInt64.max))
        sound.pitch = world.pitch
        finger = nil
        leftover = 0
        cardDelay = nil
        hold = 0
        count = simulation.count
        claps = simulation.claps
        rings = simulation.ringsLeft
        seconds = Int(level.seconds)
        screen = .playing
        show(Notice.opening(number, level))
    }

    /// The window changed shape: the phone was opened, closed, half folded or turned. The round stands still for
    /// a moment, so a thumb that slips on the way costs no clap, and the clock of a rush waits for the next press.
    /// A clap already on its way keeps its direction, because the finger is now somewhere else on the ring.
    func windowChanged() {
        guard screen == .playing else { return }
        hold = 0.9
        simulation.pauseClock()
        finger = nil
        haptics.setClosing(0, fill: 0)
    }

    func press(at angle: Float) {
        guard screen == .playing, hold <= 0 else { return }
        if simulation.press(at: angle) { finger = angle }
    }

    func steer(to angle: Float) {
        guard screen == .playing, finger != nil else { return }
        simulation.steer(to: angle)
        finger = angle
    }

    /// Called once for every frame.
    func advance(by passed: Float) {
        guard isActive else { return }
        if hold > 0 {
            hold -= min(passed, 0.05)
            return
        }
        if let mode = ProcessInfo.processInfo.environment["AUTOPLAY"] {
            if screen != .playing { shot += passed; if shot > 1.5 { shot = 0; play() } }
            else if simulation.phase != .closing && simulation.sinceClap > 1.6 && simulation.time > 1.6 { press(at: target(mode)) }
            else if mode == "jam" && simulation.used < 3 && simulation.phase == .closing { steer(to: target(mode)) }
        } else if screen == .welcome { demonstrate(passed) }
        leftover += min(passed, 0.05)
        while leftover >= Simulation.stepLength {
            leftover -= Simulation.stepLength
            for event in simulation.step() { handle(event) }
        }
        let fill = simulation.state == .won ? 1 : simulation.pressure
        let isPlaying = screen == .playing && (simulation.state == .playing || simulation.state == .full)
        sound.setFill(fill, isPlaying: isPlaying)
        guard screen == .playing else { return }

        haptics.setClosing(simulation.closing, fill: fill)
        if count != simulation.count { count = simulation.count }
        if level.isRush { watchTheClock() }
        if let delay = cardDelay {
            cardDelay = delay - passed
            if delay <= passed {
                cardDelay = nil
                notice = Notice()
                finish(hasWon: simulation.state == .won)
            }
        }
    }

    private func watchTheClock() {
        let now = Int(simulation.timeLeft.rounded(.up))
        guard now != seconds else { return }
        if now < seconds && now <= 3 && simulation.state == .playing {
            sound.countDown(now)
            haptics.countDown(now)
        }
        seconds = now
    }

    private func finish(hasWon: Bool) {
        if hasWon {
            streak += 1
            losses = 0
            furthest = max(furthest, number + 1)
        } else {
            streak = 0
            losses += 1
        }
        screen = hasWon ? .won : .lost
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
                show(clap.split ? "The stone split" : "Jammed")
            } else if let gift = clap.gifts.first {
                show(clap.gifts.count > 1 ? clap.gifts.map(\.name).joined(separator: " + ") : gift.name)
            } else if clap.caught == 0 {
                show("Missed")
            } else if clap.inArc {
                show(clap.streak > 1 ? "Gold × \(clap.streak)" : "Gold")
            } else {
                notice = Notice(id: notice.id + 1)
            }
        case .shell:
            claps = simulation.claps
            rings = simulation.ringsLeft
            show(rings == 1 ? "Last ring" : "\(rings) rings to go")
        case .burst:
            cardDelay = 2.2
        case .lost:
            cardDelay = 0.5
        case .swing, .tick, .gift, .leak, .full:
            break
        }
    }

    private func show(_ title: String) { show(Notice(title: title)) }

    private func show(_ next: Notice) {
        notice = Notice(title: next.title, detail: next.detail, id: notice.id + 1)
    }

    /// Before the first round the game plays itself, silently.
    private func demonstrate(_ passed: Float) {
        demoWait += passed
        let isOver = simulation.state == .won || simulation.state == .lost
        if isOver && demoWait > 3.4 {
            demoWait = 0
            simulation = Simulation(level: .demo, seed: UInt64.random(in: 0...UInt64.max))
        } else if simulation.state == .playing && simulation.phase != .closing && demoWait > 1.3 && simulation.claps > 0 {
            demoWait = 0
            simulation.press(at: thickestAngle())
        }
    }

    private var shot: Float = 0
    private func target(_ mode: String) -> Float {
        for i in 0..<simulation.total where mode == "jam" && simulation.used < 3 && simulation.beads[i].isStone { return atan2(simulation.beads[i].y, simulation.beads[i].x) }
        for i in 0..<simulation.total where simulation.beads[i].gift != nil && simulation.beads[i].gift != .comet {
            let a = atan2(simulation.beads[i].y, simulation.beads[i].x)
            if !(0..<simulation.total).contains(where: { simulation.beads[$0].isStone && abs(wrapped(atan2(simulation.beads[$0].y, simulation.beads[$0].x) - a)) < 0.6 }) { return a }
        }
        return thickestAngle()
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
