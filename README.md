<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="SwitchMate icon" />
</p>

<h1 align="center">SwitchMate</h1>

<p align="center">
  A fast, focused window switcher for macOS: live previews, three layouts, session-aware interaction styles, smart search &amp; app launcher, Spaces &amp; Mission Control handoff, three-finger trackpad gestures with haptics, configurable mouse toggle, and a full CLI.
</p>

<p align="center">
  <a href="https://github.com/gabrielrs0uza/switchmate/releases/latest">Download DMG</a> ·
  <a href="#installation">Installation</a> ·
  <a href="#trackpad--mouse-setup">Trackpad &amp; Mouse Setup</a> ·
  <a href="#cli">CLI</a> ·
  <a href="#automatic-updates">Automatic Updates</a> ·
  <a href="#license">License (GPL-3.0)</a>
</p>

---

**SwitchMate** switches between windows, not just apps. Press `⌥ Option + Tab`, swipe up with three fingers, or click a mouse button, and every open window appears in a switcher you can search, filter across Spaces, and act on.

## Features

- **Three Switcher Layouts** — **Thumbnails** (live or static window previews), **Compact List** (a row per window with its app icon and title), and **App Icons** (large app icons with the window title underneath). Pick one in **Settings → Switcher** or with `switchmate config set windowSwitcherLayout appIcons`. Compact List and App Icons need no Screen Recording permission.
- **Visual 5-Tab Settings** — **Switcher**, **Appearance**, **Keyboard**, **Trackpad & Mouse**, and **General**, built with visual cards, a live Appearance preview, and instant search across every setting.
- **Session-Aware Interaction Styles** — Switch in one click between **Classic Keyboard**, **Hybrid** (recommended: fast hold-and-release `⌥ Tab`, while trackpad swipe or mouse toggle stays open with Search), and **Stay Open & Search** — or customize keyboard, trackpad, toggle shortcut, and mouse triggers independently.
- **Smart Search & Installed App Launcher** — Hidden during quick hold-and-release (press `/` anytime to open Search and latch the panel open), and automatically focused when staying open. Type to filter open windows or launch installed apps that aren't running yet, ranked by exact, prefix, word, initials, and fuzzy matches plus launch frequency.
- **Spaces & Mission Control Handoff** — Floating top bar with an **All Spaces / Current Space** toggle and a **Mission Control** button (also `⌘↑` or a second quick three-finger swipe up while open). Includes multi-monitor-safe Space topology, smart **Desktop** / **Full Screen** badges (`Other Desktops`, `All Desktops`, or `Off`), and a clean empty-Desktop state so you can still search, launch apps, or jump to All Spaces.
- **Trackpad 3-Finger Gestures & Haptics** — Swipe up (or sideways, with 3 or 4 fingers) to open, slide to choose, swipe down with 3 fingers to dismiss without switching, or swipe up again for Mission Control. Choose whether lifting your fingers switches immediately or keeps the panel open, paired with **Light**, **Medium**, or **Strong** (double-pulse) Force Touch haptics.
- **Configurable Mouse & MX Master One-Button Toggle** — Bind a direct mouse button (**Middle**, **Back (4)**, or **Forward (5)**) right in **Settings → Trackpad & Mouse** with no extra mouse software, or pair a dedicated **Stay-Open Toggle Shortcut** with Logi Options+, Razer, or Stream Deck — 1 click opens with Search, 2nd click closes, without touching `⌥ Option + Tab`.
- **Useful Menu Bar Menu** — Show the switcher, pause or resume it, switch layouts, filter to the current display or Space, toggle trackpad gestures, switch Interaction Style, open Settings, and check for updates directly from the menu bar.
- **Window Actions & Deep Customization** — Close, minimize, fullscreen, maximize, bring to current Space, or quit directly from the switcher; keep running apps visible after closing their last window; collapse native tabs; tune macOS Liquid Glass, frosted materials, highlight colors, dim unselected windows, borders, and shadows.
- **74 CLI Settings** — `switchmate` inspects, configures, and controls the running app from any terminal with validation, JSON output, and presets. See [CLI](#cli).
- **Sparkle 2 Auto-Updates** — Ed25519-signed updates from GitHub Releases with native Light/Dark release notes right inside Sparkle's update dialog.
- **Homebrew Install** — One-line install via `brew install --cask gabrielrs0uza/tap/switchmate`, including the `switchmate` CLI symlink.
- **AppleScript Support** — `tell application "SwitchMate" to show switcher`.

## Requirements

- macOS 13.0 or later (macOS 14.5+ recommended; Liquid Glass requires macOS 26+).
- **Accessibility** permission (to list, focus, and switch windows).
- **Screen Recording** permission (optional — only needed for window thumbnails; Compact List and App Icons work without it).
- Force Touch trackpad or Magic Trackpad for haptic feedback.

## Installation

### Homebrew

```sh
brew install --cask gabrielrs0uza/tap/switchmate
```

### Download DMG
Download the latest `SwitchMate-*.dmg` from [GitHub Releases](https://github.com/gabrielrs0uza/switchmate/releases/latest) and drag **SwitchMate** to `/Applications`.

> **First launch note:** Since releases are currently ad-hoc signed (not notarized with a paid Apple Developer ID), if macOS Gatekeeper warns on first launch, run:
> ```sh
> xattr -dr com.apple.quarantine /Applications/SwitchMate.app
> ```

### One-line install (GitHub Release)
```sh
curl -fsSL https://raw.githubusercontent.com/gabrielrs0uza/switchmate/main/scripts/install.sh | bash
```

### Build and install from Git source
Requires full Xcode:
```sh
git clone https://github.com/gabrielrs0uza/switchmate.git
cd switchmate
./scripts/build-local.sh
```

## Trackpad & Mouse Setup

- **3 fingers up = SwitchMate, 4 fingers up = Mission Control (or swipe up twice):**
  In *System Settings → Trackpad → More Gestures*, set **Mission Control** to *Swipe Up with Four Fingers* (freeing 3 fingers up for SwitchMate). Swipe up with 3 fingers to open, swipe down with 3 fingers to dismiss, or swipe up a second time while open to hand off to Mission Control.
- **Direct one-button mouse toggle (no mouse software needed):**
  In **SwitchMate → Settings → Trackpad & Mouse → Open with Mouse**, pick **Middle**, **Back (4)**, or **Forward (5)**. One click opens SwitchMate and keeps it open with Search; the next click closes it.
- **Programmable mouse (Logitech MX Master, Razer, Stream Deck):**
  1. In **SwitchMate → Settings → Trackpad & Mouse → Open with Mouse**, set a **Toggle shortcut** (for example `⌥⇧Tab`).
  2. In **Logi Options+** (or your mouse software), assign any button to that Toggle shortcut — 1 click opens SwitchMate with Search, 2nd click closes it, while keeping `⌥ Option + Tab` fast hold-and-release.

## CLI

The app binary doubles as a command-line tool. `switchmate <command>` runs headless (no Dock icon, no menu bar icon, no window), validates every change, and applies it to the running app immediately — no plist keys to guess and nothing to restart.

The Homebrew cask links `switchmate` automatically. `scripts/install.sh` and `scripts/build-local.sh` link it at `~/.local/bin/switchmate`. With a manual DMG install, link it yourself:

```sh
mkdir -p ~/.local/bin
ln -sf /Applications/SwitchMate.app/Contents/MacOS/SwitchMate ~/.local/bin/switchmate
```

**Commands** (add `--json` to any command for machine-readable output):

```sh
switchmate status --json                          # version, build, running PID, permissions, update feed
switchmate config list                            # all 74 settings: value, default, allowed values
switchmate config get trackpadSwitcherSwipeFingers
switchmate config set trackpadSwitcherSwipeFingers 4
switchmate config set trackpadSwitcherSwipeSensitivity 1.2
switchmate config set windowSwitcherLayout appIcons   # thumbnails | compactList | appIcons
switchmate config set switcherMouseTriggerButton button4  # none | middle | button4 | button5
switchmate config set spaceBadgeDisplayMode otherDesktops # off | otherDesktops | allDesktops
switchmate config set previewCornerRadius 14
switchmate config set hoverHighlightColor '#3B82F6'   # hex colors; quote the #, or leave it out
switchmate config set customBackgroundColor none      # back to the default background
switchmate config reset [<key>]                   # one setting, or all listed settings, back to defaults
switchmate preset list
switchmate preset apply hybrid                    # classic-keyboard | hybrid | stay-open
switchmate show                                   # open the window switcher
switchmate hide                                   # close it without switching windows
switchmate --help
```

Besides triggers, Search, Spaces, and Mission Control handoff, the CLI covers layout, preview size, corner radius, animations, Light/Dark appearance, highlight and background colors, window buttons, Liquid Glass, borders, and shadows; `switchmate config list` lists all 74 settings. Colors are read and written as `#RRGGBB` or `#RRGGBBAA`.

Invalid keys, wrong types, out-of-range numbers, and unknown enum values are rejected with a clear message and a non-zero exit code (`1` for a rejected value or failed command, `2` for wrong usage). Nothing is written when a value is rejected.

| Preset | What it does |
| --- | --- |
| `classic-keyboard` | Hold `⌥ Tab` and release to switch. Minimal and fast, with trackpad swipe and mouse hover off. |
| `hybrid` | Fast hold-and-release `⌥ Tab` on keyboard; 3-finger trackpad swipe or mouse toggle stays open with Search ready. |
| `stay-open` | Tap once to open, type to filter windows or launch apps, or click to pick. Pressing the shortcut again closes it. |

Legacy preset aliases (`trackpad-sticky`, `trackpad-classic`, `mouse-1click`) remain supported for existing scripts and dotfiles.

`status` reports the permissions of the running app. When SwitchMate isn't running it can only report those of the terminal that ran the command, and says so (`permissionsSource` is `cli` instead of `app`).

## Automatic Updates

SwitchMate checks for updates automatically using **Sparkle 2** against [`appcast.xml`](https://raw.githubusercontent.com/gabrielrs0uza/switchmate/main/appcast.xml) and verifies every archive against the embedded Ed25519 public key (`SUPublicEDKey`). You can also check manually from the menu bar (**Check for Updates…**) or **Settings → General**.

## Development & Testing

Run the full test suite (374 tests across 36 suites):

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild -project SwitchMate.xcodeproj -scheme SwitchMate -configuration Debug \
  -destination 'platform=macOS' \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO test
```

Build a signed Release DMG (and update `appcast.xml` if `SPARKLE_ED25519_PRIVATE_KEY` is set or your Ed25519 private key is at `~/.config/switchmate/sparkle_ed25519.key`):

```sh
./scripts/build-release.sh 0.1.0 1 release-notes.md
```

The release notes (a Markdown or HTML file; without one, the commits since the previous tag) are embedded in `appcast.xml` as a small HTML page that follows the system font and Light/Dark appearance, so Sparkle's update dialog shows them natively. `dist/release-notes-<version>.html` keeps a copy to preview.

Build from source and install to `/Applications`, signing with a local code-signing identity (defaults to ad hoc `-`):

```sh
SIGN_IDENTITY="Your Local Identity" ./scripts/build-local.sh
```

## License

Licensed under [GPL-3.0](LICENSE). Window capture and management engine originally forked from [DockDoor](https://github.com/ejbills/DockDoor) (GPL-3.0), heavily rebuilt into SwitchMate.
