import ChimeRules
import MetalKit
import SwiftUI

/// Puts the Metal view on screen and turns touches into directions.
struct GameView: UIViewRepresentable {
    let game: Game
    let window: CGSize
    let stage: Stage

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.game = game
        view.colorPixelFormat = .bgra8Unorm
        view.preferredFramesPerSecond = 120
        view.isMultipleTouchEnabled = false
        if let renderer = Renderer(view: view, game: game, stage: stage) {
            context.coordinator.renderer = renderer
            context.coordinator.window = window
            context.coordinator.stage = stage
            view.renderer = renderer
            view.delegate = renderer
        }
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {
        let coordinator = context.coordinator
        guard coordinator.stage != stage || coordinator.window != window else { return }
        coordinator.renderer?.move(to: stage, slides: coordinator.window == window)
        if coordinator.window != window {
            // The other screen of an iPhone Duo may turn when this one may not.
            view.window?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
        coordinator.window = window
        coordinator.stage = stage
        game.probeStage = "hub \(stage.hub) scale \(stage.scale) panel \(stage.panel) split \(stage.isSplit)"
        game.windowChanged()
    }

    /// Keeps the renderer alive, because the view doesn't hold on to its delegate.
    final class Coordinator {
        var renderer: Renderer?
        var window = CGSize.zero
        var stage: Stage?
    }
}

final class TouchView: MTKView {
    weak var game: Game?
    weak var renderer: Renderer?
    private var lastAngle: Float = .pi / 2

    /// Only the direction from the middle of the ring counts, so a small move near the hub can reach any side.
    private func angle(of touch: UITouch) -> Float {
        if let angle = renderer?.angle(to: touch.location(in: self)) { lastAngle = angle }
        return lastAngle
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = touches.first { game?.press(at: angle(of: touch)) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = touches.first { game?.steer(to: angle(of: touch)) }
    }
}
