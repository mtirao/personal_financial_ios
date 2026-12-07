import SwiftUI
import PersonalFinancialKit

struct CreateAssetSheet: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    let kind: AssetKind

    @State private var draft: CreateAssetDraft
    @State private var errors: [CreateAssetDraft.Field: String] = [:]
    @State private var serverError: String?
    @State private var isSaving = false

    init(kind: AssetKind) {
        self.kind = kind
        _draft = State(initialValue: CreateAssetDraft(kind: kind))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(kind.createDescription)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if let serverError {
                    Section {
                        ErrorBanner(message: serverError)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }

                Section("Details") {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Name", text: $draft.name, prompt: Text(kind.namePlaceholder))
                        if let e = errors[.name] { fieldError(e) }
                    }

                    Picker("Category", selection: $draft.category) {
                        ForEach(AssetCategory.cases(for: kind)) { cat in
                            Label(cat.label, systemImage: cat.symbol).tag(cat)
                        }
                    }

                    Picker("Currency", selection: $draft.currency) {
                        ForEach(supportedCurrencies, id: \.self) { Text($0).tag($0) }
                    }
                }

                Section(kind.capitalizedValueNoun) {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Current \(kind.valueNoun)", text: $draft.valueText, prompt: Text("0.00"))
                            .keyboard(.decimal)
                            .monospacedDigit()
                        if let e = errors[.value] { fieldError(e) }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        DatePicker("\(kind.capitalizedValueNoun) as of", selection: $draft.valuedAt, in: ...Date(), displayedComponents: .date)
                        if let e = errors[.valuedAt] { fieldError(e) }
                    }
                }

                Section("Notes (optional)") {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Notes", text: $draft.notes, prompt: Text(kind.notesPlaceholder), axis: .vertical)
                            .lineLimit(2...4)
                        if let e = errors[.notes] { fieldError(e) }
                    }
                }
            }
            .navigationTitle("Add \(kind == .asset ? "an" : "a") \(kind.singular)")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : "Add \(kind.singular)") { save() }
                        .disabled(isSaving)
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                if supportedCurrencies.contains(session.preferences.baseCurrency) {
                    draft.currency = session.preferences.baseCurrency
                }
            }
        }
    }

    private func fieldError(_ text: String) -> some View {
        Text(text).font(.caption.weight(.medium)).foregroundStyle(.red)
    }

    private func save() {
        guard !isSaving else { return }
        switch draft.validate() {
        case .failure(let validation):
            errors = validation.fields
        case .success(let input):
            errors = [:]
            serverError = nil
            isSaving = true
            Task {
                defer { isSaving = false }
                do {
                    _ = try await session.run { try await $0.createAsset(input) }
                    NotificationCenter.default.post(name: .holdingsDidChange, object: nil)
                    dismiss()
                } catch {
                    serverError = (error as? APIError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }
}

struct EditAssetSheet: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    let asset: Asset

    @State private var draft: UpdateAssetDraft
    @State private var errors: [UpdateAssetDraft.Field: String] = [:]
    @State private var serverError: String?
    @State private var isSaving = false

    init(asset: Asset) {
        self.asset = asset
        _draft = State(initialValue: UpdateAssetDraft(asset: asset))
    }

    var body: some View {
        NavigationStack {
            Form {
                if let serverError {
                    Section {
                        ErrorBanner(message: serverError)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Name", text: $draft.name)
                        if let e = errors[.name] { fieldError(e) }
                    }

                    Picker("Category", selection: $draft.category) {
                        ForEach(AssetCategory.cases(for: asset.kind)) { cat in
                            Label(cat.label, systemImage: cat.symbol).tag(cat)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Notes (optional)", text: $draft.notes, prompt: Text(asset.kind.notesPlaceholder), axis: .vertical)
                            .lineLimit(2...4)
                        if let e = errors[.notes] { fieldError(e) }
                    }
                } footer: {
                    Text("Currency (\(asset.currency)) can’t be changed because the history is recorded in it.")
                }
            }
            .navigationTitle("Edit \(asset.kind.singular)")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : "Save changes") { save() }
                        .disabled(isSaving)
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func fieldError(_ text: String) -> some View {
        Text(text).font(.caption.weight(.medium)).foregroundStyle(.red)
    }

    private func save() {
        guard !isSaving else { return }
        switch draft.validate() {
        case .failure(let validation):
            errors = validation.fields
        case .success(let input):
            errors = [:]
            serverError = nil
            isSaving = true
            Task {
                defer { isSaving = false }
                do {
                    _ = try await session.run { try await $0.updateAsset(id: asset.id, input) }
                    NotificationCenter.default.post(name: .holdingsDidChange, object: nil)
                    dismiss()
                } catch {
                    serverError = (error as? APIError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }
}

struct AddValuationSheet: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    let asset: Asset

    @State private var draft = ValuationDraft()
    @State private var errors: [ValuationDraft.Field: String] = [:]
    @State private var serverError: String?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Record the \(asset.kind.valueNoun) of \(asset.name) on a given date. Earlier entries stay in the history.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if let serverError {
                    Section {
                        ErrorBanner(message: serverError)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("New \(asset.kind.valueNoun) (\(asset.currency))", text: $draft.valueText, prompt: Text("0.00"))
                            .keyboard(.decimal)
                            .monospacedDigit()
                        if let e = errors[.value] { fieldError(e) }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        DatePicker("\(asset.kind.capitalizedValueNoun) as of", selection: $draft.valuedAt, in: ...Date(), displayedComponents: .date)
                        if let e = errors[.valuedAt] { fieldError(e) }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Note (optional)", text: $draft.note, prompt: Text(asset.kind.valuationNotePlaceholder), axis: .vertical)
                            .lineLimit(2...3)
                        if let e = errors[.note] { fieldError(e) }
                    }
                }
            }
            .navigationTitle("Update \(asset.kind.valueNoun)")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : "Save \(asset.kind.valueNoun)") { save() }
                        .disabled(isSaving)
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func fieldError(_ text: String) -> some View {
        Text(text).font(.caption.weight(.medium)).foregroundStyle(.red)
    }

    private func save() {
        guard !isSaving else { return }
        switch draft.validate() {
        case .failure(let validation):
            errors = validation.fields
        case .success(let input):
            errors = [:]
            serverError = nil
            isSaving = true
            Task {
                defer { isSaving = false }
                do {
                    _ = try await session.run { try await $0.addValuation(assetId: asset.id, input) }
                    NotificationCenter.default.post(name: .holdingsDidChange, object: nil)
                    dismiss()
                } catch {
                    serverError = (error as? APIError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }
}
