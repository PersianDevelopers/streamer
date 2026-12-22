import SwiftUI

/// Pastes a Google Drive folder link and connects. `changeKeyAction` lets the
/// user hop back to the key form when the stored key turns out to be invalid.
struct FolderFormView: View {
    @Environment(AppModel.self) private var model
    private let changeKeyAction: () -> Void

    init(changeKeyAction: @escaping () -> Void) {
        self.changeKeyAction = changeKeyAction
    }

    @State private var text = ""
    @State private var isConnecting = false
    @State private var connectError: DriveError?
    @State private var textWasSubmitted = false
    @State private var didConnect = false

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// A successful connect leaves this view mid-dismiss while the root
    /// switches behind it — don't let the error section reappear.
    private var showsSubmittedText: Bool {
        textWasSubmitted && !didConnect
    }

    /// Drive errors win; a bare "doesn't look like a link" only shows after
    /// the first submit with unparseable text.
    private var errorMessage: String? {
        if let connectError { return connectError.userMessage }
        if showsSubmittedText && DriveLink.parse(trimmed) == nil && !trimmed.isEmpty {
            return "That doesn't look like a Google Drive folder link."
        }
        return nil
    }

    var body: some View {
        @Bindable var model = model

        Form {
            Section {
                TextField("drive.google.com/drive/folders/…", text: $text)
                    .keyboardType(.URL)
                PasteButton(payloadType: String.self) { items in
                    if let pasted = items.first { text = pasted }
                }
            } footer: {
                Text("Songs in this folder, and folders of songs inside it, appear in Streamer.")
            }

            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                    if connectError == .invalidAPIKey {
                        Button("Change API Key", action: changeKeyAction)
                    }
                }
            }

            Section {
                step(1, "Open Google Drive", "Use the Drive app or drive.google.com and find the folder with your music.")
                step(2, "Share the folder", "Tap ⋯ next to the folder, then Share › Manage Access. On a computer, right-click it and choose Share.")
                step(3, "Allow anyone with the link", "Under General Access, choose \u{201C}Anyone with the link\u{201D} as Viewer.")
                step(4, "Copy the link", "Tap Copy Link, then come back and tap Paste above.")
                Link(destination: URL(string: "https://drive.google.com")!) {
                    Label("Open Google Drive", systemImage: "arrow.up.forward.app")
                }
            } header: {
                Text("How to Get the Link")
            } footer: {
                Text("Anyone with the link can listen to these songs, but can't change or delete them.")
            }
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .navigationTitle("Music Folder")
        .disabled(isConnecting)
        .safeAreaInset(edge: .bottom) {
            Button("Connect") { connect() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
                .disabled(isConnecting || trimmed.isEmpty)
                .padding(16)
                .background(.bar)
        }
        .sensoryFeedback(.success, trigger: didConnect)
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

    private func connect() {
        textWasSubmitted = true
        connectError = nil
        guard let link = DriveLink.parse(trimmed) else { return }
        isConnecting = true
        Task {
            defer { isConnecting = false }
            do {
                try await model.library.connect(link)
                didConnect.toggle()
            } catch let error as DriveError {
                connectError = error
            } catch {
                connectError = .network
            }
        }
    }
}

#Preview("FolderFormView") {
    NavigationStack {
        FolderFormView(changeKeyAction: {})
    }
    .environment(AppModel.shared)
}