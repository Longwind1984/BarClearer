import AppKit
import Foundation

extension Notification.Name {
    static let barClearerShowPopover = Notification.Name("com.local.BarClearer.showPopover")
}

/// Application delegate managing single-instance handoff, coordinator/statusBar/popover wiring,
/// and deterministic assertion cleanup on `applicationWillTerminate`, `SIGINT`, and `SIGTERM`.
@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var preferences: Preferences!
    private var bridge: MenuBarBridge!
    private var coordinator: CollapseCoordinator!
    private var statusBarController: StatusBarController!
    private var popoverPanel: GlassPopoverPanel!
    private var signalSources: [DispatchSourceSignal] = []
    private var showPopoverObserver: NSObjectProtocol?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        if forwardToExistingInstanceIfNeeded() {
            NSApp.terminate(nil)
            return
        }

        preferences = Preferences()
        bridge = MenuBarBridge()
        coordinator = CollapseCoordinator(preferences: preferences, bridge: bridge)

        statusBarController = StatusBarController(
            style: preferences.iconStyle,
            position: preferences.triggerPosition,
            isCollapsed: coordinator.isCollapsed
        )

        let settingsView = SettingsPopoverView(
            preferences: preferences,
            coordinator: coordinator,
            onLayoutInvalidated: { [weak self] in
                self?.popoverPanel?.refreshLayoutIfVisible()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )
        popoverPanel = GlassPopoverPanel(rootView: settingsView)

        wireComponents()
        installSignalHandlers()
        observeDistributedReopen()

        coordinator.start()
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openPopover()
        return false
    }

    public func applicationWillTerminate(_ notification: Notification) {
        if let showPopoverObserver {
            DistributedNotificationCenter.default().removeObserver(showPopoverObserver)
            self.showPopoverObserver = nil
        }
        for source in signalSources {
            source.cancel()
        }
        signalSources.removeAll()

        popoverPanel?.closeImmediately()
        coordinator?.shutdown()
        statusBarController?.teardown()
    }

    // MARK: - Wiring

    private func wireComponents() {
        statusBarController.onPrimaryClick = { [weak self] in
            guard let self else { return }
            if self.popoverPanel.isVisible {
                self.popoverPanel.close()
                return
            }
            self.coordinator.toggle()
        }

        statusBarController.onSecondaryClick = { [weak self] in
            self?.togglePopover()
        }

        statusBarController.onScrollWheel = { [weak self] event in
            self?.coordinator.handleStatusItemScroll(event: event)
        }

        coordinator.onCollapseStateChanged = { [weak self] collapsed in
            guard let self else { return }
            self.statusBarController.updateAppearance(
                style: self.preferences.iconStyle,
                isCollapsed: collapsed
            )
        }

        coordinator.isPopoverVisible = { [weak self] in
            self?.popoverPanel.isVisible ?? false
        }

        coordinator.popoverWindowFrameCocoa = { [weak self] in
            self?.popoverPanel.windowFrameCocoa
        }

        coordinator.statusItemFrameCocoa = { [weak self] in
            self?.statusBarController.anchorRectInScreenCoordinates()
        }

        popoverPanel.statusItemFrameProvider = { [weak self] in
            self?.statusBarController.anchorRectInScreenCoordinates()
        }

        preferences.onTriggerAppearanceChanged = { [weak self] in
            guard let self else { return }
            self.statusBarController.updateAppearance(
                style: self.preferences.iconStyle,
                isCollapsed: self.coordinator.isCollapsed
            )
        }

        preferences.onTriggerPositionChanged = { [weak self] in
            guard let self else { return }
            self.statusBarController.updatePosition(self.preferences.triggerPosition)
            if self.popoverPanel.isVisible {
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .milliseconds(90))
                    guard let self else { return }
                    self.popoverPanel.reanchor(to: self.statusBarController.anchorRectInScreenCoordinates())
                }
            }
        }
    }

    private func togglePopover() {
        if popoverPanel.isVisible {
            popoverPanel.close()
        } else {
            openPopover()
        }
    }

    private func openPopover() {
        coordinator.refreshAccessibilityStatus()
        preferences.refreshLaunchAtLoginStatus()
        popoverPanel.show(anchoredTo: statusBarController.anchorRectInScreenCoordinates())
    }

    // MARK: - Single Instance Guard

    private func forwardToExistingInstanceIfNeeded() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != currentPID && !$0.isTerminated }

        guard !others.isEmpty else { return false }

        DistributedNotificationCenter.default().postNotificationName(
            .barClearerShowPopover,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
        return true
    }

    private func observeDistributedReopen() {
        showPopoverObserver = DistributedNotificationCenter.default().addObserver(
            forName: .barClearerShowPopover,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.openPopover()
            }
        }
    }

    // MARK: - POSIX Signal Cleanup

    private func installSignalHandlers() {
        for sig in [SIGINT, SIGTERM, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in
                self?.coordinator?.shutdown()
                NSApp.terminate(nil)
            }
            source.resume()
            signalSources.append(source)
        }
    }
}
