import Foundation

public struct Bead: Sendable {
    public var x: Float = 0
    public var y: Float = 0
    public var vx: Float = 0
    public var vy: Float = 0
    /// 1 just after a clap, fading to 0. Drawing uses it to turn beads white.
    public var heat: Float = 0
    public var size: Float = 0
    /// 0 or 1: which of the two bead colors.
    public var tint: UInt8 = 0
    public var isStone = false
    /// The power inside, if this is a special bead.
    public var gift: Gift?
    /// True while the bead is held between the closing arms.
    public var isCaught = false
    /// Claps in a row that missed this bead, in a level where beads burn out.
    public var missed = 0
    /// Set when the bead is about to be taken out of the ring.
    var exit: Exit?

    enum Exit: UInt8 {
        /// Out through the crack.
        case crack
        /// Burned out where it is.
        case burnout
        /// Thrown out as an outer ring breaks.
        case shell
    }

    /// Stones and special beads are larger, and the arms pass over them.
    var isBig: Bool { isStone || gift != nil }
}

/// A bead that is out of the ring, kept only so it can be drawn as it fades.
public struct Escape: Sendable {
    public var x: Float
    public var y: Float
    public var vx: Float
    public var vy: Float
    public var tint: UInt8
    /// 1 as it leaves, fading to 0.
    public var life: Float
}

public struct Ripple: Sendable {
    public var x: Float
    public var y: Float
    public var radius: Float
    public var limit: Float
}

public struct Clap: Sendable, Equatable {
    public var angle: Float
    public var caught: Int
    public var made: Int
    public var jammed: Bool
    public var inArc: Bool
    /// Claps in a row inside the gold arc.
    public var streak: Int
    /// 1 for the first clap of the round.
    public var number: Int
    /// Special beads that opened.
    public var gifts: [Gift] = []
    /// True if the clap jammed and made another stone.
    public var split = false
}

public enum GameEvent: Sendable, Equatable {
    /// The arms set off and will meet after this many seconds.
    case swing(seconds: Float)
    case clap(Clap)
    /// A bead hit the ring at this x position and speed.
    case tick(x: Float, speed: Float)
    /// A special bead has come into the ring.
    case gift(Gift)
    /// A bead got out through the crack at this x position.
    case leak(x: Float)
    /// An outer ring broke, and there is another inside it.
    case shell
    /// The last ring has reached its goal and is about to go.
    case full
    case burst
    case lost
}

/// The whole game with no drawing and no sound.
/// Positions are measured from the hub, x to the right and y down.
public final class Simulation {
    public enum State: Sendable { case playing, full, won, lost }
    public enum Phase: Sendable { case resting, closing, springing }

    public static let ringRadius: Float = 166
    public static let innerRadius: Float = 54
    /// Call `step` with this length of time.
    public static let stepLength: Float = 1 / 120

    static let nodes = 96
    static let pinch: Float = 0.5
    static let shut: Float = 0.1
    static let rest: Float = 2.62
    static let stoneSize: Float = 17
    static let giftSize: Float = 24
    static let mostStones = 5

    public let level: Level
    /// How wide an ordinary bead is. The ring looks full when it holds the goal.
    public let beadSize: Float
    public private(set) var state = State.playing
    public private(set) var phase = Phase.resting
    public private(set) var claps: Int
    public private(set) var used = 0
    public private(set) var streak = 0
    public private(set) var biggest = 0
    /// Beads in the ring, stones left out.
    public private(set) var count = 0
    /// Every bead and stone. Only the first `total` of `beads` are in use.
    public private(set) var total = 0
    public let beads: UnsafeMutablePointer<Bead>
    public private(set) var ripples: [Ripple] = []
    /// 0 to 1, how close the ring is to bursting, smoothed for drawing.
    public private(set) var pressure: Float = 0
    public private(set) var flash: Float = 0
    /// Middle of the gold arc, if the level has one.
    public private(set) var arc: Float?
    /// Half-width of the gold arc now. It starts as wide as the level says.
    public private(set) var arcWidth: Float = 0
    /// Rings still to break, the one the beads are in included.
    public private(set) var ringsLeft: Int
    /// Where the last clap was, once there has been one. Hunting stones go there.
    public private(set) var lastClap: Float?
    /// Where the arms will meet, or last met.
    public private(set) var aim: Float = .pi / 2
    /// The two arms. The beads they will catch are on the way round from `armA` up to `armB`.
    public private(set) var armA: Float = -.pi / 2 - 0.5
    public private(set) var armB: Float = -.pi / 2 + 0.5
    /// Seconds since the round began.
    public private(set) var time: Float = 0
    /// Seconds left in a rush.
    public private(set) var timeLeft: Float
    /// True while the clock waits for the player to touch the ring again.
    private var clockWaits = false
    /// Middle of the crack, if the level has one.
    public private(set) var crack: Float?
    public private(set) var escapes: [Escape] = []
    /// True when the next clap will land on both sides.
    public private(set) var isTwinned = false
    /// Seconds the magnet still pulls, and where to.
    public private(set) var pullLeft: Float = 0
    public private(set) var pullAngle: Float = 0
    /// Which way the beads fall, in a level that tips them.
    public private(set) var tilt: Float = .pi / 2
    /// Seconds since the last clap.
    public private(set) var sinceClap: Float = 9

