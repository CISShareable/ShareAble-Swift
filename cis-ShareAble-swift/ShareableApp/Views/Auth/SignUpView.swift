import SwiftUI

/// Replaces signup.html + signup.js
struct SignUpView: View {
    @EnvironmentObject var authService: AuthService
    @Environment(\.dismiss) private var dismiss

    @State private var username = ""
    @State private var email = ""
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var isSubmitting = false
    @State private var agreedToTerms = false

    var body: some View {
        Form {
            Section("Your info") {
                TextField("Username", text: $username)
                TextField("CIS email", text: $email)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled()
                    .textContentType(.username)
                SecureField("Password (min 6 characters)", text: $password)
            }

            if let errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .font(.footnote)
            }

            Section {
                NavigationLink("Terms & Conditions") {
                    TermsConditionsView()
                }
                Toggle(isOn: $agreedToTerms) {
                    Text("I agree to the Terms & Conditions. There is no tolerance for objectionable content or abusive users.")
                        .font(.footnote)
                }
            }

            Section {
                Button {
                    Task { await signUp() }
                } label: {
                    if isSubmitting {
                        ProgressView()
                    } else {
                        Text("Sign up")
                    }
                }
                .disabled(username.isEmpty || email.isEmpty || password.count < 6 || !agreedToTerms || isSubmitting)
            }
        }
        .navigationTitle("Create account")
    }

    private func signUp() async {
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            try await authService.signUp(username: username, email: email, password: password)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
