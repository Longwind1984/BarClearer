import AppKit
import os
import QuartzCore
import SwiftUI

private let popoverLogger = Logger(subsystem: "com.local.BarClearer", category: "Popover")

/// Borderless non-activating floating NSPanel powered by native macOS 26/27 `NSGlassEffectView`
/// (`style: .regular`, `cornerRadius: 18`).
///
/// Animation architecture (120Hz GPU Render Server):
/// - Never animates `NSWindow.frame` during open/close (which forces CPU main-thread WindowServer
///   shape updates and per-frame Liquid Glass re-layout).
/// - Hosts `NSGlassEffectView` inside a transparent padded GPU stage and drives open/close purely
///   via Core Animation `CASpringAnimation` on `glassView.layer.transform` (scale + vertical glide
///   anchored to the trigger icon's X on the top edge) and `opacity`.
/// - Fully interruptible: rapid open/close toggles read `presentation()` layer state and reverse
///   smoothly without popping or fighting layout callbacks.
@MainActor
public final class GlassPopoverPanel {
    public static let panelWidth: CGFloat = 284
    public static let cornerRadius: CGFloat = 18
    public static let menuBarGap: CGFloat = 6

    private static let screenEdgeMargin: CGFloat = 8
    /// Transparent bleed around the glass card inside the stationary panel so spring scale/glide
    /// never clips at window boundaries.
    private static let stageInsetX: CGFloat = 18
    /// Matches `menuBarGap` (6pt) so the panel never overlaps the menu bar layer while
    /// preserving full vertical glide headroom for the spring animation.
    private static let stageInsetTop: CGFloat = 6
    private static let stageInsetBottom: CGFloat = 18

    private final class FloatingPanel: NSPanel {
        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { false }
    }

