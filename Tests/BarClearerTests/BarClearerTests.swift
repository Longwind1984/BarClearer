import AppKit
import Foundation
import Testing
@testable import BarClearer

@Suite("MenuBarSystemItem & Catalog")
struct MenuBarSystemItemTests {
    @Test("Raw values 0...8 match MenuBarClientCore exactly")
    func rawValuesMatchSpec() {
        let expected: [(Int, MenuBarSystemItem, String, String, Bool, Bool)] = [
            (0, .battery, "battery", "com.apple.menuextra.battery", true, false),
            (1, .bluetooth, "bluetooth", "com.apple.menuextra.bluetooth", false, false),
            (2, .clock, "clock", "com.apple.menuextra.clock", true, true),
            (3, .displays, "displays", "com.apple.menuextra.display", false, false),
            (4, .keyboard, "keyboard", "com.apple.menuextra.keyboardbrightness", false, false),
            (5, .volume, "volume", "com.apple.menuextra.sound", false, false),
            (6, .wifi, "wifi", "com.apple.menuextra.wifi", true, false),
            (7, .screenMirroring, "screenMirroring", "com.apple.menuextra.airplay", false, false),
            (8, .primaryBentoBox, "primaryBentoBox", "com.apple.menuextra.controlcenter", true, true),
        ]

        #expect(MenuBarSystemItem.allCases.count == 9)
        for (raw, item, strVal, extraID, defVis, locked) in expected {
            #expect(item.rawValue == raw)
            #expect(MenuBarSystemItem(rawValue: raw) == item)
            #expect(item.stringValue == strVal)
            #expect(item.menuExtraIdentifier == extraID)
            #expect(item.isDefaultVisible == defVis)
            #expect(item.isLocked == locked)
            #expect(MenuBarSystemItem(menuExtraIdentifier: extraID) == item)
        }
        #expect(MenuBarSystemItem(rawValue: 9) == nil)
        #expect(MenuBarSystemItem(menuExtraIdentifier: "com.apple.menuextra.focusmode") == nil)
    }

    @Test("Uncontrollable extras map to friendly Chinese names")
    func uncontrollableExtraLocalization() {
        let focus = UncontrollableExtraCatalog.describe(identifier: "com.apple.menuextra.focusmode")
        #expect(focus.displayName == "专注模式")
        #expect(focus.symbolName == "moon.fill")

        let spotlight = UncontrollableExtraCatalog.describe(identifier: "com.apple.menuextra.spotlight")
        #expect(spotlight.displayName == "聚焦搜索")

        let unknown = UncontrollableExtraCatalog.describe(identifier: "com.apple.menuextra.custom_widget")
        #expect(unknown.displayName == "Custom widget")
    }
}

@Suite("MenuBarBridge Safety Floor & Runtime")
struct MenuBarBridgeTests {
    @Test("Whitelist safety floor always locks ownBundleID, clock, and primaryBentoBox")
    @MainActor
    func safetyFloorLocksCriticalItems() {
        let normalized = MenuBarBridge.normalizeWhitelist(
            systemItems: [],
            bundleIdentifiers: ["", "   ", "io.tailscale.ipn.macsys"],
            ownBundleIdentifier: "com.local.BarClearer"
        )

        #expect(normalized.systemItemRawValues == [2, 8])
        #expect(normalized.bundleIdentifiers == ["com.local.BarClearer", "io.tailscale.ipn.macsys"])
    }

    @Test("MenuBarClientCore loads cleanly and builds MBAssessmentModeConfiguration with exact NSNumbers")
    @MainActor
    func runtimeConfigurationConstruction() {
        let bridge = MenuBarBridge(ownBundleIdentifier: "com.local.BarClearer")
        #expect(bridge.availability == .available)

        let config = bridge.buildConfigurationForTesting(
            systemItems: [.wifi, .battery],
            bundleIdentifiers: ["com.raycast.macos"]
        )
        #expect(config != nil)

        if let config {
            let sysSel = NSSelectorFromString("allowedSystemItems")
            let bidSel = NSSelectorFromString("allowedBundleIdentifiers")
            let sysItems = config.perform(sysSel)?.takeUnretainedValue() as? [NSNumber]
            let bundleIDs = config.perform(bidSel)?.takeUnretainedValue() as? [String]

            #expect(sysItems?.map(\.intValue).sorted() == [0, 2, 6, 8])
            #expect(bundleIDs?.sorted() == ["com.local.BarClearer", "com.raycast.macos"])
        }
    }
}

