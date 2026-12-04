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
    @Published private(set) var justSentVerificationEmail = false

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
            let ref = db.collection("users").document(uid)
            var snapshot = try await ref.getDocument()
            if !snapshot.exists {
                // Account exists in Auth but its profile was never written
                // (e.g. a sign-up whose profile write failed). Recreate a
                // basic one rather than leaving the user stuck.
                let email = currentUser?.email ?? ""
                let fallbackName = String(email.split(separator: "@").first ?? "User")
                let profile = AppUser(id: uid, username: fallbackName, userId: uid,
                                      yearLevel: Self.yearLevel(fromEmail: email))
                try await ref.setData(try Firestore.Encoder().encode(profile))
                snapshot = try await ref.getDocument()
            }
            let profile = try snapshot.data(as: AppUser.self)
            currentUserProfile = profile
            profileLoadError = nil
            await SafetyService.shared.loadBlocked(for: uid)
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
        case notCISLogin
        case invalidEmailFormat
        case notSignedIn

        var errorDescription: String? {
            switch self {
            case .invalidEmailDomain:
                return String(appLocalized: "Please use a CIS affiliated email to register an account.")
            case .notCISLogin:
                return String(appLocalized: "Please log in with your CIS email address.")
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
        // Awaited (the old fire-and-forget `setData(from:)` hid failures,
        // leaving an account with no profile and the app stuck on
        // "Couldn't load your profile").
        do {
            let data = try Firestore.Encoder().encode(userDoc)
            try await db.collection("users").document(uid).setData(data)
        } catch {
            // Don't leave a half-created account behind.
            try? await result.user.delete()
            throw error
        }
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
        guard Self.isCISEmail(email) else { throw AuthFlowError.notCISLogin }
        try await Auth.auth().signIn(withEmail: email, password: password)
    }

    func signOut() throws {
        try Auth.auth().signOut()
        SafetyService.shared.clear()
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
        let newName = username.trimmingCharacters(in: .whitespacesAndNewlines)
        try await db.collection("users").document(uid).updateData(["username": newName])

        // Listings store a copy of the owner's name; update those too so
        // they don't keep showing the old one. firestore.rules only allows
        // this when the new value matches the (just-updated) profile.
        do {
            let mine = try await db.collection("items").whereField("userId", isEqualTo: uid).getDocuments()
            let stale = mine.documents.filter { ($0.data()["username"] as? String) != newName }
            for chunk in stride(from: 0, to: stale.count, by: 400).map({ Array(stale[$0..<min($0 + 400, stale.count)]) }) {
                let batch = db.batch()
                chunk.forEach { batch.updateData(["username": newName], forDocument: $0.reference) }
                try await batch.commit()
            }
        } catch {
            print("Couldn't update username on listings: \(error)")
        }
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

    // MARK: - Delete account
    // Required by App Store Review Guideline 5.1.1(v): apps that let people
    // create an account must let them delete it from inside the app.

    enum DeleteAccountError: LocalizedError {
        case wrongPassword
        var errorDescription: String? {
            String(appLocalized: "That password is incorrect.")
        }
    }

    /// Permanently deletes the signed-in user's account and data:
    /// their listings (and photos), any open reservations they hold, their
    /// block list, profile photo and profile, then the sign-in account.
    ///
    /// The password is re-checked first: Firebase requires a recent sign-in
    /// to delete an account, and it confirms the person really means it.
    /// Data is removed before the Auth account because once that is gone the
    /// security rules no longer let the client touch any of it.
    func deleteAccount(password: String) async throws {
        guard let user = Auth.auth().currentUser, let email = user.email else {
            throw AuthFlowError.notSignedIn
        }
        do {
            let credential = EmailAuthProvider.credential(withEmail: email, password: password)
            try await user.reauthenticate(with: credential)
        } catch {
            let code = AuthErrorCode(rawValue: (error as NSError).code)
            if code == .wrongPassword || code == .invalidCredential {
                throw DeleteAccountError.wrongPassword
            }
            throw error
        }

        let uid = user.uid
        let items = db.collection("items")

        // 1. Own listings and their photos.
        for doc in try await items.whereField("userId", isEqualTo: uid).getDocuments().documents {
            let imageUrl = doc.data()["itemImageUrl"] as? String ?? ""
            try await doc.reference.delete()
            await StorageService.shared.deleteOwnImage(urlString: imageUrl, uid: uid)
        }

        // 2. Release items this user has reserved but not yet received.
        for doc in try await items.whereField("reserved", isEqualTo: uid).getDocuments().documents
        where (doc.data()["closed"] as? Bool) != true {
            try await doc.reference.updateData([
                "reserved": FieldValue.delete(),
                "reservedName": FieldValue.delete(),
            ])
        }

        // 3. Block list, profile photo, profile.
        let profileRef = db.collection("users").document(uid)
        for doc in try await profileRef.collection("blocked").getDocuments().documents {
            try await doc.reference.delete()
        }
        if let photo = currentUserProfile?.profileImageUrl {
            await StorageService.shared.deleteOwnImage(urlString: photo, uid: uid)
        }
        try await profileRef.delete()

        // 4. The sign-in account. This also signs the user out, which
        //    returns the app to the login screen via the auth listener.
        try await user.delete()
        SafetyService.shared.clear()
        currentUserProfile = nil
    }
}