    /// 0 to 1 while the arms are closing.
    public var closing: Float { phase == .closing && span > 0 ? 1 - max(0, left) / span : 0 }

    private let capacity: Int
    private let room: Int
    private var random: SeededRandom
    private var events: [GameEvent] = []
    private var speedA: Float = 0
    private var speedB: Float = 0
    private var left: Float = 0
    private var span: Float = 0
    private var spreadNow: Float = 0.5
    private var springTime: Float = 0
    private var queued: Float?
    private var fuse: Float = 0
    private var giftsToCome: ArraySlice<Gift>
    private var giftCount = 0
    private var crackWait: Float = 0
    private var stoneSpin: Float
    private var edge: [Float]
    private var edgeSpeed: [Float]
    private var edgePush: [Float]
    private var head: [Int32] = []
    private var next: [Int32]

    public init(level: Level, seed: UInt64) {
        var random = SeededRandom(seed: seed)
        let room = Int((Float(level.goal) * 1.12).rounded()) + level.stones + level.gifts.count + (level.splits ? Self.mostStones : 0)
        let capacity = room + level.start + level.stones + 8
        let beads = UnsafeMutablePointer<Bead>.allocate(capacity: capacity)
        beads.initialize(repeating: Bead(), count: capacity)
        self.level = level
        self.room = room
        self.capacity = capacity
        self.beads = beads
        claps = level.claps
        timeLeft = level.seconds
        ringsLeft = level.rings
        arcWidth = level.arc
        giftsToCome = level.gifts[...]
        // Beads are sized so the ring looks full at the goal.
        let share = 0.62 * Simulation.ringRadius * Simulation.ringRadius * Float.pi / Float(level.goal)
        beadSize = min(17, share.squareRoot())
        next = [Int32](repeating: -1, count: capacity)
        edge = [Float](repeating: Simulation.ringRadius, count: Simulation.nodes)
        edgeSpeed = [Float](repeating: 0, count: Simulation.nodes)
        edgePush = [Float](repeating: 0, count: Simulation.nodes)
        stoneSpin = random.unit() < 0.5 ? -0.2 : 0.2
        self.random = random

        for k in 0..<level.start {
            let a = Float.pi / 2 + self.random.spread(1.3)
            let r = 40 + self.random.unit() * 105
            add(x: cos(a) * r, y: sin(a) * r, tint: UInt8(k % 2))
        }
        for _ in 0..<level.stones {
            let a = self.random.unit() * fullTurn
            let r = 100 + self.random.unit() * 45
            let i = add(x: cos(a) * r, y: sin(a) * r, tint: 0)
            beads[i].isStone = true
            beads[i].size = Self.stoneSize
            count -= 1
        }
        if level.arc > 0 { arc = self.random.unit() * fullTurn }
        if level.crack > 0 { crack = self.random.unit() * fullTurn }
        for _ in 0..<level.giftsAtOnce { sendGift() }
    }

    deinit {
        beads.deinitialize(count: capacity)
        beads.deallocate()
    }

    // MARK: Playing

