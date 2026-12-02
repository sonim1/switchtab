import AppKit
import ApplicationServices
import Foundation

public struct ActiveApplicationSnapshot: Equatable, Sendable {
    public let processIdentifier: Int
    public let localizedName: String?

    public init(processIdentifier: Int, localizedName: String? = nil) {
        self.processIdentifier = processIdentifier
        self.localizedName = localizedName
    }
}

public struct AccessibilityWindowSnapshot: Equatable, Sendable {
    public let windowIdentifier: Int
    public let ownerProcessIdentifier: Int
    public let ownerName: String
    public let title: String
    public let screenCaptureIdentifier: UInt32?
    public let isMinimized: Bool
    public let availability: WindowAvailability
    public let isFocused: Bool

    public init(
        windowIdentifier: Int,
        ownerProcessIdentifier: Int,
        ownerName: String,
        title: String,
        screenCaptureIdentifier: UInt32? = nil,
        isMinimized: Bool,
        availability: WindowAvailability,
        isFocused: Bool = false
    ) {
        self.windowIdentifier = windowIdentifier
        self.ownerProcessIdentifier = ownerProcessIdentifier
        self.ownerName = ownerName
        self.title = title
        self.screenCaptureIdentifier = screenCaptureIdentifier
        self.isMinimized = isMinimized
        self.availability = availability
        self.isFocused = isFocused
    }
}

public protocol ActiveApplicationProviding {
    func frontmostApplication() -> ActiveApplicationSnapshot?
}

public protocol AccessibilityWindowSnapshotProviding {
    func windowCount(ownerProcessIdentifier: Int) -> Int?

    func windows(
        ownerProcessIdentifier: Int,
        ownerName: String?,
        includeScreenCaptureIdentifiers: Bool
    ) -> [AccessibilityWindowSnapshot]?
}

public struct AccessibilityWindowInclusionCandidate: Equatable {
    public let originalIndex: Int
    public let role: String?
    public let subrole: String?
    public let windowNumber: UInt32?
    public let isMinimized: Bool

    public init(
        originalIndex: Int,
        role: String?,
        subrole: String?,
        windowNumber: UInt32? = nil,
        isMinimized: Bool = false
    ) {
        self.originalIndex = originalIndex
        self.role = role
        self.subrole = subrole
        self.windowNumber = windowNumber
        self.isMinimized = isMinimized
    }
}

public struct AccessibilityWindowInclusionMapping: Equatable {
    public let originalIndex: Int
    public let windowIdentifier: Int
    public let screenCaptureIdentifier: UInt32?

    public init(originalIndex: Int, windowIdentifier: Int, screenCaptureIdentifier: UInt32? = nil) {
        self.originalIndex = originalIndex
        self.windowIdentifier = windowIdentifier
        self.screenCaptureIdentifier = screenCaptureIdentifier
    }
}

public enum AccessibilityWindowInclusionPolicy {
    public static func shouldInclude(role: String?, subrole: String?, isMinimized: Bool = false) -> Bool {
        guard role == (kAXWindowRole as String) else { return false }

        // macOS can report a minimized standard window as AXDialog.
        return subrole == (kAXStandardWindowSubrole as String)
            || (subrole == (kAXDialogSubrole as String) && isMinimized)
    }

    public static func acceptedWindowMappings(
        ownerProcessIdentifier: Int,
        candidates: [AccessibilityWindowInclusionCandidate]
    ) -> [AccessibilityWindowInclusionMapping] {
        var mappings: [AccessibilityWindowInclusionMapping] = []
        mappings.reserveCapacity(candidates.count)

        for candidate in candidates where shouldInclude(
            role: candidate.role,
            subrole: candidate.subrole,
            isMinimized: candidate.isMinimized
        ) {
            // A negative fallback keeps an unresolved AX element distinct from any unsigned CGWindowID.
            if let windowNumber = candidate.windowNumber {
                mappings.append(AccessibilityWindowInclusionMapping(
                    originalIndex: candidate.originalIndex,
                    windowIdentifier: Int(windowNumber),
                    screenCaptureIdentifier: windowNumber
                ))
            } else {
                mappings.append(AccessibilityWindowInclusionMapping(
                    originalIndex: candidate.originalIndex,
                    windowIdentifier: -(ownerProcessIdentifier * 10_000 + mappings.count + 1),
                    screenCaptureIdentifier: nil
                ))
            }
        }

        return mappings
    }
}

public struct AccessibilityWindowProvider {
    private let activeApplicationProvider: any ActiveApplicationProviding
    private let windowSnapshotProvider: any AccessibilityWindowSnapshotProviding

