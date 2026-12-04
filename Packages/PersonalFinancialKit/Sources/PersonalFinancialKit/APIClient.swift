import Foundation

/// An error from the BFF, normalized like the React app's `ApiError`.
///
/// The BFF answers `{ error, message }`; responses passed through from the wanaka
/// services use `{ errorCode, errorMessage, errorDetails }`, where 422
/// `VALIDATION_FAILED` carries `errorDetails.fields = { field: message }`.
public struct APIError: Error, LocalizedError, Equatable, Sendable {
    /// HTTP status; `nil` when the server couldn't be reached.
    public let status: Int?
    public let code: String?
    public let message: String
    public let fields: [String: String]

    public init(status: Int?, code: String? = nil, message: String, fields: [String: String] = [:]) {
        self.status = status
        self.code = code
        self.message = message
        self.fields = fields
    }

    public var errorDescription: String? {
        guard !fields.isEmpty else { return message }
        let details = fields.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: "; ")
        return "\(message) \(details)"
    }

    public var isUnauthorized: Bool { status == 401 }

    /// The server couldn't be reached (offline, DNS, refused, timed out) — the request
    /// may not have arrived, or arrived but the response was lost.
    public var isNetworkFailure: Bool { status == nil && code != "DECODING_FAILED" }
}

/// Thin JSON client for wanaka_bff. Authentication is the BFF's httpOnly
/// `wanaka_session` cookie, kept by the session's `HTTPCookieStorage` — the app
/// never sees or stores a token.
public final class APIClient: Sendable {
    public let baseURL: URL
    private let session: URLSession

    /// - Parameter baseURL: the BFF API root, e.g. `http://localhost:4000/api`.
    public init(baseURL: URL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    public func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        try decode(try await send("GET", path, query: query, body: Optional<Empty>.none))
    }

    public func send<T: Decodable, B: Encodable>(_ method: String, _ path: String, body: B) async throws -> T {
        try decode(try await send(method, path, query: [], body: body))
    }

    /// For endpoints whose body we don't need (204, or a response we ignore).
    public func sendIgnoringBody<B: Encodable>(_ method: String, _ path: String, body: B?) async throws {
        _ = try await send(method, path, query: [], body: body)
    }

    // MARK: - Internals

    private struct Empty: Codable {}

    private func send<B: Encodable>(_ method: String, _ path: String, query: [URLQueryItem], body: B?) async throws -> Data {
        var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query }
        var request = URLRequest(url: components.url!)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 15
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError(status: nil, message: "Can't reach the server. Check your connection and try again.")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw Self.error(status: status, body: data) }
        return data
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError(status: nil, code: "DECODING_FAILED", message: "The server sent an unexpected response.")
        }
    }

    static func error(status: Int, body: Data) -> APIError {
        struct Envelope: Decodable {
            struct Details: Decodable { let fields: [String: String]? }
            let message: String?
            let error: String?
            let errorMessage: String?
            let errorCode: String?
            let errorDetails: Details?
        }
        let envelope = try? JSONDecoder().decode(Envelope.self, from: body)
        let message = envelope?.message ?? envelope?.errorMessage ?? HTTPURLResponse.localizedString(forStatusCode: status).capitalized
        return APIError(
            status: status,
            code: envelope?.errorCode ?? envelope?.error,
            message: message,
            fields: envelope?.errorDetails?.fields ?? [:]
        )
    }
}
