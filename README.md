<div align="center">

<p>
  <strong>English</strong> &nbsp;·&nbsp;
  <a href="README.zh-CN.md">简体中文</a> &nbsp;·&nbsp;
  <a href="README.ja.md">日本語</a>
</p>

<img src="docs/assets/social-preview.png" alt="BarClearer — Minimalist Native macOS 27 Menu Bar Manager with Liquid Glass UI" width="840" />

<h1>BarClearer</h1>

<p>
  <strong>A minimalist, privacy-first native macOS 27+ menu bar manager.</strong><br />
  Instant zero-flicker icon hiding via native system visibility assertions, a 120Hz Liquid Glass configuration popover, and <strong>zero Screen Recording permission</strong>.
</p>

<p>
  <a href="https://github.com/Longwind1984/BarClearer/releases/latest">
    <img src="https://img.shields.io/github/v/release/Longwind1984/BarClearer?style=flat-square&color=38BDF8&label=Release" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-27%2B-0B0D12?style=flat-square&logo=apple&logoColor=E8F3FF" alt="macOS 27+" />
  <img src="https://img.shields.io/badge/Arch-Apple%20Silicon-0B0D12?style=flat-square" alt="Apple Silicon" />
  <img src="https://img.shields.io/badge/Swift-6.2%2B-1E232B?style=flat-square&logo=swift&logoColor=F05138" alt="Swift 6.2+" />
  <img src="https://img.shields.io/badge/Screen%20Recording-Never%20Required-10A16F?style=flat-square" alt="Zero Screen Recording" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-0B0D12?style=flat-square" alt="MIT License" />
  </a>
</p>

<p>
  <a href="#installation">Install</a> &nbsp;·&nbsp;
  <a href="#why-barclearer">Comparison</a> &nbsp;·&nbsp;
  <a href="#features">Features</a> &nbsp;·&nbsp;
  <a href="#privacy--permissions">Privacy</a> &nbsp;·&nbsp;
  <a href="#how-it-works">Architecture</a> &nbsp;·&nbsp;
  <a href="#faq">FAQ</a>
</p>

</div>

---

## Why BarClearer?

Most macOS menu bar managers (such as Bartender, Ice, or Hidden Bar) hide icons by inserting oversized spacer items or capturing live screenshots of your menu bar with **Screen Recording** permissions to redraw icons into a secondary bar.

**BarClearer takes a fundamentally cleaner, native approach on macOS 27+.** It speaks directly to macOS's `MenuBarClientCore` visibility assertion engine — telling `MenuBarAgent` which real icons stay visible while natively hiding everything else in **~1–10 ms**, and restoring every real icon in place when you expand or quit.

| Capability | **BarClearer** | Traditional Screen-Capture Managers |
| :--- | :---: | :---: |
| **Screen Recording Permission** | **Never required** | Usually required |
| **Input Monitoring Permission** | **Never required** | Often required |
| **Icon Hiding Mechanism** | Native `MenuBarAgent` visibility assertion | Spacer hacks or pixel capture & redraw |
| **Collapse / Restore Behavior** | ~1–10 ms native hide, real in-place restore | Window shifting or synthetic icon bar |
| **Zero-Jump Trigger Anchoring** | **0 px movement** pinned left of Control Center | Shifts horizontally as icons expand |
| **macOS 27 Liquid Glass UI** | Native `NSGlassEffectView` + 120Hz GPU spring | Legacy popover / custom blur views |
| **Notch & Stacked Multi-Display** | Full notch + negative-Y external display math | Frequently breaks on stacked monitors |
| **macOS `<<` Overflow Protection** | Automatically yields & pauses auto-collapse | Can hijack or collapse overflow menus |
| **Footprint & Idle CPU** | **~1.4 MB binary · 0.0% idle CPU** | Heavier helper daemons / capture loops |
| **Price & License** | **Free & Open Source (MIT)** | Paid or closed-source options |

---

## Features

- **Instant Native Collapse & Restore**: Whitelist the exact system items (`Wi-Fi`, `Battery`, `Bluetooth`, `Sound`, `Displays`, `Screen Mirroring`, `Keyboard Brightness`) and third-party apps you always want visible; hide the rest natively with zero flicker.
- **Built-In Safety Floor**: `Clock`, `Control Center`, and `BarClearer` itself are locked at the bridge layer — corrupted preferences can never lock you out of your menu bar.
- **Zero-Jump Trigger Anchor**: Default **Pinned to Control Center** placement honors `NSStatusItem Preferred Position = 10.0`, keeping the trigger icon rock-solid (`0 px` shift) between collapsed and expanded states. Also supports **Leftmost** and **⌘-Drag Free** placement.
- **120Hz GPU Liquid Glass Popover**: Borderless non-activating `NSPanel` backed by macOS's native `NSGlassEffectView` (`style: .regular`, `cornerRadius: 18`), driven by WindowServer `CASpringAnimation` anchored directly beneath the trigger icon — interruptible mid-flight with zero CPU window-frame stutter.
- **Notch & Multi-Display Ready**: Handles MacBook Pro / Air notch geometry (`auxiliaryTopLeftArea` / `auxiliaryTopRightArea`) and external monitors in any arrangement (including monitors stacked vertically above the primary display with negative Quartz Y coordinates).
- **Smart Auto-Collapse**: Configurable delay (`5s`, `10s`, `15s`, `30s`, `60s`, or `Manual`) with a live countdown that automatically pauses while your cursor hovers inside the menu bar, a dropdown or macOS `<<` overflow UI is open, or the settings popover is visible.
- **6 Minimalist Monochrome Trigger Icons**: Pure template glyphs aligned optically with Apple's system icons — no divider pipes, no capsules, no hollow rings.

