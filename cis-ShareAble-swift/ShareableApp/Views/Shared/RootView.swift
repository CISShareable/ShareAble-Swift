import SwiftUI
import FirebaseAuth

struct RootView: View {
    @EnvironmentObject var authService: AuthService
    @EnvironmentObject var languageManager: LanguageManager

    var body: some View {
        Group {
            if authService.isLoading {
                ProgressView()
            } else if authService.isSignedIn && !languageManager.hasChosenLanguage {
                // First login on this device: ask English / 繁體中文.
                LanguageSelectionView(isOnboarding: true)
            } else if authService.isSignedIn && !authService.isEmailVerified {
                // Must prove they own the CIS address before using the app.
                // firestore.rules also requires a verified email.
                VerifyEmailView()
            } else if authService.isSignedIn {
                MainTabView()
            } else {
                LoginView()
            }
        }
    }
}

/// nav icon (home, upload, setting, profile — active/inactive states).
struct MainTabView: View {
    @EnvironmentObject var authService: AuthService

    var body: some View {
        // The banner sits *above* the TabView in a VStack so it pushes the
        // screens down instead of covering their titles. (An overlay or a
        // safeAreaInset on the TabView doesn't reach the navigation bars.)
        // It appears when the profile failed to load, instead of leaving
        // people stuck with "you must be logged in" everywhere.
        VStack(spacing: 0) {
            if let error = authService.profileLoadError, authService.currentUserProfile == nil {
                ProfileLoadErrorBanner(message: error) {
                    if let uid = authService.currentUser?.uid {
                        Task { await authService.fetchProfile(uid: uid) }
                    }
                }
            }
            TabView {
                HomeView()
                    .tabItem { Label("Home", systemImage: "house") }

                SearchView()
                    .tabItem { Label("Search", systemImage: "magnifyingglass") }

                UploadView()
                    .tabItem { Label("Upload", systemImage: "plus.square") }

                ProfileView()
                    .tabItem { Label("Profile", systemImage: "person") }

                SettingsView()
                    .tabItem { Label("Settings", systemImage: "gearshape") }
            }
        }
    }
}

struct ProfileLoadErrorBanner: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Couldn't load your profile")
                .font(.subheadline.bold())
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Retry", action: onRetry)
                .font(.caption.bold())
        }
        .padding(12)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding()
        .shadow(radius: 4)
    }
}
