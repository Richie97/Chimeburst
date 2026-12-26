import MetalKit
import SwiftUI

/// Puts the Metal view on screen and turns touches into directions.
struct GameView: UIViewRepresentable {
    let game: Game

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.game = game
        view.colorPixelFormat = .bgra8Unorm
        view.preferredFramesPerSecond = 120
        view.isMultipleTouchEnabled = false
        if let renderer = Renderer(view: view, game: game) {
            context.coordinator.renderer = renderer
            view.delegate = renderer
        }
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {}

    /// Keeps the renderer alive, because the view doesn't hold on to its delegate.
    final class Coordinator {
        var renderer: Renderer?
    }
}

final class TouchView: MTKView {
    weak var game: Game?
    private var lastAngle: Float = .pi / 2

    /// Only the direction from the middle counts, so a small move near the hub can reach any side.
    private func angle(of touch: UITouch) -> Float {
        let p = touch.location(in: self)
        let dx = Float(p.x - bounds.midX)
        let dy = Float(p.y - bounds.midY)
        if dx * dx + dy * dy > 100 { lastAngle = atan2(dy, dx) }
        return lastAngle
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = touches.first { game?.press(at: angle(of: touch)) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = touches.first { game?.steer(to: angle(of: touch)) }
    }
}