    /// Swings the arms round to meet at this angle. Returns false when the press can't count.
    @discardableResult
    public func press(at angle: Float) -> Bool {
        guard state == .playing, claps > 0 || level.isRush, phase != .closing else { return false }
        clockWaits = false
        if phase == .springing && springTime < 0.22 {
            queued = angle
            return true
        }
        queued = nil
        aim = angle
        phase = .closing
        // If the aim lies behind the arms, they come round the other way.
        if turned(angle - armA) > turned(armB - armA) { swap(&armA, &armB) }
        let far = max(turned(angle - armA), turned(armB - angle))
        span = min(1.05, max(0.36, far / 3.1))
        left = span
        events.append(.swing(seconds: span))
        return true
    }

    /// Stops the clock of a rush until the next press, for when the player's hands are busy with the phone.
    public func pauseClock() {
        clockWaits = true
    }

    /// Bends the meeting point while the arms swing. It has to stay between them.
    public func steer(to angle: Float) {
        guard phase == .closing, left >= 0.1 else {
            if queued != nil { queued = angle }
            return
        }
        let gap = turned(armB - armA)
        let at = turned(angle - armA)
        if at > 0.12 && at < gap - 0.12 { aim = angle }
    }

    /// Moves the game on by one `stepLength` and returns what happened.
    public func step() -> [GameEvent] {
        let dt = Self.stepLength
        time += dt
        sinceClap += dt
        flash *= exp(-dt * (state == .won ? 2.6 : 7))
        let fill = min(1, Float(count) / Float(level.goal))
        pressure += (fill - pressure) * (1 - exp(-dt * 5))
        for i in ripples.indices {
            ripples[i].radius += (ripples[i].limit - ripples[i].radius) * (1 - exp(-dt * 5)) + 20 * dt
        }
        ripples.removeAll { $0.radius >= $0.limit - 1 }
        moveExtras(dt)

        if state == .full {
            fuse -= dt
            if fuse <= 0 { burst() }
        }
        if state == .won {
            scatter(dt)
        } else {
            let met = moveArms(dt)
            moveBeads(dt)
            separate()
            keepInside()
            moveEdge(dt)
            letGo()
            if met { clap() }
        }
        let isOut = level.isRush ? timeLeft <= 0 : claps == 0 && sinceClap > 1.1
        if state == .playing && phase != .closing && (isOut || count == 0) {
            state = .lost
            events.append(.lost)
        }
        defer { events.removeAll(keepingCapacity: true) }
        return events
    }

    /// Distance from the hub to the ring at this angle.
    public func edgeRadius(at angle: Float) -> Float {
        let f = turned(angle) / fullTurn * Float(Self.nodes)
        let i = Int(f) % Self.nodes
        let u = f - Float(Int(f))
        let p0 = edge[(i + Self.nodes - 1) % Self.nodes]
        let p1 = edge[i]
        let p2 = edge[(i + 1) % Self.nodes]
        let p3 = edge[(i + 2) % Self.nodes]
        let c1 = p2 - p0
        let c2 = 2 * p0 - 5 * p1 + 4 * p2 - p3
        let c3 = 3 * (p1 - p2) + p3 - p0
        return p1 + 0.5 * u * (c1 + u * (c2 + u * c3))
    }

    /// 1 inside the gold arc, 0 outside, with a soft edge.
    public func arcWeight(at angle: Float) -> Float {
        guard let arc else { return 0 }
        return max(0, min(1, (arcWidth - abs(wrapped(angle - arc))) / 0.06 + 0.5))
    }

    /// 1 inside the crack, 0 outside, with a soft edge.
    public func crackWeight(at angle: Float) -> Float {
        guard let crack, state == .playing else { return 0 }
        return max(0, min(1, (level.crack - abs(wrapped(angle - crack))) / 0.05 + 0.5))
    }

    // MARK: Rules

    @discardableResult
    private func add(x: Float, y: Float, tint: UInt8) -> Int {
        let i = total
        beads[i] = Bead(x: x, y: y, vx: random.spread(15), vy: random.spread(15), size: beadSize, tint: tint)
        total += 1
        count += 1
        return i
    }

    /// The next special bead comes out of the hub, if there is room for one more.
    private func sendGift() {
        guard giftCount < level.giftsAtOnce, total < room, let gift = giftsToCome.popFirst() else { return }
        let a = random.unit() * fullTurn
        let i = add(x: cos(a) * 70, y: sin(a) * 70, tint: 0)
        beads[i].gift = gift
        beads[i].size = Self.giftSize
        beads[i].heat = 1
        beads[i].vx = cos(a) * 90
        beads[i].vy = sin(a) * 90
        count -= 1 // it joins the count when it opens
        giftCount += 1
        events.append(.gift(gift))
    }

