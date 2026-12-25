import AVFAudio
import os

/// Mixes the game's sounds on the audio thread. The game talks to it only through `play`, `set` and the lock.
final class Mixer: @unchecked Sendable {
    /// One sound to start: which sample, how loud, where from left (-1) to right (1), how fast and how soon.
    struct Cue {
        var sample: Int
        var level: Float
        var pan: Float = 0
        var speed: Float = 1
        var delay: Float = 0
    }

    private struct Voice {
        var sample = -1
        var position: Float = 0
        var speed: Float = 1
        var left: Float = 0
        var right: Float = 0
        var wait = 0
    }

    private struct Layer {
        var step: Float
        var level: Float
        /// The layer opens up once the ring is this full.
        var opensAt: Float
        var isSoft: Bool
        var phase: Float = 0
        var gain: Float = 0
    }

    private struct Inbox {
        var cues: [Cue] = []
        var fill: Float = 0
        var pitch: Float = 1
        var isPlaying = false
        var isMuted = false
    }

    private static let voiceCount = 40

    private let rate: Float
    private let samples: [UnsafeMutableBufferPointer<Float>]
    private let inbox = OSAllocatedUnfairLock(uncheckedState: Inbox())

    // Everything below belongs to the audio thread.
    private let voices: UnsafeMutableBufferPointer<Voice>
    private let layers: UnsafeMutableBufferPointer<Layer>
    private let pending: UnsafeMutableBufferPointer<Cue>
    private var fill: Float = 0
    private var pitch: Float = 1
    private var isPlaying = false
    private var isMuted = false
    private var bed: Float = 0
    private var hiss: Float = 0
    private var volume: Float = 0
    private var noise: UInt32 = 22_222
    private var low: Float = 0
    private var band: Float = 0

    init(rate: Double, sounds: [[Float]]) {
        self.rate = Float(rate)
        samples = sounds.map { sound in
            let copy = UnsafeMutableBufferPointer<Float>.allocate(capacity: sound.count)
            _ = copy.initialize(from: sound)
            return copy
        }
        voices = .allocate(capacity: Mixer.voiceCount)
        voices.initialize(repeating: Voice())
        pending = .allocate(capacity: Mixer.voiceCount)
        pending.initialize(repeating: Cue(sample: 0, level: 0))
        // The held chord under everything. More of it opens up as the ring fills.
        let chord: [(note: Int, level: Float, opensAt: Float)] = [
            (33, 0.5, 0), (45, 0.5, 0), (52, 0.5, 0.05), (57, 0.4, 0.2), (64, 0.26, 0.4), (69, 0.2, 0.6), (74, 0.15, 0.78),
        ]
        layers = .allocate(capacity: chord.count)
        for (i, tone) in chord.enumerated() {
            let drift = i % 2 == 0 ? 0.9988 : 1.0016
            let step = Float(Notes.hertz(tone.note) * drift / rate)
            (layers.baseAddress! + i).initialize(to: Layer(step: step, level: tone.level, opensAt: tone.opensAt, isSoft: i > 1))
        }
        inbox.withLockUnchecked { $0.cues.reserveCapacity(128) }
    }

    deinit {
        samples.forEach { $0.deallocate() }
        voices.deallocate()
        layers.deallocate()
        pending.deallocate()
    }

    func play(_ cue: Cue) {
        inbox.withLockUnchecked { if $0.cues.count < 128 { $0.cues.append(cue) } }
    }

    func set(fill: Float, isPlaying: Bool) {
        inbox.withLockUnchecked {
            $0.fill = fill
            $0.isPlaying = isPlaying
        }
    }

    /// How much faster the held chord runs, so each world has its own key.
    func setPitch(_ pitch: Float) {
        inbox.withLockUnchecked { $0.pitch = pitch }
    }

    func setMuted(_ isMuted: Bool) {
        inbox.withLockUnchecked { $0.isMuted = isMuted }
    }

