import AppKit
import ApplicationServices
import Foundation

/// A discovered third-party or system-agent app owning a menu bar status item.
public struct DiscoveredAppItem: Codable, Equatable, Sendable, Identifiable, Hashable {
    public var id: String { bundleIdentifier }

    /// Exact running process bundle identifier passed to `allowedBundleIdentifiers`.
    public let bundleIdentifier: String
    /// User-facing name resolved from the outermost `.app` bundle or friendly override.
    public let displayName: String
    /// Path to the outermost `.app` bundle for fetching its real `NSWorkspace` icon.
    public let appBundlePath: String?
    /// Optional SF Symbol fallback for agents without a user-facing app icon (e.g., TextInputMenuAgent).
    public let symbolName: String?
    /// Last live discovery timestamp.
    public let lastSeen: Date

    public init(
        bundleIdentifier: String,
        displayName: String,
        appBundlePath: String? = nil,
        symbolName: String? = nil,
        lastSeen: Date = Date()
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName
        self.appBundlePath = appBundlePath
        self.symbolName = symbolName
        self.lastSeen = lastSeen
    }
}

/// A discovered Control Center extra outside `MBSystemItemIdentifier` 0...8 (read-only "展开显示").
public struct DiscoveredExtraItem: Codable, Equatable, Sendable, Identifiable, Hashable {
    public var id: String { identifier }
    public let identifier: String
    public let displayName: String
    public let symbolName: String

    public init(identifier: String, displayName: String, symbolName: String) {
        self.identifier = identifier
        self.displayName = displayName
        self.symbolName = symbolName
    }
}

/// Result of a MenuBarAgent AX scan across all `AXDialog` windows.
public struct DiscoverySnapshot: Equatable, Sendable {
    public let apps: [DiscoveredAppItem]
    public let systemItems: Set<MenuBarSystemItem>
    public let uncontrollableExtras: [DiscoveredExtraItem]
    public let timestamp: Date

    public init(
        apps: [DiscoveredAppItem] = [],
        systemItems: Set<MenuBarSystemItem> = [],
        uncontrollableExtras: [DiscoveredExtraItem] = [],
        timestamp: Date = Date()
    ) {
        self.apps = apps
        self.systemItems = systemItems
        self.uncontrollableExtras = uncontrollableExtras
        self.timestamp = timestamp
    }
}

/// Resolves user-facing names and parent `.app` bundle paths for menu bar processes,
/// including nested Helper binaries (Electron, Chrome, WeChat, Feishu) and macOS agents.
public enum AppMetadataResolver {
    public struct ResolvedMetadata: Equatable, Sendable {
        public let bundleIdentifier: String
        public let displayName: String
        public let appBundlePath: String?
        public let symbolName: String?

        public init(
            bundleIdentifier: String,
            displayName: String,
            appBundlePath: String?,
            symbolName: String?
        ) {
            self.bundleIdentifier = bundleIdentifier
            self.displayName = displayName
            self.appBundlePath = appBundlePath
            self.symbolName = symbolName
        }
    }

    /// Walks path components from root to find the outermost `.app` bundle enclosing a helper binary.
    public static func outermostAppBundleURL(from url: URL) -> URL? {
        let components = url.standardizedFileURL.pathComponents
        guard !components.isEmpty else { return nil }

        var builtPath = ""
        for component in components {
            if component == "/" {
                builtPath = "/"
                continue
            }
            if builtPath == "/" {
                builtPath += component
            } else if builtPath.isEmpty {
                builtPath = component
            } else {
                builtPath += "/" + component
            }

            if component.lowercased().hasSuffix(".app") {
                return URL(fileURLWithPath: builtPath, isDirectory: true)
            }
        }
        return nil
    }

    /// Resolves metadata purely from identifiers and optional URLs (deterministic & unit-testable).
    public static func resolve(
        bundleIdentifier: String,
        bundleURL: URL?,
        executableURL: URL? = nil,
        localizedName: String? = nil,
        fileManager: FileManager = .default
    ) -> ResolvedMetadata {
        let bid = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)

