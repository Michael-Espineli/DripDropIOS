//
//  GenericItemDetailView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 1/27/24.
//

import SwiftUI

struct GenericItemDetailView: View {
    @State var item: GenericItem
    let dataService: any ProductionDataServiceProtocol

    @EnvironmentObject private var masterDataManager: MasterDataManager
    @State private var vendorItems: [DataBaseItem] = []
    @State private var unresolvedVendorIDs: [String] = []
    @State private var isLoading = false
    @State private var showEdit = false

    init(item: GenericItem, dataService: any ProductionDataServiceProtocol) {
        _item = State(initialValue: item)
        self.dataService = dataService
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WorkspaceIdentityHeader(
                    title: item.productDisplayName,
                    eyebrow: "Catalog Product",
                    subtitle: item.category,
                    systemImage: "shippingbox"
                )

                WorkspacePanel(title: "Product Details", systemImage: "tag") {
                    if !item.productDescription.isEmpty {
                        Text(item.productDescription)
                            .font(.subheadline)
                            .textSelection(.enabled)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .topLeading)], alignment: .leading, spacing: 12) {
                        WorkspaceDetailField(title: "SKU", value: item.sku)
                        WorkspaceDetailField(title: "Unit", value: item.UOM)
                        WorkspaceDetailField(title: "Category", value: item.category)
                        WorkspaceDetailField(title: "Subcategory", value: item.subCategory ?? "")
                        WorkspaceDetailField(title: "Product ID", value: item.id)
                    }
                }

                WorkspacePanel(title: "Pricing & Availability", systemImage: "dollarsign.circle") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .topLeading)], alignment: .leading, spacing: 12) {
                        WorkspaceDetailField(title: "Selling Price", value: PurchaseMoneyFormatter.string(fromStoredCents: item.billingRate ?? item.sellPrice))
                        if let cost = item.defaultCostCents ?? item.cost {
                            WorkspaceDetailField(title: "Default Cost", value: PurchaseMoneyFormatter.string(fromStoredCents: cost))
                        }
                        WorkspaceDetailField(title: "Available for Jobs", value: item.isAvailableForJobs ? "Yes" : "No")
                        WorkspaceDetailField(title: "Available for Part Purchase", value: item.isAvailableForPartPurchase ? "Yes" : "No")
                        if let taxable = item.taxable {
                            WorkspaceDetailField(title: "Taxable", value: taxable ? "Yes" : "No")
                        }
                    }
                }

                vendorSection
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Product Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if masterDataManager.hasCompanyPermission("854"), item.mergedIntoProductId?.isEmpty != false {
                    WorkspaceEditButton { showEdit = true }
                }
            }
        }
        .sheet(isPresented: $showEdit) {
            if let companyID = masterDataManager.currentCompany?.id {
                EditCatalogProductView(item: item, companyID: companyID, dataService: dataService) { updated in
                    item = updated
                    if masterDataManager.selectedGenericItem?.id == updated.id { masterDataManager.selectedGenericItem = updated }
                }
            }
        }
        .task(id: [masterDataManager.currentCompany?.id ?? "", item.id]) { await loadVendors() }
        .refreshable { await loadVendors() }
    }

    private var vendorSection: some View {
        WorkspacePanel(title: "Linked Vendor Items", systemImage: "storefront") {
            if isLoading {
                ProgressView("Loading vendor items…")
            } else if vendorItems.isEmpty && unresolvedVendorIDs.isEmpty && item.storeItems.isEmpty {
                Text("No linked vendor items.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(vendorItems) { vendorItem in
                    if UIDevice.isIPhone {
                        NavigationLink(value: Route.dataBaseItem(dataBaseItem: vendorItem, dataService: dataService)) {
                            vendorItemLabel(vendorItem)
                        }
                        .buttonStyle(.plain)
                    } else {
                        vendorItemLabel(vendorItem)
                    }
                }
                if vendorItems.isEmpty && !item.storeItems.isEmpty {
                    Text(item.storeItems.joined(separator: "\n"))
                        .font(.subheadline)
                }
                if !unresolvedVendorIDs.isEmpty {
                    Text("Some linked vendor items could not be loaded.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func vendorItemLabel(_ vendorItem: DataBaseItem) -> some View {
        WorkspaceDetailField(
            title: vendorItem.id == item.preferredVendorItemId
                ? "Preferred Vendor • \(vendorItem.storeName)"
                : vendorItem.storeName,
            value: vendorItem.name
        )
    }

    private func loadVendors() async {
        var ids = item.jobSupplierIDs.filter { !$0.isEmpty }.sorted()
        if let preferredID = item.preferredVendorItemId, let index = ids.firstIndex(of: preferredID) {
            ids.remove(at: index)
            ids.insert(preferredID, at: 0)
        }
        vendorItems = []
        unresolvedVendorIDs = []
        guard !ids.isEmpty else { return }
        guard let companyID = masterDataManager.currentCompany?.id else {
            unresolvedVendorIDs = ids
            return
        }

        isLoading = true
        defer { isLoading = false }
        for id in ids {
            if Task.isCancelled { return }
            do {
                let vendorItem = try await dataService.getDataBaseItem(companyId: companyID, dataBaseItemId: id)
                if !Task.isCancelled { vendorItems.append(vendorItem) }
            } catch {
                if !Task.isCancelled { unresolvedVendorIDs.append(id) }
            }
        }
    }
}

private struct EditCatalogProductView: View {
    let original: GenericItem
    let companyID: String
    let dataService: any ProductionDataServiceProtocol
    let onSaved: (GenericItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @State private var item: GenericItem
    @State private var name: String
    @State private var subcategory: String
    @State private var price: String
    @State private var cost: String
    @State private var availableForJobs: Bool
    @State private var availableForParts: Bool
    @State private var taxable: Bool
    @State private var isSaving = false
    @State private var showError = false
    @State private var errorMessage = ""

    init(item: GenericItem, companyID: String, dataService: any ProductionDataServiceProtocol, onSaved: @escaping (GenericItem) -> Void) {
        original = item
        self.companyID = companyID
        self.dataService = dataService
        self.onSaved = onSaved
        _item = State(initialValue: item)
        _name = State(initialValue: item.productDisplayName)
        _subcategory = State(initialValue: item.subCategory ?? "")
        _price = State(initialValue: Self.amountText(item.billingRate ?? item.sellPrice))
        _cost = State(initialValue: Self.amountText(item.defaultCostCents ?? item.cost))
        _availableForJobs = State(initialValue: item.isAvailableForJobs)
        _availableForParts = State(initialValue: item.isAvailableForPartPurchase)
        _taxable = State(initialValue: item.taxable ?? false)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "Edit Product", systemImage: "shippingbox", subtitle: original.productDisplayName)
                WorkspacePanel(title: "Product Details", systemImage: "tag") {
                    WorkspaceEditField(title: "Name") { TextField("Product name", text: $name) }
                    WorkspaceEditField(title: "Description") { TextField("Description", text: $item.description, axis: .vertical).lineLimit(2...6) }
                    WorkspaceEditField(title: "SKU") { TextField("SKU", text: $item.sku) }
                    WorkspaceEditField(title: "Unit") { TextField("Unit", text: $item.UOM) }
                    WorkspaceEditField(title: "Category") { TextField("Category", text: $item.category) }
                    WorkspaceEditField(title: "Subcategory") { TextField("Subcategory", text: $subcategory) }
                }
                WorkspacePanel(title: "Pricing & Availability", systemImage: "dollarsign.circle") {
                    WorkspaceEditField(title: "Selling Price") { TextField("0.00", text: $price).keyboardType(.decimalPad) }
                    WorkspaceEditField(title: "Default Cost") { TextField("Optional", text: $cost).keyboardType(.decimalPad) }
                    Toggle("Available for Jobs", isOn: $availableForJobs)
                        .disabled(original.active == false || original.archived == true)
                    Toggle("Available for Part Purchase", isOn: $availableForParts)
                    Toggle("Taxable", isOn: $taxable)
                }
                WorkspacePanel(title: "Linked Vendor Items", systemImage: "storefront") {
                    Text("\(item.jobSupplierIDs.count) linked").foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .disabled(isSaving)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceEditActions(isSaving: isSaving, canSave: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                 cancel: { dismiss() }) { Task { await save() } }
        }
        .interactiveDismissDisabled(isSaving)
        .alert("Could Not Save Product", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage) }
    }

    private static func amountText(_ cents: Double?) -> String {
        DataBaseItemMoneyFormatter.dollarInputText(fromCents: cents)
    }

    private func cents(_ text: String) -> Double? {
        DataBaseItemMoneyFormatter.validatedCents(fromDollarInput: text)
    }

    private func save() async {
        guard !isSaving, masterDataManager.currentCompany?.id == companyID, masterDataManager.hasCompanyPermission("854") else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasCost = !cost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard !trimmedName.isEmpty, let sellingPrice = cents(price), !hasCost || cents(cost) != nil else {
            errorMessage = "Enter a product name and valid nonnegative prices."
            showError = true
            return
        }

        var updated = item
        var changes: [String: Any] = [:]
        if trimmedName != original.productDisplayName {
            updated.name = trimmedName
            updated.commonName = trimmedName
            changes["name"] = trimmedName
            changes["commonName"] = trimmedName
        }
        if item.description != original.description {
            changes["description"] = item.description
            if item.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                updated.specificName = ""
                changes["specificName"] = ""
            }
        }
        if item.sku != original.sku { changes["sku"] = item.sku }
        if item.UOM != original.UOM { changes["UOM"] = item.UOM }
        if item.category != original.category { changes["category"] = item.category }
        if subcategory != (original.subCategory ?? "") {
            updated.subCategory = subcategory
            changes["subCategory"] = subcategory
        }
        if price != Self.amountText(original.billingRate ?? original.sellPrice) {
            updated.billingRate = sellingPrice
            updated.sellPrice = sellingPrice
            changes["billingRate"] = sellingPrice
            changes["sellPrice"] = sellingPrice
        }
        if cost != Self.amountText(original.defaultCostCents ?? original.cost) {
            updated.defaultCostCents = cents(cost)
            updated.cost = cents(cost)
            changes["defaultCostCents"] = updated.defaultCostCents.map { $0 as Any } ?? NSNull()
            changes["cost"] = updated.cost.map { $0 as Any } ?? NSNull()
        }
        if availableForJobs != original.isAvailableForJobs {
            updated.availableForJobs = availableForJobs
            changes["availableForJobs"] = availableForJobs
        }
        if availableForParts != original.isAvailableForPartPurchase {
            updated.availableForPartPurchase = availableForParts
            changes["availableForPartPurchase"] = availableForParts
        }
        if taxable != (original.taxable ?? false) {
            updated.taxable = taxable
            changes["taxable"] = taxable
        }
        guard !changes.isEmpty else { dismiss(); return }
        updated.dateUpdated = Date()
        changes["dateUpdated"] = updated.dateUpdated
        isSaving = true
        defer { isSaving = false }
        do {
            try await dataService.updateCatalogProduct(companyId: companyID, productID: original.id, changes: changes)
            onSaved(updated)
            dismiss()
        } catch {
            errorMessage = error.userFacingMessage
            showError = true
        }
    }
}
