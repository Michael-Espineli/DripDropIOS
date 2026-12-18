//
//  ReceiptDatabaseListView.swift
//  Pool-Secretary-V2
//
//  Created by Michael Espineli on 9/8/23.
//

import SwiftUI

private enum DatabaseBillableFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case billable = "Billable"
    case notBillable = "Not Billable"

    var id: String { rawValue }
}

private enum DatabasePriceFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case priced = "Priced"
    case missingPrice = "No Price"

    var id: String { rawValue }
}

private enum DatabaseSortOption: String, CaseIterable, Identifiable {
    case nameAZ = "Name A-Z"
    case updatedNewest = "Recently Updated"
    case priceHigh = "Price High"
    case priceLow = "Price Low"
    case costHigh = "Cost High"

    var id: String { rawValue }
}

struct ReceiptDatabaseListView: View{
    @Environment(\.dismiss) private var dismiss

    @EnvironmentObject var navigationManager: NavigationStateManager
    @EnvironmentObject var masterDataManager : MasterDataManager

    @EnvironmentObject var dataService: ProductionDataService
    init(dataService: any ProductionDataServiceProtocol){
        _viewModel = StateObject(wrappedValue: ReceiptDatabaseViewModel(dataService: dataService))
    }
    @StateObject private var viewModel : ReceiptDatabaseViewModel

    @State private var selected = Set<DataBaseItem.ID>()
    @State var dataBaseItemList:[DataBaseItem] = []
    @State var showItemView:Bool = false
    @State var selectedItem:DataBaseItem? = nil
    @State var searchTerm = ""

    @State var showAddNew = false
    @State var showSearch = false
    @State var showFilter = false
    @State var loadingNewProducts = false

    @State private var billableFilter: DatabaseBillableFilter = .all
    @State private var priceFilter: DatabasePriceFilter = .all
    @State private var categoryFilter: DataBaseItemCategory? = nil
    @State private var subCategoryFilter: String? = nil
    @State private var storeFilter: String? = nil
    @State private var sortOption: DatabaseSortOption = .nameAZ

    var body: some View{
        ZStack{
            Color.listColor.ignoresSafeArea()
            if UIDevice.isIPhone {
                databaseItems
            } else {
                macDatabaseItems
            }
            icons
        }
        .onChange(of: searchTerm){ _ in
            refreshDisplayedItems()
        }
        .onChange(of: billableFilter) { _ in
            refreshDisplayedItems()
        }
        .onChange(of: priceFilter) { _ in
            refreshDisplayedItems()
        }
        .onChange(of: categoryFilter) { _ in
            refreshDisplayedItems()
        }
        .onChange(of: subCategoryFilter) { _ in
            refreshDisplayedItems()
        }
        .onChange(of: storeFilter) { _ in
            refreshDisplayedItems()
        }
        .onChange(of: sortOption) { _ in
            refreshDisplayedItems()
        }
        .task{
            await loadDataBaseItems()
        }
    }
}

