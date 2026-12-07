import SwiftUI
import PersonalFinancialKit

/// The month view — same content as the React Expenses page — with a large
/// "Add expense" button at the bottom, within thumb reach, for logging on the spot.
struct ExpensesView: View {
    @Environment(SessionStore.self) private var session
    @Environment(NavigationCoordinator.self) private var coordinator
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State var model: ExpensesModel
    var shoppingModel: ShoppingModel
    var nudgesModel: NudgesModel
    @State private var sync = SyncService.shared
    @State private var quickActions = QuickActionCenter.shared
    @State private var editor: EditorTarget?
    @State private var linkedShoppingListId: String?
    @State private var pendingDelete: Expense?
    @State private var actionError: String?

    enum EditorTarget: Identifiable {
        case add
        case edit(Expense)
        var id: String { if case .edit(let e) = self { e.id } else { "add" } }
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    MonthSwitcher(model: model)
                    #if os(iOS)
                    if horizontalSizeClass == .compact {
                        NavigationLink {
                            ShoppingView(model: shoppingModel)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "cart.fill")
                                    .foregroundStyle(Color.brand)
                                Text("Shopping lists, stores & price compare")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Color.secondarySystemBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            NudgesView(model: nudgesModel)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "bell.badge.fill")
                                    .foregroundStyle(Color.brandSky)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Behavioral nudges & savings goal")
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                    if let stats = nudgesModel.dashboard?.stats, stats.rescuedCashTotal > 0 {
                                        Text("Rescued \(stats.rescuedCashTotal.money(stats.currency))")
                                            .font(.caption)
                                            .foregroundStyle(Color.brand)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Color.secondarySystemBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    #endif
                    InvestorProfileBanner()
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

                if !sync.isOnline || model.isOffline || session.isOfflineSession {
                    Section {
                        Label {
                            Text("You’re offline. New expenses are saved on this iPhone and sync automatically.")
                        } icon: {
                            Image(systemName: "wifi.slash")
                        }
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                    }
                }

                if sync.waitingCount > 0 || sync.pending.contains(where: \.isRejected) {
                    Section {
                        HStack {
                            Label(pendingSummary, systemImage: sync.isSyncing ? "arrow.triangle.2.circlepath" : "icloud.and.arrow.up")
                                .font(.subheadline)
                            Spacer()
                            if sync.isSyncing {
                                ProgressView()
                            } else if sync.waitingCount > 0 {
                                Button("Sync now") { Task { await sync.syncNow() } }
                                    .font(.subheadline.weight(.semibold))
                                    .disabled(!sync.isOnline)
                            }
                        }
                    }
                }

                if let message = model.loadError {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                        Button("Try again") { Task { await model.load() } }
                    }
                }

                if let stats = model.stats {
                    if stats.expenses.isEmpty && model.isOffline && !model.hasLoaded {
                        Section {
                            ContentUnavailableView {
                                Label("Can’t load this month", systemImage: "wifi.slash")
                            } description: {
                                Text("Your expenses will appear when you’re back online. You can still add new ones — they’re saved on this iPhone.")
                            }
                            .listRowBackground(Color.clear)
                        }
                    } else if stats.expenses.isEmpty {
                        Section {
                            ContentUnavailableView {
                                Label("No expenses in \(stats.month.title)", systemImage: "receipt")
                            } description: {
                                Text("Log what you spend — supermarket, transport, going out, the gym — and see where your money goes each month.")
                            }
                            .listRowBackground(Color.clear)
                        }
                    } else {
                        Section { MonthSummaryView(stats: stats, currency: model.baseCurrency) }
                        Section("Spending per day") { DailyChartView(stats: stats, currency: model.baseCurrency) }
                        Section("By category") { CategoryBreakdownView(stats: stats, currency: model.baseCurrency) }
                        ForEach(stats.days) { day in
                            Section {
                                ForEach(day.expenses) { expense in
                                    Button {
                                        if PendingExpense.id(fromExpenseId: expense.id) != nil {
                                            editor = .edit(expense)
                                        } else {
                                            coordinator.requireInvestorProfile(session: session, allowOfflineBypass: true) {
                                                editor = .edit(expense)
                                            }
                                        }
                                    } label: {
                                        ExpenseRow(expense: expense, fx: model.fx, pending: sync.pendingItem(forExpenseId: expense.id))
                                    }
                                    .buttonStyle(.plain)
                                    .swipeActions {
                                        Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = expense }
                                        if let listId = expense.shoppingListId {
                                            Button("List", systemImage: "cart") { linkedShoppingListId = listId }
                                                .tint(.brand)
                                        }
                                    }
                                }
                            } header: {
                                HStack {
                                    Text(day.day.dayHeading)
                                    Spacer()
                                    Text(day.total.money(model.baseCurrency)).monospacedDigit()
                                }
                            }
                        }
                        if !stats.missingCurrencies.isEmpty {
                            Section {
                                Text("Totals exclude \(stats.missingCurrencies.joined(separator: ", ")) (no exchange rate).")
                                    .font(.footnote).foregroundStyle(.orange)
                            }
                        }
                        if let fx = model.fx, stats.expenses.contains(where: { $0.currency != fx.base }) {
                            Section {
                                Text("Totals in \(fx.base), converted with \(fx.source) from \(fx.asOf.dayHeading).")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                } else if model.loadError == nil {
                    Section {
                        ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
                    }
                }

                // room so the floating button never covers the last row
                Color.clear.frame(height: 72).listRowBackground(Color.clear)
            }
            .insetGroupedList()
            .navigationTitle("Expenses")
            .toolbar { ToolbarItem(placement: .trailingAction) { AccountMenu() } }
            .refreshable {
                await sync.syncNow()
                await model.load()
            }
            .overlay(alignment: .bottom) { addButton }
            .overlay(alignment: .top) { toastView }
            .onReceive(NotificationCenter.default.publisher(for: .expensesDidChange)) { _ in
                Task { await model.load() }
            }
            .onChange(of: quickActions.pending) { openRequestedAction() }
            .onAppear(perform: openRequestedAction)
            .task(id: "\(model.month)-\(model.baseCurrency)") { await model.load() }
            .sheet(item: $editor) { target in
                ExpenseEditorView(model: model, editing: target.expense)
            }
            .navigationDestination(item: $linkedShoppingListId) { listId in
                ShoppingListDetailView(model: shoppingModel, listId: listId)
            }
            .confirmationDialog("Delete this expense?", isPresented: deleteDialogShown, titleVisibility: .visible, presenting: pendingDelete) { expense in
                Button("Delete", role: .destructive) { delete(expense) }
            } message: { expense in
                Text("\(expense.description ?? expense.category.label) · \(expense.amount.money(expense.currency))")
            }
            .alert("Couldn’t complete that", isPresented: actionErrorShown) {
                Button("OK", role: .cancel) {}
            } message: { Text(actionError ?? "") }
    }

