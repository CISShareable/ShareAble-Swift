import Foundation
import Combine
import FirebaseAuth
import FirebaseFirestore

/// Replaces login.js, signup.js, changePassword.js, changePassword_login.js.
/// Single source of truth for the current auth state; SwiftUI views observe this.
///
/// Note: the checks here are for a good user experience only. The real
/// enforcement (CIS domain, verified email, who may write what) lives in
/// firestore.rules / storage.rules at the repo root.
@MainActor
final class AuthService: ObservableObject {
    static let shared = AuthService()

    @Published var currentUser: FirebaseAuth.User?
    @Published var currentUserProfile: AppUser?
    @Published var isLoading = true
    @Published var profileLoadError: String?
    /// Mirrors `currentUser.isEmailVerified`; republished so the UI updates
    /// after `reloadVerificationStatus()`.
    @Published private(set) var isEmailVerified = false
    /// Set right after sign-up, which sends the first verification email.
    private(set) var justSentVerificationEmail = false

    private var authHandle: AuthStateDidChangeListenerHandle?
    private let db = Firestore.firestore()

    private init() {
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in
                guard let self else { return }
                self.currentUser = user
                self.isEmailVerified = user?.isEmailVerified ?? false
                if let user, user.isEmailVerified {
                    await self.fetchProfile(uid: user.uid)
                } else {
                    self.currentUserProfile = nil
                }
                self.isLoading = false
            }
        }
    }

    deinit {
        if let authHandle {
            Auth.auth().removeStateDidChangeListener(authHandle)
        }
    }

    var isSignedIn: Bool { currentUser != nil }

    /// The signed-in user's own email, from Firebase Auth (not Firestore).
    var currentEmail: String? { currentUser?.email }

    func fetchProfile(uid: String) async {
        do {
            let snapshot = try await db.collection("users").document(uid).getDocument()
            let profile = try snapshot.data(as: AppUser.self)
            currentUserProfile = profile
            profileLoadError = nil
            if profile.hasLegacyContactFields {
                await removeLegacyContactFields(uid: uid)
            }
        } catch {
            print("Error fetching user profile: \(error)")
            profileLoadError = error.localizedDescription
        }
    }

    /// Older accounts stored email and phone in the publicly readable
    /// profile document. Delete them the first time the owner signs in.
    private func removeLegacyContactFields(uid: String) async {
        do {
            try await db.collection("users").document(uid).updateData([
                "email": FieldValue.delete(),
                "phone": FieldValue.delete(),
                "rating": FieldValue.delete(),
                "ratingSum": FieldValue.delete(),
                "ratingCount": FieldValue.delete(),
            ])
        } catch {
            print("Couldn't remove legacy contact fields: \(error)")
        }
    }

    // MARK: - Email rules

    enum AuthFlowError: LocalizedError {
        case invalidEmailDomain
        case invalidEmailFormat
        case notSignedIn

        var errorDescription: String? {
            switch self {
            case .invalidEmailDomain:
                return String(appLocalized: "Please use a CIS affiliated email to register an account.")
            case .invalidEmailFormat:
                return String(appLocalized: "Invalid email format. Please use a valid CIS email.")
            case .notSignedIn:
                return String(appLocalized: "You must be logged in to do that.")
            }
        }
    }

    /// Exactly `something@cis.edu.hk` or `something@student.cis.edu.hk`.
    /// (The old check used `contains`, which also accepted addresses like
    /// `x@student.cis.edu.hk.example.com`.) Keep in sync with firestore.rules.
    nonisolated static func isCISEmail(_ email: String) -> Bool {
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized.range(
            of: #"^[a-z0-9._%+\-]+@(student\.)?cis\.edu\.hk$"#,
            options: .regularExpression
        ) != nil
    }

    // MARK: - Sign up
    // Mirrors signup.js: validates a CIS email, derives yearLevel from the
    // graduation year encoded in the email, writes the public profile doc,
    // then sends a verification email. The app stays on the "verify your
    // email" screen until the link is clicked.

    func signUp(username: String, email: String, password: String) async throws {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.isCISEmail(email) else { throw AuthFlowError.invalidEmailDomain }
        let yearLevel = Self.yearLevel(fromEmail: email)
        // Staff addresses (@cis.edu.hk) don't encode a graduation year.
        if email.hasSuffix("@student.cis.edu.hk"), yearLevel == nil {
            throw AuthFlowError.invalidEmailFormat
        }

        let result = try await Auth.auth().createUser(withEmail: email, password: password)
        let uid = result.user.uid

        let userDoc = AppUser(
            id: uid,
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            userId: uid,
            yearLevel: yearLevel
        )
        try db.collection("users").document(uid).setData(from: userDoc)
        try await result.user.sendEmailVerification()
        justSentVerificationEmail = true
    }

    /// Ported from calcYearLevWithGradYear in signup.js.
    /// NOTE: this assumes the graduation year is embedded in the email
    /// local-part immediately before "@", e.g. "jsmith2027@student.cis.edu.hk".
    private static func yearLevel(fromEmail email: String) -> Int? {
        guard let atIndex = email.firstIndex(of: "@") else { return nil }
        let localPart = email[..<atIndex]
        guard localPart.count >= 4 else { return nil }
        let gradYearString = localPart.suffix(4)
        guard let gradYear = Int(gradYearString) else { return nil }

        let calendar = Calendar.current
        let now = Date()
        let currentMonth = calendar.component(.month, from: now) - 1 // JS getMonth() is 0-indexed
        let currentYear = calendar.component(.year, from: now)

        if currentMonth >= 7 {
            return 14 - (gradYear - currentYear)
        } else {
            return 13 - (gradYear - currentYear)
        }
    }

    // MARK: - Email verification

    func resendVerificationEmail() async throws {
        guard let user = currentUser else { throw AuthFlowError.notSignedIn }
        try await user.sendEmailVerification()
    }

    /// Call after the user says they've clicked the link. Reloads the user
    /// and forces a fresh ID token so Firestore rules see
    /// `email_verified == true` straight away.
    func reloadVerificationStatus() async throws {
        guard let user = Auth.auth().currentUser else { throw AuthFlowError.notSignedIn }
        try await user.reload()
        _ = try await user.getIDTokenResult(forcingRefresh: true)
        let refreshed = Auth.auth().currentUser
        currentUser = refreshed
        isEmailVerified = refreshed?.isEmailVerified ?? false
        if let refreshed, refreshed.isEmailVerified {
            await fetchProfile(uid: refreshed.uid)
        }
    }

    // MARK: - Sign in / out

    func signIn(email: String, password: String) async throws {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isCISEmail(email) else { throw AuthFlowError.invalidEmailDomain }
        try await Auth.auth().signIn(withEmail: email, password: password)
    }

    func signOut() throws {
        try Auth.auth().signOut()
    }

    func sendPasswordReset(email: String) async throws {
        try await Auth.auth().sendPasswordReset(withEmail: email)
    }

    // MARK: - Edit profile
    // Only the username and photo are editable. Email can't be changed here
    // (it's your verified school login), and phone numbers are no longer
    // collected.

    func updateUsername(_ username: String) async throws {
        guard let uid = currentUser?.uid else { throw AuthFlowError.notSignedIn }
        try await db.collection("users").document(uid).updateData([
            "username": username.trimmingCharacters(in: .whitespacesAndNewlines),
        ])
        await fetchProfile(uid: uid)
    }

    func updateProfileImageURL(_ url: URL) async throws {
        guard let uid = currentUser?.uid else { throw AuthFlowError.notSignedIn }
        let previous = currentUserProfile?.profileImageUrl
        try await db.collection("users").document(uid).updateData([
            "profileImageUrl": url.absoluteString
        ])
        if let previous, previous != url.absoluteString {
            await StorageService.shared.deleteOwnProfileImage(urlString: previous, uid: uid)
        }
        await fetchProfile(uid: uid)
    }
}
