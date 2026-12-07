//
//  GenericItemDetailView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 1/27/24.
//

import SwiftUI

struct GenericItemDetailView: View {
    let item: GenericItem
    let dataService: any ProductionDataServiceProtocol

    @EnvironmentObject private var masterDataManager: MasterDataManager
    @State private var vendorItems: [DataBaseItem] = []
    @State private var unresolvedVendorIDs: [String] = []
    @State private var isLoading = false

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
        .navigationTitle("Product Details")
        .navigationBarTitleDisplayMode(.inline)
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
