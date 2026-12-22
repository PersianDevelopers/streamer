import SwiftUI

/// Saves the Google Drive API key to the Keychain. Reused by Settings.
struct APIKeyFormView<Extra: View>: View {
    @Environment(AppModel.self) private var model
    private let onSaved: () -> Void
    private let confirmTitle: String
    private let extra: Extra

    init(confirmTitle: String = "Next", onSaved: @escaping () -> Void,
         @ViewBuilder extra: () -> Extra) {
        self.confirmTitle = confirmTitle
        self.onSaved = onSaved
        self.extra = extra()
    }

    @State private var text = ""
    @State private var isRevealed = false

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        @Bindable var model = model

        Form {
            Section {
                HStack {
                    Group {
                        if isRevealed {
                            TextField("AIza…", text: $text)
                        } else {
                            SecureField("AIza…", text: $text)
                        }
                    }
                    .font(.body.monospaced())

                    Button {
                        isRevealed.toggle()
                    } label: {
                        Image(systemName: isRevealed ? "eye.slash" : "eye")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(isRevealed ? "Hide key" : "Reveal key")
                }
                PasteButton(payloadType: String.self) { items in
                    if let pasted = items.first { text = pasted }
                }
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Your key is stored in the iPhone Keychain and is only sent to Google.")
                    Link("Get an API Key", destination: URL(string: "https://console.cloud.google.com/apis/credentials")!)
                    if !trimmed.isEmpty && !APIKeyStore.looksValid(trimmed) {
                        Text("API keys start with \"AIza\" and are 39 characters.")
                            .foregroundStyle(.orange)
                    }
                }
            }
            extra
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .navigationTitle("API Key")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(confirmTitle) {
                    try? model.apiKey.save(text)
                    if model.apiKey.hasKey { onSaved() }
                }
                .disabled(trimmed.isEmpty)
            }
        }
    }
}

extension APIKeyFormView where Extra == EmptyView {
    init(confirmTitle: String = "Next", onSaved: @escaping () -> Void) {
        self.init(confirmTitle: confirmTitle, onSaved: onSaved, extra: { EmptyView() })
    }
}

#Preview("APIKeyFormView") {
    NavigationStack {
        APIKeyFormView(onSaved: {})
    }
    .environment(AppModel.shared)
}