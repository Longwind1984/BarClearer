import Foundation
import ObjectiveC

/// Availability state of the private `MenuBarClientCore` runtime bridge.
public enum BridgeAvailability: Equatable, Sendable {
    case available
    case unavailable(reason: String)

    public var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }

    public var errorMessage: String? {
        if case .unavailable(let reason) = self { return reason }
        return nil
    }
}

/// Normalized, safety-floor-enforced whitelist ready to pass to `MBAssessmentModeConfiguration`.
public struct NormalizedWhitelist: Equatable, Sendable {
    public let systemItemRawValues: [Int]
    public let bundleIdentifiers: [String]

    public init(systemItems: Set<MenuBarSystemItem>, bundleIdentifiers: Set<String>, ownBundleID: String) {
        let flooredSystem = systemItems.union(MenuBarSystemItem.lockedItems)
        self.systemItemRawValues = flooredSystem.map(\.rawValue).sorted()

        var flooredBundles = Set(
            bundleIdentifiers
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        )
        let trimmedOwn = ownBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedOwn.isEmpty {
            flooredBundles.insert(trimmedOwn)
        }
        self.bundleIdentifiers = flooredBundles.sorted()
    }
}

/// Fail-soft dynamic Objective-C bridge to `/System/Library/PrivateFrameworks/MenuBarClientCore.framework`.
///
/// Design invariants:
/// - Loaded via `dlopen` + `NSClassFromString` + `instancesRespond(to:)` (no private headers or link-time coupling).
/// - Uses `Unmanaged<AnyObject>` around `alloc` + `initWithAllowedSystemItems:allowedBundleIdentifiers:` for exact ARC balance.
/// - Strictly passes `NSArray<NSNumber>` (0...8) for system items (never `NSString`, which silently coerces to `0 = battery`).
/// - Always applies defense-in-depth safety floor (`[.clock, .primaryBentoBox]` + `ownBundleID`).
/// - Monotonic generation guard + zero-flicker assertion handoff (activate new assertion before invalidating the old one).
@MainActor
public final class MenuBarBridge {
    public static let frameworkPath = "/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore"
    public static let defaultBundleIdentifier = "com.local.BarClearer"

    private static let configClassName = "MBAssessmentModeConfiguration"
    private static let assertionClassName = "MBAssessmentModeAssertion"

    private static let allocSelector = NSSelectorFromString("alloc")
    private static let initSelector = NSSelectorFromString("init")
    private static let configInitSelector = NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:")
    private static let activateSelector = NSSelectorFromString("activateWithConfiguration:completionHandler:")
    private static let invalidateSelector = NSSelectorFromString("invalidate")

    private typealias AllocIMP = @convention(c) (AnyClass, Selector) -> Unmanaged<AnyObject>
    private typealias DefaultInitIMP = @convention(c) (Unmanaged<AnyObject>, Selector) -> Unmanaged<AnyObject>?
    private typealias ConfigInitIMP = @convention(c) (Unmanaged<AnyObject>, Selector, NSArray, NSArray) -> Unmanaged<AnyObject>?
    private typealias ActivateIMP = @convention(c) (AnyObject, Selector, AnyObject, @convention(block) (NSError?) -> Void) -> Void
    private typealias InvalidateIMP = @convention(c) (AnyObject, Selector) -> Void

    public let ownBundleIdentifier: String
    public private(set) var availability: BridgeAvailability
    public private(set) var lastError: String?
    public private(set) var activeWhitelist: NormalizedWhitelist?

    private var configClass: AnyClass?
    private var assertionClass: AnyClass?
    private var activeAssertion: AnyObject?
    private var generation: UInt64 = 0

    public var isRestricted: Bool {
        activeAssertion != nil
    }

    public init(ownBundleIdentifier: String? = nil) {
        let resolvedBundleID = ownBundleIdentifier
            ?? Bundle.main.bundleIdentifier
            ?? Self.defaultBundleIdentifier
        self.ownBundleIdentifier = resolvedBundleID
        self.availability = .unavailable(reason: "尚未初始化")
        self.availability = loadFramework()
    }

    isolated deinit {
        if let assertion = activeAssertion {
            Self.invokeInvalidate(on: assertion)
            activeAssertion = nil
        }
    }