        // Friendly overrides for macOS system agents that live in CoreServices / System Applications.
        switch bid {
        case "com.apple.TextInputMenuAgent":
            return ResolvedMetadata(
                bundleIdentifier: bid,
                displayName: "输入法",
                appBundlePath: nil,
                symbolName: "globe"
            )
        case "com.apple.campo", "com.apple.Siri":
            let siriAppPath = "/System/Applications/Siri AI.app"
            let resolvedPath: String?
            if fileManager.fileExists(atPath: siriAppPath) {
                resolvedPath = siriAppPath
            } else if let url = bundleURL.flatMap(outermostAppBundleURL(from:)) {
                resolvedPath = url.path
            } else {
                resolvedPath = nil
            }
            return ResolvedMetadata(
                bundleIdentifier: bid,
                displayName: "Siri",
                appBundlePath: resolvedPath,
                symbolName: "sparkles"
            )
        case "com.apple.AirPlayUIAgent":
            return ResolvedMetadata(
                bundleIdentifier: bid,
                displayName: "隔空播放",
                appBundlePath: nil,
                symbolName: "airplayvideo"
            )
        case "com.apple.universalcontrol":
            return ResolvedMetadata(
                bundleIdentifier: bid,
                displayName: "通用控制",
                appBundlePath: nil,
                symbolName: "macbook.and.ipad"
            )
        default:
            break
        }

        let sourceURL = bundleURL ?? executableURL
        let outermostApp = sourceURL.flatMap(outermostAppBundleURL(from:))

        var resolvedName: String?
        if let outermostApp {
            if let bundle = Bundle(url: outermostApp) {
                resolvedName = (bundle.localizedInfoDictionary?["CFBundleDisplayName"] as? String)
                    ?? (bundle.infoDictionary?["CFBundleDisplayName"] as? String)
                    ?? (bundle.localizedInfoDictionary?["CFBundleName"] as? String)
                    ?? (bundle.infoDictionary?["CFBundleName"] as? String)
            }
            if resolvedName == nil || resolvedName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true {
                let last = outermostApp.deletingPathExtension().lastPathComponent
                if !last.isEmpty {
                    resolvedName = last
                }
            }
        }

        let fallbackName = localizedName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName: String
        if let resolvedName, !resolvedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            finalName = resolvedName.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let fallbackName, !fallbackName.isEmpty {
            finalName = fallbackName
        } else {
            finalName = bid.split(separator: ".").last.map(String.init) ?? bid
        }

        return ResolvedMetadata(
            bundleIdentifier: bid,
            displayName: finalName,
            appBundlePath: outermostApp?.path,
            symbolName: nil
        )
    }

    @MainActor
    public static func resolve(runningApplication app: NSRunningApplication) -> ResolvedMetadata? {
        guard let bid = app.bundleIdentifier, !bid.isEmpty else { return nil }
        return resolve(
            bundleIdentifier: bid,
            bundleURL: app.bundleURL,
            executableURL: app.executableURL,
            localizedName: app.localizedName
        )
    }
}

// MARK: - Multi-Display Empty Menu Bar Geometry (Pure & Unit-Testable)

/// Describes one display's menu bar geometry in Quartz/AX global top-left coordinates.
public struct ScreenBarLayout: Equatable, Sendable {
    public let screenFrameCG: CGRect
    public let menuBarRectCG: CGRect
    public let auxTopLeftCG: CGRect?
    public let auxTopRightCG: CGRect?

    public var isNotchScreen: Bool {
        auxTopLeftCG != nil && auxTopRightCG != nil
    }

    public var notchRectCG: CGRect? {
        guard let left = auxTopLeftCG, let right = auxTopRightCG else { return nil }
        let width = right.minX - left.maxX
        guard width > 0 else { return nil }
        return CGRect(
            x: left.maxX,
            y: menuBarRectCG.minY,
            width: width,
            height: menuBarRectCG.height
        )
    }

    public init(
        screenFrameCG: CGRect,
        menuBarRectCG: CGRect,
        auxTopLeftCG: CGRect? = nil,
        auxTopRightCG: CGRect? = nil
    ) {
        self.screenFrameCG = screenFrameCG
        self.menuBarRectCG = menuBarRectCG
        self.auxTopLeftCG = auxTopLeftCG
        self.auxTopRightCG = auxTopRightCG
    }
}

/// Complete hit-testing context for deciding whether a click/scroll landed on empty menu bar space.
public struct MenuBarHitContext: Equatable, Sendable {
    public let screen: ScreenBarLayout
    public let frontmostMenuBarMaxX: CGFloat?
    public let occupiedItemRectsCG: [CGRect]
    public let overflowIndicatorRectCG: CGRect?
    public let isExpanded: Bool
    public let isAccessibilityTrusted: Bool
    public let isOverflowExpanded: Bool
    public let isAnyMenuOpen: Bool

    public init(
        screen: ScreenBarLayout,
        frontmostMenuBarMaxX: CGFloat? = nil,
        occupiedItemRectsCG: [CGRect] = [],
        overflowIndicatorRectCG: CGRect? = nil,
        isExpanded: Bool,
        isAccessibilityTrusted: Bool,
        isOverflowExpanded: Bool = false,
        isAnyMenuOpen: Bool = false
    ) {
        self.screen = screen
        self.frontmostMenuBarMaxX = frontmostMenuBarMaxX
        self.occupiedItemRectsCG = occupiedItemRectsCG
        self.overflowIndicatorRectCG = overflowIndicatorRectCG
        self.isExpanded = isExpanded
        self.isAccessibilityTrusted = isAccessibilityTrusted
        self.isOverflowExpanded = isOverflowExpanded
        self.isAnyMenuOpen = isAnyMenuOpen
    }
}

