//
//  ShoppingListView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 12/14/23.
//
import SwiftUI

struct ShoppingListView: View {
    @EnvironmentObject var dataService: ProductionDataService
    @EnvironmentObject var masterDataManager: MasterDataManager
    @EnvironmentObject var navigationManager: NavigationStateManager

    @StateObject var shoppingVM: ShoppingListViewModel
    private let routeDate: Date?

    init(
        dataService: any ProductionDataServiceProtocol,
        routeDate: Date? = nil,
        initialTab: ShoppingCenterTab = .routePrep,
        initialTimeScope: ShoppingCenterTimeScope = .thisWeek
    ) {
        self.routeDate = routeDate

        _shoppingVM = StateObject(
            wrappedValue: ShoppingListViewModel(dataService: dataService)
        )

        _selectedTab = State(initialValue: initialTab)
        _selectedTimeScope = State(initialValue: initialTimeScope)
    }

    @State private var selectedTab: ShoppingCenterTab
    @State private var selectedTimeScope: ShoppingCenterTimeScope
    @State private var showAddNewShoppingListItem: Bool = false
    @State private var reloadCount = 0
    @State private var showRecentlyPurchasedItems: Bool = false
    @State private var statusItem: ShoppingListItem?
    @State private var detailItem: ShoppingListItem?

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        headerCard

                        if shoppingVM.loadFailed {
                            Button("Couldn’t load shopping items. Try again.") { reloadCount += 1 }
                                .shoppingCenterCard()
                        } else {
                            selectedSection
                        }

                        Color.clear.frame(height: 90)
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 4)
                }
            }

            if shoppingVM.isLoading {
                loadingOverlay
            }
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Shopping Center")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $detailItem) { item in
            ShoppingListItemDetailView(item: item, dataService: dataService)
        }
        .listActionDock {
            Menu {
                ForEach(ShoppingCenterTab.allCases) { tab in
                    Button {
                        selectedTab = tab
                    } label: {
                        Label(tab.rawValue, systemImage: selectedTab == tab ? "checkmark" : tab.systemImage)
                    }
                }
            } label: {
                ListActionIcon(.filter, title: "Shopping Center Sections")
            }
            Button { showAddNewShoppingListItem = true } label: {
                ListActionIcon(.add, title: "Add Shopping List Item")
            }
        }
        .sheet(isPresented: $showAddNewShoppingListItem, onDismiss: {
            reloadCount += 1
        }) {
            AddNewItemToShoppingList(dataService: dataService)
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $statusItem, onDismiss: {
            reloadCount += 1
        }) { item in
            ShoppingListItemStatusSheet(item: item, shoppingVM: shoppingVM)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .task(id: loadKey) {
            await reloadShoppingCenter()
        }
        .onChange(of: detailItem) { oldItem, newItem in
            guard oldItem != nil, newItem == nil else { return }
            reloadCount += 1
        }
        .refreshable {
            await reloadShoppingCenter()
        }
    }

    @ViewBuilder
    private var selectedSection: some View {
        switch selectedTab {
        case .routePrep:
            routePrepSection

        case .outstanding:
            outstandingSection

        case .myItems:
            itemSection(
                title: "My Items",
                subtitle: "Shopping items assigned directly to you.",
                systemImage: "person.crop.circle",
                items: shoppingVM.myItems,
                emptyTitle: "No assigned prep items.",
                emptyMessage: "Your assigned shopping items for this scope will appear here."
            )

        case .customers:
            groupedByCustomerSection

        case .jobs:
            groupedByJobSection

        case .purchased:
            itemSection(
                title: "Purchased",
                subtitle: "Items purchased but not yet installed or completed.",
                systemImage: ShoppingListStatus.purchased.shoppingSystemImage,
                items: shoppingVM.purchasedButNotInstalledItems,
                emptyTitle: "No purchased items need action.",
                emptyMessage: "Purchased items that still need installation will appear here."
            )
        }
    }

}
extension ShoppingListView {

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                headerPill(
                    title: "\(shoppingVM.routePrepItems.count)",
                    label: "Prep",
                    systemImage: "map"
                )