    /// Defense-in-depth safety floor exposed as a pure helper for unit tests and callers.
    public static func normalizeWhitelist(
        systemItems: Set<MenuBarSystemItem>,
        bundleIdentifiers: Set<String>,
        ownBundleIdentifier: String
    ) -> NormalizedWhitelist {
        NormalizedWhitelist(
            systemItems: systemItems,
            bundleIdentifiers: bundleIdentifiers,
            ownBundleID: ownBundleIdentifier
        )
    }

    /// Activates (or updates with zero flicker) a native visibility assertion for the given whitelist.
    public func applyRestriction(
        systemItems: Set<MenuBarSystemItem>,
        bundleIdentifiers: Set<String>,
        force: Bool = false,
        completion: (@MainActor (Result<Void, Error>) -> Void)? = nil
    ) {
        guard availability.isAvailable,
              let configClass,
              let assertionClass else {
            let reason = availability.errorMessage ?? "MenuBarClientCore 不可用"
            lastError = reason
            completion?(.failure(BridgeError.unavailable(reason)))
            return
        }

        let normalized = Self.normalizeWhitelist(
            systemItems: systemItems,
            bundleIdentifiers: bundleIdentifiers,
            ownBundleIdentifier: ownBundleIdentifier
        )

        if !force, activeAssertion != nil, activeWhitelist == normalized {
            lastError = nil
            completion?(.success(()))
            return
        }

        guard let config = makeConfiguration(using: configClass, whitelist: normalized) else {
            let reason = "无法创建 MBAssessmentModeConfiguration"
            lastError = reason
            completion?(.failure(BridgeError.allocationFailed(reason)))
            return
        }

        guard let newAssertion = makeAssertion(using: assertionClass) else {
            let reason = "无法创建 MBAssessmentModeAssertion"
            lastError = reason
            completion?(.failure(BridgeError.allocationFailed(reason)))
            return
        }

        generation &+= 1
        let targetGeneration = generation

        // Hold `newAssertion` strongly across the async XPC callback until handed off or discarded.
        let completionBlock: @convention(block) (NSError?) -> Void = { [weak self] error in
            let errorMessage = error?.localizedDescription
            let bridgedError: Error? = error
            Task { @MainActor [weak self] in
                guard let self else {
                    Self.invokeInvalidate(on: newAssertion)
                    return
                }
                guard self.generation == targetGeneration else {
                    // Superseded by a newer applyRestriction or releaseRestriction call.
                    Self.invokeInvalidate(on: newAssertion)
                    return
                }
                if let bridgedError {
                    Self.invokeInvalidate(on: newAssertion)
                    self.lastError = errorMessage ?? "MenuBarAgent 拒绝可见性断言"
                    completion?(.failure(bridgedError))
                    return
                }

                // Zero-flicker handoff: keep old assertion active until the new one succeeds, then release old.
                let previousAssertion = self.activeAssertion
                self.activeAssertion = newAssertion
                self.activeWhitelist = normalized
                self.lastError = nil

                if let previousAssertion {
                    Self.invokeInvalidate(on: previousAssertion)
                }
                completion?(.success(()))
            }
        }

        Self.invokeActivate(on: newAssertion, configuration: config, completionHandler: completionBlock)
    }

    /// Immediately releases any active visibility assertion and invalidates any in-flight activation.
    public func releaseRestriction() {
        generation &+= 1
        if let assertion = activeAssertion {
            Self.invokeInvalidate(on: assertion)
            activeAssertion = nil
        }
        activeWhitelist = nil
        lastError = nil
    }

    /// Constructs an `MBAssessmentModeConfiguration` without activating it (useful for validation tests).
    internal func buildConfigurationForTesting(
        systemItems: Set<MenuBarSystemItem>,
        bundleIdentifiers: Set<String>
    ) -> AnyObject? {
        guard let configClass else { return nil }
        let normalized = Self.normalizeWhitelist(
            systemItems: systemItems,
            bundleIdentifiers: bundleIdentifiers,
            ownBundleIdentifier: ownBundleIdentifier
        )
        return makeConfiguration(using: configClass, whitelist: normalized)
    }

    // MARK: - Dynamic Runtime Helpers

