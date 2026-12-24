import Foundation

/// Every sound in the game, computed as plain samples. There are no audio files.
enum Notes {
    static let clapCount = 12
    static let tickCount = 10

    /// One struck partial: how high above the note, how loud, and how many seconds it takes to fade.
    private struct Partial {
        let ratio: Double
        let level: Double
        let fade: Double
        init(_ ratio: Double, _ level: Double, _ fade: Double) {
            self.ratio = ratio
            self.level = level
            self.fade = fade
        }
    }

    static func hertz(_ note: Int) -> Double { 440 * pow(2, Double(note - 69) / 12) }

    /// A five-note scale, so any notes that land together agree.
    static func scale(_ step: Int) -> Int { 45 + [0, 2, 5, 7, 9][step % 5] + 12 * (step / 5) }

    /// The two arms meeting: a struck note that falls into pitch, with a knock at the front.
    static func clap(_ step: Int, rate: Double) -> [Float] {
        var out = struck(rate, seconds: 1.7, hertz: hertz(scale(step + 5)), attack: 0.001, bend: 5, [
            Partial(1, 1, 0.34), Partial(2, 0.42, 0.2), Partial(2.98, 0.2, 0.11), Partial(5.02, 0.12, 0.05),
        ])
        add(struck(rate, seconds: 1.7, hertz: hertz(scale(step)), attack: 0.004, bend: 0, [Partial(1, 0.6, 0.4)]), to: &out, level: 1)
        add(noise(rate, seconds: 0.05, hertz: 2400, width: 0.5, fade: 0.008, seed: 7), to: &out, level: 0.55)
        return finished(out, peak: 0.85)
    }

    static func tick(_ step: Int, rate: Double) -> [Float] {
        finished(struck(rate, seconds: 0.22, hertz: hertz(scale(step + 14)), attack: 0.001, bend: 0, [
            Partial(1, 1, 0.05), Partial(2.76, 0.3, 0.02), Partial(5.4, 0.12, 0.01),
        ]), peak: 0.5)
    }

    static func jam(rate: Double) -> [Float] {
        var out = struck(rate, seconds: 0.5, hertz: 92, attack: 0.001, bend: 3, [
            Partial(1, 1, 0.09), Partial(1.47, 0.7, 0.06), Partial(2.09, 0.5, 0.04),
        ])
        add(noise(rate, seconds: 0.5, hertz: 420, width: 0.6, fade: 0.05, seed: 4), to: &out, level: 0.6)
        return finished(out, peak: 0.8)
    }

    /// Air rushing between the arms as they close. One second long; the mixer plays it faster to fit the swing.
    static func swell(rate: Double) -> [Float] {
        var out = noise(rate, seconds: 1, hertz: 500, width: 0.45, fade: 9, seed: 21, sweep: 9)
        let count = Double(out.count)
        for i in out.indices { out[i] *= pow(Double(i) / count, 2.2) }
        return finished(out, peak: 0.6)
    }

    static func burst(rate: Double) -> [Float] {
        var out = noise(rate, seconds: 3, hertz: 5200, width: 0.9, fade: 0.8, seed: 6, sweep: 0.06, attack: 0.002)
        var phase = 0.0
        for i in out.indices {
            let t = Double(i) / rate
            phase += 2 * .pi * (44 + 130 * exp(-t * 9)) / rate
            let low = sin(phase) + 0.35 * sin(2 * phase) + 0.2 * sin(3 * phase)
            out[i] = out[i] * 0.55 + low * exp(-t / 0.55)
        }
        return finished(out, peak: 0.95)
    }

    // MARK: Building blocks

    /// `bend` is how many semitones sharp the note starts before it falls into pitch.
    private static func struck(_ rate: Double, seconds: Double, hertz: Double, attack: Double, bend: Double, _ partials: [Partial]) -> [Double] {
        var out = [Double](repeating: 0, count: Int(rate * seconds))
        for partial in partials {
            let frequency = hertz * partial.ratio
            if frequency > rate * 0.42 { continue }
            let step = 2 * .pi * frequency / rate
            let fade = exp(-1 / (partial.fade * rate))
            let settle = exp(-1 / (0.035 * rate))
            var phase = 0.0
            var level = partial.level
            var sharp = bend * 0.0595
            for i in out.indices {
                phase += step * (1 + sharp)
                out[i] += sin(phase) * level
                level *= fade
                sharp *= settle
            }
        }
        let rise = attack * rate
        for i in 0..<min(out.count, Int(rise)) { out[i] *= 0.5 - 0.5 * cos(.pi * Double(i) / rise) }
        return out
    }

    /// Hiss through a band filter whose middle can slide: `sweep` is how many times higher it ends.
    private static func noise(_ rate: Double, seconds: Double, hertz: Double, width: Double, fade: Double, seed: UInt64, sweep: Double = 1, attack: Double = 0) -> [Double] {
        var out = [Double](repeating: 0, count: Int(rate * seconds))
        var state = seed
        var low = 0.0
        var band = 0.0
        for i in out.indices {
            let t = Double(i) / rate
            let middle = min(0.22, hertz * pow(sweep, t / seconds) / rate)
            let gain = 2 * sin(.pi * middle)
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let white = Double(state >> 40) / 8_388_608 - 1
            let high = white - low - width * band
            band += gain * high
            low += gain * band
            let rise = attack > 0 ? min(1, t / attack) : 1
            out[i] = band * exp(-t / fade) * rise
        }
        return out
    }

    private static func add(_ other: [Double], to out: inout [Double], level: Double) {
        for i in 0..<min(out.count, other.count) { out[i] += other[i] * level }
    }

    /// Sets the loudest point, and fades the last few milliseconds so the sound can't click as it ends.
    private static func finished(_ samples: [Double], peak: Double) -> [Float] {
        let loudest = samples.reduce(0) { max($0, abs($1)) }
        let gain = loudest > 0 ? peak / loudest : 0
        let tail = min(600, samples.count / 4)
        return samples.enumerated().map { i, value in
            let left = samples.count - i
            return Float(value * gain * (left < tail ? Double(left) / Double(tail) : 1))
        }
    }
}
