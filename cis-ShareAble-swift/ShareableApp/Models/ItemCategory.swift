import Foundation

/// Single source of truth for item categories, used by both UploadView's
/// picker and SearchView's "Browse by category" tiles. Previously these two
/// screens had separate, mismatched category lists (Upload offered
/// "Electronics"/"Furniture"/"Other", Search only knew about a different set)
/// — this fixes that by giving both screens the same list.
///
/// `id` is the raw value stored in the `category` field on `items/{itemId}`
/// documents — keep this stable, since changing it would orphan existing
/// items under a category nothing selects for anymore. `displayName` is
/// purely presentational and safe to reword any time.
struct ItemCategory: Identifiable, Hashable {
    let id: String

    /// Localized label. Computed (not stored) so it follows the current
    /// in-app language each time it's read.
    var displayName: String {
        switch id {
        case "Books": return String(appLocalized: "Books")
        case "Clothing": return String(appLocalized: "Clothing")
        case "Educational": return String(appLocalized: "Educational")
        case "Food": return String(appLocalized: "Food")
        case "ForChildren": return String(appLocalized: "For Children")
        case "SportsEquipment": return String(appLocalized: "Sports Equipment")
        case "Toys": return String(appLocalized: "Toys")
        case "Furniture": return String(appLocalized: "Furniture")
        case "Electronics": return String(appLocalized: "Electronics")
        case "Stationery": return String(appLocalized: "Stationery")
        case "HouseholdItems": return String(appLocalized: "Household Items")
        case "Others": return String(appLocalized: "Others")
        default: return id
        }
    }

    static let all: [ItemCategory] = [
        "Books", "Clothing", "Educational", "Food", "ForChildren", "SportsEquipment",
        "Toys", "Furniture", "Electronics", "Stationery", "HouseholdItems", "Others",
    ].map { ItemCategory(id: $0) }

    /// Looks up the display name for a raw category id stored in Firestore.
    /// Falls back to the raw id itself for any legacy/unrecognized value
    /// already sitting in the database, so nothing renders blank.
    static func displayName(for id: String) -> String {
        ItemCategory(id: id).displayName
    }
}
