import AppKit
import SwiftUI

/// Caches both resolved `NSWorkspace` icons and negative path lookups so hover/scroll frames
/// execute zero `FileManager.fileExists` disk syscalls on the main thread.
@MainActor
private final class AppIconCache {
    static let shared = AppIconCache()
    private var cache: [String: NSImage?] = [:]

    func icon(forAppPath path: String) -> NSImage? {
        if let entry = cache[path] {
            return entry
        }
        guard FileManager.default.fileExists(atPath: path) else {
            cache[path] = nil
            return nil
        }
        let img = NSWorkspace.shared.icon(forFile: path)
        img.size = NSSize(width: 18, height: 18)
        cache[path] = img
        return img
    }
}

/// Cohesive "Obsidian Veil" adaptive visual tokens synchronized with the brushed-titanium
/// and glacial-crystal AppIcon aesthetic across both macOS Dark and Light Liquid Glass surfaces.
private enum ObsidianPalette {
    static func glacialAccent(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.490, green: 0.827, blue: 0.988) // #7DD3FC glacial crystal rim
            : Color(red: 0.012, green: 0.518, blue: 0.780) // #0284C7 crisp optical cyan
    }

    static func collapsedDot(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.255, green: 0.847, blue: 0.643) // #41D8A4
            : Color(red: 0.063, green: 0.631, blue: 0.435) // #10A16F
    }

    static func expandedDot(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.980, green: 0.749, blue: 0.286) // #FABF49
            : Color(red: 0.851, green: 0.467, blue: 0.024) // #D97706
    }

    static func hairlineBorder(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.11)
            : Color.black.opacity(0.09)
    }

    static func subtleSurface(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.055)
            : Color.black.opacity(0.045)
    }
}

