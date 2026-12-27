import XCTest
@testable import ChimeRules

final class SimulationTests: XCTestCase {
    /// Plays a round with `choose` picking each clap, and returns the finished game.
    /// `wait` is how many seconds the player lets pass after a clap.
    private func play(level: Level = .demo, seed: UInt64, wait: Float = 1.25, choose: (Simulation) -> Float) -> Simulation {
        let game = Simulation(level: level, seed: seed)
        for _ in 0..<(120 * 60) {
            if game.state == .won || game.state == .lost { break }
            if game.phase != .closing && game.sinceClap > wait { game.press(at: choose(game)) }
            _ = game.step()
        }
        return game
    }

    /// What a careful player sees: the thickest crowd, away from the stone, in the gold when it's close.
    private func thickest(_ game: Simulation) -> Float {
        var best: Float = -1
        var answer: Float = 0
        for k in 0..<36 {
            let angle = Float(k) / 36 * fullTurn
            var score: Float = 0
            var isBlocked = false
            var bonus = false
            for i in 0..<game.total {
                let bead = game.beads[i]
                let away = abs(wrapped(atan2(bead.y, bead.x) - angle))
                if bead.isStone {
                    if away < 0.52 { isBlocked = true }
                } else if bead.gift != nil {
                    if away < 0.3 { bonus = true }
                } else {
                    score += away < 0.6 ? 1 : away < 2.4 ? 0.7 : 0.2
                }
            }
            if bonus { score *= 1.4 }
            if isBlocked { score *= 0.05 }
            if game.arcWeight(at: angle) > 0.5 { score *= 1.5 }
            if score > best {
                best = score
                answer = angle
            }
        }
        return answer
    }

    func testAimingAtTheCrowdUsuallyWins() {
        let wins = (0..<12).filter { play(seed: UInt64($0), choose: thickest).state == .won }.count
        XCTAssertGreaterThanOrEqual(wins, 9)
    }

    func testHurriedClapsInOnePlaceNeverWin() {
        let wins = (0..<12).filter { play(seed: UInt64($0), wait: 0.55, choose: { _ in 1.5 }).state == .won }.count
        XCTAssertEqual(wins, 0)
    }

    func testTheSameSeedPlaysTheSameRound() {
        let a = play(seed: 4, choose: thickest)
        let b = play(seed: 4, choose: thickest)
        XCTAssertEqual(a.count, b.count)
        XCTAssertEqual(a.used, b.used)
        XCTAssertEqual(a.beads[0].x, b.beads[0].x)
    }

    func testAClapMakesTwoMoreOfEachBeadAndThreeInTheGold() {
        for seed in 0..<20 {
            let game = Simulation(level: .demo, seed: UInt64(seed))
            game.press(at: .pi / 2)
            var clap: Clap?
            while clap == nil {
                for case .clap(let c) in game.step() { clap = c }
            }
            guard let clap else { return }
            let each = clap.jammed ? 0 : clap.inArc ? 3 : 2
            XCTAssertEqual(clap.made, clap.caught * each)
            XCTAssertEqual(game.count, Level.demo.start + clap.made)
            XCTAssertEqual(game.claps, Level.demo.claps - 1)
        }
    }

    func testAStoneJamsTheClap() throws {
        let game = Simulation(level: .demo, seed: 2)
        let stone = try XCTUnwrap((0..<game.total).first { game.beads[$0].isStone })
        let angle = { atan2(game.beads[stone].y, game.beads[stone].x) }
        game.press(at: angle())
        var clap: Clap?
        while clap == nil {
            game.steer(to: angle())
            for case .clap(let c) in game.step() { clap = c }
        }
        XCTAssertEqual(clap?.jammed, true)
        XCTAssertEqual(game.count, Level.demo.start)
    }

    func testBeadsStayInsideTheRing() {
        let game = Simulation(level: .demo, seed: 9)
        for _ in 0..<(120 * 30) where game.state == .playing || game.state == .full {
            if game.phase != .closing && game.sinceClap > 1.25 { game.press(at: thickest(game)) }
            _ = game.step()
            if game.state == .won { break }
            for i in 0..<game.total {
                let bead = game.beads[i]
                let r = (bead.x * bead.x + bead.y * bead.y).squareRoot()
                XCTAssertTrue(r.isFinite && r < Simulation.ringRadius * 1.16)
            }
        }
    }

    // MARK: Special beads

