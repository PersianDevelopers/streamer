import SwiftUI

/// Welcome → Google sign-in → folder link. "Continue" skips straight to the
/// folder when already signed in.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model

    enum Step: Hashable {
        case signIn, folder
    }

    @State private var path: [Step] = []

    var body: some View {
        NavigationStack(path: $path) {
            WelcomeView(continueAction: {
                path = model.account.isSignedIn ? [.folder] : [.signIn]
            })
            .navigationDestination(for: Step.self) { step in
                switch step {
                case .signIn:
                    GoogleSignInView(onSignedIn: { path = [.folder] })
                case .folder:
                    FolderFormView(signInAction: { path = [.signIn] })
                }
            }
        }
    }
}