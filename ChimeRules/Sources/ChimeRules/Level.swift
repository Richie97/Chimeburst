/// A bead with a power. Clap right on it and it opens.
public enum Gift: UInt8, Sendable, CaseIterable {
    /// One more clap, or a few more seconds in a rush.
    case spare
    /// Races round the ring, and breaks into a crowd of beads.
    case comet
    /// The clap that catches it makes two more of every bead.
    case prism
    /// Every bead the arms missed splits as well.
    case spark
    /// Pulls every bead to where the arms met.
    case magnet
    /// Smashes the stones into beads.
    case breaker
    /// The next clap lands on both sides of the ring.
    case twin
}

/// A rule that sets a world apart.
public enum Twist: UInt8, Sendable, CaseIterable {
    /// The beads stream round the ring.
    case current
    /// More dark stones.
    case rocks
    /// A crack in the ring lets beads out.
    case crack
    /// The beads fall to one side, and the side keeps turning.
    case tumble
    /// The gold arc never stops moving.
    case drift
    /// The lights go out between claps.
    case night
    /// The stones move to where the last clap was.
    case hunt
    /// Beads that claps keep missing burn out.
    case burnout
    /// A clap that jams on a stone makes another stone.
    case split
    /// The gold arc narrows with every clap that misses it.
    case shrink

    /// The rules of the first hundred levels, and the ones that only come after them.
    static let early: [Twist] = [.current, .rocks, .crack, .tumble, .drift, .night]
    static let late: [Twist] = [.hunt, .burnout, .split, .shrink]
}

/// What a level asks for.
public struct Level: Sendable, Equatable {
    public enum Kind: Sendable {
        case plain
        /// As many claps as you like, but against the clock.
        case rush
        /// Very few claps, and a crowd to start with.
        case sharp
        /// The last level of a world.
        case big
    }

    public var kind = Kind.plain
    public var twists: [Twist] = []
    /// Beads needed to burst the ring.
    public var goal: Int
    /// Claps allowed. Not used in a rush.
    public var claps: Int
    /// Seconds allowed in a rush, 0 in every other level.
    public var seconds: Float = 0
    /// Beads in the ring at the start.
    public var start: Int
    /// Half-width of the gold arc in radians. 0 means no arc.
    public var arc: Float = 0
    /// How fast the gold arc moves, in radians a second.
    public var arcDrift: Float = 0
    /// Dark stones that jam a clap.
    public var stones = 0
    /// Special beads, in the order they appear.
    public var gifts: [Gift] = []
    /// How many of them can be in the ring together.
    public var giftsAtOnce = 1
    /// How fast the beads stream round, in radians a second.
    public var current: Float = 0
    /// How strongly the beads fall to one side.
    public var weight: Float = 0
    /// Half-width of the crack in radians. 0 means no crack.
    public var crack: Float = 0
    /// How fast the stones hunt, in radians a second. 0 means they only circle.
    public var hunt: Float = 0
    /// How many claps in a row can miss a bead before it burns out. 0 means it never does.
    public var burnout = 0
    /// True if a jam makes another stone.
    public var splits = false
    /// True if the gold arc narrows when a clap misses it.
    public var shrinks = false
    /// Rings, one inside the other. Each has to be filled, and all but the last give `refill` claps as they break.
    public var rings = 1
    public var refill = 0

    public init(goal: Int, claps: Int, start: Int) {
        self.goal = goal
        self.claps = claps
        self.start = start
    }

    public var isRush: Bool { seconds > 0 }

    /// The round that plays itself behind the first screen.
    public static let demo: Level = {
        var level = Level(goal: 600, claps: 7, start: 10)
        level.arc = 0.45
        level.stones = 1
        return level
    }()
}
