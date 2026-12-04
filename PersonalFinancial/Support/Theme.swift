import SwiftUI
import PersonalFinancialKit

extension Color {
    /// brand-600 (#059669) — the React app's emerald.
    static let brand = Color(red: 5 / 255, green: 150 / 255, blue: 105 / 255)
    static let brandSky = Color(red: 14 / 255, green: 165 / 255, blue: 233 / 255)
}

extension ShapeStyle where Self == LinearGradient {
    /// emerald → sky, as on the web login and primary buttons.
    static var brandGradient: LinearGradient {
        LinearGradient(colors: [Color(red: 16 / 255, green: 185 / 255, blue: 129 / 255), .brandSky],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension Decimal {
    func money(_ currency: String) -> String {
        formatted(.currency(code: currency))
    }
}

extension String {
    /// "Wed, Dec 2" for a `YYYY-MM-DD` day.
    var dayHeading: String {
        CalendarDay.date(from: self)?.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? self
    }
}

extension Month {
    /// "December 2026"
    var title: String {
        CalendarDay.date(from: firstDay)?.formatted(.dateTime.month(.wide).year()) ?? description
    }

    var shortName: String {
        CalendarDay.date(from: firstDay)?.formatted(.dateTime.month(.wide)) ?? description
    }
}

/// Primary call-to-action style: brand gradient, rounded, full width.
struct BrandButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(.brandGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.5)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct ErrorBanner: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.circle.fill")
            .font(.subheadline)
            .foregroundStyle(.red)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityElement(children: .combine)
    }
}

struct CategoryIcon: View {
    let category: ExpenseCategory

    var body: some View {
        Image(systemName: category.symbol)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 40, height: 40)
            .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .accessibilityHidden(true)
    }
}
