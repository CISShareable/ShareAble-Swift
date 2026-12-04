import SwiftUI

/// Settings › Delete account (App Store Guideline 5.1.1(v)).
struct DeleteAccountView: View {
    @EnvironmentObject var authService: AuthService

    @State private var password = ""
    @State private var confirming = false
    @State private var isDeleting = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                Label("Your profile, username and profile photo", systemImage: "person.crop.circle.badge.xmark")
                Label("All items you have listed, and their photos", systemImage: "shippingbox")
                Label("Any reservations you haven't received yet", systemImage: "bookmark.slash")
                Label("Your list of blocked users", systemImage: "hand.raised.slash")
            } header: {
                Text("This permanently deletes")
            } footer: {
                Text("Ratings you gave stay on the items you received, without your name. This can't be undone.")
            }

            Section {
                SecureField("Password", text: $password)
                    .textContentType(.password)
                    .submitLabel(.done)
                    .onSubmit { if !password.isEmpty { confirming = true } }
            } header: {
                Text("Confirm with your password")
            }

            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }

            Section {
                Button(role: .destructive) {
                    confirming = true
                } label: {
                    if isDeleting {
                        ProgressView()
                    } else {
                        Text("Delete my account")
                    }
                }
                .disabled(password.isEmpty || isDeleting)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Delete account")
        .confirmationDialog("Delete your account permanently?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) {
                Task { await delete() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This can't be undone.")
        }
    }

    private func delete() async {
        isDeleting = true
        errorMessage = nil
        defer { isDeleting = false }
        do {
            try await authService.deleteAccount(password: password)
            // The auth listener returns the app to the login screen.
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
