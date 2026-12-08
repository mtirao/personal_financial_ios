import SwiftUI
import PersonalFinancialKit

/// Category totals with thin share bars (identity from the label, one color).
struct CategoryBreakdownView: View {
    let stats: MonthStats
    let currency: String

    var body: some View {
        ForEach(stats.categories) { row in
            let share = stats.total > 0 ? NSDecimalNumber(decimal: row.total / stats.total).doubleValue : 0
            HStack(spacing: 12) {
                CategoryIcon(category: row.category)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(row.category.label)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        Text("\(row.count)")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        Spacer(minLength: 4)
                        Text(row.total.money(currency))
                            .font(.subheadline)
                            .monospacedDigit()
                            .lineLimit(1)
                        Text(share.formatted(.percent.precision(.fractionLength(0))))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(width: 38, alignment: .trailing)
                    }
                    GeometryReader { proxy in
                        Capsule().fill(Color(.secondarySystemFill))
                            .overlay(alignment: .leading) {
                                Capsule().fill(Color.brand).frame(width: max(proxy.size.width * share, share > 0 ? 4 : 0))
                            }
                    }
                    .frame(height: 6)
                }
            }
            .padding(.vertical, 4)
            .listRowSeparator(.hidden)
            .accessibilityElement(children: .combine)
        }
    }
}

/// A transaction: icon, description (or category), amount in its currency and ≈ base.
struct ExpenseRow: View {
    let expense: Expense
    let fx: FxRates?
    /// Set when the expense is waiting in the offline outbox.
    var pending: PendingExpense? = nil

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: expense.category)
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.description ?? expense.category.label).font(.body.weight(.medium)).lineLimit(1)
                if let pending {
                    Label(pending.isRejected ? "Couldn’t sync — tap to fix" : "Waiting to sync",
                          systemImage: pending.isRejected ? "exclamationmark.icloud" : "clock.arrow.circlepath")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(pending.isRejected ? Color.red : Color.orange)
                } else if expense.description != nil || expense.shoppingListId != nil {
                    HStack(spacing: 6) {
                        if expense.description != nil {
                            Text(expense.category.label).font(.subheadline).foregroundStyle(.secondary)
                        }
                        if expense.shoppingListId != nil {
                            Label("Shopping list", systemImage: "cart")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(Color.brand)
                        }
                    }
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(expense.amount.money(expense.currency)).font(.body.weight(.semibold)).monospacedDigit()
                if let fx, expense.currency != fx.base, let converted = fx.convert(expense.amount, from: expense.currency) {
                    Text("≈ \(converted.money(fx.base))").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the expense to edit or delete it")
    }
}
