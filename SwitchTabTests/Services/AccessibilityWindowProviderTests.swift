import ApplicationServices
import XCTest
@testable import SwitchTab

enum AccessibilityWindowProviderTests {
    static func run() throws {
        try testProviderReturnsOnlyActiveApplicationWindows()
        try testProviderPassesActiveApplicationNameToWindowSnapshots()
        try testProviderCanSkipScreenCaptureIdentifiersForCurrentApplication()
        try testCurrentApplicationWindowsMapsUnavailableSnapshotQueryToEmpty()
        try testApplicationWindowCountDelegatesToCountPrimitive()
        try testApplicationWindowCountReturnsNilWhenSnapshotQueryIsUnavailable()
        try testApplicationWindowCountReturnsZeroWhenSnapshotQuerySucceedsWithoutWindows()
        try testWindowInclusionPolicyKeepsStandardWindows()
        try testWindowInclusionPolicyDropsChromeFindPanel()
        try testWindowInclusionPolicyMapsOnlyAcceptedWindows()
        try testWindowInclusionPolicyUsesResolvedWindowNumberAsStableIdentifier()
        try testWindowInclusionPolicyFallsBackToIndexIdentifierWithoutWindowNumber()
        try testProviderCarriesFocusedWindowFlagThrough()
        try testAXSnapshotProviderReadsAndMarksTheFocusedWindow()
        try testAXWindowCountReadsOnlyWindowsRolesAndSubroles()
        try testAXSnapshotProviderUsesBatchedWindowAttributes()
        try testAXSnapshotProviderFallsBackWhenBatchIsUnavailable()
        try testAXWindowCountUsesRoleSubroleBatch()
        try testAXSnapshotProviderReplacesRegistryOwner()
        try testApplicationWindowCountDoesNotMutateRegistryForSuccessFailureOrEmpty()
        try testRegistryReplacementDropsPreviousOwner()
    }

    static func testProviderReturnsOnlyActiveApplicationWindows() throws {
        let provider = AccessibilityWindowProvider(
            activeApplicationProvider: FakeActiveApplicationProvider(
                activeApplication: ActiveApplicationSnapshot(
                    processIdentifier: 42
                )
            ),
            windowSnapshotProvider: FakeWindowSnapshotProvider(
                snapshots: [
                    AccessibilityWindowSnapshot(
                        windowIdentifier: 1,
                        ownerProcessIdentifier: 42,
                        ownerName: "Notes",
                        title: "Work",
                        isMinimized: false,
                        availability: .available
                    ),
                    AccessibilityWindowSnapshot(
                        windowIdentifier: 2,
                        ownerProcessIdentifier: 7,
                        ownerName: "Safari",
                        title: "Docs",
                        isMinimized: false,
                        availability: .available
                    )
                ]
            )
        )

        let windows = provider.currentApplicationWindows()

        try expectEqual(windows.map(\.switcherListItem.subtitle), ["Notes"])
        try expectEqual(windows.map(\.switcherListItem.title), ["Work"])
    }

    static func testProviderPassesActiveApplicationNameToWindowSnapshots() throws {
        let snapshotProvider = RecordingWindowSnapshotProvider()
        let provider = AccessibilityWindowProvider(
            activeApplicationProvider: FakeActiveApplicationProvider(
                activeApplication: ActiveApplicationSnapshot(
                    processIdentifier: 42,
                    localizedName: "Notes"
                )
            ),
            windowSnapshotProvider: snapshotProvider
        )

        _ = provider.currentApplicationWindows()

        try expectEqual(snapshotProvider.requestedOwnerName, "Notes")
    }

    static func testProviderCanSkipScreenCaptureIdentifiersForCurrentApplication() throws {
        let snapshotProvider = RecordingWindowSnapshotProvider()
        let provider = AccessibilityWindowProvider(
            activeApplicationProvider: FakeActiveApplicationProvider(
                activeApplication: ActiveApplicationSnapshot(
                    processIdentifier: 42,
                    localizedName: "Notes"
                )
            ),
            windowSnapshotProvider: snapshotProvider
        )

        _ = provider.currentApplicationWindows(includeScreenCaptureIdentifiers: false)

        try expectEqual(snapshotProvider.requestedIncludeScreenCaptureIdentifiers, false)
    }

    static func testCurrentApplicationWindowsMapsUnavailableSnapshotQueryToEmpty() throws {
        let provider = AccessibilityWindowProvider(
            activeApplicationProvider: FakeActiveApplicationProvider(
                activeApplication: ActiveApplicationSnapshot(processIdentifier: 42)
            ),
            windowSnapshotProvider: FakeWindowSnapshotProvider(snapshots: nil)
        )

        try expectEqual(provider.currentApplicationWindows(), [])
    }

    static func testApplicationWindowCountDelegatesToCountPrimitive() throws {
        let snapshotProvider = RecordingWindowSnapshotProvider(windowCount: 3)
        let provider = AccessibilityWindowProvider(
            activeApplicationProvider: FakeActiveApplicationProvider(activeApplication: nil),
            windowSnapshotProvider: snapshotProvider
        )

        let count = provider.applicationWindowCount(ownerProcessIdentifier: 84)

        try expectEqual(count, 3)
        try expectEqual(snapshotProvider.requestedCountOwnerProcessIdentifier, 84)
        try expectEqual(snapshotProvider.windowsRequestCount, 0)
    }

