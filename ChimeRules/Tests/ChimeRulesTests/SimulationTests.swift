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
        for number in 1...2000 {
            let level = Journey.level(number)
            XCTAssertEqual(level, Journey.level(number))
            XCTAssertTrue((50...2400).contains(level.goal), "level \(number)")
            XCTAssertGreaterThan(level.goal, level.start * 2, "level \(number)")
            XCTAssertTrue(level.isRush ? (5...15).contains(level.seconds) : (3...9).contains(level.claps), "level \(number)")
            XCTAssertEqual(Set(level.twists).count, level.twists.count)
            if level.gifts.contains(.breaker) { XCTAssertGreaterThan(level.stones, 0, "level \(number)") }
        }
        for arrival in Journey.arrivals { XCTAssertEqual(Journey.level(arrival.level).gifts.first, arrival.gift) }
    }

    func testAGoodPlayerCanClearLevelsNearAndFar() {
        for number in [1, 3, 5, 8, 10, 24, 38, 47, 60, 75, 99, 150, 400, 1000] {
            let level = Journey.level(number, help: 1)
            let hasWon = (0..<6).contains { play(level: level, seed: UInt64($0), wait: level.isRush ? 0.8 : 1.25, choose: thickest).state == .won }
            XCTAssertTrue(hasWon, "level \(number)")
        }
    }

    func testAnglesWrap() {
        XCTAssertEqual(wrapped(3 * .pi / 2), -.pi / 2, accuracy: 0.0001)
        XCTAssertEqual(turned(-.pi / 2), 3 * .pi / 2, accuracy: 0.0001)
        XCTAssertGreaterThanOrEqual(turned(-1e-9), 0)
        XCTAssertLessThan(turned(-1e-9), fullTurn)
    }
}
