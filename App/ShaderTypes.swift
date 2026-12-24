import simd

// These match the structs at the top of Shaders.metal, field for field.

struct SceneUniforms {
    /// Size of the screen in game units.
    var size: SIMD2<Float>
    /// The hub, in game units.
    var hub: SIMD2<Float>
    /// Pixels in one game unit.
    var scale: Float
    /// How warm the ground glows, 0 to 1.
    var glow: Float
    /// How close the ring is to bursting, 0 to 1.
    var pressure: Float
    var unused: Float = 0
}

struct BeadPoint {
    var at: SIMD2<Float>
    var size: Float
    var heat: Float
    /// Red, green, blue, and 1 for a stone or 0 for a bead.
    var color: SIMD4<Float>
}

struct RingPoint {
    var at: SIMD2<Float>
    /// -1 on the inner side of the line, 1 on the outer.
    var side: Float
    /// 1 in the gold arc.
    var gold: Float
}

struct Patch {
    enum Kind: Float { case arm = 0, ripple = 1, light = 2, hub = 3 }

    var at: SIMD2<Float>
    var extent: SIMD2<Float>
    var angle: Float
    var kind: Float
    var a: Float
    var b: Float
    /// Red, green, blue and strength.
    var color: SIMD4<Float>
}
