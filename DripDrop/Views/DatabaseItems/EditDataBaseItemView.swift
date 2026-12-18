import SwiftUI

struct EditDataBaseItemView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var viewModel: ReceiptDatabaseViewModel
    @StateObject private var settings: SettingsViewModel

    private let dataService: any ProductionDataServiceProtocol
    private let original: DataBaseItem
    private let onSaved: (DataBaseItem) -> Void
    @State private var item: DataBaseItem
    @State private var cost: String
    @State private var price: String
    @State private var template = DosageTemplate(id: "", name: "", amount: [], UOM: "", rate: "", linkedItemId: "",
                                                  strength: 0, editable: false, chemType: "", order: 1)
    @State private var showDosagePicker = false
    @State private var isSaving = false
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var companyID: String?

    init(dataService: any ProductionDataServiceProtocol, dataBaseItem: DataBaseItem, onSaved: @escaping (DataBaseItem) -> Void) {
        self.dataService = dataService
        original = dataBaseItem
        self.onSaved = onSaved
        _item = State(initialValue: dataBaseItem)
        _cost = State(initialValue: DataBaseItemMoneyFormatter.dollarInputText(fromCents: dataBaseItem.rate))
        _price = State(initialValue: DataBaseItemMoneyFormatter.dollarInputText(fromCents: dataBaseItem.sellPrice))
        _viewModel = StateObject(wrappedValue: ReceiptDatabaseViewModel(dataService: dataService))
        _settings = StateObject(wrappedValue: SettingsViewModel(dataService: dataService))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "Edit Vendor Item", systemImage: "storefront", subtitle: original.name)
                WorkspacePanel(title: "Pricing", systemImage: "dollarsign.circle") {
                    WorkspaceEditField(title: "Cost") { TextField("0.00", text: $cost).keyboardType(.decimalPad) }
                    WorkspaceEditField(title: "Price") { TextField("0.00", text: $price).keyboardType(.decimalPad) }
                    Toggle("Billable", isOn: $item.billable)
                }
                WorkspacePanel(title: "Details", systemImage: "info.circle") {
                    WorkspaceEditField(title: "Name") { TextField("Name", text: $item.name) }
                    WorkspaceEditField(title: "SKU") { TextField("SKU", text: $item.sku) }
                    WorkspaceDetailField(title: "Store", value: item.storeName)
                    Picker("Category", selection: $item.category) {
                        ForEach(DataBaseItemCategory.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    WorkspaceEditField(title: "Subcategory") {
                        TextField("Subcategory", text: Binding(
                            get: { item.subCategory ?? "" },
                            set: { item.subCategory = $0 }
                        ))
                    }
                    Picker("Unit", selection: $item.UOM) {
                        ForEach(UnitOfMeasurment.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    WorkspaceEditField(title: "Size") { TextField("Size", text: $item.size) }
                    WorkspaceEditField(title: "Color") { TextField("Color", text: $item.color) }
                    WorkspaceDetailField(title: "Tracking", value: template.name ?? item.tracking ?? "")
                    Button("Choose Dosage Template", systemImage: "link") { showDosagePicker = true }
                        .buttonStyle(WorkspaceOutlinedButtonStyle())
                    if item.tracking?.isEmpty == false {
                        Button("Remove Tracking") {
                            item.tracking = ""
                            template = DosageTemplate(id: "", name: "", amount: [], UOM: "", rate: "", linkedItemId: "",
                                                      strength: 0, editable: false, chemType: "", order: 1)
                        }
                        .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .slate))
                    }
                }
                WorkspacePanel(title: "Description", systemImage: "note.text") {
                    TextField("Description", text: $item.description, axis: .vertical)
                        .lineLimit(3...6)
                        .modifier(WorkspaceInputSurface())
                }
            }
            .padding(14)
            .disabled(isSaving)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceEditActions(isSaving: isSaving, canSave: !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                 cancel: { dismiss() }) { Task { await save() } }
        }
        .interactiveDismissDisabled(isSaving)
        .sheet(isPresented: $showDosagePicker, onDismiss: {
            if !template.id.isEmpty { item.tracking = template.id }
        }) {
            DosageTemplatePicker(template: $template, dataService: dataService)
        }
        .task {
            companyID = masterDataManager.currentCompany?.id
            if let companyID, let tracking = item.tracking, !tracking.isEmpty {
                try? await settings.getDosageTemplates(companyId: companyID)
                if item.tracking == tracking, let match = settings.savedDosageTemplates.first(where: { $0.id == tracking }) {
                    template = match.trackingTemplate
                }
            }
        }
        .alert("Could Not Save Vendor Item", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage) }
    }

    private func priceCents(_ input: String) -> Double? {
        if input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return 0 }
        return DataBaseItemMoneyFormatter.validatedCents(fromDollarInput: input)
    }

    private func save() async {
        guard !isSaving, let companyID, masterDataManager.currentCompany?.id == companyID,
              masterDataManager.hasCompanyPermission("854") else { return }
        guard let costCents = priceCents(cost), let sellingCents = priceCents(price) else {
            errorMessage = "Enter a valid nonnegative cost and price."
            showError = true
            return
        }
        var updated = item
        updated.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !updated.name.isEmpty else { return }
        var changes: [String: Any] = [:]
        func change<Value: Equatable>(_ key: String, _ old: Value, _ new: Value) {
            if old != new { changes[key] = new }
        }
        change("name", original.name, updated.name)
        change("category", original.category.rawValue, updated.category.rawValue)
        change("subCategory", original.subCategory ?? "", updated.subCategory ?? "")
        change("description", original.description, updated.description)
        change("sku", original.sku, updated.sku)
        change("billable", original.billable, updated.billable)
        change("color", original.color, updated.color)
        change("size", original.size, updated.size)
        change("UOM", original.UOM.rawValue, updated.UOM.rawValue)
        change("tracking", original.tracking ?? "", updated.tracking ?? "")
        if cost != DataBaseItemMoneyFormatter.dollarInputText(fromCents: original.rate) {
            updated.rate = costCents
            changes["rate"] = costCents
        }
        if price != DataBaseItemMoneyFormatter.dollarInputText(fromCents: original.sellPrice) {
            updated.sellPrice = sellingCents
            changes["sellPrice"] = sellingCents
        }
        guard !changes.isEmpty else { dismiss(); return }
        updated.dateUpdated = Date()
        changes["dateUpdated"] = updated.dateUpdated
        isSaving = true
        defer { isSaving = false }

        do {
            try await viewModel.updateDataBaseItem(companyId: companyID, itemID: original.id, changes: changes)
            onSaved(updated)
            dismiss()
        } catch {
            errorMessage = error.userFacingMessage
            showError = true
        }
    }
}
