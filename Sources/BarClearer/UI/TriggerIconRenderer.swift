import AppKit
import Foundation

/// Draws and caches the 6 minimalist monochrome template status icons optically aligned with macOS system icons.
/// Zero chrome: no pipe dividers, no capsule backgrounds, no hollow rings.
@MainActor
public enum TriggerIconRenderer {
    public static let canvasSize = NSSize(width: 14, height: 18)

    private struct CacheKey: Hashable {
        let style: TriggerIconStyle
        let isCollapsed: Bool
    }

    private static var cache: [CacheKey: NSImage] = [:]

    /// Returns a cached template `NSImage` for the given style and collapse state (zero per-frame allocations).
    public static func render(style: TriggerIconStyle, isCollapsed: Bool) -> NSImage {
        let key = CacheKey(style: style, isCollapsed: isCollapsed)
        if let cached = cache[key] {
            return cached
        }

        let image: NSImage
        switch style {
        case .chevron:
            image = renderSymbol(
                name: isCollapsed ? "chevron.left" : "chevron.right",
                pointSize: 11.5,
                weight: .semibold
            )
        case .compactChevron:
            image = renderSymbol(
                name: isCollapsed ? "chevron.compact.left" : "chevron.compact.right",
                pointSize: 14.0,
                weight: .semibold
            )
        case .dot:
            image = renderDot(diameter: isCollapsed ? 5.4 : 4.2, alpha: isCollapsed ? 1.0 : 0.55)
        case .ellipsis:
            image = renderSymbol(
                name: isCollapsed ? "ellipsis" : "chevron.right",
                pointSize: isCollapsed ? 12.5 : 11.0,
                weight: .semibold
            )
        case .dash:
            image = renderDash(
                width: isCollapsed ? 10.0 : 6.5,
                height: 2.2,
                alpha: isCollapsed ? 1.0 : 0.55
            )
        case .diamond:
            image = renderDiamond(
                size: isCollapsed ? 7.0 : 5.4,
                alpha: isCollapsed ? 1.0 : 0.55
            )
        }
        image.isTemplate = true
        image.accessibilityDescription = isCollapsed ? "展开菜单栏图标" : "收纳菜单栏图标"
        cache[key] = image
        return image
    }

    private static func renderSymbol(name: String, pointSize: CGFloat, weight: NSFont.Weight) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        if let base = NSImage(systemSymbolName: name, accessibilityDescription: nil),
           let configured = base.withSymbolConfiguration(config) {
            configured.isTemplate = true
            return configured
        }
        return renderDot(diameter: 5.4, alpha: 1.0)
    }

    private static func renderDot(diameter: CGFloat, alpha: CGFloat) -> NSImage {
        NSImage(size: canvasSize, flipped: false) { bounds in
            let rect = NSRect(
                x: (bounds.width - diameter) / 2.0,
                y: (bounds.height - diameter) / 2.0,
                width: diameter,
                height: diameter
            )
            NSColor.black.withAlphaComponent(alpha).setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
    }

    private static func renderDash(width: CGFloat, height: CGFloat, alpha: CGFloat) -> NSImage {
        NSImage(size: canvasSize, flipped: false) { bounds in
            let rect = NSRect(
                x: (bounds.width - width) / 2.0,
                y: (bounds.height - height) / 2.0,
                width: width,
                height: height
            )
            NSColor.black.withAlphaComponent(alpha).setFill()
            NSBezierPath(roundedRect: rect, xRadius: height / 2.0, yRadius: height / 2.0).fill()
            return true
        }
    }

    private static func renderDiamond(size: CGFloat, alpha: CGFloat) -> NSImage {
        NSImage(size: canvasSize, flipped: false) { bounds in
            let half = size / 2.0
            let cx = bounds.midX
            let cy = bounds.midY
            let path = NSBezierPath()
            path.move(to: NSPoint(x: cx, y: cy + half))
            path.line(to: NSPoint(x: cx + half, y: cy))
            path.line(to: NSPoint(x: cx, y: cy - half))
            path.line(to: NSPoint(x: cx - half, y: cy))
            path.close()
            NSColor.black.withAlphaComponent(alpha).setFill()
            path.fill()
            return true
        }
    }
}