@Suite("AppMetadataResolver")
struct AppMetadataResolverTests {
    @Test("Walks nested helper binaries to the outermost .app bundle")
    func nestedHelperResolvesToOutermostApp() {
        let wechatHelper = URL(fileURLWithPath: "/Applications/WeChat.app/Contents/MacOS/WeChatAppEx.app/Contents/Frameworks/WeChatAppEx Framework.framework/Versions/C/Helpers/WeChatAppEx Helper (Renderer).app/Contents/MacOS/WeChatAppEx Helper (Renderer)")
        let outermostWeChat = AppMetadataResolver.outermostAppBundleURL(from: wechatHelper)
        #expect(outermostWeChat?.path == "/Applications/WeChat.app")

        let larkHelper = URL(fileURLWithPath: "/Applications/Feishu.app/Contents/Frameworks/Lark Helper.app")
        let resolvedLark = AppMetadataResolver.resolve(
            bundleIdentifier: "com.electron.lark.helper",
            bundleURL: larkHelper,
            localizedName: "Lark Helper"
        )
        #expect(resolvedLark.bundleIdentifier == "com.electron.lark.helper")
        #expect(resolvedLark.appBundlePath == "/Applications/Feishu.app")
        #expect(resolvedLark.displayName == "Feishu")
    }

    @Test("Friendly resolution for TextInputMenuAgent and Siri (com.apple.campo)")
    func friendlySystemAgentResolution() {
        let inputMethod = AppMetadataResolver.resolve(
            bundleIdentifier: "com.apple.TextInputMenuAgent",
            bundleURL: URL(fileURLWithPath: "/System/Library/CoreServices/TextInputMenuAgent.app"),
            localizedName: "TextInputMenuAgent"
        )
        #expect(inputMethod.displayName == "输入法")
        #expect(inputMethod.symbolName == "globe")

        let siri = AppMetadataResolver.resolve(
            bundleIdentifier: "com.apple.campo",
            bundleURL: URL(fileURLWithPath: "/System/Applications/Siri AI.app"),
            localizedName: "Siri"
        )
        #expect(siri.displayName == "Siri")
        #expect(siri.symbolName == "sparkles")
        #expect(siri.bundleIdentifier == "com.apple.campo")
    }
}

@Suite("Preferences")
struct PreferencesTests {
    private func makeIsolatedDefaults() -> UserDefaults {
        let suiteName = "com.local.BarClearer.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    @Test("Default settings and locked system item protection")
    @MainActor
    func defaultsAndLockedProtection() {
        let defaults = makeIsolatedDefaults()
        let prefs = Preferences(defaults: defaults, managesLoginItem: false)

        #expect(prefs.iconStyle == .chevron)
        #expect(prefs.triggerPosition == .pinnedRight)
        #expect(prefs.triggerPosition.autosaveName == "BarClearer.pinnedRight")
        #expect(prefs.triggerPosition.preferredPosition == 10.0)
        #expect(prefs.autoCollapseDelay == .seconds15)
        #expect(prefs.clickEmptyBarToToggle == true)
        #expect(prefs.scrollToToggle == true)
        #expect(prefs.clickOutsideToCollapse == true)
        #expect(prefs.allowedSystemItems == [.battery, .clock, .wifi, .primaryBentoBox])

        // Attempt to turn off locked items must be ignored
        prefs.setSystemItem(.clock, allowed: false)
        prefs.setSystemItem(.primaryBentoBox, allowed: false)
        prefs.allowedSystemItems = []
        #expect(prefs.allowedSystemItems == [.clock, .primaryBentoBox])
        #expect(prefs.isSystemItemAllowed(.clock) == true)
        #expect(prefs.isSystemItemAllowed(.primaryBentoBox) == true)
    }

    @Test("Cached app catalog filters to running or whitelisted apps")
    @MainActor
    func catalogFiltering() {
        let defaults = makeIsolatedDefaults()
        let prefs = Preferences(defaults: defaults, managesLoginItem: false)

        let snapshot = DiscoverySnapshot(
            apps: [
                DiscoveredAppItem(bundleIdentifier: "com.raycast.macos", displayName: "Raycast"),
                DiscoveredAppItem(bundleIdentifier: "io.tailscale.ipn.macsys", displayName: "Tailscale"),
                DiscoveredAppItem(bundleIdentifier: "com.closed.app", displayName: "ClosedApp"),
            ]
        )
        prefs.mergeDiscoverySnapshot(snapshot)
        prefs.setApp("com.closed.app", allowed: true)

        let visible = prefs.visibleApps(
            runningBundleIDs: ["com.raycast.macos"],
            ownBundleID: "com.local.BarClearer"
        )
        let visibleIDs = Set(visible.map(\.bundleIdentifier))
        #expect(visibleIDs == ["com.raycast.macos", "com.closed.app"])
    }
}

@Suite("EmptyMenuBarGeometry & Multi-Display")
struct EmptyMenuBarGeometryTests {
    // 14-inch notch display geometry (CG coords, top-left origin)
    private let notchScreen = ScreenBarLayout(
        screenFrameCG: CGRect(x: 0, y: 0, width: 1512, height: 982),
        menuBarRectCG: CGRect(x: 0, y: 0, width: 1512, height: 33),
        auxTopLeftCG: CGRect(x: 0, y: 0, width: 660, height: 33),
        auxTopRightCG: CGRect(x: 852, y: 0, width: 660, height: 33)
    )

