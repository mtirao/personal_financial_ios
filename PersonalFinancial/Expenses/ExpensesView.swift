import SwiftUI
import PersonalFinancialKit

/// The month view — same content as the React Expenses page — with a large
/// "Add expense" button at the bottom, within thumb reach, for logging on the spot.
struct ExpensesView: View {
    @Environment(SessionStore.self) private var session
    @State var model: ExpensesModel
    @State private var sync = SyncService.shared
    @State private var quickActions = QuickActionCenter.shared
    @State private var editor: EditorTarget?
    @State private var pendingDelete: Expense?
    @State private var actionError: String?

    enum EditorTarget: Identifiable {
        case add
        case edit(Expense)
        var id: String { if case .edit(let e) = self { e.id } else { "add" } }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    MonthSwitcher(model: model)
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
                                    Button { editor = .edit(expense) } label: {
                                        ExpenseRow(expense: expense, fx: model.fx, pending: sync.pendingItem(forExpenseId: expense.id))
                                    }
                                    .buttonStyle(.plain)
                                    .swipeActions {
                                        Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = expense }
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
            .listStyle(.insetGrouped)
            .navigationTitle("Expenses")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { AccountMenu() } }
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
            .confirmationDialog("Delete this expense?", isPresented: deleteDialogShown, titleVisibility: .visible, presenting: pendingDelete) { expense in
                Button("Delete", role: .destructive) { delete(expense) }
            } message: { expense in
                Text("\(expense.description ?? expense.category.label) · \(expense.amount.money(expense.currency))")
            }
            .alert("Couldn’t complete that", isPresented: actionErrorShown) {
                Button("OK", role: .cancel) {}
            } message: { Text(actionError ?? "") }
        }
    }

    private var addButton: some View {
        Button {
            editor = .add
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
        editor = .add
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

/// Account menu: who's signed in, base currency ("Show in"), sign out.
struct AccountMenu: View {
    @Environment(SessionStore.self) private var session
    @State private var error: String?

    var body: some View {
        Menu {
            Section(session.displayName) {
                Picker("Show in", selection: currencyBinding) {
                    ForEach(supportedCurrencies, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.menu)
            }
            Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                Task { await session.logout() }
            }
        } label: {
            Text(initials)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(.brandGradient, in: Circle())
        }
        .accessibilityLabel("Account: \(session.displayName)")
        .accessibilityIdentifier("account.menu")
        .alert("Couldn’t change the currency", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    private var initials: String {
        session.displayName.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    private var currencyBinding: Binding<String> {
        Binding(
            get: { session.preferences.baseCurrency },
            set: { code in
                Task {
                    do { try await session.setBaseCurrency(code) } catch {
                        self.error = (error as? APIError)?.errorDescription ?? error.localizedDescription
                    }
                }
            }
        )
    }
}