    /// Transparent stage view that ignores clicks outside the visual glass card frame.
    private final class StageContainerView: NSView {
        weak var glassCardView: NSView?

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let glassCardView, glassCardView.frame.contains(point) else {
                return nil
            }
            return super.hitTest(point)
        }
    }

    private let panel: FloatingPanel
    private let stageView: StageContainerView
    private let glassView: NSGlassEffectView
    private let hostingView: NSHostingView<AnyView>

    private var globalDismissMonitor: Any?
    private var localKeyMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var lastAnchorRect: CGRect?

    private var animationGeneration: UInt64 = 0
    private var isAnimatingOpen: Bool = false
    private var isOpeningOrOpen: Bool = false
    private var layoutCoalescePending: Bool = false
    private var currentCardSize: CGSize = CGSize(width: panelWidth, height: 420)
    private var currentAnchorX: CGFloat = 0.5

    public var statusItemFrameProvider: (() -> CGRect?)?
    public var onDismiss: (() -> Void)?

    public var isVisible: Bool {
        isOpeningOrOpen && panel.isVisible
    }

    /// Returns the visual Liquid Glass card rect in Cocoa screen coordinates (excluding transparent stage bleed).
    public var windowFrameCocoa: CGRect? {
        guard panel.isVisible else { return nil }
        let cardFrameInWindow = NSRect(
            x: Self.stageInsetX,
            y: Self.stageInsetBottom,
            width: currentCardSize.width,
            height: currentCardSize.height
        )
        return panel.convertToScreen(cardFrameInWindow)
    }

    public init<Content: View>(rootView: Content) {
        let initialCardSize = CGSize(width: Self.panelWidth, height: 420)
        let initialStageSize = Self.stageSize(forCardSize: initialCardSize)
        let initialRect = NSRect(origin: .zero, size: initialStageSize)

        self.panel = FloatingPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        self.stageView = StageContainerView(frame: NSRect(origin: .zero, size: initialStageSize))
        stageView.wantsLayer = true
        stageView.layer?.backgroundColor = NSColor.clear.cgColor
        stageView.layer?.masksToBounds = false

        let cardRect = NSRect(
            x: Self.stageInsetX,
            y: Self.stageInsetBottom,
            width: initialCardSize.width,
            height: initialCardSize.height
        )
        self.glassView = NSGlassEffectView(frame: cardRect)
        glassView.style = .regular
        glassView.cornerRadius = Self.cornerRadius
        glassView.wantsLayer = true

        self.hostingView = NSHostingView(rootView: AnyView(rootView))
        hostingView.frame = glassView.bounds
        hostingView.autoresizingMask = [.width, .height]

        // Per Apple NSGlassEffectView.h: always embed via `contentView`, never arbitrary `addSubview`.
        glassView.contentView = hostingView
        stageView.glassCardView = glassView
        stageView.addSubview(glassView)
        panel.contentView = stageView

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isVisible else { return }
                self.close()
            }
        }
    }

    isolated deinit {
        removeMonitors()
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
    }

    public func toggle(anchoredTo anchorRect: CGRect?) {
        if isVisible {
            close()
        } else {
            show(anchoredTo: anchorRect)
        }
    }

    public func show(anchoredTo anchorRect: CGRect?) {
        let resolvedAnchor = anchorRect ?? fallbackAnchorRect()
        lastAnchorRect = resolvedAnchor

        animationGeneration &+= 1
        let gen = animationGeneration
        let wasAlreadyOnScreen = panel.isVisible

        // Capture live presentation transform/opacity if interrupting a close animation.
        let glassLayer = ensureGlassLayer()
        let startTransform: CATransform3D
        let startOpacity: Float
        if wasAlreadyOnScreen, let presentation = glassLayer.presentation() {
            startTransform = presentation.transform
            startOpacity = presentation.opacity
        } else {
            startTransform = Self.collapsedTransform()
            startOpacity = 0.0
        }

        // Compute stationary final geometry BEFORE displaying so zero `setFrame` calls happen mid-animation.
        let layout = computeCardLayout(anchoredTo: resolvedAnchor)
        currentCardSize = layout.cardFrame.size
        currentAnchorX = layout.normalizedAnchorX

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glassLayer.removeAllAnimations()
        applyStationaryGeometry(cardFrame: layout.cardFrame, anchorX: layout.normalizedAnchorX)
        glassLayer.transform = startTransform
        glassLayer.opacity = startOpacity
        CATransaction.commit()

        panel.alphaValue = 1.0
        if !wasAlreadyOnScreen {
            panel.orderFrontRegardless()
        }
        panel.makeKey()

        isOpeningOrOpen = true
        isAnimatingOpen = true

        // GPU-driven 120Hz critically-damped Apple spring on transform + crisp opacity fade.
        let transformSpring = CASpringAnimation(keyPath: "transform")
        transformSpring.fromValue = NSValue(caTransform3D: startTransform)
        transformSpring.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        transformSpring.mass = 1.0
        transformSpring.stiffness = 540.0
        transformSpring.damping = 41.0
        transformSpring.initialVelocity = 2.0
        transformSpring.duration = min(transformSpring.settlingDuration, 0.34)
        transformSpring.fillMode = .backwards

        let opacityAnim = CABasicAnimation(keyPath: "opacity")
        opacityAnim.fromValue = startOpacity
        opacityAnim.toValue = Float(1.0)
        opacityAnim.duration = 0.13
        opacityAnim.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        opacityAnim.fillMode = .backwards

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.animationGeneration == gen else { return }
                self.isAnimatingOpen = false
                self.panel.invalidateShadow()
                // If SwiftUI measured a refined height while the spring was running, settle it once cleanly now.
                if self.layoutCoalescePending {
                    self.layoutCoalescePending = false
                    self.performCoalescedResize()
                }
            }
        }
        glassLayer.transform = CATransform3DIdentity
        glassLayer.opacity = 1.0
        glassLayer.add(transformSpring, forKey: "barclearer.open.transform")
        glassLayer.add(opacityAnim, forKey: "barclearer.open.opacity")
        CATransaction.commit()

        installMonitors()
    }

    /// Repositions the visible popover when the trigger icon moves (e.g. `pinnedRight` <-> `leftmost`).
    /// For large cross-bar jumps (> 80pt), performs a crisp fade + GPU spring-in at the new anchor
    /// instead of dragging a Live Glass window across hundreds of pixels on CPU.
    public func reanchor(to anchorRect: CGRect?) {
        guard isVisible, let anchorRect else { return }
        let oldAnchorX = lastAnchorRect?.midX ?? anchorRect.midX
        lastAnchorRect = anchorRect

        if abs(anchorRect.midX - oldAnchorX) > 80 {
            let glassLayer = ensureGlassLayer()
            animationGeneration &+= 1
            let gen = animationGeneration

            let fadeOut = CABasicAnimation(keyPath: "opacity")
            fadeOut.fromValue = glassLayer.presentation()?.opacity ?? glassLayer.opacity
            fadeOut.toValue = Float(0.0)
            fadeOut.duration = 0.08
            fadeOut.timingFunction = CAMediaTimingFunction(name: .easeIn)

            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self, self.animationGeneration == gen, self.isOpeningOrOpen else { return }
                    self.show(anchoredTo: anchorRect)
                }
            }
            glassLayer.opacity = 0.0
            glassLayer.add(fadeOut, forKey: "barclearer.reanchor.fadeOut")
            CATransaction.commit()
            return
        }

        let layout = computeCardLayout(anchoredTo: anchorRect)
        currentCardSize = layout.cardFrame.size
        currentAnchorX = layout.normalizedAnchorX
        applyStationaryGeometry(cardFrame: layout.cardFrame, anchorX: layout.normalizedAnchorX)
        panel.invalidateShadow()
    }

    /// Coalesces SwiftUI dynamic height changes (e.g. search bar, Accessibility banner, hotkey picker)
    /// into a single smooth top-pinned resize that never fights the open spring animation.
    public func refreshLayoutIfVisible() {
        guard isVisible, lastAnchorRect != nil else { return }
        if isAnimatingOpen {
            layoutCoalescePending = true
            return
        }
        guard !layoutCoalescePending else { return }
        layoutCoalescePending = true

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            guard self.layoutCoalescePending else { return }
            self.layoutCoalescePending = false
            self.performCoalescedResize()
        }
    }

    public func close() {
        removeMonitors()
        guard panel.isVisible, isOpeningOrOpen else { return }

        isOpeningOrOpen = false
        isAnimatingOpen = false
        layoutCoalescePending = false
        animationGeneration &+= 1
        let gen = animationGeneration

        let glassLayer = ensureGlassLayer()
        let currentTransform = glassLayer.presentation()?.transform ?? glassLayer.transform
        let currentOpacity = glassLayer.presentation()?.opacity ?? glassLayer.opacity
        let targetTransform = Self.dismissTransform()

        glassLayer.removeAllAnimations()

        let transformAnim = CABasicAnimation(keyPath: "transform")
        transformAnim.fromValue = NSValue(caTransform3D: currentTransform)
        transformAnim.toValue = NSValue(caTransform3D: targetTransform)
        transformAnim.duration = 0.13
        transformAnim.timingFunction = CAMediaTimingFunction(controlPoints: 0.36, 0.0, 0.66, 1.0)
        transformAnim.fillMode = .forwards

        let opacityAnim = CABasicAnimation(keyPath: "opacity")
        opacityAnim.fromValue = currentOpacity
        opacityAnim.toValue = Float(0.0)
        opacityAnim.duration = 0.12
        opacityAnim.timingFunction = CAMediaTimingFunction(controlPoints: 0.36, 0.0, 0.66, 1.0)
        opacityAnim.fillMode = .forwards

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.animationGeneration == gen, !self.isOpeningOrOpen else { return }
                self.panel.orderOut(nil)
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                glassLayer.removeAllAnimations()
                glassLayer.transform = CATransform3DIdentity
                glassLayer.opacity = 1.0
                CATransaction.commit()
                self.onDismiss?()
            }
        }
        glassLayer.transform = targetTransform
        glassLayer.opacity = 0.0
        glassLayer.add(transformAnim, forKey: "barclearer.close.transform")
        glassLayer.add(opacityAnim, forKey: "barclearer.close.opacity")
        CATransaction.commit()
    }

    public func closeImmediately() {
        removeMonitors()
        isOpeningOrOpen = false
        isAnimatingOpen = false
        layoutCoalescePending = false
        animationGeneration &+= 1

        if let glassLayer = glassView.layer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            glassLayer.removeAllAnimations()
            glassLayer.transform = CATransform3DIdentity
            glassLayer.opacity = 1.0
            CATransaction.commit()
        }
        panel.orderOut(nil)
    }

    // MARK: - Coalesced Resize & Stationary Geometry

    private func performCoalescedResize() {
        guard isVisible, !isAnimatingOpen, let anchor = lastAnchorRect else { return }
        let layout = computeCardLayout(anchoredTo: anchor)
        guard abs(layout.cardFrame.height - currentCardSize.height) > 1.5
                || abs(layout.cardFrame.origin.y - (windowFrameCocoa?.origin.y ?? 0)) > 1.5 else {
            return
        }

        currentCardSize = layout.cardFrame.size
        currentAnchorX = layout.normalizedAnchorX
        let targetStageFrame = Self.stageFrame(forCardFrame: layout.cardFrame)
        let targetGlassFrame = NSRect(
            x: Self.stageInsetX,
            y: Self.stageInsetBottom,
            width: layout.cardFrame.width,
            height: layout.cardFrame.height
        )

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        panel.setFrame(targetStageFrame, display: true)
        stageView.frame = NSRect(origin: .zero, size: targetStageFrame.size)
        setGlassFramePreservingAnchor(targetGlassFrame, anchorX: layout.normalizedAnchorX)
        hostingView.frame = glassView.bounds
        CATransaction.commit()
        panel.invalidateShadow()
    }

    private func applyStationaryGeometry(cardFrame: CGRect, anchorX: CGFloat) {
        let stageFrame = Self.stageFrame(forCardFrame: cardFrame)
        panel.setFrame(stageFrame, display: false)
        stageView.frame = NSRect(origin: .zero, size: stageFrame.size)

        let glassRect = NSRect(
            x: Self.stageInsetX,
            y: Self.stageInsetBottom,
            width: cardFrame.width,
            height: cardFrame.height
        )
        setGlassFramePreservingAnchor(glassRect, anchorX: anchorX)
        hostingView.frame = glassView.bounds
    }

    private func setGlassFramePreservingAnchor(_ rect: NSRect, anchorX: CGFloat) {
        let layer = ensureGlassLayer()
        layer.transform = CATransform3DIdentity
        glassView.frame = rect
        // In non-flipped AppKit coordinates, anchorPoint.y = 1.0 pins scaling to the top edge beneath the menu bar.
        layer.anchorPoint = CGPoint(x: anchorX, y: 1.0)
        layer.position = CGPoint(
            x: rect.minX + rect.width * anchorX,
            y: rect.maxY
        )
        layer.bounds = CGRect(origin: .zero, size: rect.size)
    }

    private func ensureGlassLayer() -> CALayer {
        glassView.wantsLayer = true
        if let layer = glassView.layer {
            return layer
        }
        let created = CALayer()
        glassView.layer = created
        return created
    }

    private static func collapsedTransform() -> CATransform3D {
        var t = CATransform3DIdentity
        t = CATransform3DTranslate(t, 0, 6.0, 0)
        t = CATransform3DScale(t, 0.945, 0.945, 1.0)
        return t
    }

    private static func dismissTransform() -> CATransform3D {
        var t = CATransform3DIdentity
        t = CATransform3DTranslate(t, 0, 5.0, 0)
        t = CATransform3DScale(t, 0.965, 0.965, 1.0)
        return t
    }

    private static func stageSize(forCardSize size: CGSize) -> CGSize {
        CGSize(
            width: size.width + stageInsetX * 2,
            height: size.height + stageInsetTop + stageInsetBottom
        )
    }

    private static func stageFrame(forCardFrame cardFrame: CGRect) -> CGRect {
        CGRect(
            x: cardFrame.minX - stageInsetX,
            y: cardFrame.minY - stageInsetBottom,
            width: cardFrame.width + stageInsetX * 2,
            height: cardFrame.height + stageInsetTop + stageInsetBottom
        )
    }

    // MARK: - Multi-Display & Notch-Aware Anchoring

    private struct CardLayout {
        let cardFrame: CGRect
        let normalizedAnchorX: CGFloat
    }

    private func computeCardLayout(anchoredTo anchor: CGRect) -> CardLayout {
        let targetScreen = screenContaining(anchorRect: anchor)
            ?? NSScreen.main
            ?? NSScreen.screens.first

        let screenFrame = targetScreen?.frame ?? CGRect(x: 0, y: 0, width: 1470, height: 956)
        let visibleFrame = targetScreen?.visibleFrame ?? screenFrame

        // Exact menu bar bottom on THIS screen (handles both 33pt notch displays and non-notch external monitors).
        let menuBarBottomY: CGFloat
        if visibleFrame.maxY < screenFrame.maxY - 1 {
            menuBarBottomY = visibleFrame.maxY
        } else {
            menuBarBottomY = screenFrame.maxY - max(24, NSStatusBar.system.thickness)
        }

        // Anchor top at exact 6pt gap beneath the menu bar.
        let anchorBottomY = max(anchor.minY, menuBarBottomY)
        let topY = min(anchorBottomY - Self.menuBarGap, menuBarBottomY - Self.menuBarGap)

        hostingView.layoutSubtreeIfNeeded()
        let maxAvailableHeight = max(240, topY - (visibleFrame.minY + Self.screenEdgeMargin))
        let fittingHeight = hostingView.fittingSize.height
        let panelHeight = min(max(220, fittingHeight > 10 ? fittingHeight : 420), maxAvailableHeight)

        let idealX = anchor.midX - Self.panelWidth / 2.0
        let minX = screenFrame.minX + Self.screenEdgeMargin
        let maxX = screenFrame.maxX - Self.panelWidth - Self.screenEdgeMargin
        let clampedX = min(max(idealX, minX), max(minX, maxX))

        let originY = max(visibleFrame.minY + Self.screenEdgeMargin, topY - panelHeight)
        let cardFrame = CGRect(x: round(clampedX), y: round(originY), width: Self.panelWidth, height: round(panelHeight))

        // Pin spring origin directly under the trigger icon's X coordinate so the glass unfurls naturally from it.
        let rawAnchorX = (anchor.midX - cardFrame.minX) / cardFrame.width
        let normalizedAnchorX = min(max(rawAnchorX, 0.14), 0.86)

        popoverLogger.debug("computeCardLayout anchor=\(NSStringFromRect(anchor), privacy: .public) card=\(NSStringFromRect(cardFrame), privacy: .public) anchorX=\(normalizedAnchorX, privacy: .public)")
        return CardLayout(cardFrame: cardFrame, normalizedAnchorX: normalizedAnchorX)
    }

    private func screenContaining(anchorRect: CGRect) -> NSScreen? {
        let mid = CGPoint(x: anchorRect.midX, y: anchorRect.midY)
        if let exact = NSScreen.screens.first(where: { $0.frame.contains(mid) }) {
            return exact
        }
        return NSScreen.screens.first(where: { $0.frame.intersects(anchorRect) })
    }

    private func fallbackAnchorRect() -> CGRect {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let frame = screen?.frame ?? CGRect(x: 0, y: 0, width: 1470, height: 956)
        let visible = screen?.visibleFrame ?? frame
        let topY = visible.maxY < frame.maxY ? visible.maxY : (frame.maxY - 25)
        return CGRect(x: frame.maxX - 180, y: topY, width: 32, height: frame.maxY - topY)
    }

    // MARK: - Dismissal Monitors

    private func installMonitors() {
        removeMonitors()

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            if event.keyCode == 53 { // Escape
                self?.close()
                return nil
            }
            return event
        }

        globalDismissMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            let mouse = NSEvent.mouseLocation
            Task { @MainActor [weak self] in
                guard let self, self.isVisible else { return }
                if let cardScreenFrame = self.windowFrameCocoa, cardScreenFrame.contains(mouse) {
                    return
                }
                if let statusFrame = self.statusItemFrameProvider?(),
                   statusFrame.insetBy(dx: -2, dy: -2).contains(mouse) {
                    // StatusBarController itself handles toggle-close on trigger clicks.
                    return
                }
                self.close()
            }
        }
    }

    private func removeMonitors() {
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        if let globalDismissMonitor {
            NSEvent.removeMonitor(globalDismissMonitor)
            self.globalDismissMonitor = nil
        }
    }
}
