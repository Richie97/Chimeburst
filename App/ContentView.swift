import ChimeRules
import SwiftUI

struct ContentView: View {
    @ObservedObject var game: Game

    private let ink = Color(red: 1, green: 0.94, blue: 0.86)
    private let gold = Color(red: 1, green: 0.79, blue: 0.24)
    private let plum = Color(red: 0.17, green: 0.09, blue: 0.2)

    /// Test only: a made-up window with its insets and fold.
    struct Shape: Equatable {
        var name = "", size = CGSize.zero, edges = Stage.Edges(), fold: CGRect?
        /// name,width,height,top,left,bottom,right[,v|h] with the fold 20 points wide in the middle
        init(_ text: String) {
            let p = text.split(separator: ",").map(String.init), n = p.map { CGFloat(Double($0) ?? 0) }
            name = p[0]; size = CGSize(width: n[1], height: n[2]); edges = .init(top: n[3], left: n[4], bottom: n[5], right: n[6])
            if p.count > 7 { fold = p[7] == "v" ? CGRect(x: size.width / 2 - 10, y: 0, width: 20, height: size.height) : CGRect(x: 0, y: size.height / 2 - 10, width: size.width, height: 20) }
        }
        static let all = (ProcessInfo.processInfo.environment["SHAPES"] ?? "").split(separator: " ").map { Shape(String($0)) }
        static var now: Shape? {
            all.isEmpty ? nil : all[Int(ProcessInfo.processInfo.systemUptime - start) / 3 % all.count]
        }
        static let start = ProcessInfo.processInfo.systemUptime
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            if let shape = Shape.now {
                let _ = print("STATE \(shape.name) at \(ProcessInfo.processInfo.systemUptime) \(game.screen) level \(game.number) claps \(game.claps) count \(game.count) left \(game.simulation.timeLeft) ran \(game.simulation.time) \(game.probeStage)")
                let _ = fflush(stdout)
                let e = shape.edges, stage = Stage(window: shape.size, edges: e, crease: shape.fold)
                content(EdgeInsets(top: e.top, leading: e.left, bottom: e.bottom, trailing: e.right), shape.size, stage, fake: true)
                    .padding(EdgeInsets(top: e.top, leading: e.left, bottom: e.bottom, trailing: e.right))
                    .frame(width: shape.size.width, height: shape.size.height).clipped()
                    .overlay { if let f = shape.fold { Rectangle().fill(.white.opacity(0.12)).frame(width: f.width, height: f.height) } }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else { real }
        }
        .persistentSystemOverlays(.hidden)
        .foregroundStyle(ink)
        .fontDesign(.rounded)
        .background(Color.black)
        .overlay { GeometryReader { proxy in TimelineView(.periodic(from: .now, by: 0.1)) { now in Text(Self.probe(proxy) + " state \(game.screen) level \(game.number) claps \(game.claps) count \(game.count) left \(game.simulation.timeLeft) ran \(game.simulation.time) at \(now.date.timeIntervalSince1970) presses\(game.presses) stage \(game.probeStage)") }.font(.system(size: 4)).opacity(0.02).accessibilityIdentifier("probe").allowsHitTesting(false) } }
    }

    private var real: some View {
        GeometryReader { proxy in
            let edges = proxy.safeAreaInsets
            let window = CGSize(width: proxy.size.width + edges.leading + edges.trailing, height: proxy.size.height + edges.top + edges.bottom)
            let stage = Stage(
                window: window,
                edges: Stage.Edges(top: edges.top, left: edges.leading, bottom: edges.bottom, right: edges.trailing),
                crease: crease(in: proxy)
            )
            content(edges, window, stage, fake: false)
        }
    }

