import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Where the ring and the words go in a window of any shape, folded or flat. In points, from the window's top left.
///
/// Only the window's own shape counts, never the kind of phone, so it also holds in Split View and iPhone Mirroring.
public struct Stage: Equatable, Sendable {
    /// Room that the system keeps at each edge of the window. The sides can differ.
    public struct Edges: Equatable, Sendable {
        public var top, left, bottom, right: CGFloat

        public init(top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0) {
            self.top = top
            self.left = left
            self.bottom = bottom
            self.right = right
        }
    }

    /// The middle of the ring.
    public let hub: CGPoint
    /// Points in one game unit.
    public let scale: CGFloat
    /// Where the claps, the count and the words go during a level.
    public let panel: CGRect
    /// Where the card goes between levels. It may cover part of the ring, but it's never too narrow to read.
    public let card: CGRect
    /// True when the words have a side of the window to themselves, so nothing covers the ring.
    public let isSplit: Bool

    /// What the ring needs across, in game units: its glow and the finger's marker too.
    static let ringWidth: CGFloat = 390
    /// The same on its own half, where only the marker has to fit.
    static let ringHeight: CGFloat = 404
    /// Kept free above the ring for the claps and the count, and below it for a line of words.
    static let above: CGFloat = 150, below: CGFloat = 100
    static let margin: CGFloat = 20
    /// The narrowest side of the window that a card fits in.
    static let cardWidth: CGFloat = 380

    /// `crease` is the fold while the phone is half open, and nil when it's flat or closed.
    public init(window: CGSize, edges: Edges = Edges(), crease: CGRect? = nil) {
        let all = CGRect(origin: .zero, size: window)
        let safe = CGRect(
            x: edges.left, y: edges.top,
            width: max(0, window.width - edges.left - edges.right), height: max(0, window.height - edges.top - edges.bottom)
        )

        if let crease, let (words, ring) = Stage.halves(of: all, at: crease) {
            isSplit = true
            // The ring takes the right side or the bottom, where the thumbs are.
            hub = CGPoint(x: ring.midX, y: ring.midY)
            scale = min(ring.width / Stage.ringWidth, ring.height / Stage.ringHeight)
            panel = Stage.inset(words.intersection(safe))
            card = panel
        } else if window.width > window.height * 1.1 {
            isSplit = true
            let column = min(360, max(230, safe.width * 0.36))
            let ring = CGRect(x: safe.minX + column, y: 0, width: safe.width - column, height: window.height)
            hub = CGPoint(x: ring.midX, y: ring.midY)
            scale = min(ring.width / Stage.ringWidth, ring.height / Stage.ringHeight)
            panel = Stage.inset(CGRect(x: safe.minX, y: safe.minY, width: column, height: safe.height))
            card = Stage.inset(CGRect(x: safe.minX, y: safe.minY, width: min(safe.width, max(column, Stage.cardWidth)), height: safe.height))
        } else {
            isSplit = false
            let top = safe.minY + Stage.above, bottom = safe.maxY - Stage.below
            // On a tall phone the ring sits in the middle. A shorter window moves and shrinks it to clear the words.
            // Closed, iPhone Duo keeps a strip free down one side, so the ring lines up with the words beside it.
            scale = max(0.1, min(safe.width / Stage.ringWidth, window.height / 600, (bottom - top) / Stage.ringWidth))
            let reach = Stage.ringWidth / 2 * scale
            hub = CGPoint(x: safe.midX, y: max(top + reach, min(bottom - reach, all.midY)))
            panel = Stage.inset(safe)
            card = panel
        }
    }

    /// The words' side and the ring's side of a fold. Nil when the fold leaves one of them too small to use.
    private static func halves(of all: CGRect, at crease: CGRect) -> (words: CGRect, ring: CGRect)? {
        let least: CGFloat = 220
        if crease.height >= crease.width {
            guard crease.minX >= least, all.maxX - crease.maxX >= least else { return nil }
            return (
                CGRect(x: 0, y: 0, width: crease.minX, height: all.height),
                CGRect(x: crease.maxX, y: 0, width: all.maxX - crease.maxX, height: all.height)
            )
        }
        guard crease.minY >= least, all.maxY - crease.maxY >= least else { return nil }
        return (
            CGRect(x: 0, y: 0, width: all.width, height: crease.minY),
            CGRect(x: 0, y: crease.maxY, width: all.width, height: all.maxY - crease.maxY)
        )
    }

    private static func inset(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX + margin, y: rect.minY, width: max(0, rect.width - margin * 2), height: max(0, rect.height - 16))
    }

    /// Whether a window this shape may turn on its side. A tall phone keeps the game upright, as it always has.
    /// iPhone Duo is squarer, closed or open, and stands on its edge like a tent.
    public static func turns(_ window: CGSize) -> Bool {
        let long = max(window.width, window.height), short = min(window.width, window.height)
        return short > 0 && long / short < 1.7
    }
}
