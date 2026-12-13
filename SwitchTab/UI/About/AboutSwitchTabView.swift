import AppKit
import SwiftUI

public struct AboutSwitchTabView: View {
    public let content: AboutSwitchTabContent
    public let onContactSupport: () -> Void
    public let onAcknowledgments: () -> Void
    private let applicationIconImage: NSImage

    public init(
        content: AboutSwitchTabContent,
        applicationIconImage: NSImage = NSApplication.shared.applicationIconImage,
        onContactSupport: @escaping () -> Void,
        onAcknowledgments: @escaping () -> Void
    ) {
        self.content = content
        self.applicationIconImage = applicationIconImage
        self.onContactSupport = onContactSupport
        self.onAcknowledgments = onAcknowledgments
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                Image(nsImage: applicationIconImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 88, height: 88)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text("SwitchTab")
                        .font(.title.weight(.semibold))
                        .accessibilityHeading(.h1)
                    HStack {
                        Text(content.versionLine)
                        if let buildLine = content.buildLine {
                            Text(buildLine)
                        }
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .accessibilityElement(children: .combine)

                    Text("Switch apps and windows with the keyboard.")
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                ForEach(content.usageDashboard.rows, id: \.title) { row in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.title)
                                .font(.headline)
                                .accessibilityHeading(.h2)
                            Text(row.shortcutLabel)
                                .font(.system(.callout, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Text("\(row.count) today")
                            .font(.headline.monospacedDigit())
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(Text(content.todaySummaryLine))
                    .accessibilityValue(Text(row.shortcutLabel))
                }

                Text("Counts stay on this Mac and include repeated presses and cancelled selections.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            HStack {
                Button("Contact Support", action: onContactSupport)
                Spacer()
                Button("Acknowledgments", action: onAcknowledgments)
            }
        }
        .padding(24)
        .frame(width: AboutWindowSizingPolicy.contentSize.width, height: AboutWindowSizingPolicy.contentSize.height)
        .background(Color(nsColor: .windowBackgroundColor))
        .accessibilityElement(children: .contain)
    }
}
