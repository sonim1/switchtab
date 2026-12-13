import AppKit
import SwiftUI

public struct ShortcutSettingsView: View {
    private static let appDidBecomeActivePublisher = NotificationCenter.default.publisher(
        for: NSApplication.didBecomeActiveNotification
    )

    @StateObject private var viewModel: ShortcutSettingsViewModel
    @StateObject private var applicationSettingsViewModel: ApplicationSettingsViewModel
    @ObservedObject private var practiceModel: SwitchingPracticeModel
    @StateObject private var recordingCoordinator: ShortcutRecordingCoordinator
    private let onBeginPractice: () -> Void
    @State private var selectedPanel = SettingsPanel.general
    @State private var hasAppeared = false

    @MainActor
    public init(
        viewModel: ShortcutSettingsViewModel = ShortcutSettingsViewModel(),
        applicationSettingsViewModel: ApplicationSettingsViewModel? = nil,
        practiceModel: SwitchingPracticeModel? = nil,
        recordingCoordinator: ShortcutRecordingCoordinator? = nil,
        onBeginPractice: @escaping () -> Void = {},
        showsGuide: Bool = false
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        _applicationSettingsViewModel = StateObject(
            wrappedValue: applicationSettingsViewModel ?? ApplicationSettingsViewModel()
        )
        _practiceModel = ObservedObject(wrappedValue: practiceModel ?? SwitchingPracticeModel())
        _recordingCoordinator = StateObject(wrappedValue: recordingCoordinator ?? ShortcutRecordingCoordinator())
        self.onBeginPractice = onBeginPractice
        _selectedPanel = State(initialValue: showsGuide ? .practice : .general)
    }

