import AppKit
import SwiftUI
import RingStatsCore

/// Where the first-run connection flow is. Oura requires each person to use
/// their own developer application, so onboarding explains that constraint in
/// two deliberate steps before it asks for a secret. The portal's create form
/// asks for the redirect URI, so the first step shows it; a separate step
/// for it sent people back to the portal twice.
enum ConnectionStep: String, CaseIterable {
    case createApplication = "create-application"
    case enterCredentials = "enter-credentials"
    case connected

    var number: Int? {
        switch self {
        case .createApplication: 1
        case .enterCredentials: 2
        case .connected: nil
        }
    }

    static let setupStepCount = 2
}

struct ConnectionSettingsView: View {
    @Environment(\.openURL) private var openURL
    static let windowWidth: CGFloat = 460
    /// The voluntary week-in check-in thread.
    static let checkInDiscussion = URL(string: "https://github.com/PetriLahdelma/ring-stats/discussions/65")!
    static let windowHeight: CGFloat = 440
    /// The portal where the user creates their application, from the
    /// provider's descriptor.
    private var developerPortal: URL {
        model.descriptor.developerPortal ?? URL(string: "https://developer.ouraring.com/applications")!
    }

    @EnvironmentObject private var model: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.textScale) private var textScale
    let onConnected: () -> Void
    /// Opens the popover with example values. Without it, the first step does
    /// not offer them.
    let onShowExample: (() -> Void)?
    @State private var step: ConnectionStep?
    @State private var clientID = ""
    @State private var clientSecret = ""
    @State private var callbackCopied = false
    /// Shown after the browser has been open a while with no callback: the
    /// usual cause is an error page in the browser that the app cannot see.
    @State private var browserHintVisible = false
    @State private var showingDisconnectConfirmation = false
    @FocusState private var focusedField: CredentialField?
    /// Moves VoiceOver to the new step's title; the button that led there is
    /// gone. The credentials step moves focus to its first field instead.
    @AccessibilityFocusState private var titleFocused: Bool
    /// False lets the content take its own height, so a test can check that
    /// it fits the window.
    var pinsHeight = true

    private enum CredentialField {
        case clientID
        case clientSecret
    }

    /// - Parameter initialStep: Starts onboarding at a given step. Used for the
    ///   state gallery; the app lets the model decide.
    init(
        initialStep: ConnectionStep? = nil,
        onConnected: @escaping () -> Void = {},
        onShowExample: (() -> Void)? = nil
    ) {
        _step = State(initialValue: initialStep)
        self.onConnected = onConnected
        self.onShowExample = onShowExample
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let step {
                onboarding(step)
            } else if model.configured {
                management
            } else {
                onboarding(.createApplication)
            }
        }
        .padding(24)
        .scaledFont(.body)
        .scaledControls()
        .frame(
            width: (Self.windowWidth * textScale).rounded(),
            height: pinsHeight ? (Self.windowHeight * textScale).rounded() : nil,
            alignment: .topLeading
        )
        .background(Palette.canvasWarm)
        .foregroundStyle(Palette.ink)
        .confirmationDialog(
            "Disconnect and delete saved authorization?",
            isPresented: $showingDisconnectConfirmation
        ) {
            Button("Disconnect & Delete", role: .destructive) {
                Task {
                    await model.disconnect()
                    ConnectionAnnouncement.post(ConnectionAnnouncement.afterDisconnecting(
                        error: model.errorMessage,
                        provider: model.descriptor.displayName
                    ))
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Ring Stats will revoke the current \(model.descriptor.displayName) token and remove the saved OAuth token, Client ID, and Client Secret from macOS Keychain.")
        }
        .onChange(of: step) { _, step in
            guard step == .createApplication || step == .connected else { return }
            Task { titleFocused = true }
        }
        .onChange(of: model.connected) { _, connected in
            // The Keychain holds them now. The window is reused, so fields left
            // filled would still show the secret after Disconnect & Delete.
            if connected {
                clientID = ""
                clientSecret = ""
            }
            // Only a connection made in this flow earns the confirmation step.
            if connected, step == .enterCredentials {
                step = .connected
                AccessibilityNotification.Announcement("Connected securely to \(model.descriptor.displayName)").post()
            }
        }
        .onDisappear {
            if model.state == .authorizing {
                Task { await model.cancelAuthorization() }
            }
            // The window is reused, so a closed confirmation must not greet the
            // next visit; configured users should land on management.
            if step == .connected {
                step = nil
            }
        }
    }

    // MARK: Onboarding

    @ViewBuilder
    private func onboarding(_ current: ConnectionStep) -> some View {
        if let number = current.number {
            StepIndicator(current: number, total: ConnectionStep.setupStepCount)
        }
        switch current {
        case .createApplication:
            createApplicationStep
        case .enterCredentials:
            enterCredentialsStep
        case .connected:
            connectedStep
        }
    }

    private var createApplicationStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Create your \(model.descriptor.displayName) application")
                .windowTitle()
                .accessibilityFocused($titleFocused)
            Text("\(model.descriptor.displayName) gives personal API access through a developer application that you own. Ring Stats has no server of its own, so it connects with your application instead of a shared one. Free, about two minutes.")
                .fixedSize(horizontal: false, vertical: true)
            Link(destination: developerPortal) {
                Label("Open \(model.descriptor.displayName) developer portal", systemImage: "arrow.up.right.square")
                    .expandedHitArea(vertical: 4)
            }
            .foregroundStyle(Palette.signalBlue)
            .keyboardActivatable(cornerRadius: 4) { openURL(developerPortal) }
            Text("Give it any name and website, and paste this as its redirect URI:")
                .fixedSize(horizontal: false, vertical: true)
            callbackURLRow
            Text("Use localhost, not 127.0.0.1. Ring Stats listens for this address on this Mac only, during sign-in. Gen3 and later rings need an active \(model.descriptor.displayName) Membership for API access.")
                .scaledFont(.caption)
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack {
                if let onShowExample, !model.configured {
                    Button("See an Example", action: onShowExample)
                        .buttonStyle(.secondaryAction)
                        .keyboardActivatable(action: onShowExample)
                }
                Spacer()
                Button("I Have Created It") { step = .enterCredentials }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.primaryAction)
                    .keyboardActivatable { step = .enterCredentials }
            }
        }
    }

    private var callbackURLRow: some View {
        HStack(spacing: 10) {
            Text(OAuthLoopback.callbackURL)
                .scaledFont(.body, design: .monospaced)
                .textSelection(.enabled)
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            Button {
                copyCallbackURL()
            } label: {
                Label(callbackCopied ? "Copied" : "Copy", systemImage: callbackCopied ? "checkmark" : "doc.on.doc")
                    .scaledFont(.body)
            }
            .keyboardActivatable { copyCallbackURL() }
            .accessibilityLabel(callbackCopied ? "Copied callback URL" : "Copy callback URL")
        }
    }

    private var enterCredentialsStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Enter your credentials")
                .windowTitle()
            Text("Open your application in the \(model.descriptor.displayName) portal and copy its Client ID and Client Secret here.")
                .fixedSize(horizontal: false, vertical: true)
            Link(destination: developerPortal) {
                Label("Open \(model.descriptor.displayName) developer portal", systemImage: "arrow.up.right.square")
                    .expandedHitArea(vertical: 4)
            }
            .foregroundStyle(Palette.signalBlue)
            .keyboardActivatable(cornerRadius: 4) { openURL(developerPortal) }
            // Labels beside the fields: a placeholder disappears as soon as
            // something is typed. The fields carry the same names, so
            // VoiceOver skips the visible ones.
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 14) {
                GridRow {
                    Text("Client ID").accessibilityHidden(true)
                    TextField("Client ID", text: $clientID, prompt: Text(verbatim: ""))
                        .focused($focusedField, equals: .clientID)
                        .disabled(model.state == .authorizing)
                        .accessibilityLabel("Client ID")
                }
                GridRow {
                    Text("Client Secret").accessibilityHidden(true)
                    SecureField("Client Secret", text: $clientSecret, prompt: Text(verbatim: ""))
                        .focused($focusedField, equals: .clientSecret)
                        .disabled(model.state == .authorizing)
                        .accessibilityLabel("Client Secret")
                }
            }
            Label {
                Text("Stored only in this Mac’s Keychain and sent only to \(model.descriptor.displayName). Disconnecting deletes them.")
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "lock.fill")
            }
            .scaledFont(.caption)
            .foregroundStyle(Palette.secondaryInk)
            if model.state == .authorizing {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Waiting for you to approve access in your browser…")
                        .scaledFont(.callout)
                }
                .accessibilityElement(children: .combine)
                if browserHintVisible {
                    Text(browserHint)
                        .scaledFont(.caption)
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if let error = model.errorMessage {
                Text(error)
                    .scaledFont(.caption)
                    .foregroundStyle(Palette.alertText)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HStack {
                if model.state == .authorizing {
                    Button("Cancel") {
                        Task { await model.cancelAuthorization() }
                    }
                    .buttonStyle(.secondaryAction)
                    .keyboardActivatable { Task { await model.cancelAuthorization() } }
                } else {
                    Button("Back") { step = .createApplication }
                        .buttonStyle(.secondaryAction)
                        .keyboardActivatable { step = .createApplication }
                }
                Spacer()
                Button(model.state == .authorizing ? "Connecting…" : "Connect in Browser", action: connect)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.primaryAction)
                .keyboardActivatable(action: connect)
                .disabled(model.loading || clientID.isEmpty || clientSecret.isEmpty)
            }
        }
        .onAppear { focusedField = .clientID }
        .task(id: model.state == .authorizing) {
            browserHintVisible = false
            guard model.state == .authorizing else { return }
            try? await Task.sleep(for: .seconds(Self.browserHintDelay))
            guard !Task.isCancelled else { return }
            browserHintVisible = true
            ConnectionAnnouncement.post(browserHint)
        }
    }

    private var browserHint: String {
        "Seeing an error in the browser? The usual cause is a redirect URI that does not match the one in step 1 exactly. Cancel, check it in the \(model.descriptor.displayName) portal, and try again."
    }

    /// Success is announced with the step change; only a failure needs words
    /// here.
    private func connect() {
        Task {
            await model.connect(clientID: clientID, clientSecret: clientSecret, metrics: RequestedMetrics.current)
            ConnectionAnnouncement.post(model.errorMessage)
        }
    }

    private func reauthorize() {
        Task { await model.reauthorizeAndAnnounce(metrics: RequestedMetrics.current) }
    }

    /// How long the browser may stay open before the hint about browser-side
    /// errors appears.
    static let browserHintDelay: TimeInterval = 20

    private var connectedStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "checkmark.shield.fill")
                .scaledFont(size: 34, weight: .regular)
                .foregroundStyle(Palette.signalBlue)
                .accessibilityHidden(true)
            Text("Connected securely")
                .windowTitle()
                .accessibilityFocused($titleFocused)
            Text("Ring Stats can now read the stats you chose. Today’s scores appear once your ring has synced with the \(model.descriptor.displayName) app, usually after you wake up.")
                .fixedSize(horizontal: false, vertical: true)
            Text("Your credentials and tokens stay in this Mac’s Keychain, and health data stays in memory only.")
                .fixedSize(horizontal: false, vertical: true)
            Text("Change permissions or disconnect at any time from Connection in the Ring Stats menu.")
                .scaledFont(.caption)
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            LoginItemRow()
            // Ring Stats keeps no telemetry; this thread is the only measure
            // of whether it earns its place.
            Link(destination: Self.checkInDiscussion) {
                Label("A week in, tell us whether you still use it", systemImage: "bubble.left")
                    .expandedHitArea()
            }
            .scaledFont(.caption)
            .foregroundStyle(Palette.signalBlue)
            .keyboardActivatable(cornerRadius: 4) { openURL(Self.checkInDiscussion) }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button("Show My Stats", action: showMyStats)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.primaryAction)
                    .keyboardActivatable(action: showMyStats)
            }
        }
    }

    private func showMyStats() {
        step = nil
        dismiss()
        onConnected()
    }

    private func copyCallbackURL() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(OAuthLoopback.callbackURL, forType: .string)
        callbackCopied = true
        AccessibilityNotification.Announcement("Callback URL copied").post()
        Task {
            try? await Task.sleep(for: .seconds(2))
            callbackCopied = false
        }
    }

    // MARK: Management

    private var reauthorizeButton: some View {
        Button(action: reauthorize) {
            Text(model.isAuthorizing ? "Reauthorizing…" : "Reauthorize Permissions")
                .scaledFont(.body, weight: model.connected ? .regular : .medium)
        }
        .keyboardActivatable(action: reauthorize)
        .disabled(model.loading)
    }

    private var management: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("\(model.descriptor.displayName) Connection")
                .windowTitle()
            VStack(alignment: .leading, spacing: 12) {
                Label {
                    Text(model.connected ? "\(model.descriptor.displayName) account connected" : "\(model.descriptor.displayName) authorization required")
                } icon: {
                    Image(systemName: model.connected ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(model.connected ? Palette.signalBlue : Palette.alertText)
                }
                .scaledFont(.body, weight: .medium)
                if let error = model.errorMessage {
                    Text(error)
                        .scaledFont(.caption)
                        .foregroundStyle(Palette.alertText)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if model.connected {
                    reauthorizeButton
                } else {
                    // Without authorization this is the next step, so it
                    // looks like one.
                    reauthorizeButton.buttonStyle(.primaryAction)
                }
            }
            .settingsCardRow()
            .settingsCard()

            VStack(alignment: .leading, spacing: 12) {
                Text("Disconnecting revokes the current token and deletes the saved client credentials from this Mac.")
                    .scaledFont(.caption)
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                Button(role: .destructive) {
                    showingDisconnectConfirmation = true
                } label: {
                    Text("Disconnect & Delete Local Data").scaledFont(.body)
                }
                .keyboardActivatable { showingDisconnectConfirmation = true }
                .disabled(model.loading)
            }
            .settingsCardRow()
            .settingsCard()
        }
    }
}

/// "Step 1 of 2" with matching dots; read as one phrase by VoiceOver.
private struct StepIndicator: View {
    let current: Int
    let total: Int

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                ForEach(1...total, id: \.self) { index in
                    Capsule()
                        .fill(index <= current ? Palette.signalBlue : Palette.separator)
                        .frame(width: index == current ? 18 : 8, height: 6)
                }
            }
            Text("Step \(current) of \(total)")
                .scaledFont(.caption, weight: .medium)
                .foregroundStyle(Palette.secondaryInk)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current) of \(total)")
        .accessibilityAddTraits(.isStaticText)
    }
}
