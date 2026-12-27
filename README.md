# Chimeburst

A one-thumb iPhone game. Two arms turn inside a ring: touch a direction and they clap there, and every bead they catch multiplies. Burst the ring before you run out of claps.

## How it goes on forever

Every level is worked out from its number, in `Journey.swift`, so there is always a next one and it is the same for everybody. Levels come in worlds of ten, each with its own colors and key:

- **Level 5** of a world is a rush against the clock, **level 8** gives you three claps, and **level 10** is the big one.
- **Worlds 2 to 7** each bring one twist: a current, more stones, a crack that lets beads out, a ring that tips, a gold arc that won't stay still, and the dark. Worlds 8 to 10 mix two at a time.
- **Special beads** open when you clap right on them. The arms pass over them, so you have to aim.

| Bead | First seen | What it does |
| --- | --- | --- |
| Spare | level 4 | gives a clap back, or three seconds in a rush |
| Comet | level 7 | races round the ring, and breaks into a crowd |
| Prism | level 9 | makes two more of every bead in its clap |
| Spark | level 12 | splits the beads the arms missed |
| Magnet | level 15 | pulls every bead to the clap |
| Breaker | level 18 | smashes the stones into beads |
| Twin | level 23 | makes the next clap land on both sides |

### After level 100

The first hundred levels teach the game. From there on it keeps getting harder, with rules that never show up before:

| New rule | First seen | What it does |
| --- | --- | --- |
| Hunting stones | levels 101 to 110 | the stones move to the spot of the last clap |
| Burnout | levels 111 to 120 | beads that three claps in a row miss burn out, and later two |
| Splitting stones | levels 121 to 130 | a clap that jams throws out another stone, up to five |
| Shrinking gold | levels 131 to 140 | the gold arc narrows with each miss, and a hit opens it again |
| Rings in rings | level 150 | every tenth level has two rings to fill, and three from level 500. A ring that breaks gives three claps back |

From level 141 on, three twists come together, one or two of them from this table. Behind them the goals creep closer to the most that the claps can reach, the gold arc gets smaller, and streams, tilts and stones get faster. The climb is steep at first and gentler later, and it levels off near level 4,500, where good play still wins.

After every second loss on a level the game gives one more clap, up to three, so nobody gets stuck.

## Run it on your iPhone

You need Xcode 27.1 or later and an Apple account. The free kind works.

1. Open `Chimeburst.xcodeproj`.
2. Select the **Chimeburst** target, open **Signing & Capabilities**, and pick your team. If Xcode says the bundle identifier is taken, change `io.speedshift.chimeburst` to one of your own.
3. Connect your iPhone, choose it at the top of the window, and press Run.
4. The first time, the phone may ask you to turn on Developer Mode under **Settings > Privacy & Security**. With a free account, also trust yourself under **Settings > General > VPN & Device Management**.

Use a real phone. The simulator has no haptics and doesn't show the real frame rate.

The Run button builds the Release version, because thousands of bead checks a frame are slow without optimization.

To try a level you haven't reached, open **Product > Scheme > Edit Scheme > Run > Arguments** and add `-furthest 101`, or any other number. The first screen then lets you pick every level up to it, for as long as the argument is there.

## Test the rules

```sh
swift test -c release -Xswiftc -enable-testing --package-path ChimeRules
```

## TestFlight

`.github/workflows/ios.yml` tests the rules and builds the app on every pull request. When one is merged to `main`, it also signs the app and sends it to TestFlight. The version is `MARKETING_VERSION` in the Xcode project, and the build number comes from the workflow run. `DEVELOPER_DIR` in the workflow's two Mac jobs says which Xcode builds it.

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

- `ChimeRules/` holds the whole game with no drawing and no sound: beads, arms, ring, claps, special beads and levels.
- `ChimeRules/Sources/ChimeRules/Stage.swift` decides where the ring and the words go in a window of any shape, iPhone Duo's two screens and its fold included.
- `App/Game.swift` runs the rules and passes what happens to the sound, the haptics and the screen.
- `App/Renderer.swift` and `App/Shaders.metal` draw it with Metal.
- `App/AppIcon.icon` is the app icon. Open it with Icon Composer, which comes with Xcode.
- `App/WebPages.swift` holds the address of the privacy policy, which the first screen links to.
- `App/World.swift` holds the colors and keys, and `App/Words.swift` what the game says.
- `App/Notes.swift` computes every sound, and `App/Mixer.swift` plays them. There are no audio files.
- `App/HapticEngine.swift` is the feel: a hum as the arms close, a knock for each clap and a long roll for the burst.

## Where to tune

- The levels: `Journey.swift`. `slack` sets how forgiving they are, and `arrivals` when each special bead turns up. After level 100, `climb` sets how fast it gets harder and `steepLevel` what that does. A test holds levels 1 to 100 as they are.
- What a special bead does: `open` in `Simulation.swift`.
- How the arms move: `press` and `moveArms` in `Simulation.swift`.
- Haptic strength: the numbers in `App/HapticEngine.swift`.
- Pitch and loudness: `App/Notes.swift` and `App/SoundEngine.swift`.
