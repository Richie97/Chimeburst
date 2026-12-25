# Chimeburst

A one-thumb iPhone game. Two arms turn inside a ring: touch a direction and they clap there, and every bead they catch multiplies. Burst the ring before you run out of claps.

This is the first native build, with one level. It exists to answer one question: is it hard to put down on a real phone?

## Run it on your iPhone

You need Xcode 26 and an Apple account. The free kind works.

1. Open `Chimeburst.xcodeproj`.
2. Select the **Chimeburst** target, open **Signing & Capabilities**, and pick your team. If Xcode says the bundle identifier is taken, change `io.speedshift.chimeburst` to one of your own.
3. Connect your iPhone, choose it at the top of the window, and press Run.
4. The first time, the phone may ask you to turn on Developer Mode under **Settings > Privacy & Security**. With a free account, also trust yourself under **Settings > General > VPN & Device Management**.

Use a real phone. The simulator has no haptics and doesn't show the real frame rate.

The Run button builds the Release version, because thousands of bead checks a frame are slow without optimization.

## Test the rules

```sh
swift test --package-path ChimeRules
```

## TestFlight

`.github/workflows/ios.yml` tests the rules and builds the app on every pull request. When one is merged to `main`, it also signs the app and sends it to TestFlight. The version is `MARKETING_VERSION` in the Xcode project, and the build number comes from the workflow run.

It needs this once:

1. **App ID:** register `io.speedshift.chimeburst` under **Identifiers** at developer.apple.com. It needs no extra capabilities.
2. **App record:** in App Store Connect, add a new iOS app with that bundle ID.
3. **API key:** in App Store Connect, under **Users and Access > Integrations > App Store Connect API**, make a **Team** key with the **Admin** role. Apple refuses to sign for lower roles. Its `.p8` file downloads only once.
4. **GitHub environment:** in this repository, under **Settings > Environments**, make one called `testflight`. Under **Deployment branches and tags**, allow only `main`, so no other branch can read the key. Then add:

| Kind | Name | Value |
| --- | --- | --- |
| Variable | `APPLE_TEAM_ID` | the ten-character team ID, under **Membership details** at developer.apple.com |
| Secret | `APP_STORE_CONNECT_ISSUER_ID` | the issuer ID above the list of keys |
| Secret | `APP_STORE_CONNECT_KEY_ID` | the key's ID |
| Secret | `APP_STORE_CONNECT_PRIVATE_KEY` | everything in the `.p8` file |

5. **Testers:** after the first upload, make an internal group on the app's TestFlight page and leave automatic distribution on. Every later build then reaches it by itself.

To upload again without a merge, open **Actions > iOS** and press **Run workflow** on `main`.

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