    // External 4K display stacked ABOVE primary (negative CG Y coords)
    private let upperExternalScreen = ScreenBarLayout(
        screenFrameCG: CGRect(x: -225, y: -1152, width: 2048, height: 1152),
        menuBarRectCG: CGRect(x: -225, y: -1152, width: 2048, height: 25),
        auxTopLeftCG: nil,
        auxTopRightCG: nil
    )

    @Test("Notch dead zone is always excluded")
    func notchExcluded() {
        let ctx = MenuBarHitContext(
            screen: notchScreen,
            frontmostMenuBarMaxX: 350,
            occupiedItemRectsCG: [CGRect(x: 1320, y: 0, width: 32, height: 33)],
            isExpanded: false,
            isAccessibilityTrusted: true
        )
        #expect(EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: CGPoint(x: 756, y: 16), context: ctx) == false)
    }

    @Test("Collapsed empty bar hits cleanly on both left and right of notch")
    func collapsedEmptyBarHit() {
        let ctx = MenuBarHitContext(
            screen: notchScreen,
            frontmostMenuBarMaxX: 350,
            occupiedItemRectsCG: [
                CGRect(x: 1290, y: 0, width: 32, height: 33),
                CGRect(x: 1350, y: 0, width: 150, height: 33),
            ],
            isExpanded: false,
            isAccessibilityTrusted: true
        )
        // Left of notch empty area (350 + 14 .. 656)
        #expect(EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: CGPoint(x: 520, y: 16), context: ctx) == true)
        // Right of notch empty area (856 .. 1290 - 22 = 1268)
        #expect(EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: CGPoint(x: 1050, y: 16), context: ctx) == true)
        // Directly over active app menu -> false
        #expect(EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: CGPoint(x: 200, y: 16), context: ctx) == false)
        // Inside 22pt buffer left of leftmost status icon -> false
        #expect(EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: CGPoint(x: 1275, y: 16), context: ctx) == false)
    }

    @Test("Protects macOS << overflow button both with and without Accessibility")
    func protectsOverflowButton() {
        // 1. With AX: direct hit on << overflow indicator or cramped sliver (<56pt) is rejected
        let overflowRect = CGRect(x: 860, y: 0, width: 28, height: 33)
        let ctxWithAX = MenuBarHitContext(
            screen: notchScreen,
            frontmostMenuBarMaxX: 320,
            occupiedItemRectsCG: [
                overflowRect,
                CGRect(x: 892, y: 0, width: 32, height: 33),
            ],
            overflowIndicatorRectCG: overflowRect,
            isExpanded: true,
            isAccessibilityTrusted: true
        )
        #expect(EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: CGPoint(x: 874, y: 16), context: ctxWithAX) == false)
        #expect(EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: CGPoint(x: 855, y: 16), context: ctxWithAX) == false)

        // 2. Without AX while expanded: NEVER guess right-of-notch empty space
        let ctxUntrustedExpanded = MenuBarHitContext(
            screen: notchScreen,
            isExpanded: true,
            isAccessibilityTrusted: false
        )
        #expect(EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: CGPoint(x: 920, y: 16), context: ctxUntrustedExpanded) == false)
        #expect(EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: CGPoint(x: 1050, y: 16), context: ctxUntrustedExpanded) == false)

        // 3. Expanded overflow popover pauses empty-bar hit everywhere
        let ctxOverflowExpanded = MenuBarHitContext(
            screen: notchScreen,
            frontmostMenuBarMaxX: 300,
            occupiedItemRectsCG: [CGRect(x: 1320, y: 0, width: 32, height: 33)],
            isExpanded: true,
            isAccessibilityTrusted: true,
            isOverflowExpanded: true
        )
        #expect(EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: CGPoint(x: 520, y: 16), context: ctxOverflowExpanded) == false)
    }

