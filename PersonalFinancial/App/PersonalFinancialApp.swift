import SwiftUI

@main
struct PersonalFinancialApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var session: SessionStore

    init() {
        #if DEBUG
        // UI tests start signed out with default quick-entry choices.
        if ProcessInfo.processInfo.arguments.contains("-PFResetState") {
            HTTPCookieStorage.shared.cookies?.forEach(HTTPCookieStorage.shared.deleteCookie)
            ["lastCategory", "lastCurrency", "cachedUser", "cachedBaseCurrency"].forEach(UserDefaults.standard.removeObject(forKey:))
            SessionCookieVault.clearAll()
            try? FileManager.default.removeItem(at: URL.applicationSupportDirectory.appending(path: "outbox.json"))
        }
        #endif
        _session = State(initialValue: SessionStore())
    }

    /// DEBUG `-PFForceDark` (screenshots; the headless simulator ignores `simctl ui appearance`).
    private static var forcedColorScheme: ColorScheme? {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-PFForceDark") ? .dark : nil
        #else
        nil
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .tint(.brand)
                .preferredColorScheme(Self.forcedColorScheme)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await SyncService.shared.syncNow() } }
                }
        }
    }
}