    static func testApplicationWindowCountReturnsNilWhenSnapshotQueryIsUnavailable() throws {
        let provider = AccessibilityWindowProvider(
            activeApplicationProvider: FakeActiveApplicationProvider(activeApplication: nil),
            windowSnapshotProvider: FakeWindowSnapshotProvider(
                snapshots: [],
                windowCount: nil
            )
        )

        let count = provider.applicationWindowCount(ownerProcessIdentifier: 84)

        try expectTrue(count == nil)
    }

    static func testApplicationWindowCountReturnsZeroWhenSnapshotQuerySucceedsWithoutWindows() throws {
        let provider = AccessibilityWindowProvider(
            activeApplicationProvider: FakeActiveApplicationProvider(activeApplication: nil),
            windowSnapshotProvider: FakeWindowSnapshotProvider(
                snapshots: nil,
                windowCount: 0
            )
        )

        let count = provider.applicationWindowCount(ownerProcessIdentifier: 84)

        try expectEqual(count, 0)
    }

    static func testWindowInclusionPolicyKeepsStandardWindows() throws {
        try expectTrue(AccessibilityWindowInclusionPolicy.shouldInclude(
            role: "AXWindow",
            subrole: "AXStandardWindow"
        ))
    }

    static func testWindowInclusionPolicyDropsChromeFindPanel() throws {
        try expectFalse(AccessibilityWindowInclusionPolicy.shouldInclude(
            role: "AXWindow",
            subrole: "AXUnknown"
        ))
    }

    static func testWindowInclusionPolicyMapsOnlyAcceptedWindows() throws {
        let mappings = AccessibilityWindowInclusionPolicy.acceptedWindowMappings(
            ownerProcessIdentifier: 42,
            candidates: [
                .init(originalIndex: 0, role: "AXWindow", subrole: "AXUnknown"),
                .init(originalIndex: 1, role: "AXWindow", subrole: "AXStandardWindow")
            ]
        )

        try expectEqual(mappings.map(\.originalIndex), [1])
        try expectEqual(mappings.map(\.windowIdentifier), [-420_001])
    }

    static func testWindowInclusionPolicyUsesResolvedWindowNumberAsStableIdentifier() throws {
        let mappings = AccessibilityWindowInclusionPolicy.acceptedWindowMappings(
            ownerProcessIdentifier: 42,
            candidates: [
                .init(originalIndex: 0, role: "AXWindow", subrole: "AXStandardWindow", windowNumber: 555),
                .init(originalIndex: 1, role: "AXWindow", subrole: "AXStandardWindow", windowNumber: 777)
            ]
        )

        try expectEqual(mappings.map(\.windowIdentifier), [555, 777])
        try expectEqual(mappings.map(\.screenCaptureIdentifier), [UInt32(555), UInt32(777)])
    }

    static func testWindowInclusionPolicyFallsBackToIndexIdentifierWithoutWindowNumber() throws {
        let mappings = AccessibilityWindowInclusionPolicy.acceptedWindowMappings(
            ownerProcessIdentifier: 42,
            candidates: [
                .init(originalIndex: 0, role: "AXWindow", subrole: "AXStandardWindow", windowNumber: 555),
                .init(originalIndex: 1, role: "AXWindow", subrole: "AXStandardWindow", windowNumber: nil)
            ]
        )

        try expectEqual(mappings.map(\.windowIdentifier), [555, -420_002])
        try expectEqual(mappings.map(\.screenCaptureIdentifier), [UInt32(555), nil])
    }

    static func testProviderCarriesFocusedWindowFlagThrough() throws {
        let provider = AccessibilityWindowProvider(
            activeApplicationProvider: FakeActiveApplicationProvider(
                activeApplication: ActiveApplicationSnapshot(processIdentifier: 42)
            ),
            windowSnapshotProvider: FakeWindowSnapshotProvider(
                snapshots: [
                    AccessibilityWindowSnapshot(
                        windowIdentifier: 1,
                        ownerProcessIdentifier: 42,
                        ownerName: "Notes",
                        title: "Work",
                        isMinimized: false,
                        availability: .available
                    ),
                    AccessibilityWindowSnapshot(
                        windowIdentifier: 2,
                        ownerProcessIdentifier: 42,
                        ownerName: "Notes",
                        title: "Personal",
                        isMinimized: false,
                        availability: .available,
                        isFocused: true
                    )
                ]
            )
        )

        let windows = provider.currentApplicationWindows()

        try expectEqual(windows.map(\.isFocused), [false, true])
        try expectEqual(
            SwitcherWindowOrderPolicy.pinningFocusedWindowFirst(windows) { $0.isFocused }
                .map(\.switcherListItem.title),
            ["Personal", "Work"]
        )
    }

