import XCTest
@testable import ChimeRules

final class SimulationTests: XCTestCase {
    /// Plays a round with `choose` picking each clap, and returns the finished game.
    /// `wait` is how many seconds the player lets pass after a clap.
    private func play(level: Level = .first, seed: UInt64, wait: Float = 1.25, choose: (Simulation) -> Float) -> Simulation {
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
            for i in 0..<game.total {
                let bead = game.beads[i]
                let away = abs(wrapped(atan2(bead.y, bead.x) - angle))
                if bead.isStone {
                    if away < 0.52 { isBlocked = true }
                } else {
                    score += away < 0.6 ? 1 : away < 2.4 ? 0.7 : 0.2
                }
            }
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
            let game = Simulation(level: .first, seed: UInt64(seed))
            game.press(at: .pi / 2)
            var clap: Clap?
            while clap == nil {
                for case .clap(let c) in game.step() { clap = c }
            }
            guard let clap else { return }
            let each = clap.jammed ? 0 : clap.inArc ? 3 : 2
            XCTAssertEqual(clap.made, clap.caught * each)
            XCTAssertEqual(game.count, Level.first.start + clap.made)
            XCTAssertEqual(game.claps, Level.first.claps - 1)
        }
    }

    func testAStoneJamsTheClap() throws {
        let game = Simulation(level: .first, seed: 2)
        let stone = try XCTUnwrap((0..<game.total).first { game.beads[$0].isStone })
        let angle = { atan2(game.beads[stone].y, game.beads[stone].x) }
        game.press(at: angle())
        var clap: Clap?
        while clap == nil {
            game.steer(to: angle())
            for case .clap(let c) in game.step() { clap = c }
        }
        XCTAssertEqual(clap?.jammed, true)
        XCTAssertEqual(game.count, Level.first.start)
    }

    func testBeadsStayInsideTheRing() {
        let game = Simulation(level: .first, seed: 9)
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

    func testAnglesWrap() {
        XCTAssertEqual(wrapped(3 * .pi / 2), -.pi / 2, accuracy: 0.0001)
        XCTAssertEqual(turned(-.pi / 2), 3 * .pi / 2, accuracy: 0.0001)
        XCTAssertGreaterThanOrEqual(turned(-1e-9), 0)
        XCTAssertLessThan(turned(-1e-9), fullTurn)
    }
}