/// Pure geometric classifier for empty menu bar hits across both notch and non-notch displays.
/// Protects app menus, status items (±10pt), notch area, and macOS 27's `<<` overflow indicator.
public enum EmptyMenuBarGeometry {
    public static let itemHorizontalPadding: CGFloat = 10
    public static let rightClusterLeftBuffer: CGFloat = 22
    public static let minRightOfNotchFreeWidth: CGFloat = 56
    public static let minLeftEmptyWidth: CGFloat = 24
    public static let appMenuRightBuffer: CGFloat = 14
    public static let overflowIndicatorPadding: CGFloat = 14
    public static let untrustedAppMenuReserve: CGFloat = 420
    public static let untrustedCollapsedRightReserve: CGFloat = 230

    /// Converts an AppKit (bottom-left primary origin) rect to Quartz/AX (top-left primary origin) coordinates.
    public static func cocoaRectToCG(_ rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX,
            y: primaryScreenHeight - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// Converts an AppKit point to Quartz/AX coordinates.
    public static func cocoaPointToCG(_ point: CGPoint, primaryScreenHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryScreenHeight - point.y)
    }

    /// Evaluates whether a MenuBarAgent window (in CG coordinates) sits below its containing screen's menu bar band,
    /// indicating an open dropdown, popover, or expanded macOS 27 `<<` overflow bar.
    /// Multi-display safe: handles screens positioned above primary (`cgY < 0`) or below primary (`cgY > primaryHeight`).
    public static func isWindowBelowMenuBar(
        windowFrameCG: CGRect,
        screens: [ScreenBarLayout]
    ) -> Bool {
        guard windowFrameCG.width > 1, windowFrameCG.height > 1 else { return false }
        let center = CGPoint(x: windowFrameCG.midX, y: windowFrameCG.midY)
        let matchedScreen = screens.first { $0.screenFrameCG.contains(center) }
            ?? screens.first { $0.screenFrameCG.intersects(windowFrameCG) }
            ?? screens.first { $0.screenFrameCG.minX <= center.x && center.x <= $0.screenFrameCG.maxX }
            ?? screens.first

        guard let screen = matchedScreen else { return false }
        let relativeMinY = windowFrameCG.minY - screen.screenFrameCG.minY
        let relativeMaxY = windowFrameCG.maxY - screen.screenFrameCG.minY
        let maxBarThreshold = max(44, screen.menuBarRectCG.height + 11)
        return relativeMinY > 24 || relativeMaxY > maxBarThreshold
    }

    /// Returns `true` strictly when `pointCG` is safely inside empty menu bar space.
    public static func isEmptyMenuBarHit(pointCG: CGPoint, context: MenuBarHitContext) -> Bool {
        // Never hijack interactions while a menu or macOS overflow popover is open.
        if context.isAnyMenuOpen || context.isOverflowExpanded {
            return false
        }

        let bar = context.screen.menuBarRectCG
        guard bar.contains(pointCG) else {
            return false
        }

        // Explicitly protect the notch region.
        if let notch = context.screen.notchRectCG,
           notch.insetBy(dx: -4, dy: 0).contains(pointCG) {
            return false
        }

        // Explicitly protect macOS 27's `<<` overflow indicator with generous horizontal margin.
        if let overflowRect = context.overflowIndicatorRectCG,
           overflowRect.insetBy(dx: -overflowIndicatorPadding, dy: -4).contains(pointCG) {
            return false
        }

        // Protect every discovered MenuBarAgent child item (±10pt padding).
        for rect in context.occupiedItemRectsCG {
            if rect.insetBy(dx: -itemHorizontalPadding, dy: -2).contains(pointCG) {
                return false
            }
        }

        if let auxLeft = context.screen.auxTopLeftCG,
           let auxRight = context.screen.auxTopRightCG {
            return evaluateNotchScreen(
                pointCG: pointCG,
                auxLeft: auxLeft,
                auxRight: auxRight,
                context: context
            )
        } else {
            return evaluateStandardScreen(
                pointCG: pointCG,
                bar: bar,
                context: context
            )
        }
    }