    public var body: some View {
        VStack(spacing: 0) {
            SettingsHeader(permissionState: viewModel.permissionState)

            Picker("Settings section", selection: $selectedPanel) {
                ForEach(SettingsPanel.allCases) { panel in
                    Label(panel.title, systemImage: panel.symbolName)
                        .tag(panel)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .padding(.horizontal, 24)
            .padding(.bottom, 14)

            Divider()
                .opacity(0.55)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    selectedPanelView

                    if let errorMessage = applicationSettingsViewModel.errorMessage {
                        Label(errorMessage, systemImage: "xmark.octagon.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.red)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .frame(width: 620, height: 500)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear(perform: refreshPermissionStateAfterFirstAppear)
        .onReceive(Self.appDidBecomeActivePublisher) { _ in
            viewModel.refreshPermissionState()
        }
        .onReceive(NotificationCenter.default.publisher(for: .showSwitchingGuide)) { _ in
            selectedPanel = .practice
        }
    }

    @ViewBuilder
    private var selectedPanelView: some View {
        switch selectedPanel {
        case .general:
            GeneralSettingsPanel(viewModel: applicationSettingsViewModel)
        case .shortcut:
            ShortcutSettingsPanel(viewModel: viewModel, recordingCoordinator: recordingCoordinator)
        case .permissions:
            PermissionsSettingsPanel(viewModel: viewModel)
        case .practice:
            SwitchingGuideView(model: practiceModel, onBeginPractice: onBeginPractice) {
                practiceModel.skipGuide()
                selectedPanel = .general
            }
        }
    }

    private func refreshPermissionStateAfterFirstAppear() {
        guard hasAppeared else {
            hasAppeared = true
            return
        }

        viewModel.refreshPermissionState()
    }
}

private enum SettingsPanel: String, CaseIterable, Identifiable {
    case general
    case shortcut
    case permissions
    case practice

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general:
            "General"
        case .shortcut:
            "Shortcuts"
        case .permissions:
            "Permissions"
        case .practice:
            "Practice"
        }
    }

    var symbolName: String {
        switch self {
        case .general:
            "switch.2"
        case .shortcut:
            "keyboard"
        case .permissions:
            "lock.shield"
        case .practice:
            "keyboard.badge.ellipsis"
        }
    }
}

private struct SettingsHeader: View {
    let permissionState: PermissionState

    var body: some View {
        let summary = SettingsPermissionSummary(permissionState: permissionState)
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)

            Text("SwitchTab")
                .font(.title2.weight(.semibold))
                .accessibilityHeading(.h1)

            Spacer(minLength: 20)

            if summary.showsStatusPill {
                HStack(spacing: 8) {
                    Image(systemName: summary.symbolName)
                        .foregroundStyle(permissionState.blocksFocusChanges ? Color.orange : Color.secondary)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(summary.title)
                            .font(.callout.weight(.medium))
                        Text(summary.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .accessibilityElement(children: .contain)
    }
}

private struct GeneralSettingsPanel: View {
    @ObservedObject var viewModel: ApplicationSettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsSection(title: "General") {
                SettingsRow(
                    symbolName: "power",
                    title: "Start at login"
                ) {
                    Toggle(
                        "Start at login",
                        isOn: Binding(
                            get: { viewModel.startsAtLogin },
                            set: { viewModel.setStartsAtLogin($0) }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }

                SettingsDivider()

                SettingsRow(
                    symbolName: "menubar.rectangle",
                    title: "Show in menu bar"
                ) {
                    Toggle(
                        "Show in menu bar",
                        isOn: Binding(
                            get: { viewModel.menuBarIconVisible },
                            set: { viewModel.setMenuBarIconVisible($0) }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }

                SettingsDivider()

                SettingsRow(
                    symbolName: "arrow.up.left.and.arrow.down.right",
                    title: "Overlay size"
                ) {
                    HStack(spacing: 10) {
                        Slider(
                            value: Binding(
                                get: { viewModel.overlaySizeScale.value },
                                set: { viewModel.setOverlaySizeScale(OverlaySizeScale($0)) }
                            ),
                            in: OverlaySizeScale.minimum...OverlaySizeScale.maximum,
                            step: OverlaySizeScale.step
                        )
                        .labelsHidden()
                        .frame(width: 180)
                        .accessibilityLabel(Text("Overlay size"))
                        .accessibilityValue(Text(viewModel.overlaySizeScale.percentageText))

                        Text(viewModel.overlaySizeScale.percentageText)
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .trailing)
                    }
                }
            }

            if viewModel.updateCheckingAvailable {
                SettingsSection(title: "Updates") {
                    SettingsRow(
                        symbolName: "info.circle",
                        title: "Version \(viewModel.currentVersionDisplay)"
                    ) {
                        Button("Check for Updates…") {
                            viewModel.checkForUpdates()
                        }
                    }

                    SettingsDivider()

                    SettingsRow(
                        symbolName: "arrow.triangle.2.circlepath",
                        title: "Automatically check for updates"
                    ) {
                        Toggle(
                            "Automatically check for updates",
                            isOn: Binding(
                                get: { viewModel.automaticallyChecksForUpdates },
                                set: { viewModel.setAutomaticallyChecksForUpdates($0) }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
                }
            }
        }
    }
}

private struct ShortcutSettingsPanel: View {
    @ObservedObject var viewModel: ShortcutSettingsViewModel
    @ObservedObject var recordingCoordinator: ShortcutRecordingCoordinator

    var body: some View {
        SettingsSection(
            title: "Shortcuts",
            subtitle: "Click a shortcut, then press the new keys. Press Esc to cancel."
        ) {
            ForEach(SwitcherMode.allCases, id: \.rawValue) { mode in
                ShortcutRecorderRow(
                    configuration: viewModel.configuration(for: mode),
                    errorMessage: viewModel.errorMessage(for: mode),
                    registrationMessage: viewModel.registrationMessage(for: mode),
                    recordingCoordinator: recordingCoordinator,
                    onEnabledChanged: { enabled in
                        viewModel.setEnabled(enabled, for: mode)
                    },
                    onRecord: { capture in
                        _ = viewModel.record(capture: capture, for: mode)
                    },
                    onReset: {
                        _ = viewModel.resetToDefault(for: mode)
                    }
                )

                if mode != .applicationSwitching {
                    SettingsDivider()
                }
            }
        }
    }
}

private struct PermissionsSettingsPanel: View {
    @ObservedObject var viewModel: ShortcutSettingsViewModel
    @State private var permissionRecoveryTask: Task<Void, Never>?

    var body: some View {
        SettingsSection(
            title: "Permissions",
            subtitle: "Switching requires Accessibility. Allow Screen Recording only if you want window previews."
        ) {
            PermissionStatusView(items: viewModel.permissionState.permissionStatusItems) { destination in
                permissionRecoveryTask?.cancel()
                permissionRecoveryTask = Task { @MainActor in
                    _ = try? await PermissionRecoveryCoordinator().recover(destination)
                }
            }
        }
        .onDisappear {
            permissionRecoveryTask?.cancel()
            permissionRecoveryTask = nil
        }
    }
}

struct SettingsSection<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .accessibilityHeading(.h2)

                if let subtitle {
                    Text(subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(spacing: 0) {
                content
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5)
            )
        }
        .accessibilityElement(children: .contain)
    }
}

private struct SettingsRow<Control: View>: View {
    let symbolName: String
    let title: String
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbolName)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)

            Text(title)
                .font(.body)

            Spacer(minLength: 16)

            control
        }
        .frame(minHeight: 44)
    }
}

private struct SettingsDivider: View {
    var body: some View {
        Divider()
            .padding(.leading, 40)
            .opacity(0.55)
    }
}

struct ShortcutSettingsRowLayout: Equatable, Sendable {
    static let standard = ShortcutSettingsRowLayout(
        keycapWidth: 184,
        keycapHorizontalPadding: 8,
        titleMinWidth: 126,
        titleSpacerMinLength: 8,
        statusWidth: 54,
        toggleWidth: 54,
        resetWidth: 20,
        rowContentWidth: 544,
        rowIconWidth: 28,
        rowHorizontalSpacing: 10,
        rightControlClusterSpacing: 6,
        minimumScaleFactor: 0.55,
        keycapLineLimit: 1,
        titleLineLimit: 1,
        rightControlClusterIsFixed: true
    )

    let keycapWidth: CGFloat
    let keycapHorizontalPadding: CGFloat
    let titleMinWidth: CGFloat
    let titleSpacerMinLength: CGFloat
    let statusWidth: CGFloat
    let toggleWidth: CGFloat
    let resetWidth: CGFloat
    let rowContentWidth: CGFloat
    let rowIconWidth: CGFloat
    let rowHorizontalSpacing: CGFloat
    let rightControlClusterSpacing: CGFloat
    let minimumScaleFactor: CGFloat
    let keycapLineLimit: Int
    let titleLineLimit: Int
    let rightControlClusterIsFixed: Bool

    var availableTitleWidth: CGFloat {
        rowContentWidth
            - rowIconWidth
            - (3 * rowHorizontalSpacing)
            - titleSpacerMinLength
            - statusWidth
            - toggleWidth
            - keycapWidth
            - resetWidth
            - (3 * rightControlClusterSpacing)
    }
}

struct ShortcutSettingsRowPresentation: Equatable, Sendable {
    let layout: ShortcutSettingsRowLayout
    let title: String
    let statusText: String
    let toggleAccessibilityLabel: String
    let shortcutAccessibilityLabel: String
    let resetAccessibilityLabel: String
    let resetAccessibilityHint: String

    init(mode: SwitcherMode, isEnabled: Bool) {
        let title: String
        switch mode {
        case .currentAppWindowSwitching:
            title = "Current App Windows"
        case .applicationSwitching:
            title = "Application Switching"
        }

        self.layout = .standard
        self.title = title
        self.statusText = isEnabled ? "Enabled" : "Disabled"
        self.toggleAccessibilityLabel = "Enable \(title)"
        self.shortcutAccessibilityLabel = "\(title) shortcut"
        self.resetAccessibilityLabel = "Restore \(title) default shortcut"
        self.resetAccessibilityHint = "Restore \(title) default shortcut."
    }

    func helperText(isRecording: Bool) -> String? {
        isRecording ? "Press shortcut now" : nil
    }
}

@MainActor
public final class ShortcutRecordingCoordinator: ObservableObject {
    @Published public private(set) var activeMode: SwitcherMode?

    private var stopActiveRecording: (() -> Void)?

    public init() {}

    public func begin(mode: SwitcherMode, onStop: @escaping () -> Void) {
        cancel()
        activeMode = mode
        stopActiveRecording = onStop
    }

    public func end(mode: SwitcherMode) {
        guard activeMode == mode else {
            return
        }

        stopActiveRecording = nil
        activeMode = nil
    }

    public func cancel() {
        let stopRecording = stopActiveRecording
        stopActiveRecording = nil
        activeMode = nil
        stopRecording?()
    }
}

private struct ShortcutRecorderRow: View {
    let configuration: SwitcherShortcutConfiguration
    let errorMessage: String?
    let registrationMessage: String?
    @ObservedObject var recordingCoordinator: ShortcutRecordingCoordinator
    let onEnabledChanged: (Bool) -> Void
    let onRecord: (ShortcutCapture) -> Void
    let onReset: () -> Void

    @State private var isRecording = false
    @State private var keyMonitor: Any?

    init(
        configuration: SwitcherShortcutConfiguration,
        errorMessage: String?,
        registrationMessage: String?,
        recordingCoordinator: ShortcutRecordingCoordinator,
        onEnabledChanged: @escaping (Bool) -> Void,
        onRecord: @escaping (ShortcutCapture) -> Void,
        onReset: @escaping () -> Void
    ) {
        self.configuration = configuration
        self.errorMessage = errorMessage
        self.registrationMessage = registrationMessage
        self.recordingCoordinator = recordingCoordinator
        self.onEnabledChanged = onEnabledChanged
        self.onRecord = onRecord
        self.onReset = onReset
    }

    var body: some View {
        let setting = configuration.shortcut
        let displayedShortcutText: String? = isRecording ? nil : setting.displayText
        let presentation = ShortcutSettingsRowPresentation(
            mode: configuration.mode,
            isEnabled: configuration.isEnabled
        )
        let layout = presentation.layout
        let isDefault = setting == SwitcherShortcutConfiguration.defaultValue(for: configuration.mode).shortcut

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: layout.rowHorizontalSpacing) {
                Image(systemName: configuration.mode == .currentAppWindowSwitching ? "macwindow.on.rectangle" : "square.grid.2x2")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: layout.rowIconWidth, height: layout.rowIconWidth)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(presentation.title)
                        .font(.body.weight(.medium))
                        .lineLimit(layout.titleLineLimit)
                    if let helperText = presentation.helperText(isRecording: isRecording) {
                        Text(helperText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(layout.titleLineLimit)
                            .truncationMode(.tail)
                    }
                }
                .frame(minWidth: layout.titleMinWidth, alignment: .leading)
                .layoutPriority(1)

                Spacer(minLength: layout.titleSpacerMinLength)

                HStack(spacing: layout.rightControlClusterSpacing) {
                    Text(presentation.statusText)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(configuration.isEnabled ? .primary : .secondary)
                        .frame(width: layout.statusWidth, alignment: .trailing)
                        .accessibilityLabel(Text("\(presentation.title) status"))
                        .accessibilityValue(Text(presentation.statusText))

                    Toggle(
                        presentation.toggleAccessibilityLabel,
                        isOn: Binding(
                            get: { configuration.isEnabled },
                            set: { newValue in
                                onEnabledChanged(newValue)
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .frame(width: layout.toggleWidth)

                    Button {
                        beginRecording()
                    } label: {
                        Text(displayedShortcutText ?? "Recording…")
                            .font(.system(.body, design: .monospaced).weight(.semibold))
                            .lineLimit(layout.keycapLineLimit)
                            .minimumScaleFactor(layout.minimumScaleFactor)
                            .padding(.horizontal, layout.keycapHorizontalPadding)
                            .padding(.vertical, 7)
                            .frame(width: layout.keycapWidth)
                            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(isRecording ? Color.accentColor : Color(nsColor: .separatorColor))
                            )
                    }
                    .disabled(isRecording)
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(presentation.shortcutAccessibilityLabel))
                    .accessibilityValue(Text(displayedShortcutText ?? "Recording"))
                    .accessibilityHint(Text("Click, then press the shortcut keys to save."))

                    Button {
                        onReset()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .frame(width: layout.resetWidth)
                    .disabled(isRecording || isDefault)
                    .buttonStyle(.borderless)
                    .help("Restore the default shortcut")
                    .accessibilityLabel(Text(presentation.resetAccessibilityLabel))
                    .accessibilityHint(Text(presentation.resetAccessibilityHint))
                }
                .fixedSize(horizontal: layout.rightControlClusterIsFixed, vertical: false)
            }
            .frame(minHeight: 44)
            .frame(maxWidth: layout.rowContentWidth, alignment: .leading)

            if let message = errorMessage ?? registrationMessage {
                Label {
                    Text(message)
                        .foregroundStyle(.primary)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                        .accessibilityHidden(true)
                }
                .font(.caption)
            }
        }
        .onDisappear {
            finishRecording()
        }
    }

    private func beginRecording() {
        guard !isRecording else {
            return
        }

        recordingCoordinator.begin(mode: configuration.mode) {
            finishRecording()
        }
        isRecording = true
        installKeyMonitor()
        NotificationCenter.default.post(name: .shortcutRecordingDidBegin, object: nil)
    }

    private func finishRecording() {
        let wasRecording = isRecording
        isRecording = false
        removeKeyMonitor()
        recordingCoordinator.end(mode: configuration.mode)

        guard wasRecording else {
            return
        }

        NotificationCenter.default.post(name: .shortcutRecordingDidEnd, object: nil)
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                finishRecording()
                return nil
            }

            guard let capture = ShortcutCapture(event: event) else {
                return nil
            }

            onRecord(capture)
            finishRecording()
            return nil
        }
    }

    private func removeKeyMonitor() {
        guard let keyMonitor else {
            return
        }
        NSEvent.removeMonitor(keyMonitor)
        self.keyMonitor = nil
    }
}

private extension ShortcutCapture {
    init?(event: NSEvent) {
        let key = ShortcutKeyCodeResolver.keyEquivalent(for: event.keyCode)
            ?? event.charactersIgnoringModifiers

        guard let key,
              !key.isEmpty else {
            return nil
        }

        self.init(keyEquivalent: key, modifiers: event.shortcutModifierNames, keyCode: event.keyCode)
    }
}

private extension NSEvent {
    var shortcutModifierNames: [String] {
        ShortcutModifierResolver.modifierNames(from: modifierFlags)
    }
}
