import SwiftUI

struct SwitchingGuideView: View {
    @ObservedObject var model: SwitchingPracticeModel
    let onBeginPractice: () -> Void
    let onSkip: () -> Void

    var body: some View {
        SettingsSection(
            title: "Practice switching windows",
            subtitle: "Starting practice hides Settings and takes you back to your previous app."
        ) {
            VStack(alignment: .leading, spacing: 12) {
                shortcutRow("Current App Windows", shortcut: model.windowShortcut)
                shortcutRow("Application Switching", shortcut: model.applicationShortcut)

                Divider()

                if let windows = model.windowShortcut {
                    Text("Hold **\(modifierNames(windows))** and press **\(keyName(windows))** to cycle through windows. Release to switch. Add Shift to go back or press Esc to cancel.")
                        .fixedSize(horizontal: false, vertical: true)

                    if let applications = model.applicationShortcut {
                        Text("In the app switcher, keep holding **\(modifierNames(applications))**. Press **\(keyName(windows))** to see the selected app’s windows, then **\(keyName(applications))** to return to the app list and advance one app.")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if model.windowShortcut?.modifiers == ["command"] || model.applicationShortcut?.modifiers == ["command"] {
                    Text("While holding **Command**, press **1–9** to highlight an item by position or **0** for the tenth. Release Command to switch.")
                        .fixedSize(horizontal: false, vertical: true)
                }

                if model.permissionState.blocksFocusChanges {
                    Text("Allow Accessibility in Permissions before practicing.")
                } else if model.windowShortcut == nil {
                    Text("Set up Current App Windows in Shortcuts before practicing.")
                }

                HStack {
                    Button(model.hasCompletedPractice ? "Practice Again" : "Start Practice", action: onBeginPractice)
                        .buttonStyle(.borderedProminent)
                        .disabled(!model.canBegin)
                    if !model.hasDismissedGuide {
                        Button("Skip for Now", action: onSkip)
                    }
                }

                Text(statusText)
                    .font(.callout)
                    .foregroundStyle(model.state == .completed ? .primary : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("switching-practice-status")
            }
            .padding(.vertical, 10)
            .accessibilityElement(children: .contain)
        }
    }

    private func modifierNames(_ shortcut: ShortcutSetting) -> String {
        shortcut.modifiers.map { $0.capitalized }.joined(separator: " + ")
    }

    private func keyName(_ shortcut: ShortcutSetting) -> String {
        shortcut.keyEquivalent == "`" ? "Backtick (`)" : shortcut.keyEquivalent
    }

    private func shortcutRow(_ title: String, shortcut: ShortcutSetting?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.callout.weight(.medium))
            Spacer(minLength: 12)
            Text(shortcut?.displayText ?? "Not registered")
                .font(.system(.callout, design: .monospaced).weight(.semibold))
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }

    private var statusText: String {
        switch model.state {
        case .ready:
            "A confirmation appears when the window you chose comes to the front."
        case .waitingForSwitch:
            "Waiting for a window switch."
        case .verifying:
            "Checking which window is in front…"
        case .completed:
            "Practice complete. You switched to the selected window."
        case .cancelled:
            "Practice cancelled. You can try again."
        case .failed(let reason):
            switch reason {
            case .accessibilityRequired:
                "Accessibility is unavailable. Allow it in Permissions and try again."
            case .shortcutUnavailable:
                "The window shortcut is unavailable or changed. Check Shortcuts and try again."
            case .applicationUnavailable:
                "Open another app with a window, then return here and start practice."
            case .noWindows:
                "The active app has no switchable windows. Try another app."
            case .focusNotConfirmed:
                "SwitchTab couldn’t confirm the switch. Try again."
            }
        }
    }
}
