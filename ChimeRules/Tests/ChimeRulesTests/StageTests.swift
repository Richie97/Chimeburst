import XCTest
@testable import ChimeRules

final class StageTests: XCTestCase {
    private func ring(_ stage: Stage) -> CGRect {
        let reach = Stage.ringWidth / 2 * stage.scale
        return CGRect(x: stage.hub.x - reach, y: stage.hub.y - reach, width: reach * 2, height: reach * 2)
    }

    /// iPhones from before the Duo look as they always did: the ring in the middle, as wide as the screen.
    func testTallPhonesKeepTheirLook() {
        for size in [CGSize(width: 390, height: 844), CGSize(width: 402, height: 874), CGSize(width: 440, height: 956)] {
            let stage = Stage(window: size, edges: .init(top: 59, bottom: 34))
            XCTAssertFalse(stage.isSplit)
            XCTAssertEqual(stage.scale, size.width / 390, accuracy: 0.001)
            XCTAssertEqual(stage.hub.x, size.width / 2, accuracy: 0.001)
            XCTAssertEqual(stage.hub.y, size.height / 2, accuracy: 0.001)
            XCTAssertFalse(Stage.turns(size))
        }
        XCTAssertFalse(Stage.turns(CGSize(width: 375, height: 667)))
    }

    /// Closed, open, on its side, and each half of Split View: the ring is whole, and clear of the words.
    func testRingFitsEveryFlatShape() {
        let shapes = [(466, 678), (678, 466), (669, 951), (951, 669), (475, 669), (375, 667), (320, 500)]
        for (width, height) in shapes {
            for edges in [Stage.Edges(), Stage.Edges(top: 24, left: 0, bottom: 21, right: 62), Stage.Edges(top: 24, left: 62, bottom: 21, right: 0)] {
                let window = CGSize(width: width, height: height)
                let stage = Stage(window: window, edges: edges)
                let ring = ring(stage)
                XCTAssertTrue(CGRect(origin: .zero, size: window).insetBy(dx: -0.5, dy: -0.5).contains(ring), "\(window) \(ring)")
                if stage.isSplit {
                    XCTAssertGreaterThanOrEqual(ring.minX, stage.panel.maxX)
                } else {
                    XCTAssertGreaterThanOrEqual(ring.minY, edges.top + Stage.above - 0.5)
                }
            }
        }
    }

    /// iPhone Duo as iOS 27.3 reports it, closed on its side: the card is as wide as on a small iPhone.
    func testCardIsReadableOnAShortScreen() {
        let stage = Stage(window: CGSize(width: 678, height: 466), edges: .init(left: 84, bottom: 34))
        XCTAssertTrue(stage.isSplit)
        XCTAssertGreaterThanOrEqual(stage.card.width, 335)
        XCTAssertGreaterThanOrEqual(stage.card.height, 400)
        XCTAssertGreaterThanOrEqual(stage.card.minX, 84)
    }

    /// Closed and upright, the ring lines up with the words, and both leave the strip with the camera free.
    func testRingLinesUpWithTheWords() {
        let stage = Stage(window: CGSize(width: 466, height: 678), edges: .init(bottom: 34, right: 84))
        XCTAssertEqual(stage.hub.x, stage.panel.midX, accuracy: 0.001)
        XCTAssertLessThanOrEqual(ring(stage).maxX, 382.5)
    }

    /// Half open, neither the ring nor the words cross the fold.
    func testNothingCrossesTheFold() {
        let book = CGRect(x: 455.5, y: 0, width: 40, height: 669)
        let side = Stage(window: CGSize(width: 951, height: 669), crease: book)
        XCTAssertGreaterThanOrEqual(ring(side).minX, book.maxX - 0.5)
        XCTAssertLessThanOrEqual(side.panel.maxX, book.minX)

        let laptop = CGRect(x: 0, y: 455.5, width: 669, height: 40)
        let up = Stage(window: CGSize(width: 669, height: 951), crease: laptop)
        XCTAssertGreaterThanOrEqual(ring(up).minY, laptop.maxY - 0.5)
        XCTAssertLessThanOrEqual(up.panel.maxY, laptop.minY)
    }

    /// A fold at the very edge, as in a window that covers little of one side, is ignored.
    func testSliverIsIgnored() {
        let stage = Stage(window: CGSize(width: 475, height: 669), crease: CGRect(x: 460, y: 0, width: 15, height: 669))
        XCTAssertEqual(stage, Stage(window: CGSize(width: 475, height: 669)))
    }

    func testDuoTurns() {
        for size in [CGSize(width: 466, height: 678), CGSize(width: 951, height: 669), CGSize(width: 475, height: 669)] {
            XCTAssertTrue(Stage.turns(size))
        }
    }
}