                headerPill(
                    title: "\(shoppingVM.purchasedButNotInstalledItems.count)",
                    label: "Purchased",
                    systemImage: ShoppingListStatus.purchased.shoppingSystemImage
                )

                headerPill(
                    title: "\(shoppingVM.myItems.count)",
                    label: "Mine",
                    systemImage: "person"
                )

                Spacer()
            }

            timeScopePicker
        }
        .shoppingCenterCard(material: true, padding: 12)
    }

    private var timeScopePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ShoppingCenterTimeScope.allCases) { scope in
                    Button {
                        guard selectedTimeScope != scope else { return }
                        selectedTimeScope = scope
                    } label: {
                        Label(timeScopeTitle(scope), systemImage: scope.systemImage)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(selectedTimeScope == scope ? .primary : .secondary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(
                                selectedTimeScope == scope ? Color.accentColor.opacity(0.16) : Color.clear,
                                in: Capsule()
                            )
                            .background(.thinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func timeScopeTitle(_ scope: ShoppingCenterTimeScope) -> String {
        guard scope == .today, let routeDate, !Calendar.current.isDateInToday(routeDate) else {
            return scope.rawValue
        }
        return routeDate.formatted(.dateTime.month(.abbreviated).day())
    }

    private var recentlyPurchasedItemsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()

            Button {
                showRecentlyPurchasedItems.toggle()

            } label: {
                HStack(spacing: 10) {
                    Image(systemName: showRecentlyPurchasedItems ? "chevron.up.circle" : ShoppingListStatus.purchased.shoppingSystemImage)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 34, height: 34)
                        .background(.thinMaterial, in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(showRecentlyPurchasedItems ? "Hide Recent Purchases" : "Show Recent Purchases")
                            .font(.subheadline.weight(.semibold))

                        Text("Recently purchased shopping items you may need to correct.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

                    Spacer()

                    if showRecentlyPurchasedItems {
                        Text("\(shoppingVM.purchasedButNotInstalledItems.count)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(.thinMaterial, in: Capsule())
                    } else {
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(12)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)

            if showRecentlyPurchasedItems {
                if shoppingVM.purchasedButNotInstalledItems.isEmpty {
                    emptyState(
                        title: "No recent purchases.",
                        message: "Purchased shopping items will appear here so mistakes are easier to fix.",
                        systemImage: ShoppingListStatus.purchased.shoppingSystemImage
                    )
                } else {
                    VStack(spacing: 8) {
                        ForEach(shoppingVM.purchasedButNotInstalledItems) { item in
                            shoppingItemLink(item)
                        }
                    }
                }
            }
        }
    }

    private var routePrepSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "Route Prep",
                subtitle: "Materials for your scheduled stops and assigned jobs.",
                systemImage: "map",
                count: shoppingVM.routePrepItems.count
            )

            if shoppingVM.routePrepItems.isEmpty {
                emptyState(
                    title: "No route prep items.",
                    message: "No open items for your scheduled stops or assigned jobs in this view.",
                    systemImage: "checkmark.circle"
                )
            } else {
                VStack(spacing: 8) {
                    ForEach(shoppingVM.routePrepItems) { item in
                        shoppingItemLink(item)
                    }
                }
            }

            recentlyPurchasedItemsSection
        }
        .shoppingCenterCard()
    }

    private var outstandingSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "Outstanding",
                subtitle: "Items to buy or install for your stops and jobs.",
                systemImage: "exclamationmark.circle",
                count: shoppingVM.routePrepItems.count
            )

            if shoppingVM.routePrepItems.isEmpty {
                emptyState(
                    title: "No outstanding items.",
                    message: "Items that need purchase or install action will appear here.",
                    systemImage: "checkmark.circle"
                )
            } else {
                VStack(spacing: 8) {
                    ForEach(shoppingVM.routePrepItems) { item in
                        shoppingItemLink(item)
                    }
                }
            }
        }
        .shoppingCenterCard()
    }

    private var groupedByCustomerSection: some View {
        groupedSection(
            title: "Customer Items",
            subtitle: "Customer items for your scheduled stops.",
            systemImage: "person.text.rectangle",
            items: shoppingVM.customerItems,
            groupTitle: { item in
                item.customerName ?? "Unknown Customer"
            },
            emptyTitle: "No customer items.",
            emptyMessage: "Customer-specific shopping actions will appear here."
        )
    }

    private var groupedByJobSection: some View {
        groupedSection(
            title: "Job Items",
            subtitle: "Materials for your assigned jobs and scheduled job visits.",
            systemImage: "briefcase",
            items: shoppingVM.jobItems,
            groupTitle: { item in
                item.jobId ?? "Unknown Job"
            },
            emptyTitle: "No job items.",
            emptyMessage: "Job materials needing route prep will appear here."
        )
    }

}
extension ShoppingListView {

