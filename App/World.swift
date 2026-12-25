import ChimeRules
import Foundation
import simd

/// The look and the key of ten levels. The eight worlds come round again and again.
struct World {
    let name: String
    /// The two bead colors.
    let beads: (SIMD3<Float>, SIMD3<Float>)
    /// The ground behind the ring and at the edges of the screen.
    let ground: (SIMD3<Float>, SIMD3<Float>)
    /// Semitones above the first world.
    let key: Int

    /// How much faster the first world's sounds play to be in this key.
    var pitch: Float { pow(2, Float(key) / 12) }

    static let all = [
        World(name: "Ember", beads: (SIMD3(1, 0.36, 0.10), SIMD3(0.10, 0.71, 1)), ground: (SIMD3(0.105, 0.055, 0.135), SIMD3(0.045, 0.024, 0.066)), key: 0),
        World(name: "Tide", beads: (SIMD3(0.10, 0.84, 0.76), SIMD3(1, 0.66, 0.38)), ground: (SIMD3(0.02, 0.088, 0.135), SIMD3(0.01, 0.036, 0.066)), key: -2),
        World(name: "Moss", beads: (SIMD3(0.60, 0.88, 0.20), SIMD3(1, 0.45, 0.55)), ground: (SIMD3(0.04, 0.094, 0.066), SIMD3(0.018, 0.045, 0.034)), key: 3),
        World(name: "Dusk", beads: (SIMD3(0.70, 0.45, 1), SIMD3(1, 0.58, 0.22)), ground: (SIMD3(0.098, 0.05, 0.165), SIMD3(0.04, 0.02, 0.082)), key: -4),
        World(name: "Honey", beads: (SIMD3(1, 0.68, 0.10), SIMD3(0.36, 0.62, 1)), ground: (SIMD3(0.125, 0.072, 0.03), SIMD3(0.058, 0.032, 0.015)), key: 5),
        World(name: "Frost", beads: (SIMD3(0.60, 0.89, 1), SIMD3(1, 0.40, 0.60)), ground: (SIMD3(0.055, 0.088, 0.145), SIMD3(0.024, 0.04, 0.074)), key: 2),
        World(name: "Orchid", beads: (SIMD3(1, 0.38, 0.78), SIMD3(0.34, 0.92, 0.60)), ground: (SIMD3(0.125, 0.04, 0.105), SIMD3(0.058, 0.018, 0.052)), key: -5),
        World(name: "Storm", beads: (SIMD3(0.44, 0.58, 1), SIMD3(0.98, 0.88, 0.34)), ground: (SIMD3(0.068, 0.074, 0.098), SIMD3(0.03, 0.032, 0.047)), key: 1),
    ]

    private static func index(for number: Int) -> Int { (max(1, number) - 1) / Journey.worldLength }

    static func of(_ number: Int) -> World { all[index(for: number) % all.count] }

    /// "Tide" the first time round, "Tide 2" the second.
    static func title(of number: Int) -> String {
        let lap = index(for: number) / all.count + 1
        return lap == 1 ? of(number).name : "\(of(number).name) \(lap)"
    }
}

extension Gift {
    var color: SIMD3<Float> {
        switch self {
        case .spare: SIMD3(1, 0.79, 0.24)
        case .comet: SIMD3(1, 0.95, 0.86)
        case .prism: SIMD3(0.80, 0.58, 1)
        case .spark: SIMD3(1, 0.55, 0.20)
        case .magnet: SIMD3(1, 0.33, 0.38)
        case .breaker: SIMD3(0.55, 0.95, 0.55)
        case .twin: SIMD3(0.35, 0.86, 1)
        }
    }
}
