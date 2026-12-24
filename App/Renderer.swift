import ChimeRules
import MetalKit
import UIKit

/// Draws the game with Metal, and moves it on by one frame each time.
@MainActor
final class Renderer: NSObject, MTKViewDelegate {
    private static let framesInFlight = 3
    private static let ringSteps = 192
    private static let maxShapes = 32

    private struct FrameBuffers {
        let beads: MTLBuffer
        let ring: MTLBuffer
        let shapes: MTLBuffer
    }

    private let game: Game
    private let queue: MTLCommandQueue
    private let ground: MTLRenderPipelineState
    private let ringLine: MTLRenderPipelineState
    private let beadDots: MTLRenderPipelineState
    private let shapePatches: MTLRenderPipelineState
    private let frames: [FrameBuffers]
    private let maxBeads: Int
    private let gate = DispatchSemaphore(value: Renderer.framesInFlight)
    private var frame = 0
    private var lastTime: CFTimeInterval?

    private let ink = SIMD3<Float>(1, 0.94, 0.86)
    private let tints: [SIMD4<Float>] = [SIMD4(1, 0.36, 0.10, 0), SIMD4(0.10, 0.71, 1, 0)]
    private let stoneTint = SIMD4<Float>(0.73, 0.66, 0.80, 1)

    init?(view: MTKView, game: Game) {
        guard let device = view.device, let queue = device.makeCommandQueue(), let library = device.makeDefaultLibrary() else { return nil }
        let format = view.colorPixelFormat

        func pipeline(_ name: String, blends: Bool) -> MTLRenderPipelineState? {
            let description = MTLRenderPipelineDescriptor()
            description.vertexFunction = library.makeFunction(name: name + "Vertex")
            description.fragmentFunction = library.makeFunction(name: name + "Fragment")
            guard let target = description.colorAttachments[0] else { return nil }
            target.pixelFormat = format
            if blends { // colors arrive already multiplied by their own coverage
                target.isBlendingEnabled = true
                target.sourceRGBBlendFactor = .one
                target.sourceAlphaBlendFactor = .one
                target.destinationRGBBlendFactor = .oneMinusSourceAlpha
                target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try? device.makeRenderPipelineState(descriptor: description)
        }

        guard let ground = pipeline("ground", blends: false),
              let ringLine = pipeline("ring", blends: true),
              let beadDots = pipeline("bead", blends: true),
              let shapePatches = pipeline("shape", blends: true)
        else { return nil }

        let maxBeads = game.level.goal * 2
        var frames: [FrameBuffers] = []
        for _ in 0..<Renderer.framesInFlight {
            guard let beads = device.makeBuffer(length: MemoryLayout<BeadPoint>.stride * maxBeads, options: .storageModeShared),
                  let ring = device.makeBuffer(length: MemoryLayout<RingPoint>.stride * (Renderer.ringSteps + 1) * 2, options: .storageModeShared),
                  let shapes = device.makeBuffer(length: MemoryLayout<Patch>.stride * Renderer.maxShapes, options: .storageModeShared)
            else { return nil }
            frames.append(FrameBuffers(beads: beads, ring: ring, shapes: shapes))
        }

        self.game = game
        self.queue = queue
        self.ground = ground
        self.ringLine = ringLine
        self.beadDots = beadDots
        self.shapePatches = shapePatches
        self.frames = frames
        self.maxBeads = maxBeads
        super.init()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        if let last = lastTime { game.advance(by: Float(now - last)) }
        lastTime = now

        let pixels = view.drawableSize
        guard pixels.width > 0, pixels.height > 0 else { return }
        gate.wait()
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let commands = queue.makeCommandBuffer(), let encoder = commands.makeRenderCommandEncoder(descriptor: pass)
        else {
            gate.signal()
            return
        }
        frame = (frame + 1) % Renderer.framesInFlight
        let buffers = frames[frame]
        let simulation = game.simulation
        let isWhole = simulation.state != .won

        // The ring needs about 390 units across and 600 down, whatever the shape of the screen.
        let scale = min(Float(pixels.width) / 390, Float(pixels.height) / 600)
        let size = SIMD2<Float>(Float(pixels.width), Float(pixels.height)) / scale
        var scene = SceneUniforms(
            size: size, hub: size / 2, scale: scale,
            glow: isWhole ? simulation.pressure : simulation.flash,
            pressure: simulation.state == .full ? 1 : simulation.pressure
        )
        let sceneLength = MemoryLayout<SceneUniforms>.stride
        encoder.setVertexBytes(&scene, length: sceneLength, index: 0)
        encoder.setFragmentBytes(&scene, length: sceneLength, index: 0)

        encoder.setRenderPipelineState(ground)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

        if isWhole {
            let points = writeRing(simulation, to: buffers.ring)
            encoder.setRenderPipelineState(ringLine)
            encoder.setVertexBuffer(buffers.ring, offset: 0, index: 1)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: points)
        }

        let beads = writeBeads(simulation, to: buffers.beads)
        if beads > 0 {
            encoder.setRenderPipelineState(beadDots)
            encoder.setVertexBuffer(buffers.beads, offset: 0, index: 1)
            encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: beads)
        }

