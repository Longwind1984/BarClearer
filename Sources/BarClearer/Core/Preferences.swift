import Foundation
import Observation
import ServiceManagement

/// Six monochrome template styles for the menu bar trigger icon.
public enum TriggerIconStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case chevron
    case compactChevron
    case dot
    case ellipsis
    case dash
    case diamond

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .chevron: "细箭头"
        case .compactChevron: "轻尖角"
        case .dot: "单微点"
        case .ellipsis: "三微点"
        case .dash: "短横线"
        case .diamond: "微菱形"
        }
    }
}

/// Deterministic `NSStatusItem` anchor position strategies honored by `MenuBarAgent`.
public enum TriggerPosition: String, CaseIterable, Codable, Sendable, Identifiable {
    case pinnedRight
    case leftmost
    case free

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .pinnedRight: "紧贴控制中心"
        case .leftmost: "最左侧"
        case .free: "⌘自由拖动"
        }
    }

    public var autosaveName: String {
        switch self {
        case .pinnedRight: "BarClearer.pinnedRight"
        case .leftmost: "BarClearer.leftmost"
        case .free: "BarClearer.free"
        }
    }

    public var preferredPosition: Double? {
        switch self {
        case .pinnedRight: 10.0
        case .leftmost: 99_999.0
        case .free: nil
        }
    }
}

/// Auto-collapse delay options after expanding the menu bar.
public enum AutoCollapseDelay: Int, CaseIterable, Codable, Sendable, Identifiable {
    case seconds5 = 5
    case seconds10 = 10
    case seconds15 = 15
    case seconds30 = 30
    case seconds60 = 60
    case manual = 0

    public var id: Int { rawValue }

    public var seconds: Int? {
        rawValue > 0 ? rawValue : nil
    }

    public var label: String {
        switch self {
        case .seconds5: "5 秒"
        case .seconds10: "10 秒"
        case .seconds15: "15 秒"
        case .seconds30: "30 秒"
        case .seconds60: "60 秒"
        case .manual: "手动"
        }
    }
}

/// Carbon global hotkey presets (requires zero Input Monitoring permission).
public enum HotKeyPreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case controlOptionB
    case controlOptionSpace
    case commandShiftB
    case optionB
    case optionSpace

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .controlOptionB: "⌃⌥B"
        case .controlOptionSpace: "⌃⌥Space"
        case .commandShiftB: "⌘⇧B"
        case .optionB: "⌥B"
        case .optionSpace: "⌥Space"
        }
    }

    /// Carbon virtual key code (`HIToolbox/Events.h`).
    public var keyCode: UInt32 {
        switch self {
        case .controlOptionB, .commandShiftB, .optionB:
            11 // kVK_ANSI_B
        case .controlOptionSpace, .optionSpace:
            49 // kVK_Space
        }
    }

    /// Carbon modifier flags (`cmdKey=256`, `shiftKey=512`, `optionKey=2048`, `controlKey=4096`).
    public var carbonModifiers: UInt32 {
        switch self {
        case .controlOptionB, .controlOptionSpace:
            4096 | 2048
        case .commandShiftB:
            256 | 512
        case .optionB, .optionSpace:
            2048
        }
    }
}

/// `@Observable` UserDefaults persistence store for all BarClearer settings and cached item catalogs.
@MainActor
@Observable
public final class Preferences {
    private enum Keys {
        static let allowedSystemItems = "BarClearer.allowedSystemItems"
        static let allowedBundleIDs = "BarClearer.allowedBundleIDs"
        static let iconStyle = "BarClearer.iconStyle"
        static let triggerPosition = "BarClearer.triggerPosition"
        static let autoCollapseDelay = "BarClearer.autoCollapseDelay"
        static let clickEmptyBarToToggle = "BarClearer.clickEmptyBarToToggle"
        static let scrollToToggle = "BarClearer.scrollToToggle"
        static let clickOutsideToCollapse = "BarClearer.clickOutsideToCollapse"
        static let hotKeyEnabled = "BarClearer.hotKeyEnabled"
        static let hotKeyPreset = "BarClearer.hotKeyPreset"
        static let cachedApps = "BarClearer.cachedApps"
        static let cachedExtras = "BarClearer.cachedExtras"
    }

    private let defaults: UserDefaults
    private let managesLoginItem: Bool

    public var onWhitelistChanged: (() -> Void)?
    public var onTriggerAppearanceChanged: (() -> Void)?
    public var onTriggerPositionChanged: (() -> Void)?
    public var onHotKeyChanged: (() -> Void)?
    public var onAutoCollapseSettingChanged: (() -> Void)?

    public var allowedSystemItems: Set<MenuBarSystemItem> {
        didSet {
            let safe = allowedSystemItems.union(MenuBarSystemItem.lockedItems)
            if safe != allowedSystemItems {
                allowedSystemItems = safe
                return
            }
            defaults.set(safe.map(\.rawValue).sorted(), forKey: Keys.allowedSystemItems)
            onWhitelistChanged?()
        }
    }

