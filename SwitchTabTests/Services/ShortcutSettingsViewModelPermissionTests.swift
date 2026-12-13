import Combine
import Foundation
import SwitchTab
import XCTest

enum ShortcutSettingsViewModelPermissionTests {
    static func run() throws {
        try testViewModelRefreshesPermissionState()
        try testViewModelDoesNotPublishUnchangedPermissionState()
        try testPermissionSummaryReportsReadyWhenAllPermissionsGranted()
        try testPermissionSummarySeparatesRequiredAndOptionalAccess()
        try testPermissionSummaryOnlyShowsStatusPillWhenActionIsNeeded()
    }

    static func testViewModelRefreshesPermissionState() throws {
        var state = PermissionState(accessibility: .missing, screenRecording: .granted)
        let viewModel = ShortcutSettingsViewModel(
            store: ShortcutSettingsStore(userDefaults: makeDefaults()),
            permissionStateProvider: { state }
        )

        try expectEqual(viewModel.permissionState, state)

        state = PermissionState(accessibility: .granted, screenRecording: .missing)
        viewModel.refreshPermissionState()

        try expectEqual(viewModel.permissionState, state)
    }

    static func testViewModelDoesNotPublishUnchangedPermissionState() throws {
        let state = PermissionState(accessibility: .granted, screenRecording: .granted)
        let viewModel = ShortcutSettingsViewModel(
            store: ShortcutSettingsStore(userDefaults: makeDefaults()),
            permissionStateProvider: { state }
        )
        var publishCount = 0
        let cancellable = viewModel.objectWillChange.sink {
            publishCount += 1
        }
        defer {
            cancellable.cancel()
        }

        viewModel.refreshPermissionState()

        try expectEqual(viewModel.permissionState, state)
        try expectEqual(publishCount, 0)
    }

    static func testPermissionSummaryReportsReadyWhenAllPermissionsGranted() throws {
        let summary = SettingsPermissionSummary(
            permissionState: PermissionState(accessibility: .granted, screenRecording: .granted)
        )

        try expectEqual(summary.title, "Ready")
        try expectEqual(summary.detail, "Focus and previews enabled.")
        try expectEqual(summary.symbolName, "checkmark.circle.fill")
        try expectEqual(summary.isReady, true)
    }

    static func testPermissionSummarySeparatesRequiredAndOptionalAccess() throws {
        let summary = SettingsPermissionSummary(
            permissionState: PermissionState(accessibility: .missing, screenRecording: .missing)
        )

        try expectEqual(summary.title, "Accessibility required")
        try expectEqual(summary.detail, "Screen Recording is optional for previews.")
        try expectEqual(summary.symbolName, "exclamationmark.triangle.fill")
        try expectEqual(summary.isReady, false)
    }

    static func testPermissionSummaryOnlyShowsStatusPillWhenActionIsNeeded() throws {
        let ready = SettingsPermissionSummary(
            permissionState: PermissionState(accessibility: .granted, screenRecording: .granted)
        )
        let missingPreview = SettingsPermissionSummary(
            permissionState: PermissionState(accessibility: .granted, screenRecording: .missing)
        )

        try expectEqual(ready.showsStatusPill, false)
        try expectEqual(missingPreview.showsStatusPill, true)
    }

    private static func makeDefaults() -> UserDefaults {
        let suiteName = "SwitchTabTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }
}

final class OptionalPreviewPermissionSummaryTests: XCTestCase {
    func testMissingPreviewsStillCommunicatesWindowSwitchingAvailability() {
        let state = PermissionState(accessibility: .granted, screenRecording: .missing)
        let summary = SettingsPermissionSummary(permissionState: state)

        XCTAssertFalse(state.blocksFocusChanges)
        XCTAssertTrue(state.blocksWindowPreviews)
        XCTAssertEqual(summary.title, "Previews off")
        XCTAssertEqual(summary.detail, "Window switching is available.")
        XCTAssertEqual(summary.symbolName, "info.circle")
        XCTAssertTrue(summary.showsStatusPill)
    }
}
