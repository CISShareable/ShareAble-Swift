import SwiftUI
import Combine
import FirebaseAuth

/// Replaces editProfile.html + editProfile.js
struct EditProfileView: View {
    @EnvironmentObject var authService: AuthService
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = EditProfileViewModel()

    var body: some View {
        Form {
            Section("Photo") {
                HStack {
                    Spacer()
                    PhotoSourceButton(selectedImage: $viewModel.selectedImage) {
                        ZStack(alignment: .bottomTrailing) {
                            profileImage
                                .frame(width: 96, height: 96)
                                .clipShape(Circle())

                            Image(systemName: "pencil.circle.fill")
                                .font(.title2)
                                .foregroundStyle(.white, Color.accentColor)
                        }
                    }
                    Spacer()
                }
                .listRowBackground(Color.clear)
            }

            Section("Your info") {
                TextField("Username", text: $viewModel.username)
                if let email = authService.currentEmail {
                    // Your school login. Shown for reference only: it can't be
                    // changed in the app and isn't visible to other users.
                    LabeledContent("Email", value: email)
                        .foregroundStyle(.secondary)
                }
            }

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }

            Section {
                Button {
                    Task {
                        await viewModel.save()
                        if viewModel.errorMessage == nil {
                            dismiss()
                        }
                    }
                } label: {
                    if viewModel.isSaving {
                        ProgressView()
                    } else {
                        Text("Save changes")
                    }
                }
                .disabled(viewModel.username.trimmingCharacters(in: .whitespaces).isEmpty || viewModel.isSaving)
            }
        }
        .navigationTitle("Edit profile")
        .onAppear {
            viewModel.load(from: authService.currentUserProfile)
        }
    }

    @ViewBuilder
    private var profileImage: some View {
        if let image = viewModel.selectedImage {
            Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
        } else if let url = ImageURLPolicy.trustedURL(authService.currentUserProfile?.profileImageUrl) {
            AsyncImage(url: url) { $0.resizable().aspectRatio(contentMode: .fill) } placeholder: {
                Image(systemName: "person.crop.circle.fill").resizable()
            }
        } else {
            Image(systemName: "person.crop.circle.fill").resizable()
        }
    }
}

@MainActor
final class EditProfileViewModel: ObservableObject {
    @Published var username = ""

    @Published var selectedImage: UIImage?

    @Published var isSaving = false
    @Published var errorMessage: String?

    private var didLoadInitialValues = false

    /// Mirrors editProfile.js's initial getDoc() call that populates the form fields.
    func load(from profile: AppUser?) {
        guard !didLoadInitialValues, let profile else { return }
        username = profile.username
        didLoadInitialValues = true
    }

    /// Mirrors editProfile.js's `edit()` function: updates the text fields,
    /// then — if a new photo was picked — uploads it and updates profileImageUrl.
    func save() async {
        errorMessage = nil
        isSaving = true
        defer { isSaving = false }

        do {
            try await AuthService.shared.updateUsername(username)

            if let selectedImage, let uid = AuthService.shared.currentUser?.uid {
                let url = try await StorageService.shared.uploadProfileImage(selectedImage, uid: uid)
                try await AuthService.shared.updateProfileImageURL(url)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

