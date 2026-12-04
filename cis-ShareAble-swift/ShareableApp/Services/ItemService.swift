import Foundation
import Combine
import FirebaseFirestore

/// Firestore query/update logic
@MainActor
final class ItemService: ObservableObject {
    static let shared = ItemService()
    private let db = Firestore.firestore()
    private init() {}

    // MARK: - Read

    /// home.js: loads the feed of items.
    func fetchAllItems() async throws -> [DonationItem] {
        let snapshot = try await db.collection("items").getDocuments()
        return snapshot.documents.compactMap { try? $0.data(as: DonationItem.self) }
    }

    /// Feed/search version of fetchAllItems: hides listings from users the
    /// signed-in user has blocked (SafetyService).
    func fetchFeedItems() async throws -> [DonationItem] {
        let blocked = SafetyService.shared.blockedIds
        return try await fetchAllItems().filter { !blocked.contains($0.userId) }
    }

    /// product_info.js: single item by ID.
    func fetchItem(id: String) async throws -> DonationItem? {
        let doc = try await db.collection("items").document(id).getDocument()
        return try doc.data(as: DonationItem.self)
    }

    /// another_profile.js / profile.js: items belonging to a given user.
    func fetchItems(forUserId userId: String) async throws -> [DonationItem] {
        let snapshot = try await db.collection("items")
            .whereField("userId", isEqualTo: userId)
            .getDocuments()
        return snapshot.documents.compactMap { try? $0.data(as: DonationItem.self) }
    }

    /// result.js: filters open (non-closed) items by name OR category matching
    /// a free-text query. Mirrors the `searchValue` branch in result.js exactly
    /// (case-insensitive substring match against name and category).
    func searchItems(byNameOrCategory query: String) async throws -> [DonationItem] {
        let all = try await fetchFeedItems()
        let lowered = query.lowercased()
        return all.filter { item in
            !item.closed &&
            (item.name.lowercased().contains(lowered) ||
             item.category.lowercased().contains(lowered))
        }
    }

    /// result.js: filters open items by an exact category tap (Books, Clothing, etc).
    /// Mirrors the `filterValue` branch in result.js.
    func fetchItems(inCategory category: String) async throws -> [DonationItem] {
        let all = try await fetchFeedItems()
        let lowered = category.lowercased()
        return all.filter { !$0.closed && $0.category.lowercased().contains(lowered) }
    }

    /// another_profile.js "reservations" section: items this user reserved
    /// and that have since been closed out (i.e. completed donations received).
    func fetchCompletedReservations(forUserId userId: String) async throws -> [DonationItem] {
        let all = try await fetchAllItems()
        return all.filter { $0.reserved == userId && $0.closed }
    }
    
    /// Items this user has reserved but which the owner hasn't closed out yet.
        /// Used on the person's own profile so they can find their way back to an
        /// active reservation (e.g. to cancel it) without hunting through search.
        func fetchActiveReservations(forUserId userId: String) async throws -> [DonationItem] {
            let all = try await fetchAllItems()
            return all.filter { $0.reserved == userId && !$0.closed }
        }

        /// Filters open items to those matching a given year level, using
        /// DonationItem.matchesYearLevel — items with no suggested range set are
        /// treated as suitable for any year level, so they still show up here.
        func fetchItems(forYearLevel year: Int) async throws -> [DonationItem] {
            let all = try await fetchFeedItems()
            return all.filter { !$0.closed && $0.matchesYearLevel(year) }
        }

    /// Fetches a single user profile by uid — used by AnotherProfileView.
    func fetchUser(id: String) async throws -> AppUser? {
        let doc = try await db.collection("users").document(id).getDocument()
        return try doc.data(as: AppUser.self)
    }

    /// result.js "Users" category: browse all user profiles instead of items.
    func fetchAllUsers() async throws -> [AppUser] {
        let snapshot = try await db.collection("users").getDocuments()
        let blocked = SafetyService.shared.blockedIds
        return snapshot.documents
            .compactMap { try? $0.data(as: AppUser.self) }
            .filter { !blocked.contains($0.id ?? $0.userId) }
    }

    // MARK: - Write

