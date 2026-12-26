import Foundation

/// The endless run of levels. A level is worked out from its number alone, so it is the same
/// for everyone and every time, and there is always a next one.
public enum Journey {
    public static let worldLength = 10

    /// The level where each special bead turns up for the first time.
    public static let arrivals: [(gift: Gift, level: Int)] = [
        (.spare, 4), (.comet, 7), (.prism, 9), (.spark, 12), (.magnet, 15), (.breaker, 18), (.twin, 23),
    ]

    /// The special bead that is new in this level, if there is one.
    public static func newGift(in number: Int) -> Gift? {
        arrivals.first { $0.level == number }?.gift
    }

    /// Level 1 is the first. `help` adds that many claps, for a player who is stuck.
    public static func level(_ number: Int, help: Int = 0) -> Level {
        let n = max(1, number)
        var random = SeededRandom(seed: UInt64(n) &* 1_000_003 &+ 17)
        func unit() -> Double { Double(random.unit()) }
        func whole(below limit: Int) -> Int { min(limit - 1, Int(unit() * Double(limit))) }

        let world = (n - 1) / worldLength
        let place = (n - 1) % worldLength
        /// Climbs from 0 toward 1, quickly at first.
        let growth = 1 - exp(-Double(n - 1) / 40)

        var level = Level(goal: 0, claps: 0, start: 0)
        level.kind = place == 4 ? .rush : place == 7 ? .sharp : place == 9 ? .big : .plain

        // The first world is plain. Each of the next six brings one twist, and later ones mix them.
        if world > 6 {
            let count = world <= 13 ? 2 : 2 + (unit() < 0.5 ? 1 : 0)
            var left = Twist.allCases
            for _ in 0..<count { level.twists.append(left.remove(at: whole(below: left.count))) }
        } else if world > 0 {
            level.twists = [Twist.allCases[world - 1]]
        }

        if n >= 3 { level.arc = Float(0.5 - 0.2 * growth + (unit() - 0.5) * 0.08) }
        if n >= 6 { level.stones = 1 }
        if n > 25 && unit() < 0.35 { level.stones = 2 }
        if level.twists.contains(.rocks) { level.stones = 2 + (world > 6 && unit() < 0.4 ? 1 : 0) }
        if level.twists.contains(.current) { level.current = Float((unit() < 0.5 ? -1 : 1) * (0.45 + 0.35 * growth)) }
        if level.twists.contains(.tumble) { level.weight = Float(120 + 90 * growth) }
        if level.twists.contains(.crack) { level.crack = Float(0.2 + 0.08 * growth) }
        if level.twists.contains(.drift) { level.arcDrift = Float((unit() < 0.5 ? -1 : 1) * (0.5 + 0.4 * growth)) }

        // A breaker is no use where there is nothing to break.
        let known = arrivals.filter { $0.level <= n && ($0.gift != .breaker || level.stones > 0) }.map(\.gift)
        if !known.isEmpty {
            let count = level.kind == .big ? 4 : level.kind == .sharp ? 2 : 2 + whole(below: 2)
            var left = known
            if let new = newGift(in: n), let i = left.firstIndex(of: new) { level.gifts.append(left.remove(at: i)) }
            while level.gifts.count < count && !left.isEmpty { level.gifts.append(left.remove(at: whole(below: left.count))) }
            if level.kind == .big || (world >= 4 && unit() < 0.4) { level.giftsAtOnce = 2 }
        }

        // The claps come first, and the goal is what a good player reaches with them.
        let slack = 0.35 + 1.35 * exp(-Double(n - 1) / 12) + (unit() - 0.5) * 0.4 + (n == 1 ? 0.6 : 0)
        var cost = 0.55
        if level.stones > 0 { cost += 0.5 * Double(level.stones) }
        if level.crack > 0 { cost += 0.25 }
        if level.weight > 0 { cost -= 0.45 }
        if !level.gifts.isEmpty { cost -= 0.35 }
        level.start = 8 + whole(below: 7)
        var claps = 5 + whole(below: n < 20 ? 2 : 3)
        var top = 1500.0
        switch level.kind {
        case .plain:
            if n == 1 { claps = 6 }
        case .sharp:
            claps = 3
            level.start = 50 + whole(below: 50)
        case .big:
            claps = 8
            top = 2400
        case .rush:
            claps = 5 + whole(below: 2)
            level.start = 12 + whole(below: 8)
            top = 1200
        }
        let bonus = level.kind == .sharp ? 0.25 : 0 // the crowd is there from the start
        func reach(_ claps: Int) -> Double { Double(level.start) * exp(0.95 * max(1.1, Double(claps) + bonus - slack - cost)) }
        while reach(claps) > top && claps > 4 { claps -= 1 }
        let goal = min(top, reach(claps))
        let round = goal < 200 ? 10.0 : goal < 1000 ? 25 : 50
        level.goal = max(50, Int((goal / round).rounded() * round))
        if level.kind == .rush {
            level.seconds = Float((Double(claps) * 1.3 + 1).rounded()) + Float(help * 3)
        } else {
            level.claps = claps + help
        }
        return level
    }
}
