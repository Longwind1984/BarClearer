import AppKit
import Foundation
import Observation

/// Gesture-aware scroll debouncer that eliminates Magic Trackpad inertial double-firing
/// AND physical scroll wheel bounce (e.g., Logitech smooth-scroll mice).
public struct ScrollGestureGate: Sendable {
    public var threshold: CGFloat
    public var wheelCooldown: TimeInterval

    private var trackpadGestureConsumed: Bool = false
    private var accumulatedDelta: CGFloat = 0
    private var lastTriggerTime: TimeInterval = 0

    public init(threshold: CGFloat = 5.0, wheelCooldown: TimeInterval = 0.42) {
        self.threshold = threshold
        self.wheelCooldown = wheelCooldown
    }

    /// Evaluates one scroll event and returns `true` at most once per intentional gesture.
    public mutating func shouldTrigger(
        deltaX: CGFloat,
        deltaY: CGFloat,
        phase: NSEvent.Phase,
        momentumPhase: NSEvent.Phase,
        timestamp: TimeInterval
    ) -> Bool {
        // Ignore inertial momentum tail completely.
        if !momentumPhase.isEmpty {
            return false
        }

        let magnitude = max(abs(deltaX), abs(deltaY))

        // Trackpad gesture path (has explicit begin/changed/ended lifecycle).
        if !phase.isEmpty {
            if phase.contains(.began) || phase.contains(.mayBegin) {
                trackpadGestureConsumed = false
                accumulatedDelta = 0
            }
            if phase.contains(.ended) || phase.contains(.cancelled) {
                trackpadGestureConsumed = false
                accumulatedDelta = 0
                return false
            }
            guard !trackpadGestureConsumed else { return false }

            accumulatedDelta += magnitude
            if accumulatedDelta >= threshold, timestamp - lastTriggerTime >= 0.25 {
                trackpadGestureConsumed = true
                lastTriggerTime = timestamp
                return true
            }
            return false
        }

        // Physical mouse scroll wheel path (`phase == [] && momentumPhase == []`).
        guard magnitude >= 1.0 else { return false }
        if timestamp - lastTriggerTime >= wheelCooldown {
            lastTriggerTime = timestamp
            return true
        }
        return false
    }
}

/// Central state machine coordinating startup scan-then-collapse, expand/collapse lifecycle,
/// live whitelist updates, auto-collapse countdown with interactive pause, unified global
/// mouse/scroll monitors, accessibility polling, and workspace/sleep resilience.
@MainActor
@Observable
public final class CollapseCoordinator {
    public let preferences: Preferences
    public let bridge: MenuBarBridge
    public let discovery: MenuBarDiscovery
    public let hotKeyManager: GlobalHotKeyManager

    public private(set) var isCollapsed: Bool = false
    public private(set) var isRefreshing: Bool = false
    public private(set) var isAccessibilityTrusted: Bool = false
    public private(set) var bridgeAvailability: BridgeAvailability
    public private(set) var lastBridgeError: String?
    public private(set) var autoCollapseRemainingSeconds: Int?
    public private(set) var isAutoCollapsePaused: Bool = false
    public private(set) var runningBundleIDs: Set<String> = []

    /// Callbacks injected by UI layer to coordinate icon updates and panel hit exclusion.
    public var onCollapseStateChanged: ((Bool) -> Void)?
    public var isPopoverVisible: (() -> Bool)?
    public var popoverWindowFrameCocoa: (() -> CGRect?)?
    public var statusItemFrameCocoa: (() -> CGRect?)?

    private var globalMouseMonitor: Any?
    private var globalScrollMonitor: Any?
    private var scrollGate = ScrollGestureGate()

    private var startupTask: Task<Void, Never>?
    private var postExpandScanTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var wakeReapplyTask: Task<Void, Never>?
    private var autoCollapseTask: Task<Void, Never>?
    private var accessibilityPollTask: Task<Void, Never>?
    private var workspaceObservers: [NSObjectProtocol] = []

    private var isStarted = false

    public init(
        preferences: Preferences,
        bridge: MenuBarBridge,
        discovery: MenuBarDiscovery = MenuBarDiscovery(),
        hotKeyManager: GlobalHotKeyManager = GlobalHotKeyManager()
    ) {
        self.preferences = preferences
        self.bridge = bridge
        self.discovery = discovery
        self.hotKeyManager = hotKeyManager
        self.bridgeAvailability = bridge.availability
        self.isAccessibilityTrusted = discovery.isAccessibilityTrusted

        wirePreferenceCallbacks()
        refreshRunningApplications()
    }