    /// upload.js: create a new donation item. Caller uploads the image first
    /// via StorageService, then passes the resulting URL in here.
    func createItem(_ item: DonationItem) async throws {
        // Awaited, so a rejected write surfaces as an error instead of the
        // UI reporting "Item uploaded!" for an item that was never saved.
        _ = try await db.collection("items").addDocument(data: Firestore.Encoder().encode(item))
    }

    /// Owner removes their own listing (and its photo, if it lives in their
    /// own Storage folder). firestore.rules only allows the owner to delete.
    func deleteItem(_ item: DonationItem) async throws {
        guard let id = item.id else { return }
        try await db.collection("items").document(id).delete()
        await StorageService.shared.deleteOwnImage(urlString: item.itemImageUrl, uid: item.userId)
    }

    // MARK: - State transitions (product_info.js button logic)

    enum ReserveError: LocalizedError {
        case unavailable
        var errorDescription: String? {
            String(appLocalized: "Sorry, this item has already been reserved or closed.")
        }
    }

    /// Reserves inside a transaction so two people tapping "Reserve" at the
    /// same time can't overwrite each other, and an owner can't reserve
    /// their own item.
    func reserve(itemId: String, byUserId userId: String, reserverName: String) async throws {
        let itemRef = db.collection("items").document(itemId)
        _ = try await db.runTransaction { transaction, errorPointer -> Any? in
            do {
                let item = try transaction.getDocument(itemRef).data(as: DonationItem.self)
                guard !item.closed, item.reserved == nil, item.userId != userId else {
                    throw ReserveError.unavailable
                }
                transaction.updateData([
                    "reserved": userId,
                    "reservedName": reserverName,
                ], forDocument: itemRef)
            } catch {
                errorPointer?.pointee = error as NSError
            }
            return nil
        }
    }

    func cancelReservation(itemId: String) async throws {
        try await db.collection("items").document(itemId).updateData([
            "reserved": FieldValue.delete(),
            "reservedName": FieldValue.delete(),
        ])
    }

    func closeItem(itemId: String) async throws {
        try await db.collection("items").document(itemId).updateData([
            "closed": true
        ])
    }

    enum RatingError: LocalizedError {
        case invalidRating, notAllowed, alreadyRated
        var errorDescription: String? {
            switch self {
            case .invalidRating: return String(appLocalized: "Please choose a rating from 1 to 5 stars.")
            case .notAllowed: return String(appLocalized: "Only the person who received this item can rate it, after it has been closed.")
            case .alreadyRated: return String(appLocalized: "This item has already been rated.")
            }
        }
    }

    /// Submits a rating for a completed donation.
    ///
    /// The previous version read and wrote the *owner's* user document first
    /// and only then the item. If the owner's profile couldn't be written
    /// (Firestore rules normally only let a user edit their own profile) the
    /// whole call threw before the item was ever marked as rated — so rating
    /// silently did nothing. It also had no guard against rating twice.
    ///
    /// Now only the item is written, inside a transaction that re-checks the
    /// item is closed, reserved by this user and not yet rated (firestore.rules
    /// enforces the same). A user's overall rating is computed from their
    /// rated items (averageRating(of:)) rather than stored on their profile,
    /// where anyone could have overwritten it.
    func submitRating(itemId: String, raterUserId: String, rating: Int) async throws {
        guard (1...5).contains(rating) else { throw RatingError.invalidRating }
        let itemRef = db.collection("items").document(itemId)

        _ = try await db.runTransaction { transaction, errorPointer -> Any? in
            do {
                let snapshot = try transaction.getDocument(itemRef)
                let item = try snapshot.data(as: DonationItem.self)
                guard item.closed, item.reserved == raterUserId, item.userId != raterUserId else {
                    throw RatingError.notAllowed
                }
                guard (item.rating ?? 0) < 1 else { throw RatingError.alreadyRated }
                transaction.updateData(["rating": rating], forDocument: itemRef)
            } catch {
                errorPointer?.pointee = error as NSError
            }
            return nil
        }
    }

    /// Average of the per-item ratings on a user's listings, or nil if none
    /// have been rated. Used for display so it doesn't depend on the
    /// denormalized aggregate on the user document.
    nonisolated static func averageRating(of items: [DonationItem]) -> Double? {
        let ratings = items.compactMap(\.rating).filter { $0 >= 1 }
        guard !ratings.isEmpty else { return nil }
        return Double(ratings.reduce(0, +)) / Double(ratings.count)
    }
}
