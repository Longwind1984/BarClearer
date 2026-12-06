import Foundation

/// Exact Int-backed enum matching `MenuBarClientCore.MBSystemItemIdentifier` (0...8) on macOS 27+.
public enum MenuBarSystemItem: Int, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case battery = 0
    case bluetooth = 1
    case clock = 2
    case displays = 3
    case keyboard = 4
    case volume = 5
    case wifi = 6
    case screenMirroring = 7
    case primaryBentoBox = 8

    public var id: Int { rawValue }

    /// Canonical string identifier matching MenuBarClientCore naming.
    public var stringValue: String {
        switch self {
        case .battery: "battery"
        case .bluetooth: "bluetooth"
        case .clock: "clock"
        case .displays: "displays"
        case .keyboard: "keyboard"
        case .volume: "volume"
        case .wifi: "wifi"
        case .screenMirroring: "screenMirroring"
        case .primaryBentoBox: "primaryBentoBox"
        }
    }

    /// Primary Accessibility `com.apple.menuextra.*` identifier.
    public var menuExtraIdentifier: String {
        switch self {
        case .battery: "com.apple.menuextra.battery"
        case .bluetooth: "com.apple.menuextra.bluetooth"
        case .clock: "com.apple.menuextra.clock"
        case .displays: "com.apple.menuextra.display"
        case .keyboard: "com.apple.menuextra.keyboardbrightness"
        case .volume: "com.apple.menuextra.sound"
        case .wifi: "com.apple.menuextra.wifi"
        case .screenMirroring: "com.apple.menuextra.airplay"
        case .primaryBentoBox: "com.apple.menuextra.controlcenter"
        }
    }

    /// User-facing localized Chinese label.
    public var label: String {
        switch self {
        case .battery: "电池"
        case .bluetooth: "蓝牙"
        case .clock: "时钟"
        case .displays: "显示器"
        case .keyboard: "键盘亮度"
        case .volume: "声音"
        case .wifi: "Wi-Fi"
        case .screenMirroring: "屏幕镜像"
        case .primaryBentoBox: "控制中心"
        }
    }

    /// SF Symbol name aligned with macOS system Control Center aesthetics.
    public var symbolName: String {
        switch self {
        case .battery: "battery.100percent"
        case .bluetooth: "wave.3.right"
        case .clock: "clock"
        case .displays: "display"
        case .keyboard: "light.max"
        case .volume: "speaker.wave.2"
        case .wifi: "wifi"
        case .screenMirroring: "rectangle.on.rectangle"
        case .primaryBentoBox: "switch.2"
        }
    }

    /// Locked safety-floor items that cannot be hidden so the user is never locked out of Clock or Control Center.
    public var isLocked: Bool {
        Self.lockedItems.contains(self)
    }

    /// Whether visible by default on first launch.
    public var isDefaultVisible: Bool {
        Self.defaultVisibleItems.contains(self)
    }

    /// Display ordering in the settings popover: commonly used items first, locked anchors clearly visible.
    public static let displayOrder: [MenuBarSystemItem] = [
        .wifi,
        .battery,
        .bluetooth,
        .volume,
        .displays,
        .screenMirroring,
        .keyboard,
        .primaryBentoBox,
        .clock,
    ]

    public static let lockedItems: Set<MenuBarSystemItem> = [
        .clock,
        .primaryBentoBox,
    ]

    public static let defaultVisibleItems: Set<MenuBarSystemItem> = [
        .battery,
        .clock,
        .wifi,
        .primaryBentoBox,
    ]

    /// Reverse mapper from Accessibility `com.apple.menuextra.*` (and known variants) to `MenuBarSystemItem`.
    public init?(menuExtraIdentifier raw: String) {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "com.apple.menuextra.battery", "battery":
            self = .battery
        case "com.apple.menuextra.bluetooth", "bluetooth":
            self = .bluetooth
        case "com.apple.menuextra.clock", "clock":
            self = .clock
        case "com.apple.menuextra.display", "com.apple.menuextra.displays", "display", "displays":
            self = .displays
        case "com.apple.menuextra.keyboardbrightness", "com.apple.menuextra.keyboard", "keyboardbrightness":
            self = .keyboard
        case "com.apple.menuextra.sound", "com.apple.menuextra.volume", "sound", "volume":
            self = .volume
        case "com.apple.menuextra.wifi", "com.apple.menuextra.airport", "wifi":
            self = .wifi
        case "com.apple.menuextra.airplay", "com.apple.menuextra.screenmirroring", "airplay", "screenmirroring":
            self = .screenMirroring
        case "com.apple.menuextra.controlcenter", "com.apple.menuextra.bento", "com.apple.menuextra.bentobox", "controlcenter", "primarybentobox":
            self = .primaryBentoBox
        default:
            return nil
        }
    }
}

/// Friendly presentation metadata for Control Center extras outside `MBSystemItemIdentifier` 0...8.
/// These cannot be whitelisted individually via `MenuBarClientCore`; they hide when collapsed and reappear natively when expanded.
public enum UncontrollableExtraCatalog {
    public struct Descriptor: Equatable, Sendable {
        public let displayName: String
        public let symbolName: String
    }

    public static func describe(identifier: String) -> Descriptor {
        let lower = identifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let suffix: String
        if let range = lower.range(of: "com.apple.menuextra.") {
            suffix = String(lower[range.upperBound...])
        } else {
            suffix = lower
        }

        switch suffix {
        case "focusmode", "focus", "donotdisturb":
            return Descriptor(displayName: "专注模式", symbolName: "moon.fill")
        case "spotlight":
            return Descriptor(displayName: "聚焦搜索", symbolName: "magnifyingglass")
        case "nowplaying":
            return Descriptor(displayName: "正在播放", symbolName: "play.circle")
        case "timemachine":
            return Descriptor(displayName: "时间机器", symbolName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
        case "user", "fastuserswitching", "userswitcher":
            return Descriptor(displayName: "用户切换", symbolName: "person.crop.circle")
        case "vpn":
            return Descriptor(displayName: "VPN", symbolName: "network.badge.shield.half.filled")
        case "hearing":
            return Descriptor(displayName: "听觉", symbolName: "ear")
        case "accessibility", "accessibilityshortcuts":
            return Descriptor(displayName: "辅助功能", symbolName: "accessibility")
        case "weather":
            return Descriptor(displayName: "天气", symbolName: "cloud.sun")
        case "stagemanager":
            return Descriptor(displayName: "台前调度", symbolName: "squares.leading.rectangle")
        case "musicrecognition", "shazam":
            return Descriptor(displayName: "音乐识别", symbolName: "shazam.logo")
        case "siri":
            return Descriptor(displayName: "Siri", symbolName: "sparkles")
        default:
            let cleaned = suffix
                .replacingOccurrences(of: "_", with: " ")
                .replacingOccurrences(of: "-", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let title = cleaned.isEmpty ? identifier : cleaned.prefix(1).uppercased() + cleaned.dropFirst()
            return Descriptor(displayName: title, symbolName: "menubar.rectangle")
        }
    }
}