    public init(
        activeApplicationProvider: any ActiveApplicationProviding = NSWorkspaceActiveApplicationProvider(),
        windowSnapshotProvider: any AccessibilityWindowSnapshotProviding = AXWindowSnapshotProvider()
    ) {
        self.activeApplicationProvider = activeApplicationProvider
        self.windowSnapshotProvider = windowSnapshotProvider
    }

    public func currentApplicationWindows(includeScreenCaptureIdentifiers: Bool = true) -> [WindowItem] {
        guard let activeApplication = activeApplicationProvider.frontmostApplication() else {
            return []
        }

        return windows(
            ownerProcessIdentifier: activeApplication.processIdentifier,
            ownerName: activeApplication.localizedName,
            includeScreenCaptureIdentifiers: includeScreenCaptureIdentifiers
        ) ?? []
    }

    /// Lists the windows of any running application, not only the frontmost
    /// one, so window switching can follow the application highlighted in the
    /// application overlay.
    public func applicationWindows(
        ownerProcessIdentifier: Int,
        ownerName: String?,
        includeScreenCaptureIdentifiers: Bool = true
    ) -> [WindowItem] {
        windows(
            ownerProcessIdentifier: ownerProcessIdentifier,
            ownerName: ownerName,
            includeScreenCaptureIdentifiers: includeScreenCaptureIdentifiers
        ) ?? []
    }

    public func applicationWindowCount(ownerProcessIdentifier: Int) -> Int? {
        windowSnapshotProvider.windowCount(ownerProcessIdentifier: ownerProcessIdentifier)
    }

    private func windows(
        ownerProcessIdentifier: Int,
        ownerName: String?,
        includeScreenCaptureIdentifiers: Bool
    ) -> [WindowItem]? {
        guard let snapshots = windowSnapshotProvider.windows(
            ownerProcessIdentifier: ownerProcessIdentifier,
            ownerName: ownerName,
            includeScreenCaptureIdentifiers: includeScreenCaptureIdentifiers
        ) else {
            return nil
        }
        guard !snapshots.isEmpty else {
            return []
        }

        var windows: [WindowItem] = []
        windows.reserveCapacity(snapshots.count)

        for snapshot in snapshots {
            guard let window = windowItem(
                for: snapshot,
                ownerProcessIdentifier: ownerProcessIdentifier
            ) else {
                continue
            }

            windows.append(window)
        }

        return windows
    }

    private func windowItem(
        for snapshot: AccessibilityWindowSnapshot,
        ownerProcessIdentifier: Int
    ) -> WindowItem? {
        guard snapshot.ownerProcessIdentifier == ownerProcessIdentifier,
              snapshot.availability != .closed else {
            return nil
        }

        return WindowItem(
            windowIdentifier: snapshot.windowIdentifier,
            ownerProcessIdentifier: snapshot.ownerProcessIdentifier,
            ownerName: snapshot.ownerName,
            title: snapshot.title,
            screenCaptureIdentifier: snapshot.screenCaptureIdentifier,
            isMinimized: snapshot.isMinimized,
            availability: snapshot.availability,
            isFocused: snapshot.isFocused
        )
    }
}

public final class NSWorkspaceActiveApplicationProvider: ActiveApplicationProviding {
    public init() {}

    public func frontmostApplication() -> ActiveApplicationSnapshot? {
        guard let application = NSWorkspace.shared.frontmostApplication else {
            return nil
        }

        return ActiveApplicationSnapshot(
            processIdentifier: Int(application.processIdentifier),
            localizedName: application.localizedName
        )
    }
}

public protocol AXWindowNumberResolving {
    func windowNumber(for element: AXUIElement) -> UInt32?
}

/// Resolves the CGWindowID backing an accessibility window element via the
/// private `_AXUIElementGetWindow` symbol. Not App Store safe; this app relies
/// on unsandboxed AX control and ships via direct distribution. Returns nil
/// when the symbol is unavailable so callers fall back to positional identity.
public final class PrivateAXWindowNumberResolver: AXWindowNumberResolving {
    private typealias GetWindowFunction = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError

    private static let getWindowFunction: GetWindowFunction? = {
        guard let handle = dlopen(nil, RTLD_NOW),
              let symbol = dlsym(handle, "_AXUIElementGetWindow") else {
            return nil
        }

        return unsafeBitCast(symbol, to: GetWindowFunction.self)
    }()

    public init() {}

    public func windowNumber(for element: AXUIElement) -> UInt32? {
        guard let getWindowFunction = Self.getWindowFunction else {
            return nil
        }

        var windowNumber: CGWindowID = 0
        guard getWindowFunction(element, &windowNumber) == .success,
              windowNumber != 0 else {
            return nil
        }

        return windowNumber
    }
}

struct AXWindowAttributeSnapshot: Equatable {
    let role: String?
    let subrole: String?
    let title: String?
    let isMinimized: Bool
}