    private func itemSection(
        title: String,
        subtitle: String,
        systemImage: String,
        items: [ShoppingListItem],
        emptyTitle: String,
        emptyMessage: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: title,
                subtitle: subtitle,
                systemImage: systemImage,
                count: items.count
            )

            if items.isEmpty {
                emptyState(
                    title: emptyTitle,
                    message: emptyMessage,
                    systemImage: systemImage
                )
            } else {
                VStack(spacing: 8) {
                    ForEach(items) { item in
                        shoppingItemLink(item)
                    }
                }
            }
        }
        .shoppingCenterCard()
    }

    private func groupedSection(
        title: String,
        subtitle: String,
        systemImage: String,
        items: [ShoppingListItem],
        groupTitle: @escaping (ShoppingListItem) -> String,
        emptyTitle: String,
        emptyMessage: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: title,
                subtitle: subtitle,
                systemImage: systemImage,
                count: items.count
            )

            if items.isEmpty {
                emptyState(
                    title: emptyTitle,
                    message: emptyMessage,
                    systemImage: systemImage
                )
            } else {
                let grouped = Dictionary(grouping: items, by: groupTitle)
                let keys = grouped.keys.sorted()

                VStack(spacing: 12) {
                    ForEach(keys, id: \.self) { key in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(key)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)

                                Spacer()

                                Text("\(grouped[key]?.count ?? 0)")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(.thinMaterial, in: Capsule())
                            }

                            VStack(spacing: 8) {
                                ForEach(grouped[key] ?? []) { item in
                                    shoppingItemLink(item)
                                }
                            }
                        }
                        .padding(12)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                }
            }
        }
        .shoppingCenterCard()
    }
}
extension ShoppingListView {

    private struct LoadKey: Equatable {
        var companyId: String?
        var userId: String?
        var timeScope: ShoppingCenterTimeScope
        var reloadCount: Int
    }

    private var loadKey: LoadKey {
        LoadKey(
            companyId: masterDataManager.currentCompany?.id,
            userId: masterDataManager.user?.id,
            timeScope: selectedTimeScope,
            reloadCount: reloadCount
        )
    }

    private func reloadShoppingCenter() async {
        await shoppingVM.loadRoutePrepShoppingItems(
            companyId: masterDataManager.currentCompany?.id,
            userId: masterDataManager.user?.id,
            timeScope: selectedTimeScope,
            referenceDate: routeDate ?? Date()
        )
    }
}
extension ShoppingListView {

    private func sectionHeader(
        title: String,
        subtitle: String,
        systemImage: String,
        count: Int
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 34, height: 34)
                .background(.thinMaterial, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline.weight(.semibold))

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            Text("\(count)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(.thinMaterial, in: Capsule())
        }
    }

    private func emptyState(
        title: String,
        message: String,
        systemImage: String
    ) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.secondary)

            Text(title)
                .font(.subheadline.weight(.semibold))

            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func headerPill(
        title: String,
        label: String,
        systemImage: String
    ) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
            Text(title)
                .fontWeight(.bold)
            Text(label)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(.thinMaterial, in: Capsule())
    }

    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.08)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                ProgressView()

                Text("Loading shopping center...")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(22)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
}
extension ShoppingListView {

