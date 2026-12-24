import Foundation

public let fullTurn: Float = 2 * .pi

/// The same angle, from -pi to pi.
public func wrapped(_ angle: Float) -> Float {
    let a = turned(angle + .pi)
    return a - .pi
}

/// The same angle, from 0 up to a full turn.
public func turned(_ angle: Float) -> Float {
    let a = angle.truncatingRemainder(dividingBy: fullTurn)
    let b = a < 0 ? a + fullTurn : a
    return b >= fullTurn ? 0 : b
}
