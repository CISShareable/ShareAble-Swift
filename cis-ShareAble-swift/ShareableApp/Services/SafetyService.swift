import Foundation
import Combine
import FirebaseAuth
import FirebaseFirestore

/// Reporting and blocking, required by App Store Review Guideline 1.2 for
/// apps with user-generated content.
///
/// - Reports go to the `reports` collection. Clients can only create them;
///   school staff review them in the Firebase console (see
///   SECURITY_NOTES.md › "Handling reports"). Apple expects reports to be
///   acted on within 24 hours.
/// - Blocks live at `users/{uid}/blocked/{blockedUid}` and only the owner
///   can read them. Blocked users' listings and profiles are hidden from the
///   blocker everywhere in the app (ItemService filters them out).
@MainActor
final class SafetyService: ObservableObject {
    static let shared = SafetyService()
    private let db = Firestore.firestore()
    private init() {}

    struct BlockedUser: Identifiable, Hashable {
        let id: String        // blocked user's uid
        let username: String
    }

    @Published private(set) var blockedUsers: [BlockedUser] = []
    var blockedIds: Set<String> { Set(blockedUsers.map(\.id)) }

    func isBlocked(_ uid: String?) -> Bool {
        guard let uid else { return false }
        return blockedIds.contains(uid)
    }

    // MARK: - Blocking

    func loadBlocked(for uid: String) async {
        do {
            let snapshot = try await blockedCollection(uid).getDocuments()
            blockedUsers = snapshot.documents.map {
                BlockedUser(id: $0.documentID, username: $0.data()["username"] as? String ?? "")
            }
            .sorted { $0.username.localizedCaseInsensitiveCompare($1.username) == .orderedAscending }
        } catch {
            print("Couldn't load blocked users: \(error)")
        }
    }

    func clear() {
        blockedUsers = []
    }

    func block(userId: String, username: String) async throws {
        guard let me = AuthService.shared.currentUser?.uid, userId != me else { return }
        try await blockedCollection(me).document(userId).setData([
            "username": String(username.prefix(40)),
            "createdAt": FieldValue.serverTimestamp(),
        ])
        if !isBlocked(userId) {
            blockedUsers.append(BlockedUser(id: userId, username: username))
        }
    }

    func unblock(userId: String) async throws {
        guard let me = AuthService.shared.currentUser?.uid else { return }
        try await blockedCollection(me).document(userId).delete()
        blockedUsers.removeAll { $0.id == userId }
    }

    private func blockedCollection(_ uid: String) -> CollectionReference {
        db.collection("users").document(uid).collection("blocked")
    }

    // MARK: - Reporting

    enum ReportReason: String, CaseIterable, Identifiable {
        case inappropriate, harassment, spam, unsafe, other
        var id: String { rawValue }

        var label: String {
            switch self {
            case .inappropriate: return String(appLocalized: "Inappropriate or offensive")
            case .harassment: return String(appLocalized: "Harassment or bullying")
            case .spam: return String(appLocalized: "Spam or scam")
            case .unsafe: return String(appLocalized: "Unsafe or prohibited item")
            case .other: return String(appLocalized: "Something else")
            }
        }
    }

    enum ReportTarget {
        case item(id: String, ownerId: String)
        case user(id: String)

        var type: String {
            switch self {
            case .item: return "item"
            case .user: return "user"
            }
        }
        var targetId: String {
            switch self {
            case .item(let id, _): return id
            case .user(let id): return id
            }
        }
        var targetUserId: String {
            switch self {
            case .item(_, let ownerId): return ownerId
            case .user(let id): return id
            }
        }
    }

    /// Field names and limits must match the `reports` rule in firestore.rules.
    func report(_ target: ReportTarget, reason: ReportReason, details: String) async throws {
        guard let me = AuthService.shared.currentUser?.uid else {
            throw AuthService.AuthFlowError.notSignedIn
        }
        try await db.collection("reports").addDocument(data: [
            "reporterId": me,
            "targetType": target.type,
            "targetId": target.targetId,
            "targetUserId": target.targetUserId,
            "reason": reason.rawValue,
            "details": String(details.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000)),
            "status": "open",
            "createdAt": FieldValue.serverTimestamp(),
        ])
    }
}
