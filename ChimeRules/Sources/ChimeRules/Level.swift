/// What a level asks for. The app ships one for now.
public struct Level: Sendable, Equatable {
    /// Beads needed to burst the ring.
    public var goal: Int
    /// Claps allowed.
    public var claps: Int
    /// Beads in the ring at the start.
    public var start: Int
    /// Half-width of the gold arc in radians. 0 means no arc.
    public var arc: Float
    /// Dark stones that jam a clap.
    public var stones: Int

    public init(goal: Int, claps: Int, start: Int, arc: Float, stones: Int) {
        self.goal = goal
        self.claps = claps
        self.start = start
        self.arc = arc
        self.stones = stones
    }

    /// Level 5 of the web prototype: the easiest one that uses every rule.
    public static let first = Level(goal: 600, claps: 7, start: 10, arc: 0.45, stones: 1)
}
