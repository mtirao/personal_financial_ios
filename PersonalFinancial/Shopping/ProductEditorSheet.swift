import PersonalFinancialKit
import SwiftUI

struct ProductEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let model: ShoppingModel
    var editing: Product?
    var onSaved: ((Product) -> Void)?

    @State private var name: String
    @State private var brand: String
    @State private var presentation: String
    @State private var defaultUnit: PricingUnit
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var confirmingDelete = false

    init(model: ShoppingModel, editing: Product? = nil, onSaved: ((Product) -> Void)? = nil) {
        self.model = model
        self.editing = editing
        self.onSaved = onSaved
        _name = State(initialValue: editing?.name ?? "")
        _brand = State(initialValue: editing?.brand ?? "")
        _presentation = State(initialValue: editing?.presentation ?? "")
        _defaultUnit = State(initialValue: editing?.defaultUnit ?? .unit)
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
                    TextField("Name (e.g. Apples, Whole Milk)", text: $name)
                    TextField("Brand / Provider (optional)", text: $brand)
                    TextField("Presentation (e.g. 1L carton, Bulk)", text: $presentation)
                }

                Section {
                    Picker("Default pricing unit", selection: $defaultUnit) {
                        ForEach(PricingUnit.allCases) { unit in
                            Text(unit.label).tag(unit)
                        }
                    }
                } footer: {
                    Text("Pick a weight unit (kg, g, lb, oz) for fruits, meat, vegetables, or cheese so prices normalize cleanly across stores.")
                }

                if editing != nil {
                    Section {
                        Button("Delete Product", role: .destructive) {
                            confirmingDelete = true
                        }
                    }
                }
            }
            .navigationTitle(editing == nil ? "New Product" : "Edit Product")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                }
            }
            .confirmationDialog("Delete this product?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { Task { await remove() } }
            } message: {
                Text("Products used in shopping lists cannot be deleted.")
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 360)
        #endif
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        let trimmedBrand = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPres = presentation.trimmingCharacters(in: .whitespacesAndNewlines)
        let input = ProductInput(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            brand: trimmedBrand.isEmpty ? nil : trimmedBrand,
            presentation: trimmedPres.isEmpty ? nil : trimmedPres,
            defaultUnit: defaultUnit
        )
        do {
            let saved: Product
            if let editing {
                saved = try await model.updateProduct(id: editing.id, input)
            } else {
                saved = try await model.createProduct(input)
            }
            onSaved?(saved)
            dismiss()
        } catch {
            errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func remove() async {
        guard let editing else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await model.deleteProduct(id: editing.id)
            dismiss()
        } catch {
            errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
        }
    }
}