protocol AXWindowAttributeReading: AnyObject {
    func windowElements(of applicationElement: AXUIElement) -> [AXUIElement]?
    func focusedWindowElement(of applicationElement: AXUIElement) -> AXUIElement?
    func batchedWindowAttributes(
        _ element: AXUIElement,
        includeDetails: Bool
    ) -> AXWindowAttributeSnapshot?
    func stringAttribute(_ element: AXUIElement, _ attribute: CFString) -> String?
    func boolAttribute(_ element: AXUIElement, _ attribute: CFString) -> Bool
}

private final class SystemAXWindowAttributeReader: AXWindowAttributeReading {
    func windowElements(of applicationElement: AXUIElement) -> [AXUIElement]? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            applicationElement,
            kAXWindowsAttribute as CFString,
            &value
        ) == .success else {
            return nil
        }
        return value as? [AXUIElement]
    }

    func focusedWindowElement(of applicationElement: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            applicationElement,
            kAXFocusedWindowAttribute as CFString,
            &value
        ) == .success,
            let focusedValue = value,
            CFGetTypeID(focusedValue) == AXUIElementGetTypeID() else {
            return nil
        }

        return unsafeDowncast(focusedValue as AnyObject, to: AXUIElement.self)
    }

    func batchedWindowAttributes(
        _ element: AXUIElement,
        includeDetails: Bool
    ) -> AXWindowAttributeSnapshot? {
        let attributes: [CFString] = includeDetails
            ? [
                kAXRoleAttribute as CFString,
                kAXSubroleAttribute as CFString,
                kAXTitleAttribute as CFString,
                kAXMinimizedAttribute as CFString
            ]
            : [
                kAXRoleAttribute as CFString,
                kAXSubroleAttribute as CFString
            ]

        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(
            element,
            attributes as CFArray,
            AXCopyMultipleAttributeOptions(rawValue: 0),
            &values
        ) == .success,
              let values,
              let values = values as? [Any],
              values.count == attributes.count,
              !values.contains(where: Self.isAXErrorPlaceholder) else {
            return nil
        }

        guard let role = values[0] as? String,
              let subrole = values[1] as? String else {
            return nil
        }

        guard includeDetails else {
            return AXWindowAttributeSnapshot(
                role: role,
                subrole: subrole,
                title: nil,
                isMinimized: false
            )
        }

        guard let title = values[2] as? String,
              let isMinimized = values[3] as? Bool else {
            return nil
        }

        return AXWindowAttributeSnapshot(
            role: role,
            subrole: subrole,
            title: title,
            isMinimized: isMinimized
        )
    }

    func stringAttribute(_ element: AXUIElement, _ attribute: CFString) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else {
            return nil
        }
        return value as? String
    }

    func boolAttribute(_ element: AXUIElement, _ attribute: CFString) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else {
            return false
        }
        return (value as? Bool) ?? false
    }

    private static func isAXErrorPlaceholder(_ value: Any) -> Bool {
        let value = value as CFTypeRef
        guard CFGetTypeID(value) == AXValueGetTypeID() else {
            return false
        }

        let axValue = unsafeDowncast(value as AnyObject, to: AXValue.self)
        return AXValueGetType(axValue) == AXValueType(rawValue: kAXValueAXErrorType)
    }
}

public final class AXWindowSnapshotProvider: AccessibilityWindowSnapshotProviding {
    private let windowNumberResolver: any AXWindowNumberResolving
    private let attributeReader: any AXWindowAttributeReading

    public convenience init(windowNumberResolver: any AXWindowNumberResolving = PrivateAXWindowNumberResolver()) {
        self.init(windowNumberResolver: windowNumberResolver, attributeReader: SystemAXWindowAttributeReader())
    }

    init(
        windowNumberResolver: any AXWindowNumberResolving,
        attributeReader: any AXWindowAttributeReading
    ) {
        self.windowNumberResolver = windowNumberResolver
        self.attributeReader = attributeReader
    }

    public func windowCount(ownerProcessIdentifier: Int) -> Int? {
        let appElement = AXUIElementCreateApplication(pid_t(ownerProcessIdentifier))
        guard let windowElements = attributeReader.windowElements(of: appElement) else {
            return nil
        }

        var count = 0
        for windowElement in windowElements {
            let attributes = windowAttributes(windowElement, includeDetails: false)
            let isMinimized = attributes.role == (kAXWindowRole as String)
                && attributes.subrole == (kAXDialogSubrole as String)
                && attributeReader.boolAttribute(windowElement, kAXMinimizedAttribute as CFString)
            if AccessibilityWindowInclusionPolicy.shouldInclude(
                role: attributes.role,
                subrole: attributes.subrole,
                isMinimized: isMinimized
            ) {
                count += 1
            }
        }
        return count
    }

