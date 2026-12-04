# RainbowBuddy 🌈

A small macOS menu-bar toy: a rubbery rainbow stick that lives on top of your windows.
Grab it with the mouse, drag it around, throw it — it sticks to window edges, Dock icons and screen borders.

Menu bar item 🌈: return the buddy to the top, or quit.

## Download

1. Download `RainbowBuddy.zip` from the [latest release](../../releases/latest) and unzip it.
2. The app is not notarized (ad-hoc signed), so macOS will block the first launch. Either:
   - right-click `RainbowBuddy.app` → **Open** → **Open**, or
   - run `xattr -dr com.apple.quarantine RainbowBuddy.app` and open it normally.
3. Optional: allow **Accessibility** (System Settings → Privacy & Security) so the buddy can stick to Dock icons. It works without it.

## Build from source

Requires macOS and the Xcode command line tools (`xcode-select --install`).

```sh
git clone https://github.com/VenskijNick/RainbowBuddy.git
cd RainbowBuddy
./build.sh              # compiles Sources/ and creates RainbowBuddy.app
open RainbowBuddy.app
```

`build.sh` runs `swiftc` over everything in `Sources/`, writes `Info.plist` and signs the bundle ad hoc.
The app runs as a menu-bar agent (no Dock icon); quit it from the 🌈 menu.

## Layout

```
Sources/
  main.swift              entry point
  App/AppDelegate.swift   menu bar item, accessibility prompt
  Core/                   constants, geometry (Surface, angles)
  World/World.swift       windows, Dock icons, screen edges -> surfaces
  View/                   overlay panel and drawing
  Buddy/                  state + game loop, mouse interaction, physics, soft body
```