    private func content(_ edges: EdgeInsets, _ window: CGSize, _ stage: Stage, fake: Bool) -> some View {
            ZStack(alignment: .topLeading) {
                GameView(game: game, window: window, stage: stage)
                    .padding(fake ? EdgeInsets(top: -edges.top, leading: -edges.leading, bottom: -edges.bottom, trailing: -edges.trailing) : EdgeInsets())
                    .ignoresSafeArea()
                    .accessibilityLabel("Game area. Touch a direction and the two arms clap there.")
                let place = game.screen == .playing ? stage.panel : stage.card
                words(on: stage)
                    .frame(width: place.width, height: place.height)
                    .offset(x: place.minX - edges.leading, y: place.minY - edges.top)
                    .animation(.smooth(duration: 0.35), value: stage)
                muteButton
                    .frame(height: 50)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
    }

    static func probe(_ proxy: GeometryProxy) -> String {
        let i = proxy.safeAreaInsets
        var words = "safe \(proxy.size) insets t\(i.top) l\(i.leading) b\(i.bottom) r\(i.trailing)"
        if #available(iOS 27.1, *) {
            for (name, kind) in [("division", ReservedRegion.Kind.division), ("occlusion", .occlusion)] {
                for region in proxy.reservedRegions(kind: kind, options: .includeInactive) { words += " \(name) \(region.isActive) \(region.frame)" }
            }
        }
        return words
    }

    /// The fold of a half open iPhone Duo, in the window's own points. Nil while it's closed or flat.
    private func crease(in proxy: GeometryProxy) -> CGRect? {
        guard #available(iOS 27.1, *) else { return nil }
        return proxy.reservedRegions(kind: .division, layoutDirectionBehavior: .fixed).first?.frame
            .offsetBy(dx: proxy.safeAreaInsets.leading, dy: proxy.safeAreaInsets.top)
    }

    private func words(on stage: Stage) -> some View {
        VStack(spacing: 6) {
            if game.screen == .playing {
                status(on: stage)
                counter
                Spacer()
                NoticeLine(notice: game.notice, gold: gold)
            } else {
                if !stage.isSplit { status(on: stage) }
                // The card needs most of a short panel. The count goes first, and then the card scrolls.
                ViewThatFits(in: .vertical) {
                    VStack(spacing: 6) {
                        if game.screen != .welcome { counter }
                        Spacer(minLength: 0)
                        card
                    }
                    VStack(spacing: 6) {
                        Spacer(minLength: 0)
                        card
                    }
                    ScrollView { card }.scrollIndicators(.hidden)
                }
            }
        }
    }

    // MARK: The top of the screen

