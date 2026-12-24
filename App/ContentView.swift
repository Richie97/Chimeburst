import SwiftUI

struct ContentView: View {
    @ObservedObject var game: Game

    private let ink = Color(red: 1, green: 0.94, blue: 0.86)
    private let gold = Color(red: 1, green: 0.79, blue: 0.24)
    private let plum = Color(red: 0.17, green: 0.09, blue: 0.2)

    var body: some View {
        ZStack {
            GameView(game: game)
                .ignoresSafeArea()
                .accessibilityLabel("Game area. Touch a direction and the two arms clap there.")
            VStack(spacing: 6) {
                header
                if game.screen != .welcome { counter }
                Spacer()
                if game.screen == .playing {
                    MessageLine(text: game.message, id: game.messageID)
                        .foregroundStyle(game.message.hasPrefix("Touch") ? ink : gold)
                } else {
                    card
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .foregroundStyle(ink)
        .fontDesign(.rounded)
        .background(Color.black)
    }

    private var header: some View {
        HStack {
            HStack(spacing: 6) {
                if game.screen != .welcome {
                    ForEach(0..<game.level.claps, id: \.self) { k in
                        Circle()
                            .strokeBorder(gold, lineWidth: 2)
                            .background(Circle().fill(k < game.claps ? gold : .clear))
                            .frame(width: 13, height: 13)
                            .opacity(k < game.claps ? 1 : 0.4)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(game.claps) claps left")
            Spacer()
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
        .frame(height: 50)
    }

    private var counter: some View {
        VStack(spacing: 0) {
            Text(game.count, format: .number)
                .font(.system(size: 42, weight: .heavy))
                .monospacedDigit()
            Text("of \(game.level.goal) to burst")
                .font(.system(size: 16, weight: .medium))
                .opacity(0.8)
        }
        .allowsHitTesting(false)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 32, weight: .heavy))
            Text(detail).font(.system(size: 17, weight: .medium)).fixedSize(horizontal: false, vertical: true)
            Button {
                game.play()
            } label: {
                Text(game.screen == .welcome ? "Play" : "Play again")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(plum)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(gold, in: Capsule())
            }
            .padding(.top, 8)
        }
        .padding(22)
        .frame(maxWidth: 440)
        .background(plum, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private var title: String {
        switch game.screen {
        case .welcome: "Chimeburst"
        case .won: "It burst"
        case .lost, .playing: game.count > game.level.goal * 7 / 10 ? "So close" : "The ring held"
        }
    }

    private var detail: String {
        switch game.screen {
        case .welcome:
            "Touch where the two arms should clap. Every bead they catch multiplies, and the gold arc makes more. Keep clear of the dark stone."
        case .won:
            "You used \(game.used) claps, and your biggest made \(game.biggest) beads."
        case .lost, .playing:
            "You reached \(game.count) of \(game.level.goal). Let the arms open wide, then clap where the beads are thickest."
        }
    }
}

/// A word or two that appears and fades.
private struct MessageLine: View {
    let text: String
    let id: Int
    @State private var isShowing = false

    var body: some View {
        Text(text)
            .font(.system(size: 28, weight: .heavy))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 84)
            .opacity(isShowing && !text.isEmpty ? 1 : 0)
            .animation(.easeOut(duration: 0.25), value: isShowing)
            .allowsHitTesting(false)
            .task(id: id) {
                isShowing = true
                try? await Task.sleep(for: .seconds(text.hasPrefix("Touch") ? 4 : 1.1))
                if !Task.isCancelled { isShowing = false }
            }
    }
}
