import FirebaseFirestore

/// Mirrors the `users/{uid}` Firestore document.
///
/// This document is readable by every signed-in user, so it holds only
/// public profile data. Email and phone number are deliberately NOT stored
/// here any more: the signed-in user's own email comes from Firebase Auth
/// (`AuthService.currentUser?.email`), and phone numbers are no longer
/// collected at all. Older documents may still contain `email`/`phone`;
/// AuthService removes them from your own document when you sign in.
struct AppUser: Codable, Identifiable {
    @DocumentID var id: String?          // Firestore doc ID == Firebase Auth uid

    var username: String
    var userId: String                   // duplicated in JS; kept for compatibility
    var yearLevel: Int?

    var profileImageUrl: String?

    /// True if this (legacy) document still contains private contact fields
    /// that should be deleted. Decoded only; never encoded.
    private(set) var hasLegacyContactFields = false

    enum CodingKeys: String, CodingKey {
        case id
        case username
        case userId
        case yearLevel
        case profileImageUrl
        case email
        case phone
        case rating
        case ratingSum
        case ratingCount
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        _id = try container.decode(DocumentID<String>.self, forKey: .id)
        username = try container.decodeIfPresent(String.self, forKey: .username) ?? ""
        userId = try container.decodeIfPresent(String.self, forKey: .userId) ?? ""
        yearLevel = try container.decodeFlexibleInt(forKey: .yearLevel)
        profileImageUrl = try container.decodeIfPresent(String.self, forKey: .profileImageUrl)
        // Legacy fields: email/phone (private data in a public doc) and the
        // forgeable rating aggregate. AuthService deletes them on sign-in.
        hasLegacyContactFields = [.email, .phone, .rating, .ratingSum, .ratingCount].contains { container.contains($0) }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        // `id` is the document ID, not a field. Encoding it would add an
        // "id" field, which firestore.rules rejects on create.
        try container.encode(username, forKey: .username)
        try container.encode(userId, forKey: .userId)
        try container.encodeIfPresent(yearLevel, forKey: .yearLevel)
        try container.encodeIfPresent(profileImageUrl, forKey: .profileImageUrl)
    }

    init(
        id: String? = nil,
        username: String,
        userId: String,
        yearLevel: Int? = nil,
        profileImageUrl: String? = nil
    ) {
        self._id = DocumentID(wrappedValue: id)
        self.username = username
        self.userId = userId
        self.yearLevel = yearLevel
        self.profileImageUrl = profileImageUrl
    }
}
private extension KeyedDecodingContainer where K == AppUser.CodingKeys {
    /// Accepts Int, Double, or a numeric String for the given key.
    /// Note: `try?` flattens nested optionals in Swift 5+, so `value` below
    /// is already the unwrapped, non-optional type — no `.map`/`.flatMap` needed.
    func decodeFlexibleInt(forKey key: K) throws -> Int? {
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(Double.self, forKey: key) { return Int(value) }
        if let value = try? decodeIfPresent(String.self, forKey: key) { return Int(value) }
        return nil
    }

    /// Accepts Double, Int, or a numeric String for the given key.
    func decodeFlexibleDouble(forKey key: K) throws -> Double? {
        if let value = try? decodeIfPresent(Double.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return Double(value) }
        if let value = try? decodeIfPresent(String.self, forKey: key) { return Double(value) }
        return nil
    }
}