    private static func evaluateNotchScreen(
        pointCG: CGPoint,
        auxLeft: CGRect,
        auxRight: CGRect,
        context: MenuBarHitContext
    ) -> Bool {
        // Left of notch: space between active app menus and the notch left edge.
        if pointCG.x >= auxLeft.minX && pointCG.x <= auxLeft.maxX {
            let menuEndX: CGFloat
            if context.isAccessibilityTrusted, let maxX = context.frontmostMenuBarMaxX {
                menuEndX = max(auxLeft.minX, maxX)
            } else {
                // Without AX we cannot see long app menus safely; reserve generous space on the left.
                menuEndX = min(auxLeft.maxX, auxLeft.minX + untrustedAppMenuReserve)
            }
            let emptyStart = menuEndX + appMenuRightBuffer
            let emptyEnd = auxLeft.maxX - 4
            guard emptyEnd - emptyStart >= minLeftEmptyWidth else {
                return false
            }
            return pointCG.x >= emptyStart && pointCG.x <= emptyEnd
        }

        // Right of notch: space between notch right edge and the right-side status item cluster.
        if pointCG.x >= auxRight.minX && pointCG.x <= auxRight.maxX {
            // Critical rule: never guess right-of-notch empty space when expanded without AX,
            // because macOS 27's `<<` overflow indicator can sit directly next to the notch.
            if context.isExpanded && !context.isAccessibilityTrusted {
                return false
            }

            let rightClusterMinX = computeRightClusterMinX(
                inRegionMinX: auxRight.minX,
                inRegionMaxX: auxRight.maxX,
                context: context
            )

            let emptyStart = auxRight.minX + 4
            let emptyEnd = rightClusterMinX - rightClusterLeftBuffer
            let freeWidth = emptyEnd - emptyStart

            // Disable right-of-notch sliver when cramped (<56pt) so users never mis-trigger near `<<`.
            guard freeWidth >= minRightOfNotchFreeWidth else {
                return false
            }
            return pointCG.x >= emptyStart && pointCG.x <= emptyEnd
        }

        return false
    }

    private static func evaluateStandardScreen(
        pointCG: CGPoint,
        bar: CGRect,
        context: MenuBarHitContext
    ) -> Bool {
        // On non-notch external displays, without AX in expanded state we cannot reliably know
        // how far left the status items (and any `<<` overflow indicator) extend.
        if context.isExpanded && !context.isAccessibilityTrusted {
            return false
        }

        let menuEndX: CGFloat
        if context.isAccessibilityTrusted, let maxX = context.frontmostMenuBarMaxX {
            menuEndX = max(bar.minX, maxX)
        } else {
            menuEndX = min(bar.maxX, bar.minX + untrustedAppMenuReserve)
        }

        let rightClusterMinX = computeRightClusterMinX(
            inRegionMinX: bar.minX,
            inRegionMaxX: bar.maxX,
            context: context
        )

        let emptyStart = menuEndX + appMenuRightBuffer
        let emptyEnd = rightClusterMinX - rightClusterLeftBuffer
        guard emptyEnd - emptyStart >= minRightOfNotchFreeWidth else {
            return false
        }
        return pointCG.x >= emptyStart && pointCG.x <= emptyEnd
    }

    private static func computeRightClusterMinX(
        inRegionMinX regionMinX: CGFloat,
        inRegionMaxX regionMaxX: CGFloat,
        context: MenuBarHitContext
    ) -> CGFloat {
        var candidates: [CGFloat] = []
        if context.isAccessibilityTrusted {
            for rect in context.occupiedItemRectsCG where rect.maxX > regionMinX && rect.minX < regionMaxX {
                candidates.append(rect.minX)
            }
            if let overflow = context.overflowIndicatorRectCG,
               overflow.maxX > regionMinX && overflow.minX < regionMaxX {
                candidates.append(overflow.minX)
            }
        }

        if let minOccupied = candidates.min() {
            return minOccupied
        }
        return regionMaxX - untrustedCollapsedRightReserve
    }
}

// MARK: - Live Accessibility Inspector

/// Reads `MenuBarAgent` Accessibility trees (merging all `AXDialog` windows),
/// detects open menus/overflow popovers, and constructs multi-display hit contexts.
@MainActor
public final class MenuBarDiscovery {
    nonisolated public static let menuBarAgentBundleID = "com.apple.MenuBarAgent"
    nonisolated public static let controlCenterBundleID = "com.apple.controlcenter"
    nonisolated public static let systemUIServerBundleID = "com.apple.systemuiserver"

    nonisolated public static let overflowIndicatorIdentifier = "menu-bar-overflow-indicator"
    nonisolated public static let overflowExpandedIdentifier = "menu-bar-overflow-indicator-expanded"

    public init() {}

