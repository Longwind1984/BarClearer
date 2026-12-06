# Changelog

All notable changes to **BarClearer** are documented in this file.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [Semantic Versioning](https://semver.org/).

## [1.0.1] - 2026-12-06

### Changed
- **Obsidian Veil Visual Identity & App Icon**: Replaced the procedural placeholder icon with a precision-machined anodized obsidian-titanium & reeded smoked-glass sliding-veil icon (`Resources/AppIconSource.png` + deterministic Apple HIG squircle generator in `scripts/generate-icon.swift`) with razor-sharp legibility down to 16–32px.
- **Cohesive Popover Visual System (`ObsidianPalette`)**: Unified the Liquid Glass configuration popover with adaptive glacial-crystal accents (`#7DD3FC` Dark / `#0284C7` Light), subtle machined hairline dividers, glowing status indicators, and the new 24px brand icon in the header.
- **Refreshed GitHub Showcase Assets**: Updated the 1280×640 `social-preview.png`, `icon-styles.svg`, and multilingual README badges to match the Obsidian Veil palette.

## [1.0.0] - 2026-12-06

### Added
- **Native macOS 27 Visibility Engine (`MenuBarBridge`)**: Fail-soft dynamic Objective-C bridge to `MenuBarClientCore` (`MBAssessmentModeConfiguration` & `MBAssessmentModeAssertion`) with ARC-exact `Unmanaged<AnyObject>` lifecycle, monotonic generation guard, zero-flicker assertion handoff, duplicate-config suppression, and non-removable safety floor (`Clock`, `Control Center`, and `BarClearer`).
- **Multi-Display & Notch-Aware Discovery (`MenuBarDiscovery`)**: Background-threaded (`Task.detached`) `MenuBarAgent` multi-`AXDialog` scanner with third-party `AXApplication` subtree pruning, nested helper `.app` resolution, friendly labels for `TextInputMenuAgent`, Siri (`com.apple.campo`), and Control Center extras, plus `EmptyMenuBarGeometry` protecting app menus, notch dead zones, negative-Y stacked external monitors, and macOS 27's `<<` overflow indicator.
- **120Hz GPU Liquid Glass Popover (`GlassPopoverPanel` & `SettingsPopoverView`)**: Borderless non-activating `NSPanel` backed by `NSGlassEffectView(style: .regular, cornerRadius: 18)` animated via WindowServer GPU `CASpringAnimation` anchored dynamically beneath the trigger icon, interruptible mid-flight, with isolated SwiftUI leaf views, cached icons, live auto-collapse countdown, inline search filter (>8 apps), and gliding `matchedGeometryEffect` style strip.
- **Trigger Icon & Interactions (`StatusBarController`, `TriggerIconRenderer`, `GlobalHotKey`, `CollapseCoordinator`)**: 6 monochrome template icons, 3 deterministic anchor modes (`Pinned to Control Center` 0px jump, `Leftmost`, `⌘-Drag Free`), gesture-gated trackpad/mouse scroll debouncer (`ScrollGestureGate`), Carbon `RegisterEventHotKey` global shortcuts (zero Input Monitoring), smart pause while hovering/browsing menus, and sleep/wake + `MenuBarAgent` restart self-healing.
- **Deterministic Packaging & Testing**: CoreGraphics `AppIcon.icns` generator, release build/install script with automatic local code-signing identity detection (preserving TCC Accessibility across rebuilds), and 15 Swift Testing unit tests across 6 suites.
