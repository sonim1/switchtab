import SwiftUI

public struct PermissionStatusView: View {
    public let items: [PermissionStatusItem]
    public let onOpenSettings: @MainActor (PermissionSettingsDestination) -> Void

    public init(
        items: [PermissionStatusItem],
        onOpenSettings: @escaping @MainActor (PermissionSettingsDestination) -> Void = { _ in }
    ) {
        self.items = items
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items, id: \.permissionName) { item in
                if item.permissionName != items.first?.permissionName {
                    Divider()
                        .padding(.leading, 40)
                }

                HStack(spacing: 12) {
                    Image(systemName: item.settingsDestination == .accessibility ? "accessibility" : "rectangle.inset.filled")
                        .foregroundStyle(.secondary)
                        .font(.system(size: 16, weight: .medium))
                        .frame(width: 28, height: 28)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.permissionName)
                            .font(.body.weight(.medium))

                        if !item.isGranted {
                            Text(item.detailText)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .combine)

                    Spacer(minLength: 12)

                    if item.isGranted {
                        Label("Enabled", systemImage: "checkmark")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.secondary)
                    } else {
                        Button(item.recoveryActionTitle) {
                            onOpenSettings(item.settingsDestination)
                        }
                        .tint(item.settingsDestination == .accessibility ? Color.accentColor : nil)
                        .buttonStyle(.bordered)
                        .help(item.recoveryActionHelp)
                        .accessibilityLabel(Text(item.recoveryActionHelp))
                    }
                }
                .padding(.vertical, 12)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(item.permissionName))
            }
        }
    }
}
