//
//  GenericItemList.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 1/27/24.
//

import SwiftUI

struct GenericItemList: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var genericItemVM: GenericItemViewModel
    @State private var searchTerm = ""
    @State private var showSearch = false
    @State private var showFilter = false
    @State private var selectedCategory: String?
    @State private var isLoading = true
    @State private var loadError: String?

    private let dataService: any ProductionDataServiceProtocol

    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
        _genericItemVM = StateObject(wrappedValue: GenericItemViewModel(dataService: dataService))
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if isLoading {
                    ProgressView("Loading products…")
                } else if let loadError {
                    ContentUnavailableView("Products Unavailable", systemImage: "exclamationmark.circle", description: Text(loadError))
                } else if displayedGenericItems.isEmpty {
                    ContentUnavailableView("No Products Found", systemImage: "shippingbox")
                } else {
                    ForEach(displayedGenericItems) { item in
                        if UIDevice.isIPhone {
                            NavigationLink(value: Route.genericItem(item: item, dataService: dataService)) {
                                productRow(item)
                            }
                        } else {
                            Button {
                                masterDataManager.selectedGenericItem = item
                                masterDataManager.selectedID = item.id
                            } label: {
                                productRow(item)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if showSearch {
                ListActionSearchField(prompt: "Search products", text: $searchTerm)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.listColor)
            }
        }
        .background(Color.listColor.ignoresSafeArea())
        .navigationTitle("Product Catalog")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showFilter = true
                } label: {
                    ListActionIcon(.filter, isSelected: showFilter || selectedCategory != nil, title: "Filter Products")
                }
                .buttonStyle(.plain)
                Button { showSearch.toggle() } label: {
                    ListActionIcon(.search, isSelected: showSearch || !searchTerm.isEmpty, title: "Search Products")
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $showFilter) { genericItemFilterSheet }
        .task(id: masterDataManager.currentCompany?.id) { await loadProducts() }
        .refreshable { await loadProducts() }
    }

    private func productRow(_ item: GenericItem) -> some View {
        WorkspaceSettingsRow(
            title: item.productDisplayName,
            systemImage: "shippingbox",
            subtitle: [item.category, item.sku].filter { !$0.isEmpty }.joined(separator: " • ")
        )
    }

    private func loadProducts() async {
        guard let companyID = masterDataManager.currentCompany?.id else {
            isLoading = false
            loadError = "Select a company to view products."
            return
        }

        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            try await genericItemVM.getAllGenericItems(companyId: companyID)
        } catch {
            if !Task.isCancelled { loadError = error.userFacingMessage }
        }
    }

    private var genericItemFilterSheet: some View {
        DripDropFilterSheet(
            title: "Product Filters",
            isPresented: $showFilter,
            isResetDisabled: selectedCategory == nil,
            onReset: resetGenericFilters
        ) {
            DripDropFilterSummaryCard(
                title: "\(displayedGenericItems.count) products",
                subtitle: selectedCategory ?? "All categories",
                systemImage: "shippingbox.fill",
                tint: .accentColor
            )

            DripDropFilterSection(
                title: "Classification",
                systemImage: "square.grid.2x2",
                tint: .poolBlue
            ) {
                DripDropFilterRow(
                    title: "Category",
                    subtitle: selectedCategory ?? "All categories",
                    systemImage: "tag",
                    tint: .poolBlue
                ) {
                    Picker("Category", selection: $selectedCategory) {
                        Text("All categories").tag(nil as String?)

                        ForEach(genericCategoryOptions, id: \.self) { category in
                            Text(category).tag(category as String?)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var displayedGenericItems: [GenericItem] {
        var items = genericItemVM.genericItems

        if let selectedCategory {
            items = items.filter { $0.category.trimmingCharacters(in: .whitespacesAndNewlines) == selectedCategory }
        }

        let term = searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !term.isEmpty {
            items = items.filter { item in
                [
                    item.productDisplayName,
                    item.specificName,
                    item.category,
                    item.subCategory ?? "",
                    item.description,
                    item.sku,
                    item.UOM
                ]
                    .joined(separator: " ")
                    .lowercased()
                    .contains(term)
            }
        }

        return items.sorted {
            $0.productDisplayName.localizedCaseInsensitiveCompare($1.productDisplayName) == .orderedAscending
        }
    }

    private var genericCategoryOptions: [String] {
        Array(Set(genericItemVM.genericItems.map { $0.category.trimmingCharacters(in: .whitespacesAndNewlines) }))
            .filter { !$0.isEmpty }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private func resetGenericFilters() {
        selectedCategory = nil
    }

}
