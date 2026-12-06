# Contributing to BarClearer

Thanks for your interest in contributing to **BarClearer**!

## Core Project Invariants

Before opening a PR, please keep these architectural rules in mind:

1. **Zero Screen Recording / Full Disk Access / Input Monitoring**: Never add ScreenCaptureKit, `CGWindowListCreateImage`, `CGWindowName` scraping, or CGEventTap keyboard monitoring. Accessibility (`AXIsProcessTrusted`) is the sole optional permission, and global hotkeys must remain on Carbon `RegisterEventHotKey`.
2. **Safety Floor Never Weakens**: `MenuBarBridge` must always union `.clock` (`2`), `.primaryBentoBox` (`8`), and `ownBundleIdentifier` into every visibility assertion so users can never be locked out of their menu bar.
3. **Swift 6 Strict Concurrency & Zero Warnings**: All code compiles cleanly under Swift 6.2+ with zero compiler warnings. Avoid blocking `@MainActor` with cross-process AX IPC.
4. **Minimalist Native UX**: Prefer native macOS 27 AppKit / SwiftUI / `NSGlassEffectView` components over custom chrome or third-party dependencies (zero external SwiftPM packages).

## Local Development

```bash
# Run the full Swift Testing suite (supports both Xcode and CommandLineTools)
./scripts/test.sh

# Build release bundle without overwriting /Applications/BarClearer.app
./scripts/build-app.sh --no-install

# Build and install locally (auto-detects local signing identity or falls back to ad-hoc)
./scripts/build-app.sh
```

## Pull Request Checklist

- [ ] `./scripts/test.sh` passes with zero warnings.
- [ ] `./scripts/build-app.sh --no-install` compiles and verifies code signature cleanly.
- [ ] New geometry, resolver, or preference logic includes unit tests in `Tests/BarClearerTests/BarClearerTests.swift`.
- [ ] User-facing docs (`README.md`, `README.zh-CN.md`, `README.ja.md`) are updated if behavior or controls changed.
