import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var authService: AuthService
    @EnvironmentObject var languageManager: LanguageManager

    var body: some View {
        NavigationStack {
            List {
                NavigationLink {
                    LanguageSelectionView()
                } label: {
                    LabeledContent("Language", value: languageManager.language.nativeName)
                }
                NavigationLink("Change password") {
                    ChangePasswordView(requireMatchWithCurrentUser: true)
                }
                NavigationLink("About us") {
                    AboutUsView()
                }
                NavigationLink("Privacy policy") {
                    PrivacyPolicyView()
                }
                NavigationLink("Terms & Conditions") {
                    TermsConditionsView()
                }
                Section("Account") {
                    NavigationLink("Blocked users") {
                        BlockedUsersView()
                    }
                    Button("Log out", role: .destructive) {
                        try? authService.signOut()
                    }
                    NavigationLink {
                        DeleteAccountView()
                    } label: {
                        Text("Delete account").foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Settings")
        }
    }
}