    static func testAXSnapshotProviderReadsAndMarksTheFocusedWindow() throws {
        let firstWindow = AXUIElementCreateApplication(101)
        let secondWindow = AXUIElementCreateApplication(102)
        let attributes = RecordingAXWindowAttributeReader(
            windowElements: [firstWindow, secondWindow],
            focusedWindowElement: secondWindow
        )
        let provider = AXWindowSnapshotProvider(
            windowNumberResolver: FixedAXWindowNumberResolver(
                elements: [firstWindow, secondWindow],
                identifiers: [11, 22]
            ),
            attributeReader: attributes
        )
        let snapshots = provider.windows(
            ownerProcessIdentifier: 42,
            ownerName: "Notes",
            includeScreenCaptureIdentifiers: false
        )

        try expectEqual(attributes.focusedWindowReadCount, 1)
        try expectEqual(snapshots?.map(\.windowIdentifier), [11, 22])
        try expectEqual(snapshots?.map(\.isFocused), [false, true])
    }

    static func testAXWindowCountReadsOnlyWindowsRolesAndSubroles() throws {
        let standardWindow = AXUIElementCreateApplication(111)
        let panelWindow = AXUIElementCreateApplication(112)
        let buttonElement = AXUIElementCreateApplication(113)
        let attributes = CountOnlyAXWindowAttributeReader(
            windowElements: [standardWindow, panelWindow, buttonElement],
            roles: [
                kAXWindowRole as String,
                kAXWindowRole as String,
                kAXButtonRole as String
            ],
            subroles: [
                kAXStandardWindowSubrole as String,
                "AXUnknown",
                kAXStandardWindowSubrole as String
            ]
        )
        let resolver = RecordingAXWindowNumberResolver()
        let provider = AXWindowSnapshotProvider(
            windowNumberResolver: resolver,
            attributeReader: attributes
        )

        let count = provider.windowCount(ownerProcessIdentifier: 42)

        try expectEqual(count, 1)
        try expectEqual(attributes.windowElementsReadCount, 1)
        try expectEqual(attributes.roleReadCount, 3)
        try expectEqual(attributes.subroleReadCount, 3)
        try expectEqual(attributes.focusedWindowReadCount, 0)
        try expectEqual(attributes.titleReadCount, 0)
        try expectEqual(attributes.boolReadCount, 0)
        try expectEqual(resolver.callCount, 0)
    }

    static func testAXSnapshotProviderUsesBatchedWindowAttributes() throws {
        let firstWindow = AXUIElementCreateApplication(501)
        let secondWindow = AXUIElementCreateApplication(502)
        let attributes = BatchedAXWindowAttributeReader(
            windowElements: [firstWindow, secondWindow],
            individualAttributes: [
                .init(role: kAXWindowRole as String, subrole: kAXStandardWindowSubrole as String, title: "First", isMinimized: false),
                .init(role: kAXWindowRole as String, subrole: kAXStandardWindowSubrole as String, title: "Second", isMinimized: true)
            ],
            batchedResults: [
                .init(role: kAXWindowRole as String, subrole: kAXStandardWindowSubrole as String, title: "First", isMinimized: false),
                .init(role: kAXWindowRole as String, subrole: kAXStandardWindowSubrole as String, title: "Second", isMinimized: true)
            ]
        )
        let provider = AXWindowSnapshotProvider(
            windowNumberResolver: FixedAXWindowNumberResolver(
                elements: [firstWindow, secondWindow],
                identifiers: [50_001, 50_002]
            ),
            attributeReader: attributes
        )

        let snapshots = provider.windows(
            ownerProcessIdentifier: 50,
            ownerName: "Notes",
            includeScreenCaptureIdentifiers: false
        )

        try expectEqual(attributes.batchedReadCount, 2)
        try expectEqual(attributes.batchedIncludeDetails, [true, true])
        try expectEqual(attributes.roleReadCount, 0)
        try expectEqual(attributes.subroleReadCount, 0)
        try expectEqual(attributes.titleReadCount, 0)
        try expectEqual(attributes.boolReadCount, 0)
        try expectEqual(snapshots?.map(\.title), ["First", "Second"])
        try expectEqual(snapshots?.map(\.isMinimized), [false, true])
    }

    static func testAXSnapshotProviderFallsBackWhenBatchIsUnavailable() throws {
        let firstWindow = AXUIElementCreateApplication(511)
        let secondWindow = AXUIElementCreateApplication(512)
        let individualAttributes = [
            AXWindowAttributeSnapshot(
                role: kAXWindowRole as String,
                subrole: kAXStandardWindowSubrole as String,
                title: "First",
                isMinimized: false
            ),
            AXWindowAttributeSnapshot(
                role: kAXWindowRole as String,
                subrole: kAXStandardWindowSubrole as String,
                title: "Second",
                isMinimized: true
            )
        ]
        let batchedReader = BatchedAXWindowAttributeReader(
            windowElements: [firstWindow, secondWindow],
            individualAttributes: individualAttributes,
            batchedResults: individualAttributes
        )
        let fallbackReader = BatchedAXWindowAttributeReader(
            windowElements: [firstWindow, secondWindow],
            individualAttributes: individualAttributes,
            batchedResults: [nil, nil]
        )
        let resolver = FixedAXWindowNumberResolver(
            elements: [firstWindow, secondWindow],
            identifiers: [51_001, 51_002]
        )
        let batchedProvider = AXWindowSnapshotProvider(
            windowNumberResolver: resolver,
            attributeReader: batchedReader
        )
        let fallbackProvider = AXWindowSnapshotProvider(
            windowNumberResolver: resolver,
            attributeReader: fallbackReader
        )

        let batchedSnapshots = batchedProvider.windows(
            ownerProcessIdentifier: 51,
            ownerName: "Notes",
            includeScreenCaptureIdentifiers: false
        )
        let fallbackSnapshots = fallbackProvider.windows(
            ownerProcessIdentifier: 51,
            ownerName: "Notes",
            includeScreenCaptureIdentifiers: false
        )

        try expectEqual(fallbackSnapshots, batchedSnapshots)
        try expectEqual(fallbackReader.batchedReadCount, 2)
        try expectEqual(fallbackReader.batchedIncludeDetails, [true, true])
        try expectEqual(fallbackReader.roleReadCount, 2)
        try expectEqual(fallbackReader.subroleReadCount, 2)
        try expectEqual(fallbackReader.titleReadCount, 2)
        try expectEqual(fallbackReader.boolReadCount, 2)
    }