/// Native macOS 27 Liquid Glass configuration popover (284pt wide).
/// Structured with isolated leaf views so row hovers and 1-second countdown ticks
/// never trigger redundant root-level re-renders.
public struct SettingsPopoverView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable private var preferences: Preferences
    private let coordinator: CollapseCoordinator
    private let onLayoutInvalidated: () -> Void
    private let onQuit: () -> Void

    @State private var searchText: String = ""
    @State private var measuredListHeight: CGFloat?

    public init(
        preferences: Preferences,
        coordinator: CollapseCoordinator,
        onLayoutInvalidated: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.preferences = preferences
        self.coordinator = coordinator
        self.onLayoutInvalidated = onLayoutInvalidated
        self.onQuit = onQuit
    }

    public var body: some View {
        let apps = coordinator.visibleApps()
        let filteredApps = filterApps(apps)
        let showSearch = apps.count > 8 || !searchText.isEmpty
        let duplicateNames = duplicateDisplayNames(in: apps)
        let fallbackHeight = estimatedListHeight(
            appCount: filteredApps.count,
            extraCount: preferences.cachedExtras.count
        )
        let resolvedListHeight = min(max(measuredListHeight ?? fallbackHeight, 44), 258)

        VStack(spacing: 0) {
            PopoverHeaderView(preferences: preferences, coordinator: coordinator)
                .padding(.horizontal, 14)
                .padding(.top, 13)
                .padding(.bottom, 10)

            if let errorBanner = bridgeBannerMessage {
                statusBanner(
                    icon: "exclamationmark.triangle.fill",
                    tint: .red,
                    title: errorBanner,
                    actionTitle: nil,
                    action: nil
                )
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
                .transition(.opacity.combined(with: .move(edge: .top)))
            } else if !coordinator.isAccessibilityTrusted {
                statusBanner(
                    icon: "hand.raised.fill",
                    tint: .orange,
                    title: "授予辅助功能以识别应用图标",
                    actionTitle: "授权",
                    action: {
                        coordinator.requestAccessibilityPermission()
                        openAccessibilitySettings()
                    }
                )
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            sectionDivider

            if showSearch {
                searchField
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
                    .transition(.opacity)
            }

            ScrollView(.vertical, showsIndicators: (measuredListHeight ?? fallbackHeight) > 258) {
                VStack(alignment: .leading, spacing: 10) {
                    if !filteredApps.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            sectionHeader("应用")
                            ForEach(filteredApps) { app in
                                AppWhitelistRow(
                                    app: app,
                                    isAllowed: preferences.isAppAllowed(app.bundleIdentifier),
                                    disambiguator: duplicateNames.contains(app.displayName)
                                        ? shortBundleSuffix(app.bundleIdentifier)
                                        : nil,
                                    onSetAllowed: { preferences.setApp(app.bundleIdentifier, allowed: $0) },
                                    onToggle: { preferences.toggleApp(app.bundleIdentifier) }
                                )
                            }
                        }
                    } else if !searchText.isEmpty {
                        Text("无匹配应用")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 12)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        sectionHeader("系统")

                        ForEach(MenuBarSystemItem.displayOrder) { item in
                            SystemWhitelistRow(
                                item: item,
                                isAllowed: preferences.isSystemItemAllowed(item),
                                onSetAllowed: { preferences.setSystemItem(item, allowed: $0) },
                                onToggle: { preferences.toggleSystemItem(item) }
                            )
                        }

                        ForEach(preferences.cachedExtras) { extra in
                            UncontrollableExtraRow(extra: extra)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { newHeight in
                    let clamped = max(44, newHeight)
                    if abs(clamped - (measuredListHeight ?? -1)) > 1.0 {
                        measuredListHeight = clamped
                        onLayoutInvalidated()
                    }
                }
            }
            .frame(height: resolvedListHeight)

            sectionDivider

            preferencesSection
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

            sectionDivider

            footerSection
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
        }
        .frame(width: GlassPopoverPanel.panelWidth)
        .tint(ObsidianPalette.glacialAccent(for: colorScheme))
        .animation(.spring(response: 0.26, dampingFraction: 0.88), value: coordinator.isAccessibilityTrusted)
        .animation(.spring(response: 0.24, dampingFraction: 0.88), value: preferences.hotKeyEnabled)
        .onChange(of: coordinator.isAccessibilityTrusted) { _, _ in
            onLayoutInvalidated()
        }
        .onChange(of: preferences.hotKeyEnabled) { _, _ in
            onLayoutInvalidated()
        }
        .onChange(of: apps.count) { _, _ in
            onLayoutInvalidated()
        }
    }

    private var bridgeBannerMessage: String? {
        if let unavailable = coordinator.bridgeAvailability.errorMessage {
            return unavailable
        }
        return coordinator.lastBridgeError
    }

    private func estimatedListHeight(appCount: Int, extraCount: Int) -> CGFloat {
        let rowHeight: CGFloat = 26
        let sectionHeaderHeight: CGFloat = 20
        var total: CGFloat = 18 // top + bottom padding
        if appCount > 0 {
            total += sectionHeaderHeight + CGFloat(appCount) * rowHeight + 10
        }
        total += sectionHeaderHeight + CGFloat(MenuBarSystemItem.displayOrder.count + extraCount) * rowHeight
        return total
    }

    // MARK: - Banners & Search

    private func statusBanner(
        icon: String,
        tint: Color,
        title: String,
        actionTitle: String?,
        action: (() -> Void)?
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)

            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                    .tint(tint)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(tint.opacity(0.24), lineWidth: 0.5)
                )
        )
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)

            TextField("筛选应用", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(ObsidianPalette.subtleSurface(for: colorScheme))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(ObsidianPalette.hairlineBorder(for: colorScheme), lineWidth: 0.5)
                )
        )
    }

    // MARK: - Preferences Section

    private var preferencesSection: some View {
        VStack(spacing: 8) {
            HStack {
                Text("自动收纳")
                    .font(.system(size: 12))
                Spacer()
                Picker("", selection: $preferences.autoCollapseDelay) {
                    ForEach(AutoCollapseDelay.allCases) { delay in
                        Text(delay.label).tag(delay)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .fixedSize()
            }

            IconStylePickerStrip(selectedStyle: $preferences.iconStyle)

            HStack {
                Text("图标位置")
                    .font(.system(size: 12))
                Spacer()
                Picker("", selection: $preferences.triggerPosition) {
                    ForEach(TriggerPosition.allCases) { position in
                        Text(position.label).tag(position)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .fixedSize()
            }

            preferenceToggleRow("点击空白菜单栏切换", isOn: $preferences.clickEmptyBarToToggle)
            preferenceToggleRow("滚轮切换展开 / 收纳", isOn: $preferences.scrollToToggle)
            preferenceToggleRow("点击外部自动收纳", isOn: $preferences.clickOutsideToCollapse)

            HStack(spacing: 6) {
                Text("全局快捷键")
                    .font(.system(size: 12))
                Spacer()
                if preferences.hotKeyEnabled {
                    Picker("", selection: $preferences.hotKeyPreset) {
                        ForEach(HotKeyPreset.allCases) { preset in
                            Text(preset.label).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.mini)
                    .fixedSize()
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .trailing)))
                }
                Toggle("", isOn: $preferences.hotKeyEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
            }

            HStack {
                Text("登录时启动")
                    .font(.system(size: 12))
                Spacer()
                Toggle(
                    "",
                    isOn: Binding(
                        get: { preferences.launchAtLogin },
                        set: { preferences.setLaunchAtLogin($0) }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
            }
        }
    }

    private func preferenceToggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12))
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack {
            let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
            Text("v\(version)")
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)

            Spacer()

            Button("退出") {
                onQuit()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - Helpers

    private var sectionDivider: some View {
        Rectangle()
            .fill(ObsidianPalette.hairlineBorder(for: colorScheme))
            .frame(height: 0.5)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 6)
            .padding(.bottom, 2)
    }

    private func filterApps(_ apps: [DiscoveredAppItem]) -> [DiscoveredAppItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return apps }
        return apps.filter {
            $0.displayName.localizedCaseInsensitiveContains(query)
                || $0.bundleIdentifier.localizedCaseInsensitiveContains(query)
        }
    }

    private func duplicateDisplayNames(in apps: [DiscoveredAppItem]) -> Set<String> {
        var counts: [String: Int] = [:]
        for app in apps {
            counts[app.displayName, default: 0] += 1
        }
        return Set(counts.compactMap { $0.value > 1 ? $0.key : nil })
    }

    private func shortBundleSuffix(_ bundleID: String) -> String {
        bundleID.split(separator: ".").suffix(2).joined(separator: ".")
    }

    private func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Isolated High-Frame-Rate Leaf Views

/// Isolated header so 1-second auto-collapse countdown ticks only re-render this compact header.
private struct PopoverHeaderView: View {
    @Environment(\.colorScheme) private var colorScheme
    let preferences: Preferences
    let coordinator: CollapseCoordinator

    var body: some View {
        let dotColor = coordinator.isCollapsed
            ? ObsidianPalette.collapsedDot(for: colorScheme)
            : ObsidianPalette.expandedDot(for: colorScheme)

        HStack(spacing: 9) {
            if let appIcon = NSApp.applicationIconImage {
                Image(nsImage: appIcon)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 24, height: 24)
            }

            VStack(alignment: .leading, spacing: 1.5) {
                Text("BarClearer")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)

                HStack(spacing: 5) {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 6, height: 6)
                        .shadow(color: dotColor.opacity(0.55), radius: 2.5)
                        .animation(.easeInOut(duration: 0.2), value: coordinator.isCollapsed)

                    Text(statusSubtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                        .animation(.snappy(duration: 0.22), value: statusSubtitle)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            CircleIconButton(
                systemName: coordinator.isCollapsed ? "eye" : "eye.slash",
                helpText: coordinator.isCollapsed ? "展开全部图标" : "立即收纳图标",
                isSpinning: false
            ) {
                coordinator.toggle()
            }

            CircleIconButton(
                systemName: "arrow.clockwise",
                helpText: "重新扫描菜单栏图标",
                isSpinning: coordinator.isRefreshing
            ) {
                coordinator.manualRefresh()
            }
        }
    }

    private var statusSubtitle: String {
        if coordinator.isCollapsed {
            return "已收纳 · \(preferences.whitelistedItemCount) 项常显"
        }
        if coordinator.isAutoCollapsePaused, preferences.autoCollapseDelay != .manual {
            return "已展开 · 暂停收纳"
        }
        if let remaining = coordinator.autoCollapseRemainingSeconds, remaining > 0 {
            return "已展开 · \(remaining)s 后收纳"
        }
        return "已展开 · 原生显示"
    }
}

private struct AppWhitelistRow: View {
    let app: DiscoveredAppItem
    let isAllowed: Bool
    let disambiguator: String?
    let onSetAllowed: @MainActor @Sendable (Bool) -> Void
    let onToggle: @MainActor () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 0) {
            // Critical gotcha #6: attach `.onTapGesture` ONLY to leading area, never wrapping the Toggle.
            HStack(spacing: 8) {
                iconView
                    .frame(width: 18, height: 18)

                VStack(alignment: .leading, spacing: 0) {
                    Text(app.displayName)
                        .font(.system(size: 12))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let disambiguator {
                        Text(disambiguator)
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onToggle)

            Toggle(
                "",
                isOn: Binding(get: { isAllowed }, set: onSetAllowed)
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.065) : Color.clear)
                .animation(.easeOut(duration: 0.12), value: isHovered)
        )
        .onHover { isHovered = $0 }
    }

    @ViewBuilder
    private var iconView: some View {
        if let path = app.appBundlePath, let nsImage = AppIconCache.shared.icon(forAppPath: path) {
            Image(nsImage: nsImage)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
        } else if let symbol = app.symbolName {
            Image(systemName: symbol)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.primary)
        } else {
            Image(systemName: "app.dashed")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }
}

private struct SystemWhitelistRow: View {
    let item: MenuBarSystemItem
    let isAllowed: Bool
    let onSetAllowed: @MainActor @Sendable (Bool) -> Void
    let onToggle: @MainActor () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: item.symbolName)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(item.isLocked ? .secondary : .primary)
                    .frame(width: 18, height: 18)

                Text(item.label)
                    .font(.system(size: 12))
                    .foregroundStyle(item.isLocked ? .secondary : .primary)
                    .lineLimit(1)

                Spacer(minLength: 6)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if !item.isLocked {
                    onToggle()
                }
            }

            if item.isLocked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .padding(.trailing, 5)
                    .help("安全常显项")
            } else {
                Toggle(
                    "",
                    isOn: Binding(get: { isAllowed }, set: onSetAllowed)
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(!item.isLocked && isHovered ? Color.primary.opacity(0.065) : Color.clear)
                .animation(.easeOut(duration: 0.12), value: isHovered)
        )
        .onHover { hovering in
            guard !item.isLocked else { return }
            isHovered = hovering
        }
    }
}