extension ReceiptDatabaseListView {
    var databaseItems: some View {
        ScrollView(showsIndicators: false){
            LazyVStack(spacing: 10){
                if dataBaseItemList.isEmpty {
                    databaseEmptyState
                }

                ForEach(dataBaseItemList) { item in
                    NavigationLink(value: Route.dataBaseItem(dataBaseItem: item,dataService:dataService), label: {
                        DataBaseItemCardView(dataBaseItem: item)
                    })
                    .buttonStyle(.plain)

                    if item == dataBaseItemList.last{
                        loadingMoreView
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, showSearch ? 224 : 176)
        }
    }

    var macDatabaseItems: some View {
        ScrollView(showsIndicators: false){
            LazyVStack(spacing: 10){
                if dataBaseItemList.isEmpty {
                    databaseEmptyState
                }

                ForEach(dataBaseItemList) { item in
                    Button(action: {
                        masterDataManager.selectedDataBaseItem = item
                    }, label: {
                        DataBaseItemCardView(dataBaseItem: item)
                    })
                    .buttonStyle(.plain)

                    if item == dataBaseItemList.last{
                        loadingMoreView
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, showSearch ? 224 : 176)
        }
    }

    var databaseEmptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: hasActiveFilters ? "line.3.horizontal.decrease.circle" : "shippingbox")
                .font(.title2)
                .foregroundStyle(.secondary)

            Text(hasActiveFilters ? "No matching items." : "No vendor items yet.")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            Text(hasActiveFilters ? "Clear search or filters to expand the vendor item list." : "Add a vendor item to set purchase details and customer pricing.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 16)
        .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    var icons: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Spacer()

            ListActionDock {
                Button { showFilter.toggle() } label: {
                    ListActionIcon(.filter, isSelected: showFilter)
                        .overlay(alignment: .topTrailing) {
                            if activeFilterCount > 0 {
                                Text("\(activeFilterCount)")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(minWidth: 18, minHeight: 18)
                                    .background(ListAction.filter.tint, in: Circle())
                                    .offset(x: 3, y: -3)
                            }
                        }
                        .accessibilityValue("\(activeFilterCount) active filters")
                }
                .sheet(isPresented: $showFilter) { filterSheet }

                Button { showAddNew.toggle() } label: {
                    ListActionIcon(.add, title: "Add Vendor Item")
                }
                .sheet(isPresented: $showAddNew, onDismiss: {
                    Task { await loadDataBaseItems() }
                }) {
                    NavigationView {
                        AddNewDatabaseItem(dataService: dataService)
                    }
                }

                Button { showSearch.toggle() } label: {
                    ListActionIcon(.search, isSelected: showSearch)
                }
            }

            if showSearch {
                searchBar
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var searchBar: some View {
        HStack(spacing: 10){
            Image(systemName: "magnifyingglass")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            TextField("Search items, SKU, category, or store", text: $searchTerm)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)

            if !searchTerm.isEmpty {
                Button(action: {
                    searchTerm = ""
                }, label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                })
                .buttonStyle(.plain)
            }
        }
        .font(.subheadline)
        .padding(12)
        .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var loadingMoreView: some View {
        HStack{
            if loadingNewProducts {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .onAppear{
            Task{
                await loadDataBaseItems(showPagingIndicator: true)
            }
        }
    }
}

extension ReceiptDatabaseListView {
    private var filterSheet: some View {
        DripDropFilterSheet(
            title: "Vendor Item Filters",
            isPresented: $showFilter,
            isResetDisabled: !hasActiveFilters,
            onReset: resetFilters
        ) {
            DripDropFilterSummaryCard(
                title: "\(dataBaseItemList.count) of \(viewModel.dataBaseItems.count) items",
                subtitle: activeFilterCount == 0 ? "No filters applied." : "\(activeFilterCount) active filter\(activeFilterCount == 1 ? "" : "s").",
                systemImage: "shippingbox.fill",
                tint: .orange
            )

            DripDropFilterSection(
                title: "Billing & Pricing",
                systemImage: "dollarsign.circle",
                tint: .poolGreen
            ) {
                DripDropFilterMenuRow(title: "Billable", selectionTitle: billableFilter.rawValue, systemImage: "checkmark.seal", tint: .poolGreen) {
                    Picker("Billable", selection: $billableFilter) {
                        ForEach(DatabaseBillableFilter.allCases) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                    .pickerStyle(.inline)
                }

                DripDropFilterMenuRow(title: "Price", selectionTitle: priceFilter.rawValue, systemImage: "tag", tint: .poolGreen) {
                    Picker("Price", selection: $priceFilter) {
                        ForEach(DatabasePriceFilter.allCases) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                    .pickerStyle(.inline)
                }
            }

            DripDropFilterSection(
                title: "Classification",
                systemImage: "square.grid.2x2",
                tint: .poolBlue
            ) {
                DripDropFilterMenuRow(
                    title: "Category",
                    selectionTitle: categoryFilter?.rawValue ?? "All categories",
                    systemImage: "tag"
                ) {
                    Picker("Category", selection: $categoryFilter) {
                        Text("All categories").tag(nil as DataBaseItemCategory?)
                        ForEach(DataBaseItemCategory.allCases.filter { $0 != .na }, id: \.self) { category in
                            Text(category.rawValue).tag(category as DataBaseItemCategory?)
                        }
                    }
                    .pickerStyle(.inline)
                }

                DripDropFilterMenuRow(
                    title: "Subcategory",
                    selectionTitle: subCategoryFilter ?? "All subcategories",
                    systemImage: "tag.circle"
                ) {
                    Picker("Subcategory", selection: $subCategoryFilter) {
                        Text("All subcategories").tag(nil as String?)
                        ForEach(subCategoryOptions, id: \.self) { subCategory in
                            Text(subCategory).tag(subCategory as String?)
                        }
                    }
                    .pickerStyle(.inline)
                }
            }

            DripDropFilterSection(
                title: "Store",
                systemImage: "storefront",
                tint: .orange
            ) {
                DripDropFilterMenuRow(
                    title: "Vendor",
                    selectionTitle: storeFilter ?? "All stores",
                    systemImage: "building.2",
                    tint: .orange
                ) {
                    Picker("Store", selection: $storeFilter) {
                        Text("All stores").tag(nil as String?)
                        ForEach(storeOptions, id: \.self) { storeName in
                            Text(storeName).tag(storeName as String?)
                        }
                    }
                    .pickerStyle(.inline)
                }
            }

            DripDropFilterSection(
                title: "Sort",
                systemImage: "arrow.up.arrow.down",
                tint: .poolBlue
            ) {
                DripDropFilterMenuRow(
                    title: "Order",
                    selectionTitle: sortOption.rawValue,
                    systemImage: "arrow.up.arrow.down"
                ) {
                    Picker("Sort", selection: $sortOption) {
                        ForEach(DatabaseSortOption.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                }
            }
        }
    }
}

extension ReceiptDatabaseListView {
    private var storeOptions: [String] {
        Array(Set(viewModel.dataBaseItems.map { $0.storeName.trimmingCharacters(in: .whitespacesAndNewlines) }))
            .filter { !$0.isEmpty }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private var hasActiveFilters: Bool {
        !searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        billableFilter != .all ||
        priceFilter != .all ||
        categoryFilter != nil ||
        subCategoryFilter != nil ||
        storeFilter != nil ||
        sortOption != .nameAZ
    }

    private var activeFilterCount: Int {
        var count = 0
        if !searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { count += 1 }
        if billableFilter != .all { count += 1 }
        if priceFilter != .all { count += 1 }
        if categoryFilter != nil { count += 1 }
        if subCategoryFilter != nil { count += 1 }
        if storeFilter != nil { count += 1 }
        if sortOption != .nameAZ { count += 1 }

        return count
    }

    private func loadDataBaseItems(showPagingIndicator: Bool = false) async {
        if loadingNewProducts { return }

        if showPagingIndicator {
            loadingNewProducts = true
        }
        defer {
            if showPagingIndicator {
                loadingNewProducts = false
            }
        }

        guard let company = masterDataManager.currentCompany else { return }

        do {
            try await viewModel.getAllDataBaseItemsByName(companyId: company.id)
            refreshDisplayedItems()
        } catch {
            print(error)
        }
    }

    private var subCategoryOptions: [String] {
        let labels = viewModel.dataBaseItems.compactMap(\.subCategory)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return Set(labels).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private func refreshDisplayedItems() {
        var items = viewModel.dataBaseItems
        let term = searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if !term.isEmpty {
            items = items.filter { item in
                searchableText(for: item).contains(term)
            }
        }

        switch billableFilter {
        case .all:
            break
        case .billable:
            items = items.filter { $0.billable }
        case .notBillable:
            items = items.filter { !$0.billable }
        }

        switch priceFilter {
        case .all:
            break
        case .priced:
            items = items.filter { $0.billable && DataBaseItemMoneyFormatter.hasCustomerPrice($0) }
        case .missingPrice:
            items = items.filter { $0.billable && !DataBaseItemMoneyFormatter.hasCustomerPrice($0) }
        }

        if let categoryFilter {
            items = items.filter { $0.category == categoryFilter }
        }

        if let subCategoryFilter {
            items = items.filter { $0.subCategory == subCategoryFilter }
        }

        if let storeFilter {
            items = items.filter { $0.storeName == storeFilter }
        }

        dataBaseItemList = sortedItems(items)
    }

    private func resetFilters() {
        searchTerm = ""
        billableFilter = .all
        priceFilter = .all
        categoryFilter = nil
        subCategoryFilter = nil
        storeFilter = nil
        sortOption = .nameAZ
        refreshDisplayedItems()
    }

    private func searchableText(for item: DataBaseItem) -> String {
        [
            item.name,
            item.sku,
            item.description,
            item.category.rawValue,
            item.subCategory ?? "",
            item.storeName,
            item.size,
            item.color,
            item.UOM.rawValue,
            item.billable ? "billable" : "not billable",
            DataBaseItemMoneyFormatter.customerPriceText(for: item),
            DataBaseItemMoneyFormatter.costText(for: item)
        ]
            .joined(separator: " ")
            .lowercased()
    }

    private func sortedItems(_ items: [DataBaseItem]) -> [DataBaseItem] {
        items.sorted { lhs, rhs in
            switch sortOption {
            case .nameAZ:
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            case .updatedNewest:
                return lhs.dateUpdated > rhs.dateUpdated
            case .priceHigh:
                if customerPriceCents(lhs) == customerPriceCents(rhs) {
                    return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                }
                return customerPriceCents(lhs) > customerPriceCents(rhs)
            case .priceLow:
                if customerPriceCents(lhs) == customerPriceCents(rhs) {
                    return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                }
                return customerPriceCents(lhs) < customerPriceCents(rhs)
            case .costHigh:
                if lhs.rate == rhs.rate {
                    return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                }
                return lhs.rate > rhs.rate
            }
        }
    }

    private func customerPriceCents(_ item: DataBaseItem) -> Double {
        guard item.billable else { return 0 }

        return item.sellPrice ?? 0
    }
}