    static func testAXWindowCountUsesRoleSubroleBatch() throws {
        let standardWindow = AXUIElementCreateApplication(521)
        let panelWindow = AXUIElementCreateApplication(522)
        let buttonElement = AXUIElementCreateApplication(523)
        let attributes = BatchedAXWindowAttributeReader(
            windowElements: [standardWindow, panelWindow, buttonElement],
            individualAttributes: [
                .init(role: kAXWindowRole as String, subrole: kAXStandardWindowSubrole as String, title: "Standard", isMinimized: false),
                .init(role: kAXWindowRole as String, subrole: "AXUnknown", title: "Panel", isMinimized: false),
                .init(role: kAXButtonRole as String, subrole: kAXStandardWindowSubrole as String, title: "Button", isMinimized: false)
            ],
            batchedResults: [
                .init(role: kAXWindowRole as String, subrole: kAXStandardWindowSubrole as String, title: nil, isMinimized: false),
                .init(role: kAXWindowRole as String, subrole: "AXUnknown", title: nil, isMinimized: false),
                .init(role: kAXButtonRole as String, subrole: kAXStandardWindowSubrole as String, title: nil, isMinimized: false)
            ]
        )
        let resolver = RecordingAXWindowNumberResolver()
        let provider = AXWindowSnapshotProvider(
            windowNumberResolver: resolver,
            attributeReader: attributes
        )

        let count = provider.windowCount(ownerProcessIdentifier: 52)

        try expectEqual(count, 1)
        try expectEqual(attributes.batchedReadCount, 3)
        try expectEqual(attributes.batchedIncludeDetails, [false, false, false])
        try expectEqual(attributes.roleReadCount, 0)
        try expectEqual(attributes.subroleReadCount, 0)
        try expectEqual(attributes.titleReadCount, 0)
        try expectEqual(attributes.boolReadCount, 0)
        try expectEqual(attributes.focusedWindowReadCount, 0)
        try expectEqual(resolver.callCount, 0)
    }

    static func testAXSnapshotProviderReplacesRegistryOwner() throws {
        let firstProcessWindow = AXUIElementCreateApplication(201)
        let secondProcessOldWindow = AXUIElementCreateApplication(202)
        let secondProcessNewWindow = AXUIElementCreateApplication(203)
        let firstProcessIdentifier = 91
        let secondProcessIdentifier = 92
        let registry = AXWindowElementRegistry.shared
        registry.removeAll(ownerProcessIdentifier: firstProcessIdentifier)
        registry.removeAll(ownerProcessIdentifier: secondProcessIdentifier)
        defer {
            registry.removeAll(ownerProcessIdentifier: firstProcessIdentifier)
            registry.removeAll(ownerProcessIdentifier: secondProcessIdentifier)
        }
        let attributes = SequencedAXWindowAttributeReader(windowElementResults: [
            [firstProcessWindow],
            [secondProcessOldWindow],
            [secondProcessNewWindow],
            nil,
            [secondProcessNewWindow],
            []
        ])
        let provider = AXWindowSnapshotProvider(
            windowNumberResolver: FixedAXWindowNumberResolver(
                elements: [firstProcessWindow, secondProcessOldWindow, secondProcessNewWindow],
                identifiers: [9_101, 9_202, 9_203]
            ),
            attributeReader: attributes
        )

        _ = provider.windows(
            ownerProcessIdentifier: firstProcessIdentifier,
            ownerName: "First",
            includeScreenCaptureIdentifiers: false
        )
        _ = provider.windows(
            ownerProcessIdentifier: secondProcessIdentifier,
            ownerName: "Second",
            includeScreenCaptureIdentifiers: false
        )
        try expectTrue(registry.element(
            ownerProcessIdentifier: firstProcessIdentifier,
            windowIdentifier: 9_101
        ) == nil)
        try expectTrue(registry.element(
            ownerProcessIdentifier: secondProcessIdentifier,
            windowIdentifier: 9_202
        ).map { CFEqual($0, secondProcessOldWindow) } ?? false)

        _ = provider.windows(
            ownerProcessIdentifier: secondProcessIdentifier,
            ownerName: "Second",
            includeScreenCaptureIdentifiers: false
        )
        try expectTrue(registry.element(
            ownerProcessIdentifier: firstProcessIdentifier,
            windowIdentifier: 9_101
        ) == nil)
        try expectTrue(registry.element(
            ownerProcessIdentifier: secondProcessIdentifier,
            windowIdentifier: 9_202
        ) == nil)
        try expectTrue(registry.element(
            ownerProcessIdentifier: secondProcessIdentifier,
            windowIdentifier: 9_203
        ).map { CFEqual($0, secondProcessNewWindow) } ?? false)

        let unavailable = provider.windows(
            ownerProcessIdentifier: secondProcessIdentifier,
            ownerName: "Second",
            includeScreenCaptureIdentifiers: false
        )
        try expectTrue(unavailable == nil)
        try expectTrue(registry.element(
            ownerProcessIdentifier: firstProcessIdentifier,
            windowIdentifier: 9_101
        ) == nil)
        try expectTrue(registry.element(
            ownerProcessIdentifier: secondProcessIdentifier,
            windowIdentifier: 9_203
        ) == nil)

        _ = provider.windows(
            ownerProcessIdentifier: secondProcessIdentifier,
            ownerName: "Second",
            includeScreenCaptureIdentifiers: false
        )
        let empty = provider.windows(
            ownerProcessIdentifier: secondProcessIdentifier,
            ownerName: "Second",
            includeScreenCaptureIdentifiers: false
        )
        try expectEqual(empty?.count, 0)
        try expectTrue(registry.element(
            ownerProcessIdentifier: firstProcessIdentifier,
            windowIdentifier: 9_101
        ) == nil)
        try expectTrue(registry.element(
            ownerProcessIdentifier: secondProcessIdentifier,
            windowIdentifier: 9_203
        ) == nil)
    }

