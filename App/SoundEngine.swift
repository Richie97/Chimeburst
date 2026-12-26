import AVFAudio
import ChimeRules
import Foundation

/// Turns what happens in the game into notes.
@MainActor
final class SoundEngine {
    var isMuted = false {
        didSet { mixer?.setMuted(isMuted) }
    }

    /// 1 in the first world. Every note moves with it, so the notes still agree.
    var pitch: Float = 1 {
        didSet { mixer?.setPitch(pitch) }
    }

    private enum Sample {
        static let swell = 0
        static let jam = 1
        static let burst = 2
        static func clap(_ step: Int) -> Int { 3 + max(0, min(Notes.clapCount - 1, step)) }
        static func tick(_ step: Int) -> Int { 3 + Notes.clapCount + max(0, min(Notes.tickCount - 1, step)) }
    }

    private let engine = AVAudioEngine()
    private var mixer: Mixer?
    private var nextTick = 0.0
    private var nextBeat = 0.0

    /// Safe to call before every round. Only the first call builds anything.
    func start() {
        if mixer == nil { build() }
        resume()
    }

    func resume() {
        guard mixer != nil, !engine.isRunning else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        try? engine.start()
    }

    func pause() {
        engine.pause()
    }

    private func build() {
        // Ambient: the player's own music keeps going, and the silent switch is respected.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        let reported = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let rate = reported > 0 ? reported : 48_000
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else { return }

        var sounds = [Notes.swell(rate: rate), Notes.jam(rate: rate), Notes.burst(rate: rate)]
        for step in 0..<Notes.clapCount { sounds.append(Notes.clap(step, rate: rate)) }
        for step in 0..<Notes.tickCount { sounds.append(Notes.tick(step, rate: rate)) }
        let mixer = Mixer(rate: rate, sounds: sounds)
        mixer.setMuted(isMuted)
        mixer.setPitch(pitch)
        self.mixer = mixer

        let source = makeSourceNode(for: mixer, format: format)
        let room = AVAudioUnitReverb()
        room.loadFactoryPreset(.mediumHall)
        room.wetDryMix = 16
        engine.attach(source)
        engine.attach(room)
        engine.connect(source, to: room, format: format)
        engine.connect(room, to: engine.mainMixerNode, format: format)
        engine.prepare()

        // Plugging in headphones stops the engine, so it has to be started again.
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { @Sendable [weak self] _ in
            Task { @MainActor [weak self] in self?.resume() }
        }
    }

    /// Called every frame with how full the ring is, 0 to 1.
    func setFill(_ fill: Float, isPlaying: Bool) {
        guard let mixer else { return }
        mixer.set(fill: fill, isPlaying: isPlaying)
        // A pulse that quickens as the ring gets tight.
        let now = ProcessInfo.processInfo.systemUptime
        if isPlaying && fill > 0.55 && fill < 1 && now >= nextBeat {
            nextBeat = now + 0.62 - 0.75 * Double(fill - 0.55)
            mixer.play(.init(sample: Sample.jam, level: 0.16 + 0.3 * (fill - 0.55), speed: 0.5))
        }
    }

    func play(_ event: GameEvent, fill: Float) {
        guard let mixer, !isMuted else { return }
        switch event {
        case .swing(let seconds):
            mixer.play(.init(sample: Sample.swell, level: 0.16 + 0.1 * fill, speed: 1 / seconds))
        case .clap(let clap):
            play(clap, on: mixer)
        case .tick(let x, let speed):
            let now = ProcessInfo.processInfo.systemUptime
            guard now >= nextTick else { return }
            nextTick = now + 0.07
            let step = Int((x / Simulation.ringRadius * 0.5 + 0.5) * 10)
            mixer.play(.init(sample: Sample.tick(step), level: min(0.13, 0.03 + speed / 5000), pan: pan(x), speed: pitch))
        case .gift:
            mixer.play(.init(sample: Sample.tick(4), level: 0.2, speed: pitch))
            mixer.play(.init(sample: Sample.tick(7), level: 0.2, speed: pitch, delay: 0.09))
        case .leak(let x):
            mixer.play(.init(sample: Sample.tick(0), level: 0.16, pan: pan(x), speed: pitch * 0.5))
        case .shell:
            mixer.play(.init(sample: Sample.burst, level: 0.5, speed: 1.35))
            for i in 0..<5 {
                mixer.play(.init(sample: Sample.clap(i * 2), level: 0.22, pan: i % 2 == 0 ? -0.4 : 0.4, speed: pitch, delay: 0.12 + Float(i) * 0.08))
            }
        case .full:
            for i in 0..<7 {
                mixer.play(.init(sample: Sample.tick(9 - i), level: 0.24, speed: pitch, delay: Float(i) * 0.075))
            }
        case .burst:
            mixer.play(.init(sample: Sample.burst, level: 0.95))
            for i in 0..<14 {
                let sample = i % 3 == 0 ? Sample.clap(9 - i) : Sample.tick(9 - i * 5 % 10)
                mixer.play(.init(sample: sample, level: 0.2, pan: i % 2 == 0 ? -0.5 : 0.5, speed: pitch, delay: 0.25 + Float(i) * 0.085))
            }
        case .lost:
            mixer.play(.init(sample: Sample.clap(2), level: 0.25, pan: -0.2, speed: 0.5 * pitch, delay: 0.1))
            mixer.play(.init(sample: Sample.clap(0), level: 0.25, pan: 0.2, speed: 0.5 * pitch, delay: 0.45))
        }
    }

