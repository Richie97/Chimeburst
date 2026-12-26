/// Small repeatable random source, so a test can replay a round exactly.
public struct SeededRandom: Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    /// SplitMix64.
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// 0 up to, but not including, 1.
    public mutating func unit() -> Float { Float(next() >> 40) / 16_777_216 }

    /// Between -half and +half.
    public mutating func spread(_ half: Float) -> Float { (unit() - 0.5) * 2 * half }
}