    private func loadFramework() -> BridgeAvailability {
        guard dlopen(Self.frameworkPath, RTLD_NOW) != nil else {
            let err = dlerror().map { String(cString: $0) } ?? "unknown dlopen error"
            return .unavailable(reason: "无法加载 MenuBarClientCore（需要 macOS 27+）：\(err)")
        }

        guard let cfgClass = NSClassFromString(Self.configClassName) else {
            return .unavailable(reason: "缺少类 \(Self.configClassName)")
        }
        guard let assertClass = NSClassFromString(Self.assertionClassName) else {
            return .unavailable(reason: "缺少类 \(Self.assertionClassName)")
        }
        guard cfgClass.instancesRespond(to: Self.configInitSelector) else {
            return .unavailable(reason: "\(Self.configClassName) 不支持 initWithAllowedSystemItems:allowedBundleIdentifiers:")
        }
        guard assertClass.instancesRespond(to: Self.activateSelector),
              assertClass.instancesRespond(to: Self.invalidateSelector) else {
            return .unavailable(reason: "\(Self.assertionClassName) 缺少 activate/invalidate 接口")
        }

        self.configClass = cfgClass
        self.assertionClass = assertClass
        return .available
    }

    private func makeConfiguration(using cls: AnyClass, whitelist: NormalizedWhitelist) -> AnyObject? {
        guard let metaClass = object_getClass(cls) else { return nil }
        let allocRawIMP = class_getMethodImplementation(metaClass, Self.allocSelector)
        let initRawIMP = class_getMethodImplementation(cls, Self.configInitSelector)
        guard let allocRawIMP, let initRawIMP else { return nil }

        let allocFn = unsafeBitCast(allocRawIMP, to: AllocIMP.self)
        let initFn = unsafeBitCast(initRawIMP, to: ConfigInitIMP.self)

        // Strict NSArray<NSNumber> (0...8) and NSArray<NSString>.
        let nsSystemItems = whitelist.systemItemRawValues.map { NSNumber(value: $0) } as NSArray
        let nsBundleIDs = whitelist.bundleIdentifiers.map { $0 as NSString } as NSArray

        let allocated = allocFn(cls, Self.allocSelector)
        return initFn(allocated, Self.configInitSelector, nsSystemItems, nsBundleIDs)?.takeRetainedValue()
    }

    private func makeAssertion(using cls: AnyClass) -> AnyObject? {
        guard let metaClass = object_getClass(cls) else { return nil }
        let allocRawIMP = class_getMethodImplementation(metaClass, Self.allocSelector)
        let initRawIMP = class_getMethodImplementation(cls, Self.initSelector)
        guard let allocRawIMP, let initRawIMP else { return nil }

        let allocFn = unsafeBitCast(allocRawIMP, to: AllocIMP.self)
        let initFn = unsafeBitCast(initRawIMP, to: DefaultInitIMP.self)

        let allocated = allocFn(cls, Self.allocSelector)
        return initFn(allocated, Self.initSelector)?.takeRetainedValue()
    }

    private static func invokeActivate(
        on assertion: AnyObject,
        configuration: AnyObject,
        completionHandler: @escaping @convention(block) (NSError?) -> Void
    ) {
        guard let cls: AnyClass = object_getClass(assertion),
              let imp = class_getMethodImplementation(cls, activateSelector) else {
            completionHandler(
                NSError(
                    domain: "com.local.BarClearer.MenuBarBridge",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "activateWithConfiguration:completionHandler: 不可用"]
                )
            )
            return
        }
        let fn = unsafeBitCast(imp, to: ActivateIMP.self)
        fn(assertion, activateSelector, configuration, completionHandler)
    }

    private static func invokeInvalidate(on assertion: AnyObject) {
        guard let cls: AnyClass = object_getClass(assertion),
              let imp = class_getMethodImplementation(cls, invalidateSelector) else {
            return
        }
        let fn = unsafeBitCast(imp, to: InvalidateIMP.self)
        fn(assertion, invalidateSelector)
    }
}

public enum BridgeError: LocalizedError, Sendable {
    case unavailable(String)
    case allocationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unavailable(let reason): reason
        case .allocationFailed(let reason): reason
        }
    }
}
