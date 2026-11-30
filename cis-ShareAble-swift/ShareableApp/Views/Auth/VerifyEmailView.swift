import SwiftUI

/// Shown after sign-up (and to any existing account that never verified)
/// until the user clicks the link in the verification email.
struct VerifyEmailView: View {
    @EnvironmentObject var authService: AuthService

    @State private var message: String?
    @State private var isError = false
    @State private var isWorking = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "envelope.badge")
                .font(.system(size: 56))
                .foregroundStyle(Color.brandGreen)
            Text("Verify your email")
                .font(.title2.bold())
            Text("To keep ShareAble limited to the CIS community, please confirm that \(authService.currentEmail ?? "") is your address. Tap “Send verification email”, open the link in that email, then come back and tap “I've verified”.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            if let message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(isError ? .red : Color.brandGreenDark)
                    .multilineTextAlignment(.center)
            }

            Button {
                Task { await checkVerified() }
            } label: {
                Group {
                    if isWorking { ProgressView() } else { Text("I've verified") }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isWorking)

            Button("Send verification email") {
                Task { await resend() }
            }
            .disabled(isWorking)

            Spacer()

            Button("Log out", role: .destructive) {
                try? authService.signOut()
            }
            .font(.footnote)
        }
        .padding()
        .onAppear { showSentConfirmationIfNeeded() }
        // Sign-up sends the email just after this screen first appears.
        .onChange(of: authService.justSentVerificationEmail) { _, _ in showSentConfirmationIfNeeded() }
    }

    private func showSentConfirmationIfNeeded() {
        if authService.justSentVerificationEmail {
            isError = false
            message = String(appLocalized: "Verification email sent.")
        }
    }

    private func checkVerified() async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await authService.reloadVerificationStatus()
            if !authService.isEmailVerified {
                isError = true
                message = String(appLocalized: "Your email isn't verified yet. Check your inbox (and junk folder).")
            }
        } catch {
            isError = true
            message = error.localizedDescription
        }
    }

    private func resend() async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await authService.resendVerificationEmail()
            isError = false
            message = String(appLocalized: "Verification email sent.")
        } catch {
            isError = true
            message = error.localizedDescription
        }
    }
}