    /// Fills the left and right channels. Runs on the audio thread, so it never waits and never allocates.
    func render(_ count: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        readInbox()
        let slow = 1 - exp(-1 / (0.25 * rate))
        let quick = 1 - exp(-1 / (0.02 * rate))
        let bedTarget: Float = isPlaying ? 0.13 : 0.05
        let hissTarget: Float = isPlaying ? 0.035 * fill * fill : 0
        let volumeTarget: Float = isMuted ? 0 : 0.85
        let bandGain = 2 * sin(Float.pi * 4800 / rate)

        for n in 0..<count {
            bed += (bedTarget - bed) * slow
            hiss += (hissTarget - hiss) * slow
            volume += (volumeTarget - volume) * quick

            var chord: Float = 0
            for i in 0..<layers.count {
                let opened = max(layers[i].opensAt > 0 ? 0 : 0.55, min(1, (fill - layers[i].opensAt) * 4))
                layers[i].gain += (layers[i].level * opened - layers[i].gain) * slow
                layers[i].phase += layers[i].step * pitch
                if layers[i].phase >= 1 { layers[i].phase -= 1 }
                let p = layers[i].phase
                let wave = layers[i].isSoft ? sin(2 * .pi * p) : 1 - 4 * abs(p - 0.5)
                chord += wave * layers[i].gain
            }

            noise ^= noise << 13
            noise ^= noise >> 17
            noise ^= noise << 5
            let white = Float(noise >> 8) / 8_388_608 - 1
            band += bandGain * (white - low - 1.4 * band)
            low += bandGain * band

            let under = chord * bed + band * hiss
            var l = under
            var r = under
            for v in 0..<voices.count where voices[v].sample >= 0 {
                if voices[v].wait > 0 {
                    voices[v].wait -= 1
                    continue
                }
                let sound = samples[voices[v].sample]
                let at = Int(voices[v].position)
                if at + 1 >= sound.count {
                    voices[v].sample = -1
                    continue
                }
                let part = voices[v].position - Float(at)
                let value = sound[at] + (sound[at + 1] - sound[at]) * part
                l += value * voices[v].left
                r += value * voices[v].right
                voices[v].position += voices[v].speed
            }
            // Loud moments bend instead of clipping.
            left[n] = tanh(l * volume)
            right[n] = tanh(r * volume)
        }
    }

    private func readInbox() {
        let limit = pending.count
        // If the game is writing right now, its cues are picked up a few milliseconds later.
        let taken: Int? = inbox.withLockIfAvailableUnchecked { box in
            fill = box.fill
            pitch = box.pitch
            isPlaying = box.isPlaying
            isMuted = box.isMuted
            let count = min(limit, box.cues.count)
            for i in 0..<count { pending[i] = box.cues[i] }
            box.cues.removeAll(keepingCapacity: true)
            return count
        }
        for i in 0..<(taken ?? 0) { start(pending[i]) }
    }

    private func start(_ cue: Cue) {
        guard cue.sample >= 0, cue.sample < samples.count, let free = voices.firstIndex(where: { $0.sample < 0 }) else { return }
        let turn = (max(-1, min(1, cue.pan)) + 1) * .pi / 4
        voices[free] = Voice(
            sample: cue.sample, position: 0, speed: cue.speed,
            left: cue.level * cos(turn) * 1.414, right: cue.level * sin(turn) * 1.414,
            wait: Int(cue.delay * rate)
        )
    }
}

/// Kept outside any actor, because the block runs on the audio thread.
func makeSourceNode(for mixer: Mixer, format: AVAudioFormat) -> AVAudioSourceNode {
    AVAudioSourceNode(format: format) { _, _, frameCount, bufferList -> OSStatus in
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        guard buffers.count >= 2,
              let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
              let right = buffers[1].mData?.assumingMemoryBound(to: Float.self)
        else { return noErr }
        mixer.render(Int(frameCount), left: left, right: right)
        return noErr
    }
}