    public var allowedBundleIdentifiers: Set<String> {
        didSet {
            defaults.set(allowedBundleIdentifiers.sorted(), forKey: Keys.allowedBundleIDs)
            onWhitelistChanged?()
        }
    }

    public var iconStyle: TriggerIconStyle {
        didSet {
            defaults.set(iconStyle.rawValue, forKey: Keys.iconStyle)
            onTriggerAppearanceChanged?()
        }
    }

    public var triggerPosition: TriggerPosition {
        didSet {
            defaults.set(triggerPosition.rawValue, forKey: Keys.triggerPosition)
            onTriggerPositionChanged?()
        }
    }

    public var autoCollapseDelay: AutoCollapseDelay {
        didSet {
            defaults.set(autoCollapseDelay.rawValue, forKey: Keys.autoCollapseDelay)
            onAutoCollapseSettingChanged?()
        }
    }

    public var clickEmptyBarToToggle: Bool {
        didSet {
            defaults.set(clickEmptyBarToToggle, forKey: Keys.clickEmptyBarToToggle)
        }
    }

    public var scrollToToggle: Bool {
        didSet {
            defaults.set(scrollToToggle, forKey: Keys.scrollToToggle)
        }
    }

    public var clickOutsideToCollapse: Bool {
        didSet {
            defaults.set(clickOutsideToCollapse, forKey: Keys.clickOutsideToCollapse)
        }
    }

    public var hotKeyEnabled: Bool {
        didSet {
            defaults.set(hotKeyEnabled, forKey: Keys.hotKeyEnabled)
            onHotKeyChanged?()
        }
    }

    public var hotKeyPreset: HotKeyPreset {
        didSet {
            defaults.set(hotKeyPreset.rawValue, forKey: Keys.hotKeyPreset)
            onHotKeyChanged?()
        }
    }

    public var cachedApps: [DiscoveredAppItem] {
        didSet {
            if let encoded = try? JSONEncoder().encode(cachedApps) {
                defaults.set(encoded, forKey: Keys.cachedApps)
            }
        }
    }

    public var cachedExtras: [DiscoveredExtraItem] {
        didSet {
            if let encoded = try? JSONEncoder().encode(cachedExtras) {
                defaults.set(encoded, forKey: Keys.cachedExtras)
            }
        }
    }

    public private(set) var launchAtLogin: Bool = false
    public private(set) var launchAtLoginError: String?

    public init(defaults: UserDefaults = .standard, managesLoginItem: Bool = true) {
        self.defaults = defaults
        self.managesLoginItem = managesLoginItem

        if let savedRaw = defaults.array(forKey: Keys.allowedSystemItems) as? [Int] {
            let decoded = Set(savedRaw.compactMap(MenuBarSystemItem.init(rawValue:)))
            self.allowedSystemItems = decoded.union(MenuBarSystemItem.lockedItems)
        } else {
            self.allowedSystemItems = MenuBarSystemItem.defaultVisibleItems
        }

        if let savedBundles = defaults.array(forKey: Keys.allowedBundleIDs) as? [String] {
            self.allowedBundleIdentifiers = Set(savedBundles.filter { !$0.isEmpty })
        } else {
            self.allowedBundleIdentifiers = []
        }

        if let rawStyle = defaults.string(forKey: Keys.iconStyle),
           let parsed = TriggerIconStyle(rawValue: rawStyle) {
            self.iconStyle = parsed
        } else {
            self.iconStyle = .chevron
        }

        if let rawPos = defaults.string(forKey: Keys.triggerPosition),
           let parsed = TriggerPosition(rawValue: rawPos) {
            self.triggerPosition = parsed
        } else {
            self.triggerPosition = .pinnedRight
        }

        if defaults.object(forKey: Keys.autoCollapseDelay) != nil,
           let parsed = AutoCollapseDelay(rawValue: defaults.integer(forKey: Keys.autoCollapseDelay)) {
            self.autoCollapseDelay = parsed
        } else {
            self.autoCollapseDelay = .seconds15
        }

        if defaults.object(forKey: Keys.clickEmptyBarToToggle) != nil {
            self.clickEmptyBarToToggle = defaults.bool(forKey: Keys.clickEmptyBarToToggle)
        } else {
            self.clickEmptyBarToToggle = true
        }

        if defaults.object(forKey: Keys.scrollToToggle) != nil {
            self.scrollToToggle = defaults.bool(forKey: Keys.scrollToToggle)
        } else {
            self.scrollToToggle = true
        }

        if defaults.object(forKey: Keys.clickOutsideToCollapse) != nil {
            self.clickOutsideToCollapse = defaults.bool(forKey: Keys.clickOutsideToCollapse)
        } else {
            self.clickOutsideToCollapse = true
        }

        self.hotKeyEnabled = defaults.bool(forKey: Keys.hotKeyEnabled)

        if let rawHotKey = defaults.string(forKey: Keys.hotKeyPreset),
           let parsed = HotKeyPreset(rawValue: rawHotKey) {
            self.hotKeyPreset = parsed
        } else {
            self.hotKeyPreset = .controlOptionB
        }

        if let appsData = defaults.data(forKey: Keys.cachedApps),
           let decoded = try? JSONDecoder().decode([DiscoveredAppItem].self, from: appsData) {
            self.cachedApps = decoded
        } else {
            self.cachedApps = []
        }

        if let extrasData = defaults.data(forKey: Keys.cachedExtras),
           let decoded = try? JSONDecoder().decode([DiscoveredExtraItem].self, from: extrasData) {
            self.cachedExtras = decoded
        } else {
            self.cachedExtras = []
        }

        if managesLoginItem {
            refreshLaunchAtLoginStatus()
        }
    }

