import SwiftUI

/// Welcome → API key → folder link. "Continue" skips the key form when a key
/// is already saved.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model

    enum Step: Hashable {
        case apiKey, folder
    }

    @State private var path: [Step] = []

    var body: some View {
        NavigationStack(path: $path) {
            WelcomeView(continueAction: {
                path = model.apiKey.hasKey ? [.folder] : [.apiKey]
            })
            .navigationDestination(for: Step.self) { step in
                switch step {
                case .apiKey:
                    APIKeyFormView(onSaved: { path = [.folder] })
                case .folder:
                    FolderFormView(changeKeyAction: { path = [.apiKey] })
                }
            }
        }
    }
}