<div align="center">
  <img src="docs/assets/icon-styles.svg" alt="BarClearer 6 trigger icon styles: Chevron, Compact, Dot, Ellipsis, Dash, Diamond" width="760" />
</div>

- **Nested Helper Resolution**: Automatically walks nested helper processes (Electron, Chromium, WeChat, Feishu/Lark, etc.) back to the outermost `.app` bundle to display the real parent app icon and name, while passing the exact running helper bundle ID to `MenuBarAgent`.
- **Self-Healing Resilience**: Automatically re-asserts your collapsed state after macOS sleep/wake (`didWake` / `screensDidWake`) or a `MenuBarAgent` restart, and guarantees immediate native icon restoration on quit, `SIGINT`, `SIGTERM`, or `SIGHUP`.
- **Zero-Lag Background Discovery**: Multi-display Accessibility scanning runs off the main thread (`Task.detached`) with third-party subtree pruning, keeping UI interactions locked at 120fps.

---

## Privacy & Permissions

BarClearer is built with a strict **least-privilege** architecture — zero analytics, zero telemetry, and zero network connections.

- **Required (Optional for System Items Only)**:
  - **Accessibility (`AXIsProcessTrusted`)** — Used *exclusively* to enumerate running third-party menu bar apps from `MenuBarAgent`'s AX tree, detect open dropdowns / macOS `<<` overflow menus, and compute exact empty menu bar click zones. Even without Accessibility, core system item collapsing works out of the box.
- **Explicitly Forbidden (Never Requested)**:
  - **No Screen Recording** — Never captures pixels or reads `CGWindowName`.
  - **No Full Disk Access** — Only reads standard app bundle metadata for icons/names.
  - **No Input Monitoring** — Optional global hotkey uses Carbon HIToolbox `RegisterEventHotKey`; empty-bar click and scroll use standard AppKit global mouse monitors.

---

## Requirements

- **macOS 27.0+** (verified on macOS 27.2.1, Build `26B131`)
- **Apple Silicon (`arm64`)**
- To build from source: **Swift 6.2+** via Apple Command Line Tools or Xcode (macOS SDK 26.0+ — full Xcode is not required)

---

## Installation

### Option 1: Download Prebuilt Release