    static func testApplicationWindowCountDoesNotMutateRegistryForSuccessFailureOrEmpty() throws {
        let registeredWindow = AXUIElementCreateApplication(301)
        let summaryWindow = AXUIElementCreateApplication(302)
        let firstProcessIdentifier = 93
        let registeredWindowIdentifier = 9_301
        let summaryWindowIdentifier = 9_302
        let registry = AXWindowElementRegistry.shared
        registry.removeAll(ownerProcessIdentifier: firstProcessIdentifier)
        defer {
            registry.removeAll(ownerProcessIdentifier: firstProcessIdentifier)
        }
        registry.replace(
            ownerProcessIdentifier: firstProcessIdentifier,
            with: [registeredWindowIdentifier: registeredWindow]
        )
        let attributes = SequencedAXWindowAttributeReader(windowElementResults: [
            [summaryWindow],
            nil,
            []
        ])
        let snapshotProvider = AXWindowSnapshotProvider(
            windowNumberResolver: FixedAXWindowNumberResolver(
                elements: [summaryWindow],
                identifiers: [UInt32(summaryWindowIdentifier)]
            ),
            attributeReader: attributes
        )
        let provider = AccessibilityWindowProvider(
            activeApplicationProvider: FakeActiveApplicationProvider(activeApplication: nil),
            windowSnapshotProvider: snapshotProvider
        )

        let availableCount = provider.applicationWindowCount(
            ownerProcessIdentifier: firstProcessIdentifier
        )
        let unavailableCount = provider.applicationWindowCount(
            ownerProcessIdentifier: firstProcessIdentifier
        )
        let emptyCount = provider.applicationWindowCount(
            ownerProcessIdentifier: firstProcessIdentifier
        )

        try expectEqual(availableCount, 1)
        try expectTrue(unavailableCount == nil)
        try expectEqual(emptyCount, 0)
        try expectEqual(attributes.windowElementsReadCount, 3)
        try expectTrue(
            registry.element(
                ownerProcessIdentifier: firstProcessIdentifier,
                windowIdentifier: registeredWindowIdentifier
            ).map { CFEqual($0, registeredWindow) } ?? false
        )
        try expectTrue(registry.element(
            ownerProcessIdentifier: firstProcessIdentifier,
            windowIdentifier: summaryWindowIdentifier
        ) == nil)
    }

    static func testRegistryReplacementDropsPreviousOwner() throws {
        let firstProcessWindow = AXUIElementCreateApplication(401)
        let secondProcessWindow = AXUIElementCreateApplication(402)
        let firstProcessIdentifier = 94
        let secondProcessIdentifier = 95
        let sharedWindowIdentifier = 9_401
        let registry = AXWindowElementRegistry.shared
        registry.removeAll(ownerProcessIdentifier: firstProcessIdentifier)
        registry.removeAll(ownerProcessIdentifier: secondProcessIdentifier)
        defer {
            registry.removeAll(ownerProcessIdentifier: firstProcessIdentifier)
            registry.removeAll(ownerProcessIdentifier: secondProcessIdentifier)
        }

        registry.replace(
            ownerProcessIdentifier: firstProcessIdentifier,
            with: [sharedWindowIdentifier: firstProcessWindow]
        )
        registry.replace(
            ownerProcessIdentifier: secondProcessIdentifier,
            with: [sharedWindowIdentifier: secondProcessWindow]
        )

        try expectTrue(
            registry.element(
                ownerProcessIdentifier: firstProcessIdentifier,
                windowIdentifier: sharedWindowIdentifier
            ) == nil
        )
        try expectTrue(
            registry.element(
                ownerProcessIdentifier: secondProcessIdentifier,
                windowIdentifier: sharedWindowIdentifier
            )
                .map { CFEqual($0, secondProcessWindow) } ?? false
        )

        registry.removeAll(ownerProcessIdentifier: firstProcessIdentifier)
        try expectTrue(registry.element(
            ownerProcessIdentifier: firstProcessIdentifier,
            windowIdentifier: sharedWindowIdentifier
        ) == nil)
        try expectTrue(
            registry.element(
                ownerProcessIdentifier: secondProcessIdentifier,
                windowIdentifier: sharedWindowIdentifier
            ).map { CFEqual($0, secondProcessWindow) } ?? false
        )
    }
}

