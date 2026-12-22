import SwiftUI

/// Welcome → Google sign-in (or API key) → folder link. "Continue" skips
/// straight to the folder when already signed in or a key is saved.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model

    enum Step: Hashable {
        case signIn, apiKey, folder
    }

    @State private var path: [Step] = []

    var body: some View {
        NavigationStack(path: $path) {
            WelcomeView(continueAction: {
                path = model.account.isSignedIn || model.apiKey.hasKey ? [.folder] : [.signIn]
            })
            .navigationDestination(for: Step.self) { step in
                switch step {
                case .signIn:
                    GoogleSignInView(onSignedIn: { path = [.folder] },
                                     useAPIKeyAction: { path.append(.apiKey) })
                case .apiKey:
                    APIKeyFormView(onSaved: { path = [.folder] })
                case .folder:
                    FolderFormView(changeKeyAction: { path = [.apiKey] })
                }
            }
        }
    }
}