    public func windows(
        ownerProcessIdentifier: Int,
        ownerName: String?,
        includeScreenCaptureIdentifiers: Bool
    ) -> [AccessibilityWindowSnapshot]? {
        AXWindowElementRegistry.shared.replace(
            ownerProcessIdentifier: ownerProcessIdentifier,
            with: [:]
        )
        let appElement = AXUIElementCreateApplication(pid_t(ownerProcessIdentifier))
        guard let windowElements = attributeReader.windowElements(of: appElement) else {
            AXWindowElementRegistry.shared.removeAll(ownerProcessIdentifier: ownerProcessIdentifier)
            return nil
        }

        guard !windowElements.isEmpty else {
            AXWindowElementRegistry.shared.removeAll(ownerProcessIdentifier: ownerProcessIdentifier)
            return []
        }

        let resolvedOwnerName = ownerName
            ?? NSRunningApplication(processIdentifier: pid_t(ownerProcessIdentifier))?.localizedName
            ?? "Application \(ownerProcessIdentifier)"

        var snapshots: [AccessibilityWindowSnapshot] = []
        var activeWindowElements: [Int: AXUIElement] = [:]
        snapshots.reserveCapacity(windowElements.count)
        activeWindowElements.reserveCapacity(windowElements.count)

        let attributes = windowElements.map { windowAttributes($0, includeDetails: true) }
        let candidates = windowElements.indices.map { index in
            AccessibilityWindowInclusionCandidate(
                originalIndex: index,
                role: attributes[index].role,
                subrole: attributes[index].subrole,
                windowNumber: windowNumberResolver.windowNumber(for: windowElements[index]),
                isMinimized: attributes[index].isMinimized
            )
        }
        let mappings = AccessibilityWindowInclusionPolicy.acceptedWindowMappings(
            ownerProcessIdentifier: ownerProcessIdentifier,
            candidates: candidates
        )
        let focusedWindowElement = attributeReader.focusedWindowElement(of: appElement)

        for mapping in mappings {
            let windowElement = windowElements[mapping.originalIndex]
            let windowIdentifier = mapping.windowIdentifier
            let windowAttributes = attributes[mapping.originalIndex]
            activeWindowElements[windowIdentifier] = windowElement
            snapshots.append(
                AccessibilityWindowSnapshot(
                    windowIdentifier: windowIdentifier,
                    ownerProcessIdentifier: ownerProcessIdentifier,
                    ownerName: resolvedOwnerName,
                    title: windowAttributes.title ?? "",
                    screenCaptureIdentifier: includeScreenCaptureIdentifiers ? mapping.screenCaptureIdentifier : nil,
                    isMinimized: windowAttributes.isMinimized,
                    availability: windowAttributes.isMinimized ? .minimized : .available,
                    isFocused: focusedWindowElement.map { CFEqual($0, windowElement) } ?? false
                )
            )
        }

        AXWindowElementRegistry.shared.replace(
            ownerProcessIdentifier: ownerProcessIdentifier,
            with: activeWindowElements
        )
        return snapshots
    }

    private func windowAttributes(
        _ element: AXUIElement,
        includeDetails: Bool
    ) -> AXWindowAttributeSnapshot {
        if let attributes = attributeReader.batchedWindowAttributes(
            element,
            includeDetails: includeDetails
        ) {
            return attributes
        }

        return AXWindowAttributeSnapshot(
            role: attributeReader.stringAttribute(element, kAXRoleAttribute as CFString),
            subrole: attributeReader.stringAttribute(element, kAXSubroleAttribute as CFString),
            title: includeDetails
                ? attributeReader.stringAttribute(element, kAXTitleAttribute as CFString)
                : nil,
            isMinimized: includeDetails
                ? attributeReader.boolAttribute(element, kAXMinimizedAttribute as CFString)
                : false
        )
    }

}

final class AXWindowElementRegistry: @unchecked Sendable {
    static let shared = AXWindowElementRegistry()

    private let lock = NSLock()
    private var elementsByOwnerProcessIdentifier: [Int: [Int: AXUIElement]] = [:]

    func replace(
        ownerProcessIdentifier: Int,
        with activeElements: [Int: AXUIElement]
    ) {
        lock.lock()
        defer { lock.unlock() }
        elementsByOwnerProcessIdentifier = [ownerProcessIdentifier: activeElements]
    }

    func element(
        ownerProcessIdentifier: Int,
        windowIdentifier: Int
    ) -> AXUIElement? {
        lock.lock()
        defer { lock.unlock() }
        return elementsByOwnerProcessIdentifier[ownerProcessIdentifier]?[windowIdentifier]
    }

    func removeAll(ownerProcessIdentifier: Int) {
        lock.lock()
        defer { lock.unlock() }
        elementsByOwnerProcessIdentifier.removeValue(forKey: ownerProcessIdentifier)
    }
}
