import XCTest
@testable import ChimeRules
final class PlayersTests: XCTestCase {
    struct Player { var name: String, aim: Float, look: Float, stones: Float, gold: Float, gifts: Float, wait: Float, rush: Float }
    static let players = [
        Player(name: "casual", aim: 0.32, look: 0.45, stones: 0.75, gold: 0.5, gifts: 0.35, wait: 1.35, rush: 0.95),
        Player(name: "good", aim: 0.15, look: 0.2, stones: 0.95, gold: 0.85, gifts: 0.7, wait: 1.25, rush: 0.85),
        Player(name: "sharp", aim: 0, look: 0, stones: 1, gold: 1, gifts: 1, wait: 1.25, rush: 0.8),
    ]
    func pick(_ game: Simulation, _ p: Player, _ r: inout SeededRandom) -> Float {
        let seesStones = r.unit() < p.stones, seesGold = r.unit() < p.gold, seesGifts = r.unit() < p.gifts
        let angles = (0..<game.total).map { atan2(game.beads[$0].y, game.beads[$0].x) }
        var best: Float = -1, answer: Float = 0
        for k in 0..<36 {
            let angle = Float(k) / 36 * fullTurn
            var score: Float = 0, blocked = false, bonus = false
            for i in 0..<game.total {
                let away = abs(wrapped(angles[i] - angle))
                if game.beads[i].isStone { if away < 0.52 { blocked = true } }
                else if game.beads[i].gift != nil { if away < 0.3 { bonus = true } }
                else { score += away < 0.6 ? 1 : away < 2.4 ? 0.7 : 0.2 }
            }
            if bonus && seesGifts { score *= 1.4 }
            if blocked && seesStones { score *= 0.05 }
            if seesGold && game.arcWeight(at: angle) > 0.5 { score *= 1.5 }
            score *= 1 + p.look * (r.unit() - 0.5)
            if score > best { best = score; answer = angle }
        }
        return answer + p.aim * (r.unit() + r.unit() + r.unit() + r.unit() - 2) * 1.732
    }
    func won(_ level: Level, _ seed: UInt64, _ p: Player) -> Bool {
        let game = Simulation(level: level, seed: seed)
        var r = SeededRandom(seed: seed * 7919 + 13)
        let wait = level.isRush ? p.rush : p.wait
        for _ in 0..<(120 * 90) {
            if game.state == .full || game.state == .won { return true }
            if game.state == .lost { return false }
            if game.phase != .closing && game.sinceClap > wait { game.press(at: pick(game, p, &r)) }
            _ = game.step()
        }
        return false
    }
    func testPlayers() {
        let first = Int(ProcessInfo.processInfo.environment["FIRST"]!)!
        var line = "P \(first)"
        for p in Self.players {
            var wins = 0
            for n in first..<(first + 20) { for s in 0..<12 where won(Journey.level(n), UInt64(n * 31 + s), p) { wins += 1 } }
            line += " \(p.name) \(Int((Double(wins) / 2.4).rounded()))"
        }
        var never: [Int] = []
        for p in Self.players.prefix(2) {
            var wins = 0
            for n in first..<(first + 20) {
                let w = (0..<12).filter { won(Journey.level(n, help: 3), UInt64(n * 37 + $0), p) }.count
                wins += w
                if w == 0 && p.name == "good" { never.append(n) }
            }
            line += " \(p.name)+help \(Int((Double(wins) / 2.4).rounded()))"
        }
        print(line, "never:", never)
    }
}
