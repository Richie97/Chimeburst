import XCTest

@MainActor
final class DuoTests: XCTestCase {
    let app = XCUIApplication()
    var out: String { ProcessInfo.processInfo.environment["OUT"] ?? "/tmp/shots" }

    func snap(_ name: String) {
        let probe = app.staticTexts["probe"]
        print("PROBE \(name) | hinge \(String(describing: XCUIDevice.shared.hinge?.angle)) | \(probe.exists ? probe.label : "none")")
        for (i, screen) in XCUIScreen.screens.enumerated() {
            let png = screen.screenshot().pngRepresentation
            print("SHOT \(name)-\(i) \(png.count)")
            try? png.write(to: URL(fileURLWithPath: "\(out)/\(name)-s\(i).png"))
        }
    }

    /// The Duo as the simulator starts it, both ways up.
    func testAsItStarts() throws {
        for (turn, orientation) in [("up", UIDeviceOrientation.portrait), ("side", .landscapeLeft)] {
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            app.launchEnvironment["AUTOPLAY"] = nil
            app.launchArguments = ["-furthest", "24"]
            app.launch(); sleep(3)
            snap("flat-\(turn)-welcome")
            app.launchEnvironment["AUTOPLAY"] = "1"
            for level in ["9", "45", "75"] {
                app.launchArguments = ["-furthest", level]
                app.launch(); sleep(4)
                for k in 1...4 { snap("flat-\(turn)-\(level)-\(k)"); sleep(1) }
            }
        }
    }

    func testPoses() throws {
        continueAfterFailure = true
        let hinge = try XCTUnwrap(XCUIDevice.shared.hinge)
        app.launchArguments = ["-furthest", "9"]
        app.launchEnvironment["AUTOPLAY"] = "1"
        for (pose, angle) in [("closed", 0), ("half", CGFloat.pi / 2), ("open", CGFloat.pi)] {
            for (turn, orientation) in [("up", UIDeviceOrientation.portrait), ("side", .landscapeLeft)] {
                hinge.angle = angle
                XCUIDevice.shared.orientation = orientation
                sleep(2)
                app.launch()
                sleep(3)
                snap("\(pose)-\(turn)-play")
            }
        }
        app.launchEnvironment["AUTOPLAY"] = nil
        for (pose, angle) in [("closed", 0), ("half", CGFloat.pi / 2), ("open", CGFloat.pi)] {
            hinge.angle = angle
            XCUIDevice.shared.orientation = .portrait
            sleep(1); app.launch(); sleep(2)
            snap("\(pose)-welcome")
        }
    }

    /// Folds and unfolds in the middle of a round. Nothing may change but the shape.
    func testFoldsMidLevel() throws {
        continueAfterFailure = true
        let hinge = try XCTUnwrap(XCUIDevice.shared.hinge)
        for level in ["9", "15"] {
            hinge.angle = CGFloat.pi
            XCUIDevice.shared.orientation = .portrait
            app.launchArguments = ["-furthest", level]
            app.launchEnvironment["AUTOPLAY"] = nil
            app.launch()
            app.buttons["Play"].tap()
            sleep(1)
            snap("mid\(level)-0-open")
            for (n, angle) in [("1-half", CGFloat.pi / 2), ("2-closed", 0), ("3-half", CGFloat.pi / 2), ("4-open", CGFloat.pi)] {
                hinge.angle = angle
                sleep(1)
                snap("mid\(level)-\(n)")
            }
            // A clap still goes where it's pointed.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
            snap("mid\(level)-5-clap")
        }
    }

    /// Settings bigger text can't break, and the lost card in the shortest window.
    func testCards() throws {
        continueAfterFailure = true
        let hinge = try XCTUnwrap(XCUIDevice.shared.hinge)
        for (pose, angle, turn) in [("closed", CGFloat(0), UIDeviceOrientation.landscapeLeft), ("half", CGFloat.pi / 2, .landscapeLeft), ("half", CGFloat.pi / 2, .portrait), ("open", CGFloat.pi, .landscapeLeft)] {
            hinge.angle = angle
            XCUIDevice.shared.orientation = turn
            app.launchArguments = ["-furthest", "24"]
            app.launchEnvironment["AUTOPLAY"] = nil
            app.launch(); sleep(2)
            let side = turn == .portrait ? "up" : "side"
            snap("card-\(pose)-\(side)-welcome")
            print("HIT Play \(app.buttons["Play"].isHittable) Privacy \(app.links["Privacy and help"].exists) \(app.buttons["Privacy and help"].exists)")
        }
    }
}
