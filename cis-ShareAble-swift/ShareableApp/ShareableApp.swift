import SwiftUI
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        FirebaseApp.configure()
        #if DEBUG
        connectToLocalEmulatorsIfRequested()
        #endif
        return true
    }

    #if DEBUG
    /// Debug builds only: launch with the environment variable
    /// USE_FIREBASE_EMULATOR=1 (in Xcode: Scheme › Run › Arguments, or
    /// `SIMCTL_CHILD_USE_FIREBASE_EMULATOR=1 xcrun simctl launch …`) to talk
    /// to a local `firebase emulators:start` instead of the live project.
    /// That runs firestore.rules / storage.rules from this repo against
    /// throwaway data and test accounts. Must run before any other Firebase use.
    private func connectToLocalEmulatorsIfRequested() {
        guard ProcessInfo.processInfo.environment["USE_FIREBASE_EMULATOR"] == "1" else { return }
        let host = "127.0.0.1"
        Auth.auth().useEmulator(withHost: host, port: 9099)
        let settings = Firestore.firestore().settings
        settings.host = "\(host):8080"
        settings.isSSLEnabled = false
        settings.cacheSettings = MemoryCacheSettings()
        Firestore.firestore().settings = settings
        Storage.storage().useEmulator(withHost: host, port: 9199)
        print("⚠️ Using local Firebase emulators")
    }
    #endif
}

@main
struct ShareableApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var authService = AuthService.shared
    @StateObject private var languageManager = LanguageManager.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(authService)
                .environmentObject(languageManager)
                .environment(\.locale, languageManager.language.locale)
                // Rebuild the view tree when the language changes so every
                // already-rendered string is re-resolved.
                .id(languageManager.language)
                .tint(.brandGreen)
        }
    }
}

