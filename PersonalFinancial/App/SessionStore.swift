import Foundation
import Observation
import PersonalFinancialKit

/// Who is signed in, plus the per-user data every screen needs (profile name,
/// base currency). The session itself is the BFF's httpOnly cookie, kept by
/// `HTTPCookieStorage.shared` across launches; `restore()` asks the BFF who we are.
@MainActor @Observable
final class SessionStore {
    enum State: Equatable {
        case checking
        case signedOut
        case signedIn(User)
    }

    private(set) var state: State = .checking
    private(set) var api: BFFAPI
    private(set) var serverURL: URL
    private(set) var profile: Profile?
    private(set) var preferences: Preferences = .default
    /// Shown on the login screen when the previous session ended on its own.
    var notice: String?
    /// Opened from the cached user because the BFF couldn't be reached at launch;
    /// expenses are saved offline until a call gets through.
    private(set) var isOfflineSession = false

    init() {
        let url = AppConfig.serverURL
        serverURL = url
        api = BFFAPI(client: APIClient(baseURL: url))
        SessionCookieVault.restore(for: url)
    }

    var user: User? {
        if case .signedIn(let user) = state { return user }
        return nil
    }

    /// Profile name when there is one, else the name used to sign in.
    var displayName: String {
        guard let user else { return "" }
        let full = profile?.fullName ?? ""
        return full.isEmpty ? user.name : full
    }

    // MARK: - Session

    /// At launch. With a previous user the app opens on their expenses right away
    /// (logging an expense shouldn't wait for the network) and the BFF session is
    /// checked in the background: gone → login, unreachable → offline mode.
    func restore() async {
        if let cached = SessionCache.user {
            preferences = Preferences(baseCurrency: SessionCache.baseCurrency ?? Preferences.default.baseCurrency)
            state = .signedIn(cached)
        } else {
            state = .checking
        }
        do {
            if let user = try await api.currentUser() {
                await signedIn(user)
            } else {
                signOutLocally(notice: SessionCache.user == nil ? nil : "Your session has expired. Please sign in again.")
            }
        } catch let error as APIError where error.isNetworkFailure && SessionCache.user != nil {
            // No connection at launch: stay with the last user so expenses can still be logged.
            isOfflineSession = true
            await SyncService.shared.signedIn(userId: SessionCache.user!.id, session: self)
        } catch {
            notice = (error as? APIError)?.errorDescription ?? error.localizedDescription
            state = .signedOut
        }
    }

    func login(_ credentials: LoginCredentials) async throws {
        let user = try await api.login(credentials)
        resetUserData()
        notice = nil
        await signedIn(user)
    }

    private func signedIn(_ user: User) async {
        isOfflineSession = false
        SessionCache.user = user
        SessionCookieVault.save(for: serverURL)
        state = .signedIn(user)
        await loadUserData()
        await SyncService.shared.signedIn(userId: user.id, session: self)
    }

    func logout() async {
        try? await api.logout()
        signOutLocally()
    }

    /// Forget the user (a 401 from any call means the BFF session is gone).
    func signOutLocally(notice: String? = nil) {
        resetUserData()
        isOfflineSession = false
        SessionCache.user = nil
        SessionCookieVault.clear(for: serverURL)
        SyncService.shared.signedOut()
        self.notice = notice
        state = .signedOut
    }

    /// Runs a BFF call; a 401 signs the user out, like the React app's interceptor.
    func run<T: Sendable>(_ operation: @Sendable (BFFAPI) async throws -> T) async throws -> T {
        do {
            return try await operation(api)
        } catch let error as APIError where error.isUnauthorized {
            signOutLocally(notice: "Your session has expired. Please sign in again.")
            throw error
        }
    }

    // MARK: - Server

    func setServerURL(_ url: URL?) {
        signOutLocally()
        AppConfig.setServerURL(url)
        serverURL = AppConfig.serverURL
        api = BFFAPI(client: APIClient(baseURL: serverURL))
    }

    // MARK: - Per-user data

    func setBaseCurrency(_ code: String) async throws {
        let previous = preferences
        preferences = Preferences(baseCurrency: code)               // optimistic, like the web app
        do {
            preferences = try await run { try await $0.updatePreferences(Preferences(baseCurrency: code)) }
            SessionCache.baseCurrency = preferences.baseCurrency
        } catch {
            preferences = previous
            throw error
        }
    }

    private func loadUserData() async {
        async let prefs = try? run { try await $0.preferences() }
        async let profile = try? run { try await $0.profile() }
        let (loadedPrefs, loadedProfile) = await (prefs, profile)
        guard user != nil else { return }                            // signed out meanwhile
        if let loadedPrefs {
            preferences = loadedPrefs
            SessionCache.baseCurrency = loadedPrefs.baseCurrency
        }
        self.profile = loadedProfile ?? nil
    }

    private func resetUserData() {
        profile = nil
        preferences = .default
    }
}
