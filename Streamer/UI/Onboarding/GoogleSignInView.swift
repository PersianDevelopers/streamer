import AuthenticationServices
import SwiftUI

/// Sign in with the user's Google account (read-only Drive access), using
/// their own OAuth client id from Google Cloud.
struct GoogleSignInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession

    /// Called after a successful sign-in.
    var onSignedIn: () -> Void = {}
    /// Shown in onboarding: the API-key-only route.
    var useAPIKeyAction: (() -> Void)?

    @State private var clientID = ""
    @State private var isWorking = false
    @State private var errorMessage: String?

    private var config: GoogleOAuthConfig? { GoogleOAuthConfig(clientID: clientID) }

    var body: some View {
        let account = model.account
        Form {
            if account.isSignedIn {
                Section {
                    Label("Signed in to Google", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Button("Sign Out", role: .destructive) {
                        Task { await account.signOut() }
                    }
                } footer: {
                    Text("Songs stream as your Google account, so Google doesn't treat them as anonymous downloads.")
                }
            } else {
                Section {
                    TextField("123-abc.apps.googleusercontent.com", text: $clientID, axis: .vertical)
                        .font(.body.monospaced())
                        .lineLimit(1...3)
                    PasteButton(payloadType: String.self) { items in
                        if let pasted = items.first { clientID = pasted.trimmingCharacters(in: .whitespacesAndNewlines) }
                    }
                } header: {
                    Text("OAuth Client ID")
                } footer: {
                    if !clientID.isEmpty, config == nil {
                        Text("A client ID looks like 123456789012-abc….apps.googleusercontent.com.")
                            .foregroundStyle(.red)
                    } else if let config, config.clientID != clientID {
                        Label("Found: \(config.clientID)", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .textSelection(.enabled)
                    } else {
                        Text("Your own iOS client from Google Cloud. It isn't secret.")
                    }
                }

                Section {
                    Button {
                        Task { await signIn() }
                    } label: {
                        HStack {
                            Label("Sign In with Google", systemImage: "person.crop.circle.badge.checkmark")
                            Spacer()
                            if isWorking { ProgressView() }
                        }
                    }
                    .disabled(config == nil || isWorking)
                } footer: {
                    if let errorMessage {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }

                Section("How to Get a Client ID") {
                    step(1, "Open Google Cloud", "Use the project that has your Drive API key, then go to Google Auth Platform.")
                    step(2, "Set up the consent screen", "Choose External, add your email as a test user, then Publish App.")
                    step(3, "Create an iOS client", "Under Clients, create an iOS client with bundle ID \(appBundleID).")
                    step(4, "Copy the client ID", "Paste it above, then sign in.")
                    Link(destination: URL(string: "https://console.cloud.google.com/auth/clients")!) {
                        Label("Open Google Cloud", systemImage: "arrow.up.forward.app")
                    }
                }

                if let useAPIKeyAction {
                    Section {
                        Button("Use an API Key Instead", action: useAPIKeyAction)
                    } footer: {
                        Text("Without sign-in, the folder must be shared publicly and Google may limit downloads.")
                    }
                }
            }
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .navigationTitle("Google Account")
        .onAppear { if clientID.isEmpty { clientID = account.clientID } }
    }

    private func signIn() async {
        errorMessage = nil
        isWorking = true
        defer { isWorking = false }
        let account = model.account
        do {
            try account.saveClientID(clientID)
            guard let request = account.beginSignIn() else { return }
            let callback = try await webAuthenticationSession.authenticate(
                using: request.url, callbackURLScheme: request.callbackScheme,
                preferredBrowserSession: .shared)
            try await account.completeSignIn(callback: callback)
            onSignedIn()
            Task { await model.library.refresh() }
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return
        } catch is InvalidClientID {
            errorMessage = "That doesn't look like an OAuth client ID."
        } catch {
            errorMessage = "Sign-in didn't finish. Check the client ID and that you're a test user, then try again."
        }
    }

    private func step(_ number: Int, _ title: String, _ detail: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: "\(number).circle.fill")
                .foregroundStyle(.tint)
                .font(.title3)
        }
        .accessibilityElement(children: .combine)
    }
}