    public var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    public func requestAccessibilityPrompt() {
        // Use the documented string value of `kAXTrustedCheckOptionPrompt` to stay strict-concurrency safe in Swift 6.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// Computes Quartz/AX `ScreenBarLayout` for every attached display.
    public func currentScreenLayouts() -> [ScreenBarLayout] {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return [] }
        let primaryHeight = primary.frame.height
        let fallbackThickness = max(24, NSStatusBar.system.thickness)

        return screens.map { screen in
            let screenFrameCG = EmptyMenuBarGeometry.cocoaRectToCG(screen.frame, primaryScreenHeight: primaryHeight)

            let auxLeftCG = screen.auxiliaryTopLeftArea.map {
                EmptyMenuBarGeometry.cocoaRectToCG($0, primaryScreenHeight: primaryHeight)
            }
            let auxRightCG = screen.auxiliaryTopRightArea.map {
                EmptyMenuBarGeometry.cocoaRectToCG($0, primaryScreenHeight: primaryHeight)
            }

            let visibleTopInset = max(0, screen.frame.maxY - screen.visibleFrame.maxY)
            let auxHeight = max(auxLeftCG?.height ?? 0, auxRightCG?.height ?? 0)
            let barHeight = max(visibleTopInset, auxHeight, fallbackThickness)
            let menuBarRectCG = CGRect(
                x: screenFrameCG.minX,
                y: screenFrameCG.minY,
                width: screenFrameCG.width,
                height: barHeight
            )

            return ScreenBarLayout(
                screenFrameCG: screenFrameCG,
                menuBarRectCG: menuBarRectCG,
                auxTopLeftCG: auxLeftCG,
                auxTopRightCG: auxRightCG
            )
        }
    }