    private func status(on stage: Stage) -> some View {
        clapsOrClock
            .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50, alignment: .leading)
            .padding(.trailing, stage.isSplit ? 0 : 54)
    }

    @ViewBuilder private var clapsOrClock: some View {
        if game.screen != .welcome {
            if game.level.isRush {
                Label("\(game.seconds)", systemImage: "timer")
                    .font(.system(size: 22, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(game.seconds <= 3 ? Color.red : gold)
                    .accessibilityLabel("\(game.seconds) seconds left")
            } else {
                clapDots
            }
        } else {
            Color.clear.allowsHitTesting(false)
        }
    }

    private var muteButton: some View {
        Button {
            game.isMuted.toggle()
        } label: {
            Image(systemName: game.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 46, height: 46)
                .background(ink.opacity(0.12), in: Circle())
        }
        .accessibilityLabel(game.isMuted ? "Turn sound on" : "Mute sound")
    }

    private var clapDots: some View {
        HStack(spacing: 6) {
            ForEach(0..<max(game.level.claps, game.claps), id: \.self) { k in
                Circle()
                    .strokeBorder(gold, lineWidth: 2)
                    .background(Circle().fill(k < game.claps ? gold : .clear))
                    .frame(width: 13, height: 13)
                    .opacity(k < game.claps ? 1 : 0.4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(game.claps) claps left")
    }

    private var counter: some View {
        VStack(spacing: 0) {
            Text(game.count, format: .number)
                .font(.system(size: 42, weight: .heavy))
                .monospacedDigit()
            Text("of \(game.level.goal) to burst")
                .font(.system(size: 16, weight: .medium))
                .opacity(0.8)
            Text("\(World.title(of: game.number)) · Level \(game.number)")
                .font(.system(size: 14, weight: .semibold))
                .opacity(0.6)
                .padding(.top, 2)
        }
        .allowsHitTesting(false)
    }

    // MARK: Between levels

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 32, weight: .heavy))
            Text(detail).font(.system(size: 17, weight: .medium)).fixedSize(horizontal: false, vertical: true)
            if game.screen == .welcome && game.furthest > 1 { picker }
            Button {
                game.play()
            } label: {
                Text(action)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(plum)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(gold, in: Capsule())
            }
            .padding(.top, 8)
            if game.screen == .welcome {
                Link("Privacy and help", destination: WebPages.privacy)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            if game.screen != .welcome {
                Button("Levels") { game.showLevels() }
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .padding(22)
        .frame(maxWidth: 440)
        .background(plum, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    /// Any level reached so far can be played again.
    private var picker: some View {
        HStack {
            step("chevron.left", by: -1, label: "Level before")
            VStack(spacing: 0) {
                Text("Level \(game.number)").font(.system(size: 20, weight: .heavy)).monospacedDigit()
                Text(World.title(of: game.number)).font(.system(size: 15, weight: .medium)).opacity(0.7)
            }
            .frame(maxWidth: .infinity)
            step("chevron.right", by: 1, label: "Level after")
        }
        .padding(.top, 6)
    }

    private func step(_ symbol: String, by change: Int, label: String) -> some View {
        Button {
            game.pick(game.number + change)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .frame(width: 48, height: 48)
                .background(ink.opacity(0.12), in: Circle())
        }
        .buttonRepeatBehavior(.enabled)
        .disabled(!(1...game.furthest).contains(game.number + change))
        .accessibilityLabel(label)
    }

    private var action: String {
        switch game.screen {
        case .welcome: "Play"
        case .won: "Level \(game.number + 1)"
        case .lost, .playing: "Try again"
        }
    }

    private var title: String {
        switch game.screen {
        case .welcome: "Chimeburst"
        case .won: game.level.kind == .big ? "\(World.title(of: game.number)) is clear" : "It burst"
        case .lost, .playing: game.level.isRush ? "Time's up" : game.count > game.level.goal * 7 / 10 ? "So close" : "The ring held"
        }
    }

    private var detail: String {
        switch game.screen {
        case .welcome:
            return "Touch where the two arms should clap. Every bead they catch multiplies, until the ring bursts."
        case .won:
            let run = game.streak > 1 ? " That's \(game.streak) levels in a row." : ""
            return "You used \(game.used) claps, and your biggest made \(game.biggest) beads.\(run)"
        case .lost, .playing:
            let reached = "You reached \(game.count) of \(game.level.goal)."
            guard game.help > 0 else { return "\(reached) Let the arms open wide, then clap where the beads are thickest." }
            let extra = game.level.isRush ? "\(game.help * 3) more seconds" : game.help == 1 ? "1 extra clap" : "\(game.help) extra claps"
            return "\(reached) You get \(extra) this time."
        }
    }
}

/// A few words that appear and fade.
private struct NoticeLine: View {
    let notice: Notice
    let gold: Color
    @State private var isShowing = false

    var body: some View {
        VStack(spacing: 4) {
            Text(notice.title)
                .font(.system(size: 28, weight: .heavy))
                .foregroundStyle(gold)
            if !notice.detail.isEmpty {
                Text(notice.detail)
                    .font(.system(size: 18, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 420, minHeight: 96)
        .opacity(isShowing && !notice.title.isEmpty ? 1 : 0)
        .animation(.easeOut(duration: 0.25), value: isShowing)
        .allowsHitTesting(false)
        .task(id: notice.id) {
            isShowing = true
            try? await Task.sleep(for: .seconds(notice.detail.isEmpty ? 1.1 : 5))
            if !Task.isCancelled { isShowing = false }
        }
    }
}
