import ChimeRules

/// A few words over the game: a line, and sometimes a sentence under it.
struct Notice: Equatable {
    var title = ""
    var detail = ""
    /// Changes every time, so the same words can appear twice in a row.
    var id = 0
}

extension Gift {
    var name: String {
        switch self {
        case .spare: "Spare"
        case .comet: "Comet"
        case .prism: "Prism"
        case .spark: "Spark"
        case .magnet: "Magnet"
        case .breaker: "Breaker"
        case .twin: "Twin"
        }
    }

    /// Shown the first time it turns up.
    var lesson: String {
        switch self {
        case .spare: "Clap right on the plus bead to get a clap back."
        case .comet: "It races round the ring. Catch it for a crowd of beads."
        case .prism: "Clap on it, and every bead you catch makes two more."
        case .spark: "Clap on it, and the beads you missed split too."
        case .magnet: "Clap on it, and the beads rush to that spot."
        case .breaker: "Clap on it to smash the stones into beads."
        case .twin: "Clap on it, and your next clap lands on both sides."
        }
    }
}

extension Twist {
    var lesson: String {
        switch self {
        case .current: "The beads stream round the ring here."
        case .rocks: "More stones. A clap on one jams."
        case .crack: "Beads escape through the crack, so be quick."
        case .tumble: "The beads fall to one side, and the side keeps turning."
        case .drift: "The gold arc won't stay still here."
        case .night: "The lights go out between claps. Remember where the beads were."
        }
    }
}

extension Notice {
    /// What to say as a level starts.
    static func opening(_ number: Int, _ level: Level) -> Notice {
        let isNewWorld = number > 1 && (number - 1) % Journey.worldLength == 0
        if let gift = Journey.newGift(in: number) { return Notice(title: gift.name, detail: gift.lesson) }
        if isNewWorld { return Notice(title: World.title(of: number), detail: level.twists.map(\.lesson).joined(separator: " ")) }
        switch level.kind {
        case .rush: return Notice(title: "Rush", detail: "Beat the clock. Clap as often as you like.")
        case .sharp: return Notice(title: "\(level.claps) claps", detail: "That's all you get, so make them count.")
        case .big: return Notice(title: "The big one", detail: "\(level.goal) beads to finish \(World.title(of: number)).")
        case .plain: break
        }
        switch number {
        case 1: return Notice(title: "Touch the ring", detail: "The arms clap where you touch, and every bead they catch multiplies.")
        case 3: return Notice(title: "Gold", detail: "Clap in the gold arc for more beads.")
        case 6: return Notice(title: "Stone", detail: "A clap on the dark stone jams.")
        default: return Notice(title: "Level \(number)")
        }
    }
}