final class WindowPreviewMatchingTests: XCTestCase {
    func testUnresolvedWindowsRemainSwitchableWithoutBeingAssignedAnotherPreview() throws {
        let owner = 23_000
        let attributes: [AXWindowAttributeSnapshot] = [
            .init(role: "AXWindow", subrole: "AXStandardWindow", title: "Document", isMinimized: false),
            .init(role: "AXWindow", subrole: "AXStandardWindow", title: "Document", isMinimized: true),
            .init(role: "AXWindow", subrole: "AXUnknown", title: "Document", isMinimized: false),
            .init(role: "AXWindow", subrole: "AXStandardWindow", title: "Document", isMinimized: false)
        ]
        let elements = attributes.indices.map { AXUIElementCreateApplication(pid_t(owner + $0)) }
        defer { AXWindowElementRegistry.shared.removeAll(ownerProcessIdentifier: owner) }
        let provider = AXWindowSnapshotProvider(
            windowNumberResolver: FixedAXWindowNumberResolver(
                elements: [elements[0], elements[2]], identifiers: [230_000_002, 103]
            ),
            attributeReader: BatchedAXWindowAttributeReader(
                windowElements: elements, individualAttributes: attributes, batchedResults: attributes
            )
        )
        let snapshots = try XCTUnwrap(provider.windows(
            ownerProcessIdentifier: owner, ownerName: "Fixture", includeScreenCaptureIdentifiers: true
        ))
        XCTAssertEqual(snapshots.map(\.screenCaptureIdentifier), [230_000_002, nil, nil])
        XCTAssertEqual(Set(snapshots.map(\.windowIdentifier)).count, snapshots.count)
        XCTAssertTrue(AXWindowElementRegistry.shared.element(
            ownerProcessIdentifier: owner,
            windowIdentifier: snapshots[2].windowIdentifier
        ).map { CFEqual($0, elements[3]) } ?? false)
    }
}

final class MinimizedWindowDiscoveryTests: XCTestCase {
    func testSnapshotsIncludeMinimizedDialogWindowsWithStableIdentity() {
        let attributes = windowAttributes
        let elements = attributes.indices.map { AXUIElementCreateApplication(pid_t(21_000 + $0)) }
        let identifiers = attributes.indices.map { UInt32(21_000 + $0) }
        defer { AXWindowElementRegistry.shared.removeAll(ownerProcessIdentifier: 21_000) }

        for supportsBatch in [true, false] {
            let reader = BatchedAXWindowAttributeReader(
                windowElements: elements,
                individualAttributes: attributes,
                batchedResults: attributes.map { supportsBatch ? $0 : nil }
            )
            let provider = AXWindowSnapshotProvider(
                windowNumberResolver: FixedAXWindowNumberResolver(elements: elements, identifiers: identifiers),
                attributeReader: reader
            )

            let snapshots = provider.windows(
                ownerProcessIdentifier: 21_000,
                ownerName: "Notes",
                includeScreenCaptureIdentifiers: false
            )

            XCTAssertEqual(snapshots?.map(\.windowIdentifier), [21_000, 21_001], "batch: \(supportsBatch)")
            XCTAssertEqual(snapshots?.map(\.title), ["Standard", "Minimized"], "batch: \(supportsBatch)")
            XCTAssertEqual(snapshots?.map(\.isMinimized), [false, true], "batch: \(supportsBatch)")
            XCTAssertTrue(AXWindowElementRegistry.shared.element(
                ownerProcessIdentifier: 21_000,
                windowIdentifier: 21_001
            ).map { CFEqual($0, elements[1]) } ?? false, "batch: \(supportsBatch)")
        }
    }

    func testCountsIncludeMinimizedDialogWindowsWithoutReadingDetails() {
        let attributes = windowAttributes
        let elements = attributes.indices.map { AXUIElementCreateApplication(pid_t(22_000 + $0)) }

        for supportsBatch in [true, false] {
            let reader = BatchedAXWindowAttributeReader(
                windowElements: elements,
                individualAttributes: attributes,
                batchedResults: attributes.map {
                    supportsBatch
                        ? .init(role: $0.role, subrole: $0.subrole, title: nil, isMinimized: false)
                        : nil
                }
            )
            let resolver = RecordingAXWindowNumberResolver()
            let provider = AXWindowSnapshotProvider(windowNumberResolver: resolver, attributeReader: reader)

            XCTAssertEqual(provider.windowCount(ownerProcessIdentifier: 22_000), 2, "batch: \(supportsBatch)")
            XCTAssertEqual(reader.titleReadCount, 0)
            XCTAssertEqual(reader.focusedWindowReadCount, 0)
            XCTAssertEqual(resolver.callCount, 0)
        }
    }