    /// A ring with one special bead and no gold arc, played until a clap opens it.
    private func opening(_ gift: Gift, stones: Int = 0, seconds: Float = 0, seed: UInt64 = 1) throws -> (game: Simulation, clap: Clap, before: Int) {
        var level = Level(goal: 500, claps: 9, start: 40)
        level.gifts = [gift]
        level.stones = stones
        level.seconds = seconds
        let game = Simulation(level: level, seed: seed)
        while game.used < 9 {
            let i = try XCTUnwrap((0..<game.total).first { game.beads[$0].gift == gift })
            let angle = { atan2(game.beads[i].y, game.beads[i].x) }
            let before = game.count
            for _ in 0..<150 { _ = game.step() }
            game.press(at: angle())
            var clap: Clap?
            while clap == nil {
                game.steer(to: angle())
                for case .clap(let c) in game.step() { clap = c }
            }
            if let clap, clap.gifts == [gift] { return (game, clap, before) }
        }
        throw XCTSkip("No clap reached the \(gift) bead")
    }

    func testASpareGivesAClapBack() throws {
        let round = try opening(.spare)
        XCTAssertEqual(round.game.claps, 9 - round.game.used + 1)
        let rush = try opening(.spare, seconds: 60)
        XCTAssertGreaterThan(rush.game.timeLeft, 60)
    }

    func testAPrismMakesTwoMoreOfEachBead() throws {
        let clap = try opening(.prism).clap
        XCTAssertEqual(clap.made, clap.caught * 4)
    }

    func testACometBreaksIntoACrowd() throws {
        let clap = try opening(.comet).clap
        XCTAssertEqual(clap.made, clap.caught * 2 + 50)
    }

    func testASparkSplitsTheBeadsTheArmsMissed() throws {
        let round = try opening(.spark)
        XCTAssertEqual(round.clap.made, round.clap.caught * 2 + round.before - (round.clap.caught - 1))
    }

    func testABreakerLeavesNoStones() throws {
        for seed in 1..<20 {
            guard let round = try? opening(.breaker, stones: 1, seed: UInt64(seed)) else { continue }
            XCTAssertFalse((0..<round.game.total).contains { round.game.beads[$0].isStone })
            return
        }
        XCTFail("No round opened the breaker")
    }

    func testAMagnetGathersTheBeads() throws {
        let round = try opening(.magnet)
        let game = round.game
        for _ in 0..<(120 * 3) { _ = game.step() }
        let near = (0..<game.total).filter { abs(wrapped(atan2(game.beads[$0].y, game.beads[$0].x) - round.clap.angle)) < 0.8 }.count
        XCTAssertGreaterThan(near, game.total * 6 / 10)
    }

    func testATwinClapsOnBothSidesOnce() throws {
        let game = try opening(.twin).game
        XCTAssertTrue(game.isTwinned)
        for _ in 0..<150 { _ = game.step() }
        game.press(at: 0)
        while game.phase == .closing { _ = game.step() }
        XCTAssertFalse(game.isTwinned)
    }

    // MARK: Kinds of level

    func testARushEndsWithTheClockAndNotTheClaps() {
        var level = Level(goal: 2000, claps: 0, start: 10)
        level.seconds = 8
        let game = play(level: level, seed: 3, wait: 0.5, choose: { _ in 1.5 })
        XCTAssertEqual(game.state, .lost)
        XCTAssertEqual(game.timeLeft, 0)
        XCTAssertGreaterThan(game.used, 3)
    }

    func testTheClockWaitsForAPressAfterAFold() {
        var level = Level(goal: 100_000, claps: 0, start: 40)
        level.seconds = 20
        let game = Simulation(level: level, seed: 3)
        game.press(at: 1.5)
        for _ in 0..<240 { _ = game.step() }
        XCTAssertEqual(game.used, 1)
        let left = game.timeLeft
        XCTAssertLessThan(left, 20)
        game.pauseClock()
        for _ in 0..<600 { _ = game.step() }
        XCTAssertEqual(game.timeLeft, left)
        game.press(at: 0)
        for _ in 0..<120 { _ = game.step() }
        XCTAssertLessThan(game.timeLeft, left)
    }

    func testACrackLetsBeadsOut() {
        var level = Level(goal: 400, claps: 20, start: 60)
        level.crack = 0.25
        level.weight = 200
        let game = Simulation(level: level, seed: 5)
        var out = 0
        for _ in 0..<(120 * 25) {
            for case .leak in game.step() { out += 1 }
        }
        XCTAssertGreaterThan(out, 0)
        XCTAssertEqual(game.count, 60 - out)
        XCTAssertEqual(game.total, game.count)
    }