    public func isSystemItemAllowed(_ item: MenuBarSystemItem) -> Bool {
        item.isLocked || allowedSystemItems.contains(item)
    }

    public func setSystemItem(_ item: MenuBarSystemItem, allowed: Bool) {
        guard !item.isLocked else { return }
        var updated = allowedSystemItems
        if allowed {
            updated.insert(item)
        } else {
            updated.remove(item)
        }
        allowedSystemItems = updated
    }

    public func toggleSystemItem(_ item: MenuBarSystemItem) {
        setSystemItem(item, allowed: !isSystemItemAllowed(item))
    }

    public func isAppAllowed(_ bundleIdentifier: String) -> Bool {
        allowedBundleIdentifiers.contains(bundleIdentifier)
    }

    public func setApp(_ bundleIdentifier: String, allowed: Bool) {
        let trimmed = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var updated = allowedBundleIdentifiers
        if allowed {
            updated.insert(trimmed)
        } else {
            updated.remove(trimmed)
        }
        allowedBundleIdentifiers = updated
    }

    public func toggleApp(_ bundleIdentifier: String) {
        setApp(bundleIdentifier, allowed: !isAppAllowed(bundleIdentifier))
    }

    /// Merges a fresh live discovery snapshot into the persisted catalog without discarding previously known apps.
    public func mergeDiscoverySnapshot(_ snapshot: DiscoverySnapshot) {
        var appsMap = Dictionary(uniqueKeysWithValues: cachedApps.map { ($0.bundleIdentifier, $0) })
        for app in snapshot.apps {
            appsMap[app.bundleIdentifier] = app
        }
        let mergedApps = appsMap.values.sorted {
            $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
        if mergedApps != cachedApps {
            cachedApps = mergedApps
        }

        if !snapshot.uncontrollableExtras.isEmpty || cachedExtras.isEmpty {
            var extrasMap = Dictionary(uniqueKeysWithValues: cachedExtras.map { ($0.identifier, $0) })
            for extra in snapshot.uncontrollableExtras {
                extrasMap[extra.identifier] = extra
            }
            let mergedExtras = extrasMap.values.sorted {
                $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
            }
            if mergedExtras != cachedExtras {
                cachedExtras = mergedExtras
            }
        }
    }

    /// Filters cached discovered apps to currently running processes OR actively whitelisted entries.
    public func visibleApps(runningBundleIDs: Set<String>, ownBundleID: String) -> [DiscoveredAppItem] {
        var byID: [String: DiscoveredAppItem] = [:]
        for item in cachedApps {
            guard item.bundleIdentifier != ownBundleID else { continue }
            if runningBundleIDs.contains(item.bundleIdentifier) || allowedBundleIdentifiers.contains(item.bundleIdentifier) {
                byID[item.bundleIdentifier] = item
            }
        }

        // Ensure any whitelisted bundle ID not yet in cache still appears so user can toggle it off.
        for bid in allowedBundleIdentifiers where bid != ownBundleID && byID[bid] == nil {
            let meta = AppMetadataResolver.resolve(bundleIdentifier: bid, bundleURL: nil)
            byID[bid] = DiscoveredAppItem(
                bundleIdentifier: bid,
                displayName: meta.displayName,
                appBundlePath: meta.appBundlePath,
                symbolName: meta.symbolName
            )
        }

        return byID.values.sorted {
            let cmp = $0.displayName.localizedStandardCompare($1.displayName)
            if cmp != .orderedSame { return cmp == .orderedAscending }
            return $0.bundleIdentifier < $1.bundleIdentifier
        }
    }

    /// Number of user-visible whitelisted icons shown in collapsed state (excluding BarClearer itself).
    public var whitelistedItemCount: Int {
        allowedSystemItems.union(MenuBarSystemItem.lockedItems).count + allowedBundleIdentifiers.count
    }

    // MARK: - Launch at Login (SMAppService.mainApp)

    public func refreshLaunchAtLoginStatus() {
        guard managesLoginItem else { return }
        launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        guard managesLoginItem else {
            launchAtLogin = enabled
            return
        }
        launchAtLoginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshLaunchAtLoginStatus()
        } catch {
            launchAtLoginError = error.localizedDescription
            refreshLaunchAtLoginStatus()
        }
    }
}
