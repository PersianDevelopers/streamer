import SwiftUI

/// Standard iOS settings: Google Drive, library, appearance, storage, about.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmChangeFolder = false
    @State private var confirmClearArtwork = false
    @State private var artworkBytes: Int64 = 0

    var body: some View {
        @Bindable var model = model
        let library = model.library

        Form {
            Section {
                NavigationLink {
                    GoogleSignInView()
                } label: {
                    LabeledContent("Google Account",
                                   value: model.account.isSignedIn ? "Signed In" : "Not Signed In")
                }
                NavigationLink {
                    APIKeySettingsView()
                } label: {
                    LabeledContent("API Key") {
                        HStack(spacing: 6) {
                            connectionBadge
                            Text(maskedKey).monospaced(model.apiKey.hasKey)
                        }
                    }
                }
                LabeledContent("Music Folder", value: library.library?.rootName ?? "—")
                Button("Change Folder…") { confirmChangeFolder = true }
            } header: {
                Text("Google Drive")
            } footer: {
                Text("Anyone with the folder link can access these files.")
            }

            Section("Library") {
                LabeledContent("Playlists", value: "\(library.library?.playlists.filter { !$0.isRoot }.count ?? 0)")
                LabeledContent("Songs", value: "\(library.library?.allTracks.count ?? 0)")
                Button {
                    Task { await library.refresh() }
                } label: {
                    HStack {
                        Text("Refresh Library")
                        Spacer()
                        if library.isRefreshing { ProgressView() }
                    }
                }
                .disabled(library.isRefreshing)
            }

            Section("Appearance") {
                Picker("Appearance", selection: $model.appearance) {
                    Text("System").tag(Appearance.system)
                    Text("Light").tag(Appearance.light)
                    Text("Dark").tag(Appearance.dark)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Section("Storage") {
                LabeledContent("Artwork Cache",
                               value: ByteCountFormatter.string(fromByteCount: artworkBytes, countStyle: .file))
                Button("Clear Artwork Cache") { confirmClearArtwork = true }
                    .disabled(artworkBytes == 0)
                DownloadsSettingsRows()
            }

            Section("About") {
                LabeledContent("Version", value: appVersion)
            }
        }
        .navigationTitle("Settings")
        .onAppear { artworkBytes = model.artwork.diskSize() }
        .confirmationDialog("Change your music folder? Your current library will be cleared.",
                            isPresented: $confirmChangeFolder, titleVisibility: .visible) {
            Button("Change Folder", role: .destructive) { library.disconnect() }
        }
        .confirmationDialog("Clear cached artwork? It downloads again as songs play.",
                            isPresented: $confirmClearArtwork, titleVisibility: .visible) {
            Button("Clear Artwork Cache", role: .destructive) {
                model.artwork.removeAll()
                artworkBytes = model.artwork.diskSize()
            }
        }
    }

    private var maskedKey: String {
        let key = model.apiKey.apiKey
        guard key.count > 8 else { return key.isEmpty ? "Not Set" : "••••" }
        return "\(key.prefix(4))••••\(key.suffix(4))"
    }

    @ViewBuilder
    private var connectionBadge: some View {
        if !model.apiKey.hasKey {
            EmptyView()
        } else if model.library.lastDriveError == .invalidAPIKey {
            Image(systemName: "xmark.octagon.fill")
                .foregroundStyle(.red)
                .accessibilityLabel("Invalid")
        } else if model.library.lastDriveError == nil, model.library.library != nil {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .accessibilityLabel("Connected")
        }
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}

/// Change, test or remove the API key.
private struct APIKeySettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var testResult: String?
    @State private var isTesting = false
    @State private var confirmRemove = false

    var body: some View {
        APIKeyFormView(confirmTitle: "Save", onSaved: { Task { await test() } }) {
            Section {
                Button {
                    Task { await test() }
                } label: {
                    HStack {
                        Text("Test Connection")
                        Spacer()
                        if isTesting { ProgressView() }
                    }
                }
                .disabled(isTesting || !model.apiKey.hasKey)
            } footer: {
                if let testResult { Text(testResult) }
            }
            Section {
                Button("Remove API Key", role: .destructive) { confirmRemove = true }
                    .disabled(!model.apiKey.hasKey)
            }
        }
        .confirmationDialog("Remove the API key? Music will stop loading until you add a new one.",
                            isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove API Key", role: .destructive) { try? model.apiKey.remove() }
        }
    }

    private func test() async {
        isTesting = true
        defer { isTesting = false }
        await model.library.refresh()
        if let error = model.library.lastDriveError {
            testResult = error.userMessage
        } else {
            testResult = "Connected to Google Drive."
        }
    }
}

/// Download size and "Remove All Downloads".
struct DownloadsSettingsRows: View {
    @Environment(AppModel.self) private var model
    @State private var confirmRemoveAll = false

    var body: some View {
        let bytes = model.downloads.totalBytes()
        LabeledContent("Downloads", value: ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
        Button("Remove All Downloads", role: .destructive) { confirmRemoveAll = true }
            .disabled(bytes == 0)
            .confirmationDialog("Remove all downloaded songs? They'll stream from Google Drive again.",
                                isPresented: $confirmRemoveAll, titleVisibility: .visible) {
                Button("Remove All Downloads", role: .destructive) { model.downloads.removeAll() }
            }
    }
}