    private func clap() {
        let inArc = arc.map { abs(wrapped(aim - $0)) < arcWidth + 0.06 } ?? false
        let before = total
        var caught = 0
        let stone = (0..<before).first { beads[$0].isCaught && beads[$0].isStone }
        let jammed = stone != nil

        // Special beads turn into ordinary ones as they open. A jammed clap opens none.
        var opened: [(gift: Gift, x: Float, y: Float)] = []
        if !jammed {
            for i in 0..<before where beads[i].isCaught {
                guard let gift = beads[i].gift else { continue }
                opened.append((gift, beads[i].x, beads[i].y))
                beads[i].gift = nil
                beads[i].size = beadSize
                count += 1
                giftCount -= 1
            }
        }
        let isDouble = isTwinned && !jammed
        if isDouble { isTwinned = false }
        let otherSide = aim + .pi
        let prisms = opened.reduce(0) { $0 + ($1.gift == .prism ? 1 : 0) }
        let copies = jammed ? 0 : (inArc ? 3 : 2) + 2 * prisms
        let color = UInt8(used & 1)
        var made = 0
        for i in 0..<before {
            var side = aim
            if !beads[i].isCaught {
                if level.burnout > 0 && !jammed && !beads[i].isBig { beads[i].missed += 1 }
                guard isDouble, !beads[i].isBig else { continue }
                let r2 = beads[i].x * beads[i].x + beads[i].y * beads[i].y
                guard r2 > Self.innerRadius * Self.innerRadius,
                      abs(wrapped(atan2(beads[i].y, beads[i].x) - otherSide)) < Self.pinch
                else { continue }
                side = otherSide
            }
            beads[i].isCaught = false
            beads[i].missed = 0
            beads[i].heat = jammed ? 0.4 : 1
            if beads[i].isStone {
                beads[i].vx = 0
                beads[i].vy = 0
                continue
            }
            throwInward(i, from: side)
            if beads[i].gift != nil { continue }
            caught += 1
            if !jammed { beads[i].tint = color }
            for _ in 0..<copies where total < room {
                let j = add(x: beads[i].x + random.spread(4.5), y: beads[i].y + random.spread(4.5), tint: color)
                beads[j].heat = 1
                throwInward(j, from: side)
                made += 1
            }
        }
        for item in opened { made += open(item.gift, x: item.x, y: item.y, tint: color) }

        if !level.isRush { claps = max(0, claps - 1) }
        used += 1
        sinceClap = 0
        lastClap = aim
        biggest = max(biggest, made)
        streak = inArc && made > 0 ? streak + 1 : 0
        ripples.append(Ripple(x: cos(aim) * 120, y: sin(aim) * 120, radius: 8, limit: 60 + 90 * min(1, Float(caught) / 60)))
        flash = max(flash, jammed ? 0.05 : 0.12 + 0.3 * min(1, Float(caught) / 200))
        let fill = min(1, Float(count) / Float(level.goal))
        for k in 0..<Self.nodes {
            let away = abs(wrapped(Float(k) / Float(Self.nodes) * fullTurn - aim))
            if away < 0.6 { edgeSpeed[k] += (0.6 - away) * (120 + 200 * fill) }
        }
        let report = events.count
        events.append(.clap(Clap(angle: aim, caught: caught, made: made, jammed: jammed, inArc: inArc, streak: streak, number: used, gifts: opened.map(\.gift))))

        phase = .springing
        springTime = 0
        spreadNow = Self.shut
        if let old = arc {
            let way: Float = random.unit() < 0.5 ? -1 : 1
            arc = turned(old + (1.3 + random.unit() * 2.4) * way)
            if level.shrinks && !jammed { arcWidth = inArc ? level.arc : max(level.arc * 0.4, arcWidth * 0.75) }
        }
        if isDouble { ripples.append(Ripple(x: cos(otherSide) * 120, y: sin(otherSide) * 120, radius: 8, limit: 120)) }
        if let stone, splitStone(stone), case .clap(var clap) = events[report] {
            clap.split = true
            events[report] = .clap(clap)
        }
        if level.burnout > 0 {
            for i in 0..<total where !beads[i].isBig && beads[i].missed >= level.burnout { beads[i].exit = .burnout }
        }
        if count < level.goal {
            sendGift()
        } else if ringsLeft > 1 {
            breakShell()
            sendGift()
        } else {
            state = .full
            fuse = 0.55
            events.append(.full)
        }
    }

