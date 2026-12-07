import PersonalFinancialKit
import SwiftUI

struct StoreEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let model: ShoppingModel
    var editing: Store?
    var onSaved: ((Store) -> Void)?

    @State private var name: String
    @State private var address: String
    @State private var latitude: Double?
    @State private var longitude: Double?
    @State private var showingMapPicker = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var confirmingDelete = false

    init(model: ShoppingModel, editing: Store? = nil, onSaved: ((Store) -> Void)? = nil) {
        self.model = model
        self.editing = editing
        self.onSaved = onSaved
        _name = State(initialValue: editing?.name ?? "")
        _address = State(initialValue: editing?.address ?? "")
        _latitude = State(initialValue: editing?.latitude)
        _longitude = State(initialValue: editing?.longitude)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section { ErrorBanner(message: errorMessage) }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }

                Section("Store details") {
                    TextField("Store name (e.g. Walmart)", text: $name)
                    TextField("Address (optional)", text: $address, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("Map location") {
                    Button {
                        showingMapPicker = true
                    } label: {
                        Label(
                            latitude == nil ? "Pick location on map" : "Change location on map",
                            systemImage: "map"
                        )
                    }

                    if let latitude, let longitude {
                        HStack {
                            Label(
                                String(format: "%.5f, %.5f", latitude, longitude),
                                systemImage: "mappin.and.ellipse"
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            Spacer()
                            Button("Clear pin", role: .destructive) {
                                self.latitude = nil
                                self.longitude = nil
                            }
                            .font(.caption)
                        }
                    }
                }

                if editing != nil {
                    Section {
                        Button("Delete Store", role: .destructive) {
                            confirmingDelete = true
                        }
                    }
                }
            }
            .navigationTitle(editing == nil ? "Add Store" : "Edit Store")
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
            .sheet(isPresented: $showingMapPicker) {
                StoreMapPickerView(
                    initialName: name,
                    initialLatitude: latitude,
                    initialLongitude: longitude
                ) { picked in
                    if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let pickedName = picked.name {
                        name = pickedName
                    }
                    if !picked.address.isEmpty {
                        address = picked.address
                    }
                    latitude = picked.latitude
                    longitude = picked.longitude
                }
            }
            .confirmationDialog("Delete this store?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { Task { await remove() } }
            } message: {
                Text("Stores referenced by existing shopping lists cannot be deleted.")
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

        let trimmedAddr = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let input = StoreInput(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            address: trimmedAddr.isEmpty ? nil : trimmedAddr,
            latitude: latitude,
            longitude: longitude
        )
        do {
            let saved: Store
            if let editing {
                saved = try await model.updateStore(id: editing.id, input)
            } else {
                saved = try await model.createStore(input)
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
            try await model.deleteStore(id: editing.id)
            dismiss()
        } catch {
            errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
        }
    }
}