    /// Returns whether the current mouse cursor (in Cocoa coordinates) lies inside any screen's menu bar strip.
    public func isPointInAnyMenuBar(cocoaPoint: CGPoint) -> Bool {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return false }
        let pointCG = EmptyMenuBarGeometry.cocoaPointToCG(cocoaPoint, primaryScreenHeight: primaryHeight)
        return currentScreenLayouts().contains { $0.menuBarRectCG.contains(pointCG) }
    }

    private struct RunningAppInfo: Sendable {
        let pid: pid_t
        let bundleIdentifier: String
        let bundleURL: URL?
        let executableURL: URL?
        let localizedName: String?
    }

    /// Scans ALL `AXDialog` windows off the main thread so multi-monitor AX IPC never stalls UI animations.
    public func scanMenuBarItemsAsync(ownBundleID: String) async -> DiscoverySnapshot {
        guard isAccessibilityTrusted else {
            return DiscoverySnapshot()
        }
        guard let agentApp = menuBarAgentApplication() else {
            return DiscoverySnapshot()
        }
        let agentPID = agentApp.processIdentifier
        var runningMap: [pid_t: RunningAppInfo] = [:]
        for app in NSWorkspace.shared.runningApplications {
            guard let bid = app.bundleIdentifier, !bid.isEmpty else { continue }
            runningMap[app.processIdentifier] = RunningAppInfo(
                pid: app.processIdentifier,
                bundleIdentifier: bid,
                bundleURL: app.bundleURL,
                executableURL: app.executableURL,
                localizedName: app.localizedName
            )
        }
        let snapshotMap = runningMap
        return await Task.detached(priority: .utility) {
            Self.performAXScanOffMain(
                agentPID: agentPID,
                ownBundleID: ownBundleID,
                runningMap: snapshotMap
            )
        }.value
    }

    /// Synchronous scan across ALL `AXDialog` windows exposed by `MenuBarAgent`.
    public func scanMenuBarItems(ownBundleID: String) -> DiscoverySnapshot {
        guard isAccessibilityTrusted else {
            return DiscoverySnapshot()
        }
        guard let agentApp = menuBarAgentApplication() else {
            return DiscoverySnapshot()
        }
        var runningMap: [pid_t: RunningAppInfo] = [:]
        for app in NSWorkspace.shared.runningApplications {
            guard let bid = app.bundleIdentifier, !bid.isEmpty else { continue }
            runningMap[app.processIdentifier] = RunningAppInfo(
                pid: app.processIdentifier,
                bundleIdentifier: bid,
                bundleURL: app.bundleURL,
                executableURL: app.executableURL,
                localizedName: app.localizedName
            )
        }
        return Self.performAXScanOffMain(
            agentPID: agentApp.processIdentifier,
            ownBundleID: ownBundleID,
            runningMap: runningMap
        )
    }

    nonisolated private static func performAXScanOffMain(
        agentPID: pid_t,
        ownBundleID: String,
        runningMap: [pid_t: RunningAppInfo]
    ) -> DiscoverySnapshot {
        let appElement = AXUIElementCreateApplication(agentPID)
        let windows = copyAXWindows(of: appElement)

        var appsByBundleID: [String: DiscoveredAppItem] = [:]
        var systemItems: Set<MenuBarSystemItem> = []
        var extrasByID: [String: DiscoveredExtraItem] = [:]

        // Critical gotcha #1: iterate and merge across ALL AXDialog windows (never early-return on first non-empty).
        let dialogWindows = windows.filter { window in
            let subrole = copyAXString(window, kAXSubroleAttribute)
            return subrole == kAXDialogSubrole || subrole == nil
        }
        let targetWindows = dialogWindows.isEmpty ? windows : dialogWindows

        var visitedPIDs: Set<pid_t> = []
        let now = Date()

        for window in targetWindows {
            traverseAXTree(root: window, maxDepth: 6) { element in
                if let identifier = copyAXString(element, kAXIdentifierAttribute),
                   identifier.lowercased().contains("com.apple.menuextra.") {
                    if let sysItem = MenuBarSystemItem(menuExtraIdentifier: identifier) {
                        systemItems.insert(sysItem)
                    } else {
                        let descriptor = UncontrollableExtraCatalog.describe(identifier: identifier)
                        extrasByID[identifier] = DiscoveredExtraItem(
                            identifier: identifier,
                            displayName: descriptor.displayName,
                            symbolName: descriptor.symbolName
                        )
                    }
                }

                var childPID: pid_t = 0
                if AXUIElementGetPid(element, &childPID) == .success,
                   childPID != 0,
                   childPID != agentPID {
                    if visitedPIDs.insert(childPID).inserted,
                       let info = runningMap[childPID] {
                        classifyProcessSnapshot(
                            info: info,
                            ownBundleID: ownBundleID,
                            now: now,
                            appsByBundleID: &appsByBundleID,
                            systemItems: &systemItems,
                            extrasByID: &extrasByID
                        )
                    }
                    let role = copyAXString(element, kAXRoleAttribute)
                    if role == kAXApplicationRole {
                        return false
                    }
                }
                return true
            }
        }

        let sortedApps = appsByBundleID.values.sorted {
            $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
        let sortedExtras = extrasByID.values.sorted {
            $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }

        return DiscoverySnapshot(
            apps: sortedApps,
            systemItems: systemItems,
            uncontrollableExtras: sortedExtras,
            timestamp: now
        )
    }

    nonisolated private static func classifyProcessSnapshot(
        info: RunningAppInfo,
        ownBundleID: String,
        now: Date,
        appsByBundleID: inout [String: DiscoveredAppItem],
        systemItems: inout Set<MenuBarSystemItem>,
        extrasByID: inout [String: DiscoveredExtraItem]
    ) {
        let bid = info.bundleIdentifier
        if bid == ownBundleID || bid == menuBarAgentBundleID {
            return
        }

        if bid == controlCenterBundleID || bid == systemUIServerBundleID {
            let el = AXUIElementCreateApplication(info.pid)
            var extrasBarRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(el, "AXExtrasMenuBar" as CFString, &extrasBarRef) == .success,
               let extrasBarRef,
               CFGetTypeID(extrasBarRef) == AXUIElementGetTypeID() {
                let extrasBar = extrasBarRef as! AXUIElement
                traverseAXTree(root: extrasBar, maxDepth: 3) { child in
                    if let identifier = copyAXString(child, kAXIdentifierAttribute),
                       identifier.lowercased().contains("com.apple.menuextra.") {
                        if let sysItem = MenuBarSystemItem(menuExtraIdentifier: identifier) {
                            systemItems.insert(sysItem)
                        } else {
                            let descriptor = UncontrollableExtraCatalog.describe(identifier: identifier)
                            extrasByID[identifier] = DiscoveredExtraItem(
                                identifier: identifier,
                                displayName: descriptor.displayName,
                                symbolName: descriptor.symbolName
                            )
                        }
                    }
                    return true
                }
            }
            return
        }

        let resolved = AppMetadataResolver.resolve(
            bundleIdentifier: bid,
            bundleURL: info.bundleURL,
            executableURL: info.executableURL,
            localizedName: info.localizedName
        )
        appsByBundleID[resolved.bundleIdentifier] = DiscoveredAppItem(
            bundleIdentifier: resolved.bundleIdentifier,
            displayName: resolved.displayName,
            appBundlePath: resolved.appBundlePath,
            symbolName: resolved.symbolName,
            lastSeen: now
        )
    }

    nonisolated private static func copyAXWindows(of appElement: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &value) == .success,
              let array = value as? [AXUIElement] else {
            return []
        }
        return array
    }

    nonisolated private static func copyAXChildren(of element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success,
              let array = value as? [AXUIElement] else {
            return []
        }
        return array
    }

    nonisolated private static func copyAXString(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return nil
        }
        return value as? String
    }

    nonisolated private static func traverseAXTree(root: AXUIElement, maxDepth: Int, visit: (AXUIElement) -> Bool) {
        var stack: [(AXUIElement, Int)] = [(root, 0)]
        var visitedCount = 0
        let maxNodes = 4000

        while let (node, depth) = stack.popLast() {
            visitedCount += 1
            if visitedCount > maxNodes { break }
            let shouldDescend = visit(node)
            guard shouldDescend, depth < maxDepth else { continue }
            for child in copyAXChildren(of: node) {
                stack.append((child, depth + 1))
            }
        }
    }

    /// Detects open menu bar dropdowns, Control Center popovers, or macOS 27's expanded `<<` overflow UI.
    public func isAnyMenuBarMenuOpen() -> Bool {
        guard isAccessibilityTrusted else { return false }
        let layouts = currentScreenLayouts()

        if let agentApp = menuBarAgentApplication() {
            let agentElement = AXUIElementCreateApplication(agentApp.processIdentifier)
            let windows = axWindows(of: agentElement)

            for window in windows {
                if let frame = axFrame(of: window),
                   EmptyMenuBarGeometry.isWindowBelowMenuBar(windowFrameCG: frame, screens: layouts) {
                    return true
                }

                var foundExpandedOverflowOrMenu = false
                walkAXTree(root: window, maxDepth: 4) { element in
                    if foundExpandedOverflowOrMenu { return false }
                    if let identifier = axStringAttribute(element, kAXIdentifierAttribute),
                       identifier == Self.overflowExpandedIdentifier {
                        foundExpandedOverflowOrMenu = true
                        return false
                    }
                    if let role = axStringAttribute(element, kAXRoleAttribute),
                       role == kAXMenuRole {
                        foundExpandedOverflowOrMenu = true
                        return false
                    }
                    return true
                }
                if foundExpandedOverflowOrMenu {
                    return true
                }
            }
        }

        // Check Control Center popovers (e.g., Wi-Fi, Battery, Sound, Focus panels)
        if let ccApp = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == Self.controlCenterBundleID }) {
            let ccElement = AXUIElementCreateApplication(ccApp.processIdentifier)
            for window in axWindows(of: ccElement) {
                if let frame = axFrame(of: window),
                   frame.height > 60,
                   EmptyMenuBarGeometry.isWindowBelowMenuBar(windowFrameCG: frame, screens: layouts) {
                    return true
                }
            }
        }

        // Check frontmost app's open menu bar dropdown
        if let frontApp = NSWorkspace.shared.frontmostApplication {
            let frontElement = AXUIElementCreateApplication(frontApp.processIdentifier)
            var menuBarRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(frontElement, kAXMenuBarAttribute as CFString, &menuBarRef) == .success,
               let menuBarRef,
               CFGetTypeID(menuBarRef) == AXUIElementGetTypeID() {
                let menuBar = menuBarRef as! AXUIElement
                for item in axChildren(of: menuBar) {
                    for sub in axChildren(of: item) {
                        if axStringAttribute(sub, kAXRoleAttribute) == kAXMenuRole {
                            return true
                        }
                    }
                }
            }
        }

        return false
    }

    /// Builds a full `MenuBarHitContext` for a global Quartz/AX coordinate point.
    public func buildHitContext(at pointCG: CGPoint, isExpanded: Bool) -> MenuBarHitContext? {
        let layouts = currentScreenLayouts()
        guard let screen = layouts.first(where: { $0.menuBarRectCG.contains(pointCG) }) else {
            return nil
        }

        let trusted = isAccessibilityTrusted
        guard trusted else {
            return MenuBarHitContext(
                screen: screen,
                frontmostMenuBarMaxX: nil,
                occupiedItemRectsCG: [],
                overflowIndicatorRectCG: nil,
                isExpanded: isExpanded,
                isAccessibilityTrusted: false,
                isOverflowExpanded: false,
                isAnyMenuOpen: false
            )
        }

        let frontmostMaxX = frontmostAppMenuBarMaxX(on: screen)
        let (occupiedRects, overflowRect, overflowExpanded, menuOpenInAgent) = inspectAgentMenuBarRects(
            on: screen,
            allScreens: layouts
        )
        let anyMenuOpen = menuOpenInAgent || overflowExpanded || isAnyMenuBarMenuOpen()

        return MenuBarHitContext(
            screen: screen,
            frontmostMenuBarMaxX: frontmostMaxX,
            occupiedItemRectsCG: occupiedRects,
            overflowIndicatorRectCG: overflowRect,
            isExpanded: isExpanded,
            isAccessibilityTrusted: true,
            isOverflowExpanded: overflowExpanded,
            isAnyMenuOpen: anyMenuOpen
        )
    }

    // MARK: - Private AX Helpers

    private func menuBarAgentApplication() -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == Self.menuBarAgentBundleID }
    }

    private func frontmostAppMenuBarMaxX(on screen: ScreenBarLayout) -> CGFloat? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return nil }
        let appEl = AXUIElementCreateApplication(frontApp.processIdentifier)
        var menuBarRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appEl, kAXMenuBarAttribute as CFString, &menuBarRef) == .success,
              let menuBarRef,
              CFGetTypeID(menuBarRef) == AXUIElementGetTypeID() else {
            return nil
        }

        let menuBar = menuBarRef as! AXUIElement
        var maxX: CGFloat?
        for child in axChildren(of: menuBar) {
            guard let frame = axFrame(of: child),
                  frame.width > 0,
                  frame.intersects(screen.menuBarRectCG) else {
                continue
            }
            // Ignore right-side extras if ever reported inside AXMenuBar
            if let auxLeft = screen.auxTopLeftCG, frame.minX > auxLeft.maxX {
                continue
            }
            if let current = maxX {
                maxX = max(current, frame.maxX)
            } else {
                maxX = frame.maxX
            }
        }
        return maxX
    }

    private func inspectAgentMenuBarRects(
        on screen: ScreenBarLayout,
        allScreens: [ScreenBarLayout]
    ) -> (occupied: [CGRect], overflowRect: CGRect?, overflowExpanded: Bool, menuOpen: Bool) {
        guard let agentApp = menuBarAgentApplication() else {
            return ([], nil, false, false)
        }

        let agentEl = AXUIElementCreateApplication(agentApp.processIdentifier)
        let windows = axWindows(of: agentEl)
        var occupied: [CGRect] = []
        var overflowRect: CGRect?
        var overflowExpanded = false
        var menuOpen = false

        for window in windows {
            if let winFrame = axFrame(of: window),
               EmptyMenuBarGeometry.isWindowBelowMenuBar(windowFrameCG: winFrame, screens: allScreens) {
                menuOpen = true
            }

            let subrole = axStringAttribute(window, kAXSubroleAttribute)
            guard subrole == kAXDialogSubrole || subrole == nil else { continue }

            walkAXTree(root: window, maxDepth: 5) { element in
                let identifier = axStringAttribute(element, kAXIdentifierAttribute)
                if identifier == Self.overflowExpandedIdentifier {
                    overflowExpanded = true
                }

                guard let frame = axFrame(of: element),
                      frame.width > 1,
                      frame.height > 1,
                      frame.width < screen.menuBarRectCG.width * 0.5,
                      frame.intersects(screen.menuBarRectCG) else {
                    return true
                }

                if identifier == Self.overflowIndicatorIdentifier {
                    overflowRect = frame
                    occupied.append(frame)
                    return false
                }

                let role = axStringAttribute(element, kAXRoleAttribute)
                if role == kAXButtonRole || role == kAXMenuBarItemRole || role == "AXStatusItem" || role == kAXApplicationRole {
                    occupied.append(frame)
                    return role != kAXApplicationRole
                } else if role == kAXGroupRole, frame.width <= 120 {
                    // Leaf-sized item group representing an icon container
                    if axChildren(of: element).isEmpty {
                        occupied.append(frame)
                    }
                }
                return true
            }
        }

        return (occupied, overflowRect, overflowExpanded, menuOpen)
    }

    private func axWindows(of appElement: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &value) == .success,
              let array = value as? [AXUIElement] else {
            return []
        }
        return array
    }

    private func axChildren(of element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success,
              let array = value as? [AXUIElement] else {
            return []
        }
        return array
    }

    private func axStringAttribute(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return nil
        }
        return value as? String
    }

    private func axFrame(of element: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posRef, let sizeRef,
              CFGetTypeID(posRef) == AXValueGetTypeID(),
              CFGetTypeID(sizeRef) == AXValueGetTypeID() else {
            return nil
        }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(posRef as! AXValue, .cgPoint, &point),
              AXValueGetValue(sizeRef as! AXValue, .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: point, size: size)
    }

    /// Depth-first bounded AX traversal. Return `false` from `visit` to prune descent into that subtree.
    private func walkAXTree(root: AXUIElement, maxDepth: Int, visit: (AXUIElement) -> Bool) {
        var stack: [(AXUIElement, Int)] = [(root, 0)]
        var visitedCount = 0
        let maxNodes = 4000

        while let (node, depth) = stack.popLast() {
            visitedCount += 1
            if visitedCount > maxNodes { break }
            let shouldDescend = visit(node)
            guard shouldDescend, depth < maxDepth else { continue }
            for child in axChildren(of: node) {
                stack.append((child, depth + 1))
            }
        }
    }
}