    /// A jam throws another stone across the ring. Returns false when there are enough already.
    private func splitStone(_ stone: Int) -> Bool {
        guard level.splits, total < room, (0..<total).filter({ beads[$0].isStone }).count < Self.mostStones else { return false }
        let i = add(x: beads[stone].x, y: beads[stone].y, tint: 0)
        count -= 1
        beads[i].isStone = true
        beads[i].size = Self.stoneSize
        beads[i].heat = 1
        let way = aim + .pi + random.spread(0.6)
        beads[i].vx = cos(way) * 380
        beads[i].vy = sin(way) * 380
        return true
    }

    /// The outer ring goes and takes most of the beads with it. One in eight stays to fill the next.
    private func breakShell() {
        ringsLeft -= 1
        claps += level.refill
        var k = 0
        for i in 0..<total where !beads[i].isBig {
            if k % 8 != 0 { beads[i].exit = .shell }
            k += 1
        }
        flash = max(flash, 0.7)
        ripples.append(Ripple(x: 0, y: 0, radius: 120, limit: 330))
        events.append(.shell)
    }

    /// What each special bead does. Returns how many beads it made.
    private func open(_ gift: Gift, x: Float, y: Float, tint: UInt8) -> Int {
        let before = total
        switch gift {
        case .spare:
            if level.isRush { timeLeft += 3 } else { claps += 1 }
        case .prism:
            break // counted with the clap that caught it
        case .magnet:
            pullLeft = 3.5
            pullAngle = aim
        case .twin:
            isTwinned = true
        case .comet:
            for _ in 0..<max(15, level.goal / 10) where total < room {
                let j = add(x: x + random.spread(9), y: y + random.spread(9), tint: tint)
                beads[j].heat = 1
                throwInward(j, from: aim)
            }
        case .spark:
            for i in 0..<before where !beads[i].isBig && beads[i].heat < 0.99 && total < room {
                beads[i].heat = 0.9
                beads[i].missed = 0
                let j = add(x: beads[i].x + random.spread(4), y: beads[i].y + random.spread(4), tint: beads[i].tint)
                beads[j].heat = 0.9
            }
        case .breaker:
            for i in 0..<before where beads[i].isStone {
                beads[i].isStone = false
                beads[i].size = beadSize
                beads[i].heat = 1
                beads[i].tint = tint
                count += 1
                ripples.append(Ripple(x: beads[i].x, y: beads[i].y, radius: 6, limit: 70))
                for _ in 0..<max(5, level.goal / 50) where total < room {
                    let j = add(x: beads[i].x + random.spread(8), y: beads[i].y + random.spread(8), tint: tint)
                    beads[j].heat = 1
                    beads[j].vx = random.spread(260)
                    beads[j].vy = random.spread(260)
                }
            }
        }
        return total - before
    }

    /// Takes out the beads that reached the crack, burned out or went with an outer ring.
    private func letGo() {
        var i = 0
        while i < total {
            guard let exit = beads[i].exit else {
                i += 1
                continue
            }
            let bead = beads[i]
            let r = max(1, (bead.x * bead.x + bead.y * bead.y).squareRoot())
            let speed: Float = exit == .crack ? 130 : exit == .shell ? 330 : 0
            escapes.append(Escape(x: bead.x, y: bead.y, vx: bead.x / r * speed + bead.vx * 0.3, vy: bead.y / r * speed + bead.vy * 0.3, tint: bead.tint, life: exit == .burnout ? 0.6 : 1))
            if exit == .crack { events.append(.leak(x: bead.x)) }
            total -= 1
            count -= 1
            beads[i] = beads[total]
        }
    }

    private func throwInward(_ i: Int, from side: Float) {
        let speed = 170 + 520 * random.unit() * random.unit()
        let way = side + .pi + random.spread(0.95)
        beads[i].vx = cos(way) * speed
        beads[i].vy = sin(way) * speed
    }

