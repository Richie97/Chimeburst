import ChimeRules
import MetalKit
import UIKit

/// Draws the game with Metal, and moves it on by one frame each time.
@MainActor
final class Renderer: NSObject, MTKViewDelegate {
    private static let framesInFlight = 3
    private static let ringSteps = 192
    private static let maxShapes = 40
    /// Room for the biggest level when its ring is full, and the beads that got out.
    private static let maxBeads = 3200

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
    private let gate = DispatchSemaphore(value: Renderer.framesInFlight)
    private var frame = 0
    private var lastTime: CFTimeInterval?
    /// Where the ring goes, and where it is drawn while it moves there.
    private var stage: Stage
    private var hub: CGPoint
    private var pointsPerUnit: CGFloat

    private let ink = SIMD3<Float>(1, 0.94, 0.86)
    private let stoneTint = SIMD3<Float>(0.73, 0.66, 0.80)
    /// Stones that hunt, and the spot they are after.
    private let huntTint = SIMD3<Float>(0.96, 0.50, 0.42)
    private static let mostRings = 3

    init?(view: MTKView, game: Game, stage: Stage) {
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

        var frames: [FrameBuffers] = []
        for _ in 0..<Renderer.framesInFlight {
            guard let beads = device.makeBuffer(length: MemoryLayout<BeadPoint>.stride * Renderer.maxBeads, options: .storageModeShared),
                  let ring = device.makeBuffer(length: MemoryLayout<RingPoint>.stride * (Renderer.ringSteps + 1) * 2 * Renderer.mostRings, options: .storageModeShared),
                  let shapes = device.makeBuffer(length: MemoryLayout<Patch>.stride * Renderer.maxShapes, options: .storageModeShared)
            else { return nil }
            frames.append(FrameBuffers(beads: beads, ring: ring, shapes: shapes))
        }

        self.game = game
        self.stage = stage
        hub = stage.hub
        pointsPerUnit = stage.scale
        self.queue = queue
        self.ground = ground
        self.ringLine = ringLine
        self.beadDots = beadDots
        self.shapePatches = shapePatches
        self.frames = frames
        super.init()
    }

    /// The ring slides to its new place when the phone folds under it. In a window of a new size it starts there.
    func move(to next: Stage, slides: Bool) {
        stage = next
        guard !slides else { return }
        hub = next.hub
        pointsPerUnit = next.scale
    }

    private func slide(_ passed: Double) {
        let part = 1 - exp(-min(passed, 0.05) * 12)
        hub.x += (stage.hub.x - hub.x) * part
        hub.y += (stage.hub.y - hub.y) * part
        pointsPerUnit += (stage.scale - pointsPerUnit) * part
    }

    /// The direction from the middle of the ring to a point in the view, or nil too close to tell.
    func angle(to point: CGPoint) -> Float? {
        let dx = Float(point.x - hub.x), dy = Float(point.y - hub.y)
        return dx * dx + dy * dy > 100 ? atan2(dy, dx) : nil
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        if let last = lastTime {
            game.advance(by: Float(now - last))
            slide(now - last)
        }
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
        let world = game.world

        let pixelsPerPoint = Float(pixels.width / max(1, view.bounds.width))
        let scale = Float(pointsPerUnit) * pixelsPerPoint
        let size = SIMD2<Float>(Float(pixels.width), Float(pixels.height)) / scale
        var scene = SceneUniforms(
            size: size, hub: SIMD2(Float(hub.x), Float(hub.y)) * pixelsPerPoint / scale, scale: scale,
            glow: isWhole ? simulation.pressure : simulation.flash,
            pressure: simulation.state == .full ? 1 : simulation.pressure,
            time: simulation.time, inner: SIMD4(world.ground.0, 1), outer: SIMD4(world.ground.1, 1)
        )
        let sceneLength = MemoryLayout<SceneUniforms>.stride
        encoder.setVertexBytes(&scene, length: sceneLength, index: 0)
        encoder.setFragmentBytes(&scene, length: sceneLength, index: 0)

        encoder.setRenderPipelineState(ground)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

        if isWhole {
            let rings = min(simulation.ringsLeft, Renderer.mostRings)
            let points = writeRings(simulation, count: rings, to: buffers.ring)
            encoder.setRenderPipelineState(ringLine)
            encoder.setVertexBuffer(buffers.ring, offset: 0, index: 1)
            for ring in 0..<rings {
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: ring * points, vertexCount: points)
            }
        }

