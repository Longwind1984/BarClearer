import AppKit
import Foundation
import QuartzCore

/// Transparent overlay installed over `NSStatusBarButton` to handle left-click,
/// right/Option/Control-click, and scroll wheel while letting `⌘+Drag` pass through natively.
@MainActor
private final class StatusItemInteractionOverlay: NSView {
    var onPrimaryClick: (() -> Void)?
    var onSecondaryClick: (() -> Void)?
    var onScrollWheel: ((NSEvent) -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        // Preserve native macOS ⌘+Drag status item repositioning!
        if flags.contains(.command) {
            super.mouseDown(with: event)
            return
        }

        if flags.contains(.option) || flags.contains(.control) {
            onSecondaryClick?()
            return
        }

        onPrimaryClick?()
    }

    override func rightMouseDown(with event: NSEvent) {
        onSecondaryClick?()
    }

    override func otherMouseDown(with event: NSEvent) {
        if event.buttonNumber == 2 {
            onSecondaryClick?()
        }
    }

    override func scrollWheel(with event: NSEvent) {
        onScrollWheel?(event)
    }
}

/// Manages the single `NSStatusItem` (`length = 16` -> sleek 32pt native slot in macOS 27 `MenuBarAgent`),
/// deterministic positioning via `autosaveName` + `NSStatusItem Preferred Position`,
/// and live icon updates.
@MainActor
public final class StatusBarController {
    private static let statusItemLength: CGFloat = 16

    private var statusItem: NSStatusItem?
    private weak var overlayView: StatusItemInteractionOverlay?
    private var currentStyle: TriggerIconStyle
    private var currentPosition: TriggerPosition
    private var currentCollapsed: Bool

    public var onPrimaryClick: (() -> Void)?
    public var onSecondaryClick: (() -> Void)?
    public var onScrollWheel: ((NSEvent) -> Void)?

    public init(
        style: TriggerIconStyle,
        position: TriggerPosition,
        isCollapsed: Bool
    ) {
        self.currentStyle = style
        self.currentPosition = position
        self.currentCollapsed = isCollapsed
        rebuildStatusItem()
    }

    public func updateAppearance(style: TriggerIconStyle, isCollapsed: Bool) {
        let changed = (style != currentStyle) || (isCollapsed != currentCollapsed)
        currentStyle = style
        currentCollapsed = isCollapsed
        applyIcon(animated: changed)
    }

    public func updatePosition(_ position: TriggerPosition) {
        guard position != currentPosition else { return }
        currentPosition = position
        rebuildStatusItem()
    }

    /// Returns the status item button window's screen frame in Cocoa coordinates,
    /// filtering out uninitialized macOS 27 remote-scene placeholder frames (e.g. `(0, 0, 32, 0)`).
    public func anchorRectInScreenCoordinates() -> CGRect? {
        guard let button = statusItem?.button,
              let window = button.window else {
            return nil
        }
        let frame = window.frame
        guard frame.width > 1, frame.height > 1 else {
            return nil
        }
        // Sanity check: a real menu bar status item sits near the top edge of one of the attached screens.
        let isNearAnyMenuBar = NSScreen.screens.contains { screen in
            frame.midX >= screen.frame.minX - 20
                && frame.midX <= screen.frame.maxX + 20
                && frame.maxY >= screen.frame.maxY - 80
                && frame.minY <= screen.frame.maxY + 4
        }
        return isNearAnyMenuBar ? frame : nil
    }

    public func teardown() {
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
        overlayView = nil
    }

    // MARK: - Private

    private func rebuildStatusItem() {
        if let existing = statusItem {
            NSStatusBar.system.removeStatusItem(existing)
            statusItem = nil
            overlayView = nil
        }

        // Write `NSStatusItem Preferred Position <autosaveName>` BEFORE creating/attaching the item
        // so `MenuBarAgent` honors deterministic placement (`pinnedRight = 10.0` -> 0px jump!).
        let defaultsKey = "NSStatusItem Preferred Position \(currentPosition.autosaveName)"
        if let preferred = currentPosition.preferredPosition {
            UserDefaults.standard.set(preferred, forKey: defaultsKey)
        }

        let item = NSStatusBar.system.statusItem(withLength: Self.statusItemLength)
        item.autosaveName = currentPosition.autosaveName
        item.isVisible = true

        if let button = item.button {
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleNone
            button.isBordered = false
            button.title = ""

            let overlay = StatusItemInteractionOverlay(frame: button.bounds)
            overlay.autoresizingMask = [.width, .height]
            overlay.onPrimaryClick = { [weak self] in
                self?.onPrimaryClick?()
            }
            overlay.onSecondaryClick = { [weak self] in
                self?.onSecondaryClick?()
            }
            overlay.onScrollWheel = { [weak self] event in
                self?.onScrollWheel?(event)
            }
            button.addSubview(overlay)
            self.overlayView = overlay
        }

        self.statusItem = item
        applyIcon(animated: false)
    }

    private func applyIcon(animated: Bool) {
        guard let button = statusItem?.button else { return }
        let nextImage = TriggerIconRenderer.render(style: currentStyle, isCollapsed: currentCollapsed)
        if animated {
            button.wantsLayer = true
            let transition = CATransition()
            transition.type = .fade
            transition.duration = 0.14
            transition.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            button.layer?.add(transition, forKey: "barclearer.iconFade")
        }
        button.image = nextImage
    }
}