    // MARK: The journey

    func testEveryLevelMakesSense() {
        for number in Array(1...2000) + [4600, 9999, 10_000, 123_450, 1_000_000] {
            let level = Journey.level(number)
            XCTAssertEqual(level, Journey.level(number))
            XCTAssertTrue((50...2400).contains(level.goal), "level \(number)")
            XCTAssertGreaterThan(level.goal, level.start * 2, "level \(number)")
            XCTAssertLessThanOrEqual(level.stones, Simulation.mostStones)
            XCTAssertTrue(level.isRush ? (5...15).contains(level.seconds) : (3...9).contains(level.claps), "level \(number)")
            XCTAssertEqual(Set(level.twists).count, level.twists.count)
            if level.gifts.contains(.breaker) { XCTAssertGreaterThan(level.stones, 0, "level \(number)") }
        }
        for arrival in Journey.arrivals { XCTAssertEqual(Journey.level(arrival.level).gifts.first, arrival.gift) }
    }

    func testAGoodPlayerCanClearLevelsNearAndFar() {
        for number in [1, 3, 5, 8, 10, 24, 38, 47, 60, 75, 99, 101, 115, 128, 137, 150, 200, 305, 400, 510, 1000, 2008, 4600, 20_000] {
            let level = Journey.level(number, help: number > Journey.summit ? 3 : 1)
            let hasWon = (0..<6).contains { play(level: level, seed: UInt64($0), wait: level.isRush ? 0.8 : 1.25, choose: thickest).state == .won }
            XCTAssertTrue(hasWon, "level \(number)")
        }
    }

    /// Levels that people have already played don't change under them.
    func testTheFirstHundredLevelsStayAsTheyWere() {
        var print: UInt64 = 0xcbf2_9ce4_8422_2325
        func add(_ value: UInt32) { print = (print ^ UInt64(value)) &* 0x100_0000_01b3 }
        for number in 1...100 {
            let level = Journey.level(number)
            for value in [level.goal, level.claps, level.start, level.stones, level.giftsAtOnce] { add(UInt32(value)) }
            for value in [level.seconds, level.arc, level.arcDrift, level.current, level.weight, level.crack] { add(value.bitPattern) }
            for twist in level.twists { add(UInt32(twist.rawValue)) }
            for gift in level.gifts { add(UInt32(gift.rawValue)) }
            XCTAssertTrue(level.rings == 1 && level.hunt == 0 && level.burnout == 0 && !level.splits && !level.shrinks)
        }
        XCTAssertEqual(print, 0x3372e01d04293783)
    }

    func testTheClimbNeverTurnsBack() {
        XCTAssertEqual(Journey.climb(100), 0)
        for number in 101...5000 { XCTAssertGreaterThanOrEqual(Journey.climb(number), Journey.climb(number - 1)) }
        for number in 101...4500 { XCTAssertGreaterThan(Journey.climb(number), Journey.climb(number - 1)) }
        for (i, twist) in Twist.late.enumerated() {
            for number in (101 + i * 10)...(110 + i * 10) { XCTAssertTrue(Journey.level(number).twists.contains(twist)) }
        }
        XCTAssertEqual([140, 150, 490, 500].map { Journey.level($0).rings }, [1, 2, 2, 3])
    }

    /// The same player, playing just as well, wins less and less often.
    func testLevelsKeepGettingHarder() {
        func wins(from first: Int) -> Int {
            (0..<40).filter { k in
                let level = Journey.level(first + k)
                return play(level: level, seed: UInt64(k), wait: level.isRush ? 0.8 : 1.25, choose: thickest).state == .won
            }.count
        }
        let climb = [61, 301, 2001].map(wins)
        XCTAssertGreaterThan(climb[0], climb[1] + 3, "\(climb)")
        XCTAssertGreaterThan(climb[1], climb[2] + 3, "\(climb)")
    }

    // MARK: After level 100

    /// Claps once at `angle` and returns what the clap did.
    private func clap(_ game: Simulation, at angle: () -> Float) -> Clap {
        while game.sinceClap < 1.2 || game.phase == .closing { _ = game.step() }
        game.press(at: angle())
        while true {
            game.steer(to: angle())
            for case .clap(let clap) in game.step() { return clap }
            if game.state != .playing { return Clap(angle: 0, caught: 0, made: 0, jammed: false, inArc: false, streak: 0, number: 0) }
        }
    }

