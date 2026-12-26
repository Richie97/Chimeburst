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
    /// Turns slowly, for anything that shimmers.
    var time: Float
    /// The ground behind the ring, and at the edges of the screen.
    var inner: SIMD4<Float>
    var outer: SIMD4<Float>
}

struct BeadPoint {
    var at: SIMD2<Float>
    var size: Float
    var heat: Float
    var color: SIMD4<Float>
    /// 1 in full light, less when a level goes dark.
    var light: Float
    /// 0 for a bead, 1 for a stone, 2 and up for each special bead.
    var kind: Float
    var unused = SIMD2<Float>(0, 0)
}

struct RingPoint {
    var at: SIMD2<Float>
    /// -1 on the inner side of the line, 1 on the outer.
    var side: Float
    /// 1 in the gold arc, -1 in the crack.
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