private struct UncontrollableExtraRow: View {
    let extra: DiscoveredExtraItem

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: extra.symbolName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.tertiary)
                .frame(width: 18, height: 18)

            Text(extra.displayName)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer(minLength: 6)

            Text("展开显示")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule()
                        .fill(Color.primary.opacity(0.06))
                )
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
    }
}

/// 6-cell visual trigger icon picker with fluid spring-gliding selection pill (`matchedGeometryEffect`).
private struct IconStylePickerStrip: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding var selectedStyle: TriggerIconStyle
    @Namespace private var selectionNamespace
    @State private var hoveredStyle: TriggerIconStyle?

    var body: some View {
        let accent = ObsidianPalette.glacialAccent(for: colorScheme)

        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("触发图标")
                    .font(.system(size: 12))
                Spacer()
                Text(selectedStyle.label)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
                    .animation(.easeOut(duration: 0.15), value: selectedStyle)
            }

            HStack(spacing: 4) {
                ForEach(TriggerIconStyle.allCases) { style in
                    let isSelected = selectedStyle == style
                    Button {
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                            selectedStyle = style
                        }
                    } label: {
                        Image(nsImage: TriggerIconRenderer.render(style: style, isCollapsed: true))
                            .renderingMode(.template)
                            .foregroundStyle(isSelected ? accent : Color.primary.opacity(0.85))
                            .frame(maxWidth: .infinity)
                            .frame(height: 26)
                            .background {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(
                                            hoveredStyle == style && !isSelected
                                                ? Color.primary.opacity(0.09)
                                                : ObsidianPalette.subtleSurface(for: colorScheme)
                                        )
                                        .animation(.easeOut(duration: 0.12), value: hoveredStyle == style)

                                    if isSelected {
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(accent.opacity(colorScheme == .dark ? 0.15 : 0.12))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .strokeBorder(accent.opacity(colorScheme == .dark ? 0.58 : 0.45), lineWidth: 0.9)
                                            )
                                            .matchedGeometryEffect(id: "iconStylePill", in: selectionNamespace)
                                    }
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .help(style.label)
                    .onHover { hovering in
                        hoveredStyle = hovering ? style : (hoveredStyle == style ? nil : hoveredStyle)
                    }
                }
            }
        }
    }
}