    func testStonesHuntForTheLastClap() {
        var level = Level(goal: 2000, claps: 9, start: 20)
        level.stones = 3
        level.hunt = 1
        let game = Simulation(level: level, seed: 7)
        let spot = clap(game, at: { 0.4 }).angle
        for _ in 0..<(120 * 5) { _ = game.step() }
        for i in 0..<game.total where game.beads[i].isStone {
            XCTAssertLessThan(abs(wrapped(atan2(game.beads[i].y, game.beads[i].x) - spot)), 0.6)
        }
    }

    func testBeadsThatAreMissedBurnOut() {
        var level = Level(goal: 20_000, claps: 7, start: 60)
        level.burnout = 2
        let game = Simulation(level: level, seed: 3)
        let first = clap(game, at: { 1 })
        XCTAssertEqual((0..<game.total).filter { game.beads[$0].missed == 1 }.count, 60 - first.caught)
        var burned = 0
        while game.claps > 0 && game.state == .playing {
            let before = game.count
            let result = clap(game, at: { 1 })
            XCTAssertEqual(game.count, before + result.made)
            let out = (0..<game.total).filter { game.beads[$0].exit == .burnout }.count
            _ = game.step()
            XCTAssertEqual(game.count, before + result.made - out)
            XCTAssertFalse((0..<game.total).contains { game.beads[$0].missed >= 2 })
            burned += out
        }
        XCTAssertGreaterThan(burned, 0)
    }

    func testAJamSplitsTheStoneUpToALimit() throws {
        var level = Level(goal: 500, claps: 12, start: 40)
        level.stones = 1
        level.splits = true
        let game = Simulation(level: level, seed: 2)
        func stones() -> [Int] { (0..<game.total).filter { game.beads[$0].isStone } }
        for _ in 0..<9 {
            let before = stones().count
            let count = game.count
            let stone = try XCTUnwrap(stones().first)
            let result = clap(game, at: { atan2(game.beads[stone].y, game.beads[stone].x) })
            guard result.jammed else { continue }
            XCTAssertEqual(result.split, before < Simulation.mostStones)
            XCTAssertEqual(stones().count, min(Simulation.mostStones, before + 1))
            XCTAssertEqual(game.count, count)
        }
        XCTAssertEqual(stones().count, Simulation.mostStones)
    }

    func testTheGoldArcNarrowsUntilItIsHit() throws {
        var level = Level(goal: 2000, claps: 9, start: 40)
        level.arc = 0.4
        level.shrinks = true
        let game = Simulation(level: level, seed: 5)
        let arc = { game.arc ?? 0 }
        XCTAssertFalse(clap(game, at: { arc() + 2 }).inArc)
        XCTAssertEqual(game.arcWidth, 0.3, accuracy: 0.001)
        XCTAssertFalse(clap(game, at: { arc() + 2 }).inArc)
        XCTAssertEqual(game.arcWidth, 0.225, accuracy: 0.001)
        XCTAssertTrue(clap(game, at: arc).inArc)
        XCTAssertEqual(game.arcWidth, 0.4, accuracy: 0.001)
    }

    func testEveryRingHasToBreak() {
        var level = Level(goal: 60, claps: 9, start: 40)
        level.rings = 3
        level.refill = 3
        let game = Simulation(level: level, seed: 4)
        var shells = 0
        for _ in 0..<(120 * 60) where game.state != .won && game.state != .lost {
            if game.phase != .closing && game.sinceClap > 1.25 { game.press(at: thickest(game)) }
            let claps = game.claps
            for event in game.step() where event == .shell {
                shells += 1
                XCTAssertEqual(game.claps, claps + 2) // this clap, and three back
                XCTAssertEqual(game.ringsLeft, 3 - shells)
                XCTAssertEqual(game.state, .playing)
                _ = game.step()
                XCTAssertLessThan(game.count, 60)
            }
        }
        XCTAssertEqual(game.state, .won)
        XCTAssertEqual(shells, 2)
    }

    func testAnglesWrap() {
        XCTAssertEqual(wrapped(3 * .pi / 2), -.pi / 2, accuracy: 0.0001)
        XCTAssertEqual(turned(-.pi / 2), 3 * .pi / 2, accuracy: 0.0001)
        XCTAssertGreaterThanOrEqual(turned(-1e-9), 0)
        XCTAssertLessThan(turned(-1e-9), fullTurn)
    }
}
