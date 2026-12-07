import PersonalFinancialKit
import SwiftUI

struct ShoppingListEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let model: ShoppingModel
    var editing: ShoppingListDetail?
    var onSaved: ((ShoppingListDetail) -> Void)?

    @State private var storeId: String
    @State private var title: String
    @State private var date: Date
    @State private var currency: String
    @State private var category: ExpenseCategory
    @State private var notes: String
    @State private var showingNewStore = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(model: ShoppingModel, editing: ShoppingListDetail? = nil, onSaved: ((ShoppingListDetail) -> Void)? = nil) {
        self.model = model
        self.editing = editing
        self.onSaved = onSaved
        _storeId = State(initialValue: editing?.store.id ?? model.stores.first?.id ?? "")
        _title = State(initialValue: editing?.title ?? "")
        _date = State(initialValue: editing.flatMap { CalendarDay.date(from: $0.shoppingDate) } ?? Date())
        _currency = State(initialValue: editing?.currency ?? model.baseCurrency)
        _category = State(initialValue: editing?.category ?? .groceries)
        _notes = State(initialValue: editing?.notes ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section { ErrorBanner(message: errorMessage) }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }

                Section("Store") {
                    if model.stores.isEmpty {
                        Text("No stores yet. Add one to start your list.")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Store", selection: $storeId) {
                            ForEach(model.stores) { store in
                                Text(store.name).tag(store.id)
                            }
                        }
                    }
                    Button {
                        showingNewStore = true
                    } label: {
                        Label("Add new store", systemImage: "plus.circle")
                    }
                }

                Section("Trip details") {
                    TextField("Title (optional, e.g. Weekly groceries)", text: $title)
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    Picker("Currency", selection: $currency) {
                        ForEach(supportedCurrencies, id: \.self) { code in
                            Text(code).tag(code)
                        }
                    }
                    Picker("Expense category", selection: $category) {
                        ForEach(ExpenseCategory.allCases) { cat in
                            Label(cat.label, systemImage: cat.symbol).tag(cat)
                        }
                    }
                    TextField("Notes (optional)", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            .navigationTitle(editing == nil ? "New Shopping List" : "Edit List")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(storeId.isEmpty || isSaving)
                }
            }
            .sheet(isPresented: $showingNewStore) {
                StoreEditorSheet(model: model) { created in
                    storeId = created.id
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 420)
        #endif
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let isoDate = CalendarDay.string(from: date)
        do {
            let saved: ShoppingListDetail
            if let editing {
                saved = try await model.updateList(
                    id: editing.id,
                    UpdateShoppingListInput(
                        storeId: storeId,
                        title: trimmedTitle.isEmpty ? nil : trimmedTitle,
                        shoppingDate: isoDate,
                        currency: currency,
                        category: category,
                        notes: trimmedNotes.isEmpty ? nil : trimmedNotes
                    )
                )
            } else {
                saved = try await model.createList(
                    CreateShoppingListInput(
                        storeId: storeId,
                        title: trimmedTitle.isEmpty ? nil : trimmedTitle,
                        shoppingDate: isoDate,
                        currency: currency,
                        category: category,
                        notes: trimmedNotes.isEmpty ? nil : trimmedNotes
                    )
                )
            }
            onSaved?(saved)
            dismiss()
        } catch {
            errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
        }
    }
}
