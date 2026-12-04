import Foundation

/// The wanaka_bff endpoints the app uses — the same contracts as the React app
/// (`src/features/*/api.ts`), relative to the API root (e.g. `…:4000/api`).
public struct BFFAPI: Sendable {
    public let client: APIClient

    public init(client: APIClient) { self.client = client }

    // MARK: Auth (cookie session)

    /// POST /auth/login → 200 { user } + `wanaka_session` cookie.
    public func login(_ credentials: LoginCredentials) async throws -> User {
        do {
            let response: UserEnvelope = try await client.send("POST", "auth/login", body: credentials)
            return response.user.toUser()
        } catch let error as APIError {
            if error.status == 401 {
                throw APIError(status: 401, code: error.code, message: "Incorrect username or password")
            }
            if error.status == nil || (error.status ?? 0) >= 500 {
                throw APIError(status: error.status, code: error.code,
                               message: "The sign-in service is unavailable right now. Please try again in a moment.")
            }
            throw error
        }
    }

    /// GET /auth/me → the session user, or nil when signed out (401).
    public func currentUser() async throws -> User? {
        do {
            let response: UserEnvelope = try await client.get("auth/me")
            return response.user.toUser()
        } catch let error as APIError where error.isUnauthorized {
            return nil
        }
    }

    /// POST /auth/logout (clears the cookie server-side).
    public func logout() async throws {
        try await client.sendIgnoringBody("POST", "auth/logout", body: Optional<String>.none)
    }

    // MARK: Profile

    /// GET /profile → nil when the user has no profile yet (404).
    public func profile() async throws -> Profile? {
        do {
            return try await client.get("profile")
        } catch let error as APIError where error.status == 404 {
            return nil
        }
    }

    // MARK: Expenses (wanaka_financial via the BFF)

    /// GET /expenses?from=&to= (inclusive), newest date first.
    public func expenses(from: String, to: String) async throws -> [Expense] {
        try await client.get("expenses", query: [URLQueryItem(name: "from", value: from), URLQueryItem(name: "to", value: to)])
    }

    public func createExpense(_ input: ExpenseInput) async throws -> Expense {
        try await client.send("POST", "expenses", body: input)
    }

    /// PATCH /expenses/{id} with every field (same as the React app).
    public func updateExpense(id: String, _ input: ExpenseInput) async throws -> Expense {
        try await client.send("PATCH", "expenses/\(id)", body: input)
    }

    public func deleteExpense(id: String) async throws {
        try await client.sendIgnoringBody("DELETE", "expenses/\(id)", body: Optional<String>.none)
    }

    // MARK: Preferences and FX

    public func preferences() async throws -> Preferences {
        try await client.get("preferences")
    }

    public func updatePreferences(_ preferences: Preferences) async throws -> Preferences {
        try await client.send("PUT", "preferences", body: preferences)
    }

    /// GET /fx/rates?base= (the BFF's configured sample rates for now).
    public func fxRates(base: String) async throws -> FxRates {
        try await client.get("fx/rates", query: [URLQueryItem(name: "base", value: base)])
    }
}

// MARK: - BFF user mapping

struct UserEnvelope: Decodable {
    let user: BFFUser
}

/// What the BFF knows about the user: wanaka_authentication returns only a JWT,
/// so this is its claims (`sub`…) plus `id` (= sub) and the `username` typed at login.
struct BFFUser: Decodable {
    let id: String?
    let sub: String?
    let username: String?
    let email: String?
    let name: String?

    /// Same mapping as the React app's `toUser()`.
    func toUser() -> User {
        let login = username ?? email ?? ""
        let isEmail = login.contains("@")
        let handle = isEmail ? String(login.split(separator: "@").first ?? "") : login
        return User(
            id: id ?? sub ?? login,
            email: email ?? (isEmail ? login : ""),
            name: (name?.isEmpty == false ? name! : nil) ?? (handle.isEmpty ? "User" : handle)
        )
    }
}