    private func burst() {
        state = .won
        flash = 1
        for i in 0..<total {
            let d = (beads[i].x * beads[i].x + beads[i].y * beads[i].y).squareRoot() + 1
            let speed = 120 + 420 * random.unit() + d * 1.2
            let way = atan2(beads[i].y, beads[i].x) + random.spread(0.55)
            beads[i].vx = cos(way) * speed
            beads[i].vy = sin(way) * speed - 60
            beads[i].heat = 1
            beads[i].isCaught = false
        }
        ripples.append(Ripple(x: 0, y: 0, radius: 30, limit: 430))
        ripples.append(Ripple(x: 0, y: 0, radius: 5, limit: 260))
        events.append(.burst)
    }

    // MARK: Motion

    /// The clock, the gold arc, the crack and everything else that moves by itself.
    private func moveExtras(_ dt: Float) {
        for i in escapes.indices {
            escapes[i].x += escapes[i].vx * dt
            escapes[i].y += escapes[i].vy * dt
            escapes[i].life -= dt * 1.6
        }
        escapes.removeAll { $0.life <= 0 }
        pullLeft = max(0, pullLeft - dt)
        crackWait -= dt
        tilt = turned(tilt + 0.3 * dt)
        if let old = arc { arc = turned(old + level.arcDrift * dt) }
        if let old = crack { crack = turned(old + 0.16 * dt) }
        // The clock waits for the first clap.
        if level.isRush && state == .playing && used > 0 && !clockWaits { timeLeft = max(0, timeLeft - dt) }
    }

    /// Returns true on the step when the arms meet.
    private func moveArms(_ dt: Float) -> Bool {
        let a0 = armA
        let b0 = armB
        var met = false
        switch phase {
        case .closing:
            left -= dt
            let gapA = max(0, turned(aim - armA) - Self.shut)
            let gapB = max(0, turned(armB - aim) - Self.shut)
            let share = left > 0 ? min(1, dt * 0.62 / left) : 1
            // A gap of nearly a full turn means the arm is already a hair past the aim.
            armA += gapA > 6 ? 0 : gapA * share
            armB -= gapB > 6 ? 0 : gapB * share
            met = left <= 0
        case .springing:
            springTime += dt
            let want = Self.rest - (Self.rest - Self.shut) * exp(-springTime * 1.55)
            armA -= want - spreadNow
            armB += want - spreadNow
            spreadNow = want
            if let angle = queued, springTime >= 0.22 {
                queued = nil
                press(at: angle)
            } else if springTime > 2.6 {
                phase = .resting
            }
        case .resting:
            break
        }
        speedA = wrapped(armA - a0) / dt
        speedB = wrapped(armB - b0) / dt
        // A queued press can swap the arms' names, which is not movement.
        if abs(speedA) > 60 || abs(speedB) > 60 {
            speedA = 0
            speedB = 0
        }
        return met
    }