    @ViewBuilder
    private func shoppingItemLink(_ item: ShoppingListItem) -> some View {
        if selectedTab == .routePrep {
            ShoppingListItemCardView(
                dataService: dataService,
                shoppingListItem: item,
                compact: true,
                onOpenDetails: {
                    if UIDevice.isIPhone {
                        detailItem = item
                    } else {
                        masterDataManager.selectedShoppingListItem = item
                    }
                },
                onChangeStatus: {
                    statusItem = item
                }
            )
        } else if UIDevice.isIPhone {
            NavigationLink {
                ShoppingListItemDetailView(
                    item: item,
                    dataService: dataService
                )
            } label: {
                ShoppingListItemCardView(
                    dataService: dataService,
                    shoppingListItem: item,
                    compact: true
                )
            }
            .buttonStyle(.plain)
        } else {
            Button {
                masterDataManager.selectedShoppingListItem = item
            } label: {
                ShoppingListItemCardView(
                    dataService: dataService,
                    shoppingListItem: item,
                    compact: true
                )
            }
            .buttonStyle(.plain)
        }
    }
}

struct CompanyShoppingListView: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var masterDataManager: MasterDataManager

    let dataService: any ProductionDataServiceProtocol

    @StateObject private var shoppingVM: ShoppingListViewModel
    @State private var searchTerm = ""
    @State private var selectedStatus: ShoppingListStatus?
    @State private var showFilters = false
    @State private var showSearch = false
    @State private var showAddNewShoppingListItem = false
    @State private var isLoading = false
    @State private var errorMessage: String?

    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
        _shoppingVM = StateObject(
            wrappedValue: ShoppingListViewModel(dataService: dataService)
        )
    }

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 14) {
                    headerCard
                    itemsSection
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .refreshable {
                await reloadCompanyShoppingList()
            }

            if isLoading {
                loadingOverlay
            }
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Company Shopping List")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .top, spacing: 0) {
            if showSearch {
                ListActionSearchField(prompt: "Search company shopping list", text: $searchTerm)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.listColor)
            }
        }
        .listActionDock {
            Button { showFilters = true } label: {
                ListActionIcon(.filter, isSelected: showFilters || selectedStatus != nil, title: "Filter Shopping List")
            }
            Button {
                Task { await reloadCompanyShoppingList() }
            } label: {
                ListActionIcon(.refresh, title: "Refresh Shopping List")
            }
            Button { showAddNewShoppingListItem = true } label: {
                ListActionIcon(.add, title: "Add Shopping List Item")
            }
            Button { showSearch.toggle() } label: {
                ListActionIcon(.search, isSelected: showSearch || !searchTerm.isEmpty, title: "Search Shopping List")
            }
        }
        .sheet(isPresented: $showFilters) { filterSheet }
        .sheet(isPresented: $showAddNewShoppingListItem, onDismiss: {
            Task { await reloadCompanyShoppingList() }
        }) {
            AddNewItemToShoppingList(dataService: dataService)
                .presentationDragIndicator(.visible)
        }
        .task {
            await reloadCompanyShoppingList()
        }
    }
}

private extension CompanyShoppingListView {
    var headerCard: some View {
        WorkspaceListHeader(
            title: "Company Shopping List",
            subtitle: "Items across jobs, customers, route prep, and personal lists.",
            systemImage: "cart.fill",
            metrics: [
                .init(title: "Total", value: companyItems.count.formatted(), tint: WorkspaceTone.blue.foreground(in: colorScheme)),
                .init(title: "Open", value: openItems.count.formatted(), tint: WorkspaceTone.amber.foreground(in: colorScheme)),
                .init(title: "Purchased", value: purchasedItems.count.formatted(), tint: WorkspaceTone.emerald.foreground(in: colorScheme))
            ],
            usesPanelSurface: true
        )
    }