        let beads = writeBeads(simulation, world: world, to: buffers.beads)
        if beads > 0 {
            encoder.setRenderPipelineState(beadDots)
            encoder.setVertexBuffer(buffers.beads, offset: 0, index: 1)
            encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: beads)
        }

        let shapes = writeShapes(simulation, world: world, isWhole: isWhole, to: buffers.shapes)
        encoder.setRenderPipelineState(shapePatches)
        encoder.setVertexBuffer(buffers.shapes, offset: 0, index: 1)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: shapes)
        encoder.endEncoding()

        let gate = self.gate
        commands.addCompletedHandler { @Sendable _ in gate.signal() }
        commands.present(drawable)
        commands.commit()
    }

    /// How well the beads can be seen. In a dark level the light goes after a clap, and comes back as the arms close.
    private func light(in simulation: Simulation) -> Float {
        guard simulation.level.twists.contains(.night), simulation.state == .playing else { return 1 }
        let sinceLit = min(simulation.sinceClap, simulation.time - 1)
        let fading = exp(-max(0, sinceLit - 0.7) * 2.2)
        return max(0.07, max(fading, simulation.closing * 0.6))
    }

    private func writeBeads(_ simulation: Simulation, world: World, to buffer: MTLBuffer) -> Int {
        let limit = Renderer.maxBeads
        let out = buffer.contents().bindMemory(to: BeadPoint.self, capacity: limit)
        let ahead = game.leftover
        let light = self.light(in: simulation)
        let tints = [SIMD4(world.beads.0, 1), SIMD4(world.beads.1, 1)]
        var count = 0
        for i in 0..<min(simulation.total, limit) {
            let bead = simulation.beads[i]
            var color = tints[Int(bead.tint & 1)]
            var kind: Float = 0
            var seen = max(light, bead.heat)
            if bead.missed > 0 { // it goes dark before it burns out
                seen *= 1 - 0.72 * Float(bead.missed) / Float(max(1, simulation.level.burnout - 1))
            }
            if bead.isStone {
                color = SIMD4(simulation.level.hunt > 0 ? huntTint : stoneTint, 1)
                kind = 1
                seen = max(light, 0.45)
            } else if let gift = bead.gift {
                color = SIMD4(gift.color, 1)
                kind = 2 + Float(gift.rawValue)
                seen = max(light, 0.6)
            }
            out[count] = BeadPoint(
                at: SIMD2(bead.x + bead.vx * ahead, bead.y + bead.vy * ahead),
                size: bead.size, heat: bead.heat, color: color, light: seen, kind: kind
            )
            count += 1
        }
        for escape in simulation.escapes.prefix(limit - count) {
            out[count] = BeadPoint(
                at: SIMD2(escape.x, escape.y), size: simulation.beadSize, heat: 0,
                color: tints[Int(escape.tint & 1)], light: escape.life, kind: 0
            )
            count += 1
        }
        return count
    }

    /// The ring the beads are in comes first, with its gold arc. The rings still around it are plain lines.
    /// Returns the number of points in each.
    private func writeRings(_ simulation: Simulation, count rings: Int, to buffer: MTLBuffer) -> Int {
        let count = (Renderer.ringSteps + 1) * 2
        let out = buffer.contents().bindMemory(to: RingPoint.self, capacity: count * rings)
        for i in 0...Renderer.ringSteps {
            let angle = Float(i % Renderer.ringSteps) / Float(Renderer.ringSteps) * fullTurn
            let edge = simulation.edgeRadius(at: angle) + 1
            let way = SIMD2<Float>(cos(angle), sin(angle))
            let crack = simulation.crackWeight(at: angle)
            for ring in 0..<rings {
                let radius = edge + 7 * Float(ring)
                let gold = crack > 0 ? -crack : ring == 0 ? simulation.arcWeight(at: angle) : 0
                let at = ring * count + i * 2
                out[at] = RingPoint(at: way * (radius - 13), side: -1, gold: gold)
                out[at + 1] = RingPoint(at: way * (radius + 13), side: 1, gold: gold)
            }
        }
        return count
    }

    private func writeShapes(_ simulation: Simulation, world: World, isWhole: Bool, to buffer: MTLBuffer) -> Int {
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
            if simulation.isTwinned { // a pale second pair, for the clap on the other side
                add(.arm, extent: SIMD2(190, 20), angle: angle + .pi, a: 58, b: end, color: ink, strength: 0.4)
            }
        }
        if isWhole && simulation.level.weight > 0 { // the side the beads are falling to
            add(.light, at: SIMD2(cos(simulation.tilt), sin(simulation.tilt)) * 200, extent: SIMD2(repeating: 130), a: 130, color: world.beads.1, strength: 0.35)
        }
        if isWhole, simulation.level.hunt > 0, let spot = simulation.lastClap { // where the stones are heading
            add(.light, at: SIMD2(cos(spot), sin(spot)) * 112, extent: SIMD2(repeating: 52), a: 52, color: huntTint, strength: 0.4)
        }
        if isWhole && simulation.pullLeft > 0 {
            let strength = 0.6 * min(1, simulation.pullLeft)
            add(.light, at: SIMD2(cos(simulation.pullAngle), sin(simulation.pullAngle)) * 118, extent: SIMD2(repeating: 90), a: 90, color: SIMD3(1, 0.35, 0.4), strength: strength)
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
