import Foundation
import FirebaseCore
import FirebaseStorage
import UIKit

/// Replaces the uploadBytesResumable / getDownloadURL logic duplicated in
/// upload.js and editProfile.js.
///
/// Uploads go to `items/{uid}/{uuid}.jpg` and `profile/{uid}/{uuid}.jpg`, so
/// storage.rules can restrict each user to writing only their own folder.
/// Images are downscaled and re-encoded as JPEG before upload so they stay
/// well under the 5 MB limit those rules enforce.
final class StorageService {
    static let shared = StorageService()
    private let storage = Storage.storage()
    private init() {}

    /// Keep in sync with storage.rules.
    static let maxUploadBytes = 5 * 1024 * 1024
    private static let maxPixelDimension: CGFloat = 1600

    enum StorageError: LocalizedError {
        case invalidImage
        case notSignedIn
        var errorDescription: String? {
            switch self {
            case .invalidImage:
                return String(appLocalized: "Couldn't process that image. Please try a different photo.")
            case .notSignedIn:
                return String(appLocalized: "You must be logged in to do that.")
            }
        }
    }

    /// Uploads a donation item photo for the signed-in user.
    func uploadItemImage(_ image: UIImage, uid: String) async throws -> URL {
        try await upload(image: image, folder: "items/\(uid)")
    }

    /// Uploads a profile photo for the signed-in user.
    func uploadProfileImage(_ image: UIImage, uid: String) async throws -> URL {
        try await upload(image: image, folder: "profile/\(uid)")
    }

    /// Best-effort delete of a replaced profile photo. Only touches files in
    /// this user's own `profile/{uid}/` folder in our bucket.
    func deleteOwnProfileImage(urlString: String, uid: String) async {
        await deleteOwnImage(urlString: urlString, uid: uid)
    }

    /// Best-effort delete of one of the user's own uploads (items/{uid}/… or
    /// profile/{uid}/…). Anything else, including legacy flat paths, is left
    /// alone — storage.rules wouldn't allow it anyway.
    func deleteOwnImage(urlString: String, uid: String) async {
        guard ImageURLPolicy.isTrusted(urlString) else { return }
        let ref = storage.reference(forURL: urlString)
        guard ref.fullPath.hasPrefix("profile/\(uid)/") || ref.fullPath.hasPrefix("items/\(uid)/") else { return }
        do {
            try await ref.delete()
        } catch {
            print("Couldn't delete image: \(error)")
        }
    }

    private func upload(image: UIImage, folder: String) async throws -> URL {
        guard let data = Self.preparedJPEG(from: image) else {
            throw StorageError.invalidImage
        }
        let ref = storage.reference().child("\(folder)/\(UUID().uuidString).jpg")

        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"

        _ = try await ref.putDataAsync(data, metadata: metadata)
        return try await ref.downloadURL()
    }

    /// Downscales to at most 1600 px on the long edge and JPEG-encodes,
    /// lowering quality until it fits under maxUploadBytes.
    private static func preparedJPEG(from image: UIImage) -> Data? {
        let longest = max(image.size.width, image.size.height)
        let scale = longest > maxPixelDimension ? maxPixelDimension / longest : 1
        let targetSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        for quality in [0.8, 0.6, 0.4, 0.25] as [CGFloat] {
            if let data = resized.jpegData(compressionQuality: quality), data.count < maxUploadBytes {
                return data
            }
        }
        return nil
    }
}

/// Image URLs are stored in Firestore documents that other users can write,
/// so never load them blindly: an attacker could point them at any server
/// (e.g. a tracking pixel that logs every viewer's IP address). Only
/// download URLs from this project's own Firebase Storage bucket are loaded.
/// firestore.rules enforces the same prefix on writes.
enum ImageURLPolicy {
    private static var bucket: String? {
        FirebaseApp.app()?.options.storageBucket
    }

    static func isTrusted(_ urlString: String?) -> Bool {
        trustedURL(urlString) != nil
    }

    /// Returns the URL only if it's an HTTPS Firebase Storage download URL
    /// for our bucket; otherwise nil (the view shows its placeholder).
    static func trustedURL(_ urlString: String?) -> URL? {
        guard let urlString, let bucket,
              let components = URLComponents(string: urlString),
              components.percentEncodedPath.hasPrefix("/v0/b/\(bucket)/o/")
        else { return nil }
        if components.scheme == "https", components.host == "firebasestorage.googleapis.com" {
            return components.url
        }
        #if DEBUG
        // Local Storage emulator (see AppDelegate.connectToLocalEmulatorsIfRequested).
        if ProcessInfo.processInfo.environment["USE_FIREBASE_EMULATOR"] == "1",
           components.scheme == "http", components.host == "127.0.0.1", components.port == 9199 {
            return components.url
        }
        #endif
        return nil
    }
}
