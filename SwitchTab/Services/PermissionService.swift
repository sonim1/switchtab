import ApplicationServices
import CoreGraphics

public struct PermissionService: Sendable {
    public init() {}

    public func currentState() -> PermissionState {
        currentState(accessibility: currentAccessibilityState())
    }

    public func currentState(accessibility: PermissionGrantState) -> PermissionState {
        PermissionState(
            accessibility: accessibility,
            screenRecording: currentScreenRecordingState()
        )
    }

    public func currentAccessibilityState() -> PermissionGrantState {
        AXIsProcessTrusted() ? .granted : .missing
    }

    public func currentScreenRecordingState() -> PermissionGrantState {
        CGPreflightScreenCaptureAccess() ? .granted : .missing
    }
}