    private func moveBeads(_ dt: Float) {
        let isClosing = phase == .closing
        let half: Float = isClosing ? max(turned(aim - armA), turned(armB - aim)) : 9
        let isPinching = isClosing && half < Self.pinch
        let gap = turned(armB - armA)
        let drag = exp(-dt * 1.7)
        let cool = exp(-dt * 2.1)
        for k in 0..<Self.nodes { edgePush[k] = 0 }
        let fallX = cos(tilt) * level.weight * dt
        let fallY = sin(tilt) * level.weight * dt
        let stream = level.current * dt * 1.7
        let magnetX = cos(pullAngle) * 118
        let magnetY = sin(pullAngle) * 118

        for i in 0..<total {
            var b = beads[i]
            b.vx *= drag
            b.vy *= drag
            b.heat *= cool
            if !b.isBig { // a gentle push off the hub, so beads don't settle where the arms can't reach
                let near = 150 * max(0, 1 - (b.x * b.x + b.y * b.y).squareRoot() / 135)
                b.vx += b.x / 60 * near * dt * 1.6
                b.vy += b.y / 60 * near * dt * 1.6
                b.vx += fallX - b.y * stream
                b.vy += fallY + b.x * stream
                if pullLeft > 0 {
                    let mx = magnetX - b.x
                    let my = magnetY - b.y
                    let distance = (mx * mx + my * my).squareRoot() + 12
                    b.vx += mx / distance * 520 * dt
                    b.vy += my / distance * 520 * dt
                }
            }
            var x = b.x + b.vx * dt
            var y = b.y + b.vy * dt
            var r = (x * x + y * y).squareRoot() + 0.0001

            if b.isBig { // these circle by themselves, and only a clap right on them catches them
                let isComet = b.gift == .comet
                var spin = stoneSpin
                if b.isStone, level.hunt > 0, let lastClap {
                    spin = level.hunt * max(-1, min(1, wrapped(lastClap - atan2(y, x)) * 2.5))
                }
                let turn = (isComet ? 1.3 : b.isStone ? spin : stoneSpin * -0.8) * dt
                let settle = ((isComet ? 134 : 112) / r - 1) * dt * 2
                let sx = x - y * turn + x * settle
                let sy = y + x * turn + y * settle
                x = sx
                y = sy
                r = (x * x + y * y).squareRoot() + 0.0001
                let width: Float = b.isStone ? 0.3 : 0.34
                if isPinching && half < width && abs(wrapped(atan2(y, x) - aim)) < width { b.isCaught = true }
            } else if r > Self.innerRadius - 4 {
                var a = atan2(y, x)
                let w = (5 + b.size / 2) / r
                var pushed: Float = 0
                sweep(&a, width: w, arm: armA, speed: speedA, dt: dt, pushed: &pushed)
                sweep(&a, width: w, arm: armB, speed: speedB, dt: dt, pushed: &pushed)
                if isPinching && !b.isCaught && turned(a - armA) < gap + 0.02 { b.isCaught = true }
                if b.isCaught {
                    let limit = half - w * 0.5
                    a = limit > 0 ? aim + max(-limit, min(limit, wrapped(a - aim))) : aim
                    b.heat = min(1, b.heat + dt * 7)
                    r = max(r, Self.innerRadius + 3)
                }
                x = cos(a) * r
                y = sin(a) * r
                if pushed != 0 {
                    let along = pushed * r * 0.55
                    b.vx = b.vx * 0.5 - sin(a) * along * 0.5
                    b.vy = b.vy * 0.5 + cos(a) * along * 0.5
                }
            }

            let f = turned(atan2(y, x)) / fullTurn * Float(Self.nodes)
            let k0 = Int(f) % Self.nodes
            let k1 = (k0 + 1) % Self.nodes
            let u = f - Float(Int(f))
            let limit = edge[k0] * (1 - u) + edge[k1] * u - b.size / 2 - 1
            if r > limit {
                let push = min(6, r - limit) * (b.isStone ? 2 : 1)
                edgePush[k0] += push * (1 - u)
                edgePush[k1] += push * u
                x *= limit / r
                y *= limit / r
                let out = (b.vx * x + b.vy * y) / limit
                if out > 0 {
                    b.vx -= 1.5 * out * x / limit
                    b.vy -= 1.5 * out * y / limit
                    if out > 90 { events.append(.tick(x: x, speed: out)) }
                }
                if let crack, crackWait <= 0, state == .playing, !b.isBig, !b.isCaught,
                   abs(wrapped(atan2(y, x) - crack)) < level.crack {
                    b.exit = .crack
                    crackWait = 1 / (3 + Float(level.goal) * 0.02)
                }
            }
            b.x = x
            b.y = y
            beads[i] = b
        }
    }

    /// An arm carries beads along on the side it is moving toward.
    private func sweep(_ a: inout Float, width w: Float, arm: Float, speed: Float, dt: Float, pushed: inout Float) {
        let away = wrapped(a - arm)
        if speed != 0 {
            let way: Float = speed > 0 ? 1 : -1
            if away * way > -abs(speed) * dt - w * 0.6 && away * way < w {
                a = arm + way * w
                pushed = speed
            }
        } else if abs(away) < w {
            a = arm + (away < 0 ? -w : w)
        }
    }

