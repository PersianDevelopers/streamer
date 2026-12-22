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
                Text("Share the folder in Google Drive as \"Anyone with the link\", then paste its link here.")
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