    private var windowAttributes: [AXWindowAttributeSnapshot] {
        [
            .init(role: "AXWindow", subrole: "AXStandardWindow", title: "Standard", isMinimized: false),
            .init(role: "AXWindow", subrole: "AXDialog", title: "Minimized", isMinimized: true),
            .init(role: "AXWindow", subrole: "AXDialog", title: "Dialog", isMinimized: false),
            .init(role: "AXWindow", subrole: "AXUnknown", title: "Panel", isMinimized: true),
            .init(role: "AXWindow", subrole: "AXSheet", title: "Sheet", isMinimized: true),
            .init(role: "AXButton", subrole: "AXDialog", title: "Button", isMinimized: true),
            .init(role: "AXWindow", subrole: nil, title: "Unknown", isMinimized: true)
        ]
    }
}

private final class SequencedAXWindowAttributeReader: AXWindowAttributeReading {
    let windowElementResults: [[AXUIElement]?]
    private var nextResultIndex = 0
    private(set) var windowElementsReadCount = 0

    init(windowElementResults: [[AXUIElement]?]) {
        self.windowElementResults = windowElementResults
    }

    func windowElements(of _: AXUIElement) -> [AXUIElement]? {
        defer { nextResultIndex += 1 }
        windowElementsReadCount += 1
        return windowElementResults[nextResultIndex]
    }

    func focusedWindowElement(of _: AXUIElement) -> AXUIElement? {
        nil
    }

    func batchedWindowAttributes(
        _: AXUIElement,
        includeDetails _: Bool
    ) -> AXWindowAttributeSnapshot? {
        nil
    }

    func stringAttribute(_: AXUIElement, _ attribute: CFString) -> String? {
        let attributeName = attribute as String
        if attributeName == kAXRoleAttribute as String {
            return kAXWindowRole as String
        }
        if attributeName == kAXSubroleAttribute as String {
            return kAXStandardWindowSubrole as String
        }
        if attributeName == kAXTitleAttribute as String {
            return "Window"
        }
        return nil
    }

    func boolAttribute(_: AXUIElement, _: CFString) -> Bool {
        false
    }
}

private final class CountOnlyAXWindowAttributeReader: AXWindowAttributeReading {
    let windowElements: [AXUIElement]
    let roles: [String?]
    let subroles: [String?]
    private(set) var windowElementsReadCount = 0
    private(set) var focusedWindowReadCount = 0
    private(set) var roleReadCount = 0
    private(set) var subroleReadCount = 0
    private(set) var titleReadCount = 0
    private(set) var boolReadCount = 0

    init(windowElements: [AXUIElement], roles: [String?], subroles: [String?]) {
        self.windowElements = windowElements
        self.roles = roles
        self.subroles = subroles
    }

    func windowElements(of _: AXUIElement) -> [AXUIElement]? {
        windowElementsReadCount += 1
        return windowElements
    }

    func focusedWindowElement(of _: AXUIElement) -> AXUIElement? {
        focusedWindowReadCount += 1
        return nil
    }

    func batchedWindowAttributes(
        _: AXUIElement,
        includeDetails _: Bool
    ) -> AXWindowAttributeSnapshot? {
        nil
    }

    func stringAttribute(_ element: AXUIElement, _ attribute: CFString) -> String? {
        guard let index = windowElements.firstIndex(where: { CFEqual($0, element) }) else {
            return nil
        }

        let attributeName = attribute as String
        if attributeName == kAXRoleAttribute as String {
            roleReadCount += 1
            return roles[index]
        }
        if attributeName == kAXSubroleAttribute as String {
            subroleReadCount += 1
            return subroles[index]
        }
        if attributeName == kAXTitleAttribute as String {
            titleReadCount += 1
        }
        return nil
    }

    func boolAttribute(_: AXUIElement, _: CFString) -> Bool {
        boolReadCount += 1
        return false
    }
}

private final class RecordingAXWindowAttributeReader: AXWindowAttributeReading {
    let windowElements: [AXUIElement]
    let focusedWindowElement: AXUIElement?
    private(set) var focusedWindowReadCount = 0

    init(windowElements: [AXUIElement], focusedWindowElement: AXUIElement?) {
        self.windowElements = windowElements
        self.focusedWindowElement = focusedWindowElement
    }

    func windowElements(of _: AXUIElement) -> [AXUIElement]? {
        windowElements
    }

    func focusedWindowElement(of _: AXUIElement) -> AXUIElement? {
        focusedWindowReadCount += 1
        return focusedWindowElement
    }

    func batchedWindowAttributes(
        _: AXUIElement,
        includeDetails _: Bool
    ) -> AXWindowAttributeSnapshot? {
        nil
    }

    func stringAttribute(_ element: AXUIElement, _ attribute: CFString) -> String? {
        let attributeName = attribute as String
        if attributeName == kAXRoleAttribute as String {
            return kAXWindowRole as String
        }
        if attributeName == kAXSubroleAttribute as String {
            return kAXStandardWindowSubrole as String
        }
        if attributeName == kAXTitleAttribute as String {
            return CFEqual(element, windowElements[0]) ? "First" : "Second"
        }
        return nil
    }

