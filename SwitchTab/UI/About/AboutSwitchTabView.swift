import AppKit
import SwiftUI

public struct AboutSwitchTabView: View {
    public let content: AboutSwitchTabContent
    private let sendFeedback: @MainActor (SupportFeedback) async throws -> Void
    @State private var showingSupport = false
    public let onAcknowledgments: () -> Void
    private let applicationIconImage: NSImage

    public init(
        content: AboutSwitchTabContent,
        applicationIconImage: NSImage = NSApplication.shared.applicationIconImage,
        sendFeedback: @escaping @MainActor (SupportFeedback) async throws -> Void = { try await $0.send() },
        onAcknowledgments: @escaping () -> Void
    ) {
        self.content = content
        self.applicationIconImage = applicationIconImage
        self.sendFeedback = sendFeedback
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
                Button("Contact Support") { showingSupport = true }
                Spacer()
                Button("Acknowledgments", action: onAcknowledgments)
            }
        }
        .padding(24)
        .frame(width: AboutWindowSizingPolicy.contentSize.width, height: AboutWindowSizingPolicy.contentSize.height)
        .background(Color(nsColor: .windowBackgroundColor))
        .accessibilityElement(children: .contain)
        .sheet(isPresented: $showingSupport) {
            SupportSheet(version: content.version, build: content.build, sendFeedback: sendFeedback)
        }
    }
}

private struct SupportSheet: View {
    let version: String
    let build: String
    let sendFeedback: @MainActor (SupportFeedback) async throws -> Void

    private enum Field { case email, message }
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: Field?
    @State private var email = ""
    @State private var message = ""
    @State private var sending = false
    @State private var sent = false
    @State private var sendError: String?

    var body: some View {
        let feedback = SupportFeedback(version: version, build: build, email: email, message: message)
        VStack(alignment: .leading, spacing: 16) {
            if sent {
                Text("Message sent")
                    .font(.title2.bold())
                    .accessibilityHeading(.h1)
                Text(verbatim: "Replies will go to \(feedback.email).")
                    .fixedSize(horizontal: false, vertical: true)
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("support-done")
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Contact Support")
                        .font(.title2.bold())
                        .accessibilityHeading(.h1)
                    Text(verbatim: "To admin@royjen.com")
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Your email").fontWeight(.medium)
                    TextField("Your email", text: $email, prompt: Text("you@example.com"))
                        .textFieldStyle(.roundedBorder)
                        .focused($focus, equals: .email)
                        .onSubmit { focus = .message }
                        .onChange(of: email) { sendError = nil }
                        .accessibilityIdentifier("support-email")
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Message").fontWeight(.medium)
                    TextEditor(text: $message)
                        .font(.body)
                        .focused($focus, equals: .message)
                        .padding(5)
                        .frame(height: 128)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(focus == .message ? Color.accentColor : Color(nsColor: .separatorColor))
                        }
                        .onChange(of: message) { sendError = nil }
                        .accessibilityLabel("Message")
                        .accessibilityIdentifier("support-message")
                    Text("Included with your message\n\(feedback.service) \(version) (build \(build)) · \(feedback.os) · \(feedback.architecture)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !email.isEmpty, !message.isEmpty, let error = sendError ?? feedback.validationError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("support-error")
                }

                HStack {
                    if sending {
                        ProgressView().controlSize(.small)
                        Text("Sending…").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("support-cancel")
                    Button("Send") { submit(feedback) }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return, modifiers: .command)
                        .help("Send message (⌘Return)")
                        .disabled(!feedback.isValid)
                        .accessibilityIdentifier("support-send")
                }
            }
        }
        .disabled(sending)
        .interactiveDismissDisabled(sending)
        .onAppear { focus = .email }
        .padding(24)
        .frame(width: AboutWindowSizingPolicy.contentSize.width)
    }

    private func submit(_ feedback: SupportFeedback) {
        guard feedback.isValid, !sending, !sent else { return }
        sending = true
        sendError = nil
        Task {
            defer { sending = false }
            do {
                try await sendFeedback(feedback)
                sent = true
            } catch let error as URLError where error.code == .notConnectedToInternet {
                sendError = "You’re offline. Reconnect and try again."
            } catch is URLError {
                sendError = "Couldn’t confirm delivery. Check your connection or email admin@royjen.com."
            } catch {
                sendError = error.localizedDescription
            }
        }
    }
}