        let shapes = writeShapes(simulation, isWhole: isWhole, to: buffers.shapes)
        encoder.setRenderPipelineState(shapePatches)
        encoder.setVertexBuffer(buffers.shapes, offset: 0, index: 1)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: shapes)
        encoder.endEncoding()

        let gate = self.gate
        commands.addCompletedHandler { @Sendable _ in gate.signal() }
        commands.present(drawable)
        commands.commit()
    }

    private func writeBeads(_ simulation: Simulation, to buffer: MTLBuffer) -> Int {
        let count = min(simulation.total, maxBeads)
        let out = buffer.contents().bindMemory(to: BeadPoint.self, capacity: maxBeads)
        let ahead = game.leftover
        for i in 0..<count {
            let bead = simulation.beads[i]
            out[i] = BeadPoint(
                at: SIMD2(bead.x + bead.vx * ahead, bead.y + bead.vy * ahead),
                size: bead.size, heat: bead.heat,
                color: bead.isStone ? stoneTint : tints[Int(bead.tint & 1)]
            )
        }
        return count
    }

    private func writeRing(_ simulation: Simulation, to buffer: MTLBuffer) -> Int {
        let count = (Renderer.ringSteps + 1) * 2
        let out = buffer.contents().bindMemory(to: RingPoint.self, capacity: count)
        for i in 0...Renderer.ringSteps {
            let angle = Float(i % Renderer.ringSteps) / Float(Renderer.ringSteps) * fullTurn
            let radius = simulation.edgeRadius(at: angle) + 1
            let way = SIMD2<Float>(cos(angle), sin(angle))
            let gold = simulation.arcWeight(at: angle)
            out[i * 2] = RingPoint(at: way * (radius - 13), side: -1, gold: gold)
            out[i * 2 + 1] = RingPoint(at: way * (radius + 13), side: 1, gold: gold)
        }
        return count
    }

    private func writeShapes(_ simulation: Simulation, isWhole: Bool, to buffer: MTLBuffer) -> Int {
        let out = buffer.contents().bindMemory(to: Patch.self, capacity: Renderer.maxShapes)
        var count = 0
        func add(_ kind: Patch.Kind, at: SIMD2<Float> = .zero, extent: SIMD2<Float>, angle: Float = 0, a: Float, b: Float = 0, color: SIMD3<Float>, strength: Float = 1) {
            guard count < Renderer.maxShapes else { return }
            out[count] = Patch(at: at, extent: extent, angle: angle, kind: kind.rawValue, a: a, b: b, color: SIMD4(color, strength))
            count += 1
        }

        for ripple in simulation.ripples.prefix(12) {
            add(.ripple, at: SIMD2(ripple.x, ripple.y), extent: SIMD2(repeating: ripple.radius + 16), a: ripple.radius, b: 1, color: ink, strength: 0.75 * (1 - ripple.radius / ripple.limit))
        }
        for angle in [simulation.armA, simulation.armB] {
            let end = isWhole ? max(120, min(176, simulation.edgeRadius(at: angle) - 8)) : 158
            add(.arm, extent: SIMD2(190, 20), angle: angle, a: 58, b: end, color: ink)
        }
        add(.hub, extent: SIMD2(repeating: 8), a: 4, color: ink)
        if let finger = game.finger, isWhole {
            let radius = simulation.edgeRadius(at: finger) + 13
            add(.light, at: SIMD2(cos(finger), sin(finger)) * radius, extent: SIMD2(repeating: 13), a: 13, color: ink, strength: 1.3)
        }
        if simulation.flash > 0.01 {
            let flash = simulation.flash * (UIAccessibility.isReduceMotionEnabled ? 0.3 : 1)
            if isWhole {
                add(.light, at: SIMD2(cos(simulation.aim), sin(simulation.aim)) * 125, extent: SIMD2(repeating: 210), a: 210, color: SIMD3(1, 0.9, 0.8), strength: flash)
            } else {
                add(.light, extent: SIMD2(repeating: 620), a: 620, color: SIMD3(1, 0.93, 0.86), strength: flash * 1.5)
            }
        }
        return count
    }
}
