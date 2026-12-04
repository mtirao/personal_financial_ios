import Foundation

/// The signed-in user as the app knows it (mapped from the BFF's session user,
/// which is the JWT claims plus the name typed at login).
public struct User: Codable, Equatable, Sendable {
    public let id: String
    public let email: String
    public let name: String

    public init(id: String, email: String, name: String) {
        self.id = id
        self.email = email
        self.name = name
    }
}

public struct LoginCredentials: Encodable, Sendable {
    public var username: String
    public var password: String
    public var rememberMe: Bool

    public init(username: String, password: String, rememberMe: Bool) {
        self.username = username
        self.password = password
        self.rememberMe = rememberMe
    }
}

/// wanaka_profiles profile (empty strings = not set).
public struct Profile: Codable, Equatable, Sendable {
    public var firstname: String
    public var lastname: String
    public var email: String

    public var fullName: String {
        [firstname, lastname].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

public struct Expense: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    /// Calendar day the money was spent, `YYYY-MM-DD` (local, no time zone).
    public var date: String
    public var amount: Decimal
    public var currency: String
    public var category: ExpenseCategory
    public var description: String?
    public let createdAt: String
    public let updatedAt: String

    public init(id: String, date: String, amount: Decimal, currency: String, category: ExpenseCategory,
                description: String?, createdAt: String, updatedAt: String) {
        self.id = id
        self.date = date
        self.amount = amount
        self.currency = currency
        self.category = category
        self.description = description
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// Body for creating or updating (PATCH with every field) an expense.
public struct ExpenseInput: Codable, Equatable, Sendable {
    public var date: String
    public var amount: Decimal
    public var currency: String
    public var category: ExpenseCategory
    public var description: String?

    public init(date: String, amount: Decimal, currency: String, category: ExpenseCategory, description: String?) {
        self.date = date
        self.amount = amount
        self.currency = currency
        self.category = category
        self.description = description
    }

    private enum CodingKeys: String, CodingKey { case date, amount, currency, category, description }

    /// `description` is always sent — `null` when empty. The update is a PATCH, where a
    /// missing key means "keep the stored value", so omitting nil (JSONEncoder's default
    /// for optionals) would make clearing a description impossible.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(date, forKey: .date)
        try container.encode(amount, forKey: .amount)
        try container.encode(currency, forKey: .currency)
        try container.encode(category, forKey: .category)
        try container.encode(description, forKey: .description)   // encodes nil as null
    }
}

public struct Preferences: Codable, Equatable, Sendable {
    public var baseCurrency: String
    public init(baseCurrency: String) { self.baseCurrency = baseCurrency }
    public static let `default` = Preferences(baseCurrency: "USD")
}

/// `rates[X]` = units of X per 1 `base`.
public struct FxRates: Codable, Equatable, Sendable {
    public let base: String
    public let asOf: String
    public let source: String
    public let rates: [String: Double]

    public init(base: String, asOf: String, source: String, rates: [String: Double]) {
        self.base = base
        self.asOf = asOf
        self.source = source
        self.rates = rates
    }

    /// `amount` in `currency` converted to `base`; nil when there's no rate.
    public func convert(_ amount: Decimal, from currency: String) -> Decimal? {
        if currency == base { return amount }
        guard let rate = rates[currency], rate > 0 else { return nil }
        return amount / Decimal(rate)
    }
}

/// Same currency list as the React app.
public let supportedCurrencies = ["USD", "EUR", "GBP", "ARS", "BRL", "MXN", "CAD", "AUD", "CHF", "JPY"]