    @Test("Cramped right-of-notch sliver (<56pt) is disabled")
    func crampedSliverDisabled() {
        // auxRight starts at 852; leftmost item at 920 -> emptyEnd = 898, freeWidth = 898 - 856 = 42pt (<56pt)
        let ctx = MenuBarHitContext(
            screen: notchScreen,
            frontmostMenuBarMaxX: 300,
            occupiedItemRectsCG: [CGRect(x: 920, y: 0, width: 32, height: 33)],
            isExpanded: true,
            isAccessibilityTrusted: true
        )
        #expect(EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: CGPoint(x: 875, y: 16), context: ctx) == false)
    }

    @Test("Multi-display upper external monitor (negative CG Y) hit-test and dropdown detection")
    func multiDisplayUpperExternalMonitor() {
        let screens = [notchScreen, upperExternalScreen]

        // External display's own menu bar window sits at y = -1152, height = 25 -> NOT below menu bar!
        let externalBarWindow = CGRect(x: 1000, y: -1152, width: 500, height: 25)
        #expect(EmptyMenuBarGeometry.isWindowBelowMenuBar(windowFrameCG: externalBarWindow, screens: screens) == false)

        // An open dropdown / overflow popover on the external monitor sits at y = -1120, height = 220 -> IS below menu bar!
        let externalDropdown = CGRect(x: 1100, y: -1120, width: 300, height: 220)
        #expect(EmptyMenuBarGeometry.isWindowBelowMenuBar(windowFrameCG: externalDropdown, screens: screens) == true)

        // Empty-bar click on upper external monitor hits cleanly
        let ctx = MenuBarHitContext(
            screen: upperExternalScreen,
            frontmostMenuBarMaxX: 200,
            occupiedItemRectsCG: [CGRect(x: 1500, y: -1152, width: 40, height: 25)],
            isExpanded: false,
            isAccessibilityTrusted: true
        )
        #expect(EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: CGPoint(x: 800, y: -1140), context: ctx) == true)
        #expect(EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: CGPoint(x: 1510, y: -1140), context: ctx) == false)
    }
}

@Suite("ScrollGestureGate & TriggerIconRenderer")
struct InteractionAndIconTests {
    @Test("Trackpad gesture triggers once and ignores momentum tail")
    func trackpadDebounce() {
        var gate = ScrollGestureGate(threshold: 5, wheelCooldown: 0.4)

        #expect(gate.shouldTrigger(deltaX: 0, deltaY: 2, phase: .began, momentumPhase: [], timestamp: 1.0) == false)
        #expect(gate.shouldTrigger(deltaX: 0, deltaY: 4, phase: .changed, momentumPhase: [], timestamp: 1.02) == true)
        // Further events in the same gesture must not re-fire
        #expect(gate.shouldTrigger(deltaX: 0, deltaY: 12, phase: .changed, momentumPhase: [], timestamp: 1.05) == false)
        #expect(gate.shouldTrigger(deltaX: 0, deltaY: 0, phase: .ended, momentumPhase: [], timestamp: 1.10) == false)
        // Momentum tail must be ignored
        #expect(gate.shouldTrigger(deltaX: 0, deltaY: 20, phase: [], momentumPhase: .changed, timestamp: 1.50) == false)
        // New gesture after end fires cleanly
        #expect(gate.shouldTrigger(deltaX: 0, deltaY: 7, phase: .began, momentumPhase: [], timestamp: 1.60) == true)
    }

    @Test("All 6 trigger icon styles render valid monochrome template images")
    @MainActor
    func allTriggerIconsRender() {
        for style in TriggerIconStyle.allCases {
            for collapsed in [true, false] {
                let image = TriggerIconRenderer.render(style: style, isCollapsed: collapsed)
                #expect(image.isTemplate == true)
                #expect(image.size.width > 0)
                #expect(image.size.height > 0)
            }
        }
    }
}
