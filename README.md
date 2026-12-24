# Chimeburst

A one-thumb iPhone game. Two arms turn inside a ring: touch a direction and they clap there, and every bead they catch multiplies. Burst the ring before you run out of claps.

This is the first native build, with one level. It exists to answer one question: is it hard to put down on a real phone?

## Run it on your iPhone

You need Xcode 26 and an Apple account. The free kind works.

1. Open `Chimeburst.xcodeproj`.
2. Select the **Chimeburst** target, open **Signing & Capabilities**, and pick your team. If Xcode says the bundle identifier is taken, change `app.chimeburst` to one of your own.
3. Connect your iPhone, choose it at the top of the window, and press Run.
4. The first time, the phone may ask you to turn on Developer Mode under **Settings > Privacy & Security**. With a free account, also trust yourself under **Settings > General > VPN & Device Management**.

Use a real phone. The simulator has no haptics and doesn't show the real frame rate.

The Run button builds the Release version, because thousands of bead checks a frame are slow without optimization.

## Test the rules

```sh
swift test --package-path ChimeRules
```

## What's where

- `ChimeRules/` holds the whole game with no drawing and no sound: beads, arms, ring, claps, stones and the gold arc.
- `App/Game.swift` runs the rules and passes what happens to the sound, the haptics and the screen.
- `App/Renderer.swift` and `App/Shaders.metal` draw it with Metal.
- `App/Notes.swift` computes every sound, and `App/Mixer.swift` plays them. There are no audio files.
- `App/HapticEngine.swift` is the feel: a hum as the arms close, a knock for each clap and a long roll for the burst.

## Where to tune

- The level: `Level.first` in `ChimeRules/Sources/ChimeRules/Level.swift`.
- How the arms move: `press` and `moveArms` in `Simulation.swift`.
- Haptic strength: the numbers in `App/HapticEngine.swift`.
- Pitch and loudness: `App/Notes.swift` and `App/SoundEngine.swift`.