    /// Beads push apart. The ones between the arms are allowed to crush together.
    private func separate() {
        let cell = max(6, beadSize + 0.6)
        let side = Int((420 / cell).rounded(.up)) + 2
        if head.count != side * side { head = [Int32](repeating: -1, count: side * side) }
        for c in head.indices { head[c] = -1 }
        func column(_ v: Float) -> Int { max(0, min(side - 1, Int((v + 208) / cell))) }
        for i in 0..<total {
            let c = column(beads[i].x) + column(beads[i].y) * side
            next[i] = head[c]
            head[c] = Int32(i)
        }
        let bigReach = Int((Self.giftSize / cell).rounded(.up))
        for i in 0..<total {
            let reach = beads[i].isBig ? bigReach : 1
            let cx = column(beads[i].x)
            let cy = column(beads[i].y)
            for row in max(0, cy - reach)...min(side - 1, cy + reach) {
                for col in max(0, cx - reach)...min(side - 1, cx + reach) {
                    var j = Int(head[col + row * side])
                    while j >= 0 {
                        pushApart(i, j)
                        j = Int(next[j])
                    }
                }
            }
        }
    }

    private func pushApart(_ i: Int, _ j: Int) {
        // Each pair is handled once: by the big one if only one is, otherwise by the lower number.
        let isBigI = beads[i].isBig
        let isBigJ = beads[j].isBig
        if j == i || (isBigI == isBigJ ? j < i : isBigJ) { return }
        let reach = (beads[i].size + beads[j].size) / 2
        let dx = beads[j].x - beads[i].x
        let dy = beads[j].y - beads[i].y
        let d2 = dx * dx + dy * dy
        if d2 >= reach * reach { return }
        let d = max(0.01, d2.squareRoot())
        let bothCaught = beads[i].isCaught && beads[j].isCaught
        let isHot = beads[i].heat + beads[j].heat > 1
        let m = (reach - d) / d * (bothCaught ? 0.03 : isHot ? 0.16 : 0.42)
        let wi: Float = isBigI ? 0.25 : 1
        let wj: Float = isBigJ ? 0.25 : 1
        beads[i].x -= dx * m * wi
        beads[i].y -= dy * m * wi
        beads[j].x += dx * m * wj
        beads[j].y += dy * m * wj
        if bothCaught { return }
        let closing = ((beads[j].vx - beads[i].vx) * dx + (beads[j].vy - beads[i].vy) * dy) / d
        if closing < 0 {
            let q = closing * 0.4 / d
            beads[i].vx += dx * q * wi
            beads[i].vy += dy * q * wi
            beads[j].vx -= dx * q * wj
            beads[j].vy -= dy * q * wj
        }
    }

    private func keepInside() {
        for i in 0..<total {
            let r2 = beads[i].x * beads[i].x + beads[i].y * beads[i].y
            if r2 < 22_000 { continue }
            let r = r2.squareRoot()
            let limit = edgeRadius(at: atan2(beads[i].y, beads[i].x)) - 2
            if r > limit {
                beads[i].x *= limit / r
                beads[i].y *= limit / r
            }
        }
    }

    /// The ring is a loop of springs. It bulges where beads press and shivers when it is nearly full.
    private func moveEdge(_ dt: Float) {
        let isFull = state == .full
        let p: Float = isFull ? 1 : pressure
        let base = Self.ringRadius * (1 + 0.09 * p * p)
        let gain = 9000 / Float(level.goal).squareRoot()
        let shiver: Float = isFull ? 2600 : p > 0.6 ? 2600 * (p - 0.6) : 0
        for k in 0..<Self.nodes {
            let before = edge[(k + Self.nodes - 1) % Self.nodes]
            let after = edge[(k + 1) % Self.nodes]
            let angle = Float(k) / Float(Self.nodes) * fullTurn
            let shake = shiver * 0.6 * (sin(angle * 3 + time * 31) + sin(angle * 5 - time * 43))
            var force = (base - edge[k]) * 90
            force += ((before + after) / 2 - edge[k]) * 1500
            force += min(9000, edgePush[k] * gain)
            force += shake
            force -= edgeSpeed[k] * 7
            edgeSpeed[k] += force * dt
        }
        let low = Self.ringRadius * 0.9
        let high = Self.ringRadius * 1.14
        for k in 0..<Self.nodes { edge[k] = max(low, min(high, edge[k] + edgeSpeed[k] * dt)) }
    }

    private func scatter(_ dt: Float) {
        let drag = exp(-dt * 1.5)
        let cool = exp(-dt * 1.1)
        for i in 0..<total {
            beads[i].vx *= drag
            beads[i].vy = beads[i].vy * drag + 210 * dt
            beads[i].x += beads[i].vx * dt
            beads[i].y += beads[i].vy * dt
            beads[i].heat *= cool
        }
    }
}