    private func play(_ clap: Clap, on mixer: Mixer) {
        let from = pan(cos(clap.angle) * 120)
        if clap.jammed {
            mixer.play(.init(sample: Sample.jam, level: 0.8, pan: from))
            return
        }
        // Later claps sound higher, bigger catches sound louder.
        let size = min(1, log2(1 + Float(clap.caught)) / 8)
        let step = min(Notes.clapCount - 1, clap.number - 1 + (clap.inArc ? 2 : 0))
        mixer.play(.init(sample: Sample.clap(step), level: 0.38 + 0.32 * size, pan: from, speed: pitch))
        if clap.inArc { mixer.play(.init(sample: Sample.clap(step - 2), level: 0.22, pan: -from, speed: pitch, delay: 0.07)) }
        for gift in clap.gifts { play(gift, on: mixer) }
        guard clap.caught > 0 else { return }
        let sparks = min(16, Int((2 + size * 15).rounded()))
        for i in 0..<sparks {
            let share = Float(i) / Float(sparks)
            mixer.play(.init(
                sample: Sample.tick(Int.random(in: 0..<Notes.tickCount)), level: 0.10 + 0.12 * (1 - share),
                pan: from + Float.random(in: -0.4...0.4), speed: pitch, delay: 0.03 + pow(share, 1.6) * 0.55
            ))
        }
    }

    /// Each special bead opens with a figure of its own.
    private func play(_ gift: Gift, on mixer: Mixer) {
        /// Steps of the scale one after another: high small notes, or the deeper clap notes.
        func run(_ steps: [Int], every gap: Float, level: Float, isDeep: Bool = false) {
            for (i, step) in steps.enumerated() {
                let side: Float = i % 2 == 0 ? -0.35 : 0.35
                mixer.play(.init(sample: isDeep ? Sample.clap(step) : Sample.tick(step), level: level, pan: side, speed: pitch, delay: 0.1 + Float(i) * gap))
            }
        }
        switch gift {
        case .spare: run([4, 6, 9], every: 0.09, level: 0.3)
        case .comet: run([9, 8, 7, 6, 5, 4, 3, 2, 1, 0], every: 0.045, level: 0.26)
        case .prism: run([5, 7, 9], every: 0.03, level: 0.2, isDeep: true)
        case .spark: run([3, 9, 5, 8, 4, 9, 6, 8], every: 0.05, level: 0.24)
        case .magnet:
            mixer.play(.init(sample: Sample.swell, level: 0.3, speed: 0.7, delay: 0.05))
            run([0, 2], every: 0.3, level: 0.2, isDeep: true)
        case .breaker:
            mixer.play(.init(sample: Sample.burst, level: 0.3, speed: 1.7))
            run([2, 1, 0], every: 0.07, level: 0.25)
        case .twin: run([4, 4], every: 0.16, level: 0.26, isDeep: true)
        }
    }

    /// The last seconds of a rush.
    func countDown(_ seconds: Int) {
        guard let mixer, !isMuted else { return }
        mixer.play(.init(sample: seconds == 0 ? Sample.jam : Sample.tick(9 - seconds * 2), level: 0.4, speed: seconds == 0 ? 1 : pitch))
    }

    private func pan(_ x: Float) -> Float { max(-0.7, min(0.7, x / 280)) }
}