private struct CircleIconButton: View {
    @Environment(\.colorScheme) private var colorScheme
    let systemName: String
    let helpText: String
    let isSpinning: Bool
    let action: () -> Void

    @State private var isHovered = false
    @State private var spinRotation: Double = 0

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.primary)
                .contentTransition(.symbolEffect(.replace.offUp))
                .rotationEffect(.degrees(spinRotation))
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .fill(Color.primary.opacity(isHovered ? 0.14 : 0.065))
                        .overlay(
                            Circle()
                                .strokeBorder(ObsidianPalette.hairlineBorder(for: colorScheme), lineWidth: 0.5)
                        )
                        .animation(.easeOut(duration: 0.12), value: isHovered)
                )
        }
        .buttonStyle(.plain)
        .help(helpText)
        .onHover { isHovered = $0 }
        .onChange(of: isSpinning) { _, spinning in
            if spinning {
                withAnimation(.linear(duration: 0.65).repeatForever(autoreverses: false)) {
                    spinRotation += 360
                }
            } else {
                // Snap cleanly forward to the nearest 360° boundary instead of spinning backwards.
                let nextFullTurn = ceil(spinRotation / 360.0) * 360.0
                withAnimation(.easeOut(duration: 0.22)) {
                    spinRotation = nextFullTurn
                }
            }
        }
    }
}