1. Download `BarClearer-1.0.1-arm64.zip` from the [**Latest Release**](https://github.com/Longwind1984/BarClearer/releases/latest).
2. Unzip and move **`BarClearer.app`** into `/Applications/` *(required for `MenuBarAgent` bundle recognition and `SMAppService.mainApp` Launch at Login)*.
3. Because the prebuilt release uses an ad-hoc signature (no paid Developer ID notarization), clear the download quarantine attribute on first launch:
   ```bash
   xattr -cr /Applications/BarClearer.app
   open /Applications/BarClearer.app
   ```

### Option 2: Build from Source (Recommended — ~10 Seconds)

Building locally takes ~10 seconds and automatically reuses any valid local `Apple Development` or custom code-signing certificate in your Keychain so future rebuilds preserve macOS Accessibility permissions without resetting TCC:

```bash
git clone https://github.com/Longwind1984/BarClearer.git
cd BarClearer
./scripts/build-app.sh
open /Applications/BarClearer.app
```

> To force ad-hoc signing or specify a custom Keychain identity:
> ```bash
> CODESIGN_IDENTITY="-" ./scripts/build-app.sh
> # or
> CODESIGN_IDENTITY="Your Local Cert Name" ./scripts/build-app.sh
> ```

---

## Controls & Gestures

| Action | Result |
| :--- | :--- |
| **Left-click** trigger icon | Toggle expand / collapse (closes popover first if open) |
| **Right-click** / **⌥+Click** / **⌃+Click** trigger icon | Toggle the 284pt Liquid Glass settings popover |
| **Click empty menu bar space** | Toggle expand / collapse (safely excludes app menus, notch, icons, and `<<` overflow) |
| **Scroll on trigger or empty menu bar** | Gesture-gated toggle (ignores trackpad momentum tail & smooth-scroll bounce) |
| **Click outside menu bar** | Auto-collapse when expanded (pauses automatically if any menu or overflow UI is open) |
| **Global Hotkey** *(optional, off by default)* | Toggle expand / collapse (`⌃⌥B`, `⌃⌥Space`, `⌘⇧B`, `⌥B`, or `⌥Space`) |
| **⌘+Drag** trigger icon *(in `⌘-Drag Free` mode)* | Freely reposition the icon natively in macOS |
| **Re-launch `/Applications/BarClearer.app`** | Single-instance guard wakes the existing instance and opens its settings popover |

---

## How It Works

```mermaid
flowchart LR
    User["Trigger Icon / Empty Bar / Scroll / Hotkey"] --> Coord["CollapseCoordinator<br/>(State Machine & Auto-Collapse)"]
    Coord --> Bridge["MenuBarBridge<br/>(Fail-Soft dlopen · Safety Floor)"]
    Bridge -->|"MBAssessmentModeAssertion<br/>NSArray&lt;NSNumber&gt; (0..8) + BundleIDs"| Agent["macOS MenuBarAgent"]
    Coord -.->|"Background Task.detached"| Disc["MenuBarDiscovery<br/>(Multi-AXDialog Merge & Geometry)"]
    Disc -.->|"AX Tree (No Screen Recording)"| Agent
    Coord --> UI["GlassPopoverPanel<br/>(NSGlassEffectView · 120Hz GPU Spring)"]
```

### Project Layout

```text
BarClearer/
├── Package.swift
├── Resources/
│   ├── Info.plist                        # LSUIElement=true, LSMinimumSystemVersion=26.0
│   └── AppIcon.icns                      # CoreGraphics-rendered continuous rounded-square icon
├── Sources/BarClearer/
│   ├── App/
│   │   ├── BarClearerApp.swift           # @main @MainActor .accessory entry point
│   │   └── AppDelegate.swift             # Single-instance guard & POSIX signal cleanup
│   ├── Core/
│   │   ├── MenuBarSystemItem.swift       # Exact Int-backed 0...8 enum & menuextra reverse mapper
│   │   ├── MenuBarBridge.swift           # Dynamic ObjC bridge, ARC-exact alloc/init, safety floor
│   │   ├── MenuBarDiscovery.swift        # Background multi-AXDialog scan, helper resolver, geometry
│   │   ├── Preferences.swift             # @Observable UserDefaults store & SMAppService login item
│   │   ├── GlobalHotKey.swift            # Carbon RegisterEventHotKey manager (no Input Monitoring)
│   │   └── CollapseCoordinator.swift     # Central state machine, wake self-healing, gesture gate
│   └── UI/
│       ├── TriggerIconRenderer.swift     # Cached 6 monochrome template icons
│       ├── StatusBarController.swift     # 16pt NSStatusItem, Preferred Position, overlay & fade
│       ├── GlassPopoverPanel.swift       # Stationary stage + 120Hz GPU CASpringAnimation panel
│       └── SettingsPopoverView.swift     # Isolated SwiftUI Liquid Glass UI with gliding picker
├── Tests/BarClearerTests/
│   └── BarClearerTests.swift             # 15 Swift Testing tests across 6 suites
└── scripts/
    ├── generate-icon.swift               # Deterministic CoreGraphics .iconset -> .icns generator
    ├── build-app.sh                      # Release build, auto cert detection, codesign & install
    └── test.sh                           # Swift Testing runner (Xcode & CommandLineTools ready)
```

### Running Tests

```bash
./scripts/test.sh
```

---

## FAQ

<details>
<summary><strong>Why do I see some Control Center modules labeled "Show when expanded"?</strong></summary>

`MenuBarClientCore`'s `MBSystemItemIdentifier` enum exposes 9 individually controllable system items (`0...8`: Battery, Bluetooth, Clock, Displays, Keyboard Brightness, Sound, Wi-Fi, Screen Mirroring, Control Center). Additional Control Center extras (such as Focus Mode, Spotlight, or Time Machine) cannot be whitelisted individually at the OS level — they hide cleanly when collapsed and reappear natively when expanded.
</details>

<details>
<summary><strong>Why did my Accessibility permission reset after rebuilding with ad-hoc signing?</strong></summary>

Rebuilding with `codesign --sign -` changes the binary's CDHash, causing macOS TCC to invalidate previous Accessibility grants. Create a local self-signed Code Signing certificate in Keychain Access (or use an existing `Apple Development` identity) and run `./scripts/build-app.sh` — the script automatically picks up your stable identity so TCC grants survive every rebuild.
</details>

<details>
<summary><strong>What happens if BarClearer crashes or is force-quit?</strong></summary>

Because visibility assertions are bound to the XPC connection lifecycle, `MenuBarAgent` immediately detects disconnection — whether via graceful quit, `SIGTERM`, or even `SIGKILL` — and restores all menu bar icons natively in place.
</details>

<details>
<summary><strong>How do I uninstall BarClearer cleanly?</strong></summary>

1. Disable **Launch at Login** in the settings popover and click **Quit**.
2. Delete `/Applications/BarClearer.app`.
3. Optionally remove saved preferences: `defaults delete com.local.BarClearer`.
</details>

---

## Contributing & License

Contributions, bug reports, and feature suggestions are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md).

Released under the [MIT License](LICENSE).