    private var addButton: some View {
        Button {
            coordinator.requireInvestorProfile(session: session, allowOfflineBypass: true) {
                editor = .add
            }
        } label: {
            Label("Add expense", systemImage: "plus")
        }
        .buttonStyle(BrandButtonStyle())
        .accessibilityIdentifier("expenses.add")
        .shadow(color: .brand.opacity(0.35), radius: 14, y: 6)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private var pendingSummary: String {
        let rejected = sync.pending.filter(\.isRejected).count
        let waiting = sync.waitingCount
        var parts: [String] = []
        if waiting > 0 { parts.append("\(waiting) waiting to sync") }
        if rejected > 0 { parts.append("\(rejected) need\(rejected == 1 ? "s" : "") attention") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var toastView: some View {
        if let toast = model.toast {
            Label(toast, systemImage: "checkmark.icloud")
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.thinMaterial, in: Capsule())
                .shadow(radius: 6, y: 2)
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task {
                    try? await Task.sleep(for: .seconds(3))
                    withAnimation { model.toast = nil }
                }
        }
    }

    /// Home Screen quick action / "Add expense" intent → open the add sheet.
    private func openRequestedAction() {
        guard quickActions.pending == .addExpense else { return }
        quickActions.pending = nil
        coordinator.requireInvestorProfile(session: session, allowOfflineBypass: true) {
            editor = .add
        }
    }

    private var deleteDialogShown: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    private var actionErrorShown: Binding<Bool> {
        Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })
    }

    private func delete(_ expense: Expense) {
        Task {
            do { try await model.delete(expense) } catch {
                actionError = (error as? APIError)?.errorDescription ?? error.localizedDescription
            }
        }
    }
}

private extension ExpensesView.EditorTarget {
    var expense: Expense? { if case .edit(let e) = self { e } else { nil } }
}

/// ‹ December 2026 › — no future months, "This month" shortcut when browsing back.
struct MonthSwitcher: View {
    let model: ExpensesModel

    var body: some View {
        HStack(spacing: 12) {
            Button { Task { await model.show(model.month.adding(-1)) } } label: {
                Image(systemName: "chevron.left").frame(width: 36, height: 36)
            }
            .accessibilityLabel("Previous month")

            Text(model.month.title)
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity)
                .contentTransition(.numericText())

            Button { Task { await model.show(model.month.adding(1)) } } label: {
                Image(systemName: "chevron.right").frame(width: 36, height: 36)
            }
            .disabled(model.isCurrentMonth)
            .accessibilityLabel("Next month")
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle(radius: 10))
        .overlay(alignment: .bottom) {
            if !model.isCurrentMonth {
                Button("This month") { Task { await model.show(Month.current()) } }
                    .font(.caption.weight(.semibold))
                    .offset(y: 22)
            }
        }
        .padding(.bottom, model.isCurrentMonth ? 0 : 18)
    }
}
