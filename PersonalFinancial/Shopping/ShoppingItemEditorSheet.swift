import PersonalFinancialKit
import SwiftUI

struct ShoppingItemEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let model: ShoppingModel
    let listId: String
    let currency: String
    var editing: ShoppingListItem?
    var onSaved: () -> Void

    @State private var productId: String
    @State private var unit: PricingUnit
    @State private var quantityText: String
    @State private var unitPriceText: String
    @State private var totalPriceText: String
    @State private var purchased: Bool
    @State private var notes: String
    @State private var showingNewProduct = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(
        model: ShoppingModel,
        listId: String,
        currency: String,
        editing: ShoppingListItem? = nil,
        onSaved: @escaping () -> Void
    ) {
        self.model = model
        self.listId = listId
        self.currency = currency
        self.editing = editing
        self.onSaved = onSaved
        let initialProd = editing?.product ?? model.products.first
        _productId = State(initialValue: initialProd?.id ?? "")
        _unit = State(initialValue: editing?.unit ?? initialProd?.defaultUnit ?? .unit)
        _quantityText = State(initialValue: editing.map { "\($0.quantity)" } ?? "1")
        _unitPriceText = State(initialValue: editing?.unitPrice.map { "\($0)" } ?? "")
        _totalPriceText = State(initialValue: editing?.totalPrice.map { "\($0)" } ?? "")
        _purchased = State(initialValue: editing?.purchased ?? false)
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

                Section("Product") {
                    if let editing {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(editing.product.name).font(.body.weight(.medium))
                            if let subtitle = editing.product.subtitle {
                                Text(subtitle).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        if model.products.isEmpty {
                            Text("No products yet. Create one below.")
                                .foregroundStyle(.secondary)
                        } else {
                            Picker("Product", selection: $productId) {
                                ForEach(model.products) { product in
                                    let label = product.subtitle.map { "\(product.name) (\($0))" } ?? product.name
                                    Text(label).tag(product.id)
                                }
                            }
                            .onChange(of: productId) { _, newId in
                                if let found = model.products.first(where: { $0.id == newId }) {
                                    unit = found.defaultUnit
                                }
                            }
                        }
                        Button {
                            showingNewProduct = true
                        } label: {
                            Label("Add new product", systemImage: "plus.circle")
                        }
                    }
                }

                Section("Quantity & Pricing (\(currency))") {
                    Picker("Pricing unit", selection: $unit) {
                        ForEach(PricingUnit.allCases) { u in
                            Text(u.label).tag(u)
                        }
                    }

                    HStack {
                        Text(unit.isWeight ? "Weight (\(unit.shortLabel))" : "Quantity")
                        Spacer()
                        TextField("1", text: $quantityText)
                            .multilineTextAlignment(.trailing)
                            .keyboard(.decimal)
                            .onChange(of: quantityText) { _, newVal in
                                if let q = ShoppingPricing.parseDecimal(newVal), q > 0,
                                   let up = ShoppingPricing.parseDecimal(unitPriceText)
                                {
                                    totalPriceText = "\(ShoppingPricing.totalPrice(quantity: q, unitPrice: up))"
                                }
                            }
                    }

                    HStack {
                        Text("Price / \(unit.shortLabel)")
                        Spacer()
                        TextField("0.00", text: $unitPriceText)
                            .multilineTextAlignment(.trailing)
                            .keyboard(.decimal)
                            .onChange(of: unitPriceText) { _, newVal in
                                if newVal.trimmingCharacters(in: .whitespaces).isEmpty {
                                    return
                                }
                                if let q = ShoppingPricing.parseDecimal(quantityText), q > 0,
                                   let up = ShoppingPricing.parseDecimal(newVal)
                                {
                                    totalPriceText = "\(ShoppingPricing.totalPrice(quantity: q, unitPrice: up))"
                                }
                            }
                    }

                    HStack {
                        Text("Total paid")
                        Spacer()
                        TextField("0.00", text: $totalPriceText)
                            .multilineTextAlignment(.trailing)
                            .keyboard(.decimal)
                            .onChange(of: totalPriceText) { _, newVal in
                                if let q = ShoppingPricing.parseDecimal(quantityText), q > 0,
                                   let tp = ShoppingPricing.parseDecimal(newVal),
                                   let up = ShoppingPricing.unitPrice(quantity: q, totalPrice: tp)
                                {
                                    unitPriceText = "\(up)"
                                }
                            }
                    }

                    Toggle("Purchased", isOn: $purchased)
                }

                Section("Notes") {
                    TextField("Optional note (e.g. on sale, organic)", text: $notes)
                }
            }
            .navigationTitle(editing == nil ? "Add Item" : "Edit Item")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled((editing == nil && productId.isEmpty) || isSaving)
                }
            }
            .sheet(isPresented: $showingNewProduct) {
                ProductEditorSheet(model: model) { created in
                    productId = created.id
                    unit = created.defaultUnit
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 420)
        #endif
    }

    private func save() async {
        guard let qty = ShoppingPricing.parseDecimal(quantityText), qty > 0 else {
            errorMessage = "Enter a quantity or weight greater than 0."
            return
        }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        let up = ShoppingPricing.parseDecimal(unitPriceText)
        let tp = ShoppingPricing.parseDecimal(totalPriceText)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let noteVal = trimmedNotes.isEmpty ? nil : trimmedNotes
        let markPurchased = editing == nil ? (purchased || up != nil || tp != nil) : purchased

        do {
            if let editing {
                _ = try await model.updateItem(
                    listId: listId,
                    itemId: editing.id,
                    UpdateShoppingItemInput(
                        unit: unit,
                        quantity: qty,
                        unitPrice: up,
                        totalPrice: tp,
                        purchased: markPurchased,
                        notes: noteVal
                    )
                )
            } else {
                _ = try await model.addItem(
                    listId: listId,
                    CreateShoppingItemInput(
                        productId: productId,
                        unit: unit,
                        quantity: qty,
                        unitPrice: up,
                        totalPrice: tp,
                        purchased: markPurchased,
                        notes: noteVal
                    )
                )
            }
            onSaved()
            dismiss()
        } catch {
            errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
        }
    }
}