    func boolAttribute(_: AXUIElement, _: CFString) -> Bool {
        false
    }
}

private final class BatchedAXWindowAttributeReader: AXWindowAttributeReading {
    let windowElements: [AXUIElement]
    let individualAttributes: [AXWindowAttributeSnapshot]
    let batchedResults: [AXWindowAttributeSnapshot?]
    private(set) var focusedWindowReadCount = 0
    private(set) var batchedReadCount = 0
    private(set) var batchedIncludeDetails: [Bool] = []
    private(set) var roleReadCount = 0
    private(set) var subroleReadCount = 0
    private(set) var titleReadCount = 0
    private(set) var boolReadCount = 0

    init(
        windowElements: [AXUIElement],
        individualAttributes: [AXWindowAttributeSnapshot],
        batchedResults: [AXWindowAttributeSnapshot?]
    ) {
        self.windowElements = windowElements
        self.individualAttributes = individualAttributes
        self.batchedResults = batchedResults
    }

    func windowElements(of _: AXUIElement) -> [AXUIElement]? {
        windowElements
    }

    func focusedWindowElement(of _: AXUIElement) -> AXUIElement? {
        focusedWindowReadCount += 1
        return nil
    }

    func batchedWindowAttributes(
        _ element: AXUIElement,
        includeDetails: Bool
    ) -> AXWindowAttributeSnapshot? {
        batchedReadCount += 1
        batchedIncludeDetails.append(includeDetails)
        guard let index = index(of: element) else {
            return nil
        }
        return batchedResults[index]
    }

    func stringAttribute(_ element: AXUIElement, _ attribute: CFString) -> String? {
        guard let index = index(of: element) else {
            return nil
        }

        let snapshot = individualAttributes[index]
        if CFEqual(attribute, kAXRoleAttribute as CFString) {
            roleReadCount += 1
            return snapshot.role
        }
        if CFEqual(attribute, kAXSubroleAttribute as CFString) {
            subroleReadCount += 1
            return snapshot.subrole
        }
        if CFEqual(attribute, kAXTitleAttribute as CFString) {
            titleReadCount += 1
            return snapshot.title
        }
        return nil
    }

    func boolAttribute(_ element: AXUIElement, _: CFString) -> Bool {
        boolReadCount += 1
        guard let index = index(of: element) else {
            return false
        }
        return individualAttributes[index].isMinimized
    }

    private func index(of element: AXUIElement) -> Int? {
        windowElements.firstIndex(where: { CFEqual($0, element) })
    }
}

private struct FixedAXWindowNumberResolver: AXWindowNumberResolving {
    let elements: [AXUIElement]
    let identifiers: [UInt32]

    func windowNumber(for element: AXUIElement) -> UInt32? {
        guard let index = elements.firstIndex(where: { CFEqual($0, element) }) else {
            return nil
        }
        return identifiers[index]
    }
}

private final class RecordingAXWindowNumberResolver: AXWindowNumberResolving {
    private(set) var callCount = 0

    func windowNumber(for _: AXUIElement) -> UInt32? {
        callCount += 1
        return nil
    }
}

struct FakeActiveApplicationProvider: ActiveApplicationProviding {
    let activeApplication: ActiveApplicationSnapshot?

    func frontmostApplication() -> ActiveApplicationSnapshot? {
        activeApplication
    }
}

struct FakeWindowSnapshotProvider: AccessibilityWindowSnapshotProviding {
    let snapshots: [AccessibilityWindowSnapshot]?
    let count: Int?

    init(snapshots: [AccessibilityWindowSnapshot]?, windowCount: Int? = 0) {
        self.snapshots = snapshots
        self.count = windowCount
    }

    func windows(
        ownerProcessIdentifier: Int,
        ownerName: String?,
        includeScreenCaptureIdentifiers: Bool
    ) -> [AccessibilityWindowSnapshot]? {
        snapshots
    }

    func windowCount(ownerProcessIdentifier: Int) -> Int? {
        count
    }
}

final class RecordingWindowSnapshotProvider: AccessibilityWindowSnapshotProviding {
    let snapshots: [AccessibilityWindowSnapshot]?
    let count: Int?
    private(set) var requestedOwnerProcessIdentifier: Int?
    private(set) var requestedOwnerName: String?
    private(set) var requestedIncludeScreenCaptureIdentifiers: Bool?
    private(set) var requestedCountOwnerProcessIdentifier: Int?
    private(set) var windowsRequestCount = 0

    init(snapshots: [AccessibilityWindowSnapshot]? = [], windowCount: Int? = 0) {
        self.snapshots = snapshots
        self.count = windowCount
    }

    func windows(
        ownerProcessIdentifier: Int,
        ownerName: String?,
        includeScreenCaptureIdentifiers: Bool
    ) -> [AccessibilityWindowSnapshot]? {
        windowsRequestCount += 1
        requestedOwnerProcessIdentifier = ownerProcessIdentifier
        requestedOwnerName = ownerName
        requestedIncludeScreenCaptureIdentifiers = includeScreenCaptureIdentifiers
        return snapshots
    }

    func windowCount(ownerProcessIdentifier: Int) -> Int? {
        requestedCountOwnerProcessIdentifier = ownerProcessIdentifier
        return count
    }
}
