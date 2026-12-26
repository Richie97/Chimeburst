import XCTest
@testable import ChimeRules
final class ParityTests: XCTestCase {
    func testParity() {
        for n in [1, 5, 8, 10, 33, 47, 60, 75, 99, 100] + Array(101...150) + [200, 333, 400, 500, 510, 777, 1000, 2010, 4600, 5000, 10000, 20000] {
            for help in [0, 3] {
                let game = Simulation(level: Journey.level(n, help: help), seed: UInt64(n * 7 + help))
                var k = 0
                for _ in 0..<(120 * 60) where game.state != .won && game.state != .lost {
                    if game.phase != .closing && game.sinceClap > 1.2 { game.press(at: Float(k) * 2.399 + Float(n)); k += 1 }
                    _ = game.step()
                }
                var h: UInt64 = 0xcbf2_9ce4_8422_2325
                for i in 0..<game.total { h = (h ^ UInt64(game.beads[i].x.bitPattern)) &* 0x100_0000_01b3 }
                print("P \(n) \(help) \(game.level.goal) \(game.used) \(game.claps) \(game.ringsLeft) \(game.count) \(game.total) \(h)")
            }
        }
    }
}