    public func start() {
        guard !isStarted else { return }
        isStarted = true

        installGlobalEventMonitors()
        installWorkspaceObservers()
        syncHotKey()
        startAccessibilityPollingIfNeeded()

        // Startup sequence: scan live off-main-thread while expanded, wait 0.45s grace period, then auto-collapse.
        startupTask?.cancel()
        startupTask = Task { @MainActor [weak self] in
            guard let self else { return }
            if self.discovery.isAccessibilityTrusted {
                await self.performLiveScanAsync()
            }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            if self.discovery.isAccessibilityTrusted {
                await self.performLiveScanAsync()
            }
            self.collapse(force: true)
        }
    }

    public func shutdown() {
        startupTask?.cancel()
        postExpandScanTask?.cancel()
        refreshTask?.cancel()
        wakeReapplyTask?.cancel()
        autoCollapseTask?.cancel()
        accessibilityPollTask?.cancel()

        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let globalScrollMonitor {
            NSEvent.removeMonitor(globalScrollMonitor)
            self.globalScrollMonitor = nil
        }

        let center = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            center.removeObserver(observer)
        }
        workspaceObservers.removeAll()

        hotKeyManager.unregister()
        bridge.releaseRestriction()
        isCollapsed = false
        autoCollapseRemainingSeconds = nil
        isAutoCollapsePaused = false
    }

    // MARK: - Expand / Collapse Lifecycle

    public func toggle() {
        if isCollapsed {
            expand()
        } else {
            collapse()
        }
    }

    public func collapse(force: Bool = false) {
        startupTask?.cancel()
        postExpandScanTask?.cancel()
        stopAutoCollapseTimer()

        bridge.applyRestriction(
            systemItems: preferences.allowedSystemItems,
            bundleIdentifiers: preferences.allowedBundleIdentifiers,
            force: force
        ) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success:
                self.lastBridgeError = nil
                self.isCollapsed = true
                self.onCollapseStateChanged?(true)
            case .failure(let error):
                self.lastBridgeError = error.localizedDescription
                self.isCollapsed = self.bridge.isRestricted
                self.onCollapseStateChanged?(self.isCollapsed)
            }
        }
    }

    public func expand() {
        startupTask?.cancel()
        refreshTask?.cancel()
        isRefreshing = false

        bridge.releaseRestriction()
        lastBridgeError = nil
        isCollapsed = false
        onCollapseStateChanged?(false)

        schedulePostExpandScan()
        startAutoCollapseTimerIfNeeded()
    }

    /// Re-evaluates whitelist immediately when user toggles an app/system item.
    public func applyWhitelistUpdate() {
        guard isCollapsed else { return }
        bridge.applyRestriction(
            systemItems: preferences.allowedSystemItems,
            bundleIdentifiers: preferences.allowedBundleIdentifiers,
            force: false
        ) { [weak self] result in
            guard let self else { return }
            if case .failure(let error) = result {
                self.lastBridgeError = error.localizedDescription
            } else {
                self.lastBridgeError = nil
            }
        }
    }

    /// Manually refreshes the discovered menu bar catalog.
    /// If collapsed, briefly releases the assertion (420ms) so MenuBarAgent repopulates its AX tree, then reapplies.
    public func manualRefresh() {
        refreshAccessibilityStatus()
        refreshRunningApplications()

        guard isAccessibilityTrusted else {
            discovery.requestAccessibilityPrompt()
            return
        }

        refreshTask?.cancel()

        if !isCollapsed {
            isRefreshing = true
            refreshTask = Task { @MainActor [weak self] in
                guard let self else { return }
                await self.performLiveScanAsync()
                guard !Task.isCancelled else { return }
                self.isRefreshing = false
            }
            return
        }

        isRefreshing = true
        bridge.releaseRestriction()
        refreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(420))
            guard let self, !Task.isCancelled else { return }
            await self.performLiveScanAsync()
            guard !Task.isCancelled else { return }
            self.bridge.applyRestriction(
                systemItems: self.preferences.allowedSystemItems,
                bundleIdentifiers: self.preferences.allowedBundleIdentifiers,
                force: true
            ) { [weak self] result in
                guard let self else { return }
                self.isRefreshing = false
                if case .failure(let error) = result {
                    self.lastBridgeError = error.localizedDescription
                } else {
                    self.lastBridgeError = nil
                }
            }
        }
    }

    /// Handles a scroll wheel event directly on the BarClearer status item overlay.
    public func handleStatusItemScroll(event: NSEvent) {
        guard preferences.scrollToToggle else { return }
        if scrollGate.shouldTrigger(
            deltaX: event.scrollingDeltaX,
            deltaY: event.scrollingDeltaY,
            phase: event.phase,
            momentumPhase: event.momentumPhase,
            timestamp: event.timestamp
        ) {
            toggle()
        }
    }

    public func refreshAccessibilityStatus() {
        let trusted = discovery.isAccessibilityTrusted
        let becameTrusted = trusted && !isAccessibilityTrusted
        isAccessibilityTrusted = trusted
        if becameTrusted {
            accessibilityPollTask?.cancel()
            accessibilityPollTask = nil
            manualRefresh()
        } else if !trusted {
            startAccessibilityPollingIfNeeded()
        }
    }

    public func requestAccessibilityPermission() {
        discovery.requestAccessibilityPrompt()
        startAccessibilityPollingIfNeeded()
    }

    public func visibleApps() -> [DiscoveredAppItem] {
        preferences.visibleApps(
            runningBundleIDs: runningBundleIDs,
            ownBundleID: bridge.ownBundleIdentifier
        )
    }

    // MARK: - Auto-Collapse Countdown with Smart Interactive Pause

    private func startAutoCollapseTimerIfNeeded() {
        stopAutoCollapseTimer()
        guard !isCollapsed, let totalSeconds = preferences.autoCollapseDelay.seconds else {
            return
        }

        autoCollapseRemainingSeconds = totalSeconds
        isAutoCollapsePaused = false

        autoCollapseTask = Task { @MainActor [weak self] in
            var remaining = totalSeconds
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                guard !self.isCollapsed else { return }

                let shouldPause = self.shouldPauseAutoCollapse()
                self.isAutoCollapsePaused = shouldPause

                if shouldPause {
                    // Hold generously while interacting with popover, menus, overflow UI, or hovering the menu bar.
                    remaining = max(remaining, min(totalSeconds, 5))
                    self.autoCollapseRemainingSeconds = remaining
                    continue
                }

                remaining -= 1
                self.autoCollapseRemainingSeconds = max(0, remaining)
                if remaining <= 0 {
                    self.collapse()
                    return
                }
            }
        }
    }

    private func stopAutoCollapseTimer() {
        autoCollapseTask?.cancel()
        autoCollapseTask = nil
        autoCollapseRemainingSeconds = nil
        isAutoCollapsePaused = false
    }

    private func shouldPauseAutoCollapse() -> Bool {
        if isPopoverVisible?() == true {
            return true
        }
        if discovery.isPointInAnyMenuBar(cocoaPoint: NSEvent.mouseLocation) {
            return true
        }
        if discovery.isAnyMenuBarMenuOpen() {
            return true
        }
        return false
    }

    // MARK: - Discovery & Polling

    private func performLiveScanAsync() async {
        refreshRunningApplications()
        let snapshot = await discovery.scanMenuBarItemsAsync(ownBundleID: bridge.ownBundleIdentifier)
        preferences.mergeDiscoverySnapshot(snapshot)
    }

    private func schedulePostExpandScan() {
        postExpandScanTask?.cancel()
        guard discovery.isAccessibilityTrusted else { return }
        postExpandScanTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(380))
            guard let self, !Task.isCancelled, !self.isCollapsed else { return }
            await self.performLiveScanAsync()
        }
    }

    private func startAccessibilityPollingIfNeeded() {
        guard !isAccessibilityTrusted, accessibilityPollTask == nil else { return }
        accessibilityPollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1500))
                guard let self, !Task.isCancelled else { return }
                if self.discovery.isAccessibilityTrusted {
                    self.isAccessibilityTrusted = true
                    self.accessibilityPollTask = nil
                    self.manualRefresh()
                    return
                }
            }
        }
    }

    // MARK: - Global Event Monitors (No Input Monitoring Required)

    private func installGlobalEventMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
            let mouseCocoa = NSEvent.mouseLocation
            Task { @MainActor [weak self] in
                self?.handleGlobalLeftMouseDown(atCocoaPoint: mouseCocoa)
            }
        }

        globalScrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.scrollWheel]) { [weak self] event in
            let deltaX = event.scrollingDeltaX
            let deltaY = event.scrollingDeltaY
            let phase = event.phase
            let momentumPhase = event.momentumPhase
            let timestamp = event.timestamp
            let mouseCocoa = NSEvent.mouseLocation

            Task { @MainActor [weak self] in
                self?.handleGlobalScrollWheel(
                    deltaX: deltaX,
                    deltaY: deltaY,
                    phase: phase,
                    momentumPhase: momentumPhase,
                    timestamp: timestamp,
                    atCocoaPoint: mouseCocoa
                )
            }
        }
    }

    private func handleGlobalLeftMouseDown(atCocoaPoint mouseCocoa: CGPoint) {
        // Ignore clicks on BarClearer's own status bar button (handled directly by StatusBarController).
        if let statusFrame = statusItemFrameCocoa?(), statusFrame.insetBy(dx: -2, dy: -2).contains(mouseCocoa) {
            return
        }

        // Ignore clicks inside BarClearer's own settings popover.
        if isPopoverVisible?() == true,
           let popoverFrame = popoverWindowFrameCocoa?(),
           popoverFrame.contains(mouseCocoa) {
            return
        }

        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return }
        let pointCG = EmptyMenuBarGeometry.cocoaPointToCG(mouseCocoa, primaryScreenHeight: primaryHeight)

        // Fast path: check if click landed in ANY screen's menu bar band.
        if let hitContext = discovery.buildHitContext(at: pointCG, isExpanded: !isCollapsed) {
            if preferences.clickEmptyBarToToggle,
               EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: pointCG, context: hitContext) {
                toggle()
            }
            return
        }

        // Click landed outside the menu bar: optionally collapse if expanded and no menu/overflow is open.
        if !isCollapsed, preferences.clickOutsideToCollapse {
            if isPopoverVisible?() == true { return }
            if discovery.isAnyMenuBarMenuOpen() { return }
            collapse()
        }
    }

    private func handleGlobalScrollWheel(
        deltaX: CGFloat,
        deltaY: CGFloat,
        phase: NSEvent.Phase,
        momentumPhase: NSEvent.Phase,
        timestamp: TimeInterval,
        atCocoaPoint mouseCocoa: CGPoint
    ) {
        guard preferences.scrollToToggle else { return }
        // Status bar overlay handles scrolls directly over our own icon.
        if let statusFrame = statusItemFrameCocoa?(), statusFrame.contains(mouseCocoa) {
            return
        }
        guard discovery.isPointInAnyMenuBar(cocoaPoint: mouseCocoa) else { return }
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return }
        let pointCG = EmptyMenuBarGeometry.cocoaPointToCG(mouseCocoa, primaryScreenHeight: primaryHeight)

        guard scrollGate.shouldTrigger(
            deltaX: deltaX,
            deltaY: deltaY,
            phase: phase,
            momentumPhase: momentumPhase,
            timestamp: timestamp
        ) else {
            return
        }

        if let hitContext = discovery.buildHitContext(at: pointCG, isExpanded: !isCollapsed),
           EmptyMenuBarGeometry.isEmptyMenuBarHit(pointCG: pointCG, context: hitContext) {
            toggle()
        }
    }

    // MARK: - Workspace & System Resilience

    private func installWorkspaceObservers() {
        let center = NSWorkspace.shared.notificationCenter

        workspaceObservers.append(
            center.addObserver(
                forName: NSWorkspace.didLaunchApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                let launchedBid = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.refreshRunningApplications()

                    // Self-heal if MenuBarAgent restarted while we were collapsed.
                    if launchedBid == MenuBarDiscovery.menuBarAgentBundleID, self.isCollapsed {
                        self.scheduleResilientReapply(delayMilliseconds: 600)
                    } else if !self.isCollapsed, self.discovery.isAccessibilityTrusted {
                        self.schedulePostExpandScan()
                    }
                }
            }
        )

        workspaceObservers.append(
            center.addObserver(
                forName: NSWorkspace.didTerminateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshRunningApplications()
                }
            }
        )

        let wakeHandler: @Sendable (Notification) -> Void = { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isCollapsed else { return }
                self.scheduleResilientReapply(delayMilliseconds: 500)
            }
        }

        workspaceObservers.append(
            center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: wakeHandler)
        )
        workspaceObservers.append(
            center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main, using: wakeHandler)
        )
        workspaceObservers.append(
            center.addObserver(
                forName: NSWorkspace.willPowerOffNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.bridge.releaseRestriction()
                }
            }
        )
    }

    private func scheduleResilientReapply(delayMilliseconds: Int) {
        wakeReapplyTask?.cancel()
        wakeReapplyTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(delayMilliseconds))
            guard let self, !Task.isCancelled, self.isCollapsed else { return }
            self.collapse(force: true)
        }
    }

    private func refreshRunningApplications() {
        runningBundleIDs = Set(
            NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
        )
    }

    // MARK: - Wiring

    private func wirePreferenceCallbacks() {
        preferences.onWhitelistChanged = { [weak self] in
            self?.applyWhitelistUpdate()
        }
        preferences.onHotKeyChanged = { [weak self] in
            self?.syncHotKey()
        }
        preferences.onAutoCollapseSettingChanged = { [weak self] in
            guard let self, !self.isCollapsed else { return }
            self.startAutoCollapseTimerIfNeeded()
        }
    }

    private func syncHotKey() {
        if preferences.hotKeyEnabled {
            _ = hotKeyManager.register(preset: preferences.hotKeyPreset) { [weak self] in
                self?.toggle()
            }
        } else {
            hotKeyManager.unregister()
        }
    }
}