    var filterSheet: some View {
        DripDropFilterSheet(
            title: "Shopping List Filters",
            isPresented: $showFilters,
            isResetDisabled: selectedStatus == nil,
            onReset: { selectedStatus = nil }
        ) {
            DripDropFilterSummaryCard(
                title: "\(filteredItems.count) items showing",
                subtitle: selectedStatus?.rawValue ?? "All statuses",
                systemImage: "cart.fill",
                tint: .orange
            )

            DripDropFilterSection(title: "Status", systemImage: "checklist", tint: .orange) {
                DripDropFilterMenuRow(
                    title: "Status",
                    selectionTitle: selectedStatus?.rawValue ?? "All statuses",
                    systemImage: "checklist",
                    tint: .orange
                ) {
                    Button {
                        selectedStatus = nil
                    } label: {
                        Label("All statuses (\(companyItems.count))", systemImage: selectedStatus == nil ? "checkmark" : "circle")
                    }

                    ForEach(ShoppingListStatus.allCases) { status in
                        let count = companyItems.filter { $0.status == status }.count
                        Button {
                            selectedStatus = status
                        } label: {
                            Label("\(status.rawValue) (\(count))", systemImage: selectedStatus == status ? "checkmark" : "circle")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    var itemsSection: some View {
        let items = filteredItems

        HStack {
            WorkspaceSectionHeading(title: selectedStatus?.rawValue ?? "All Items", systemImage: "list.bullet")
            Spacer()
            Text(items.count.formatted())
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .modifier(WorkspacePanelSurface())

        if let errorMessage {
            emptyState(
                title: "Could not load shopping list.",
                message: errorMessage,
                systemImage: "exclamationmark.triangle"
            )
        } else if items.isEmpty {
            emptyState(
                title: "No shopping items found.",
                message: "Try another search or status filter.",
                systemImage: "cart"
            )
        } else {
            ForEach(items) { item in
                NavigationLink(value: Route.shoppingListDetail(item: item, dataService: dataService)) {
                    ShoppingListItemCardView(
                        dataService: dataService,
                        shoppingListItem: item,
                        compact: true,
                        usesPanelSurface: true
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    var companyItems: [ShoppingListItem] {
        shoppingVM.allShoppingItems
            .filter { $0.shoppingListActive }
            .sorted { lhs, rhs in
            if lhs.status == rhs.status {
                return sortDate(lhs) > sortDate(rhs)
            }

            return lhs.status.rawValue < rhs.status.rawValue
        }
    }

    var filteredItems: [ShoppingListItem] {
        let statusFiltered = companyItems.filter { item in
            selectedStatus.map { item.status == $0 } ?? true
        }

        let cleanSearch = searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanSearch.isEmpty else { return statusFiltered }

        return statusFiltered.filter { item in
            [
                item.name,
                item.description,
                item.status.rawValue,
                item.category.rawValue,
                item.subCategory.rawValue,
                item.customerName ?? "",
                item.jobId ?? "",
                item.userName ?? "",
                item.purchaserName,
                item.dbItemId ?? "",
                item.purchasedItem ?? ""
            ]
            .joined(separator: " ")
            .lowercased()
            .contains(cleanSearch)
        }
    }

    var openItems: [ShoppingListItem] {
        companyItems.filter { $0.status.needsShoppingAction }
    }

    var purchasedItems: [ShoppingListItem] {
        companyItems.filter { $0.status == .purchased }
    }

    func sortDate(_ item: ShoppingListItem) -> Date {
        item.actionDate ?? item.datePurchased ?? .distantPast
    }

    func emptyState(
        title: String,
        message: String,
        systemImage: String
    ) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.secondary)

            Text(title)
                .font(.subheadline.weight(.semibold))

            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .modifier(WorkspacePanelSurface(padding: 0))
    }

    var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.08)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                ProgressView()

                Text("Loading company shopping list...")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(22)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    @MainActor
    func reloadCompanyShoppingList() async {
        guard let company = masterDataManager.currentCompany else { return }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            try await shoppingVM.getAllShoppingListItemsByCompany(companyId: company.id)
        } catch {
            errorMessage = error.userFacingMessage
            print("[CompanyShoppingListView][reloadCompanyShoppingList] \(error)")
        }
    }
}

private extension View {
    func shoppingCenterCard(material: Bool = false, padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(
                WorkspaceCardBackground(light: material ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(.background)),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
    }
}
