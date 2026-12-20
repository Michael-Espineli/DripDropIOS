//
//  MobileHome.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 4/2/24.
//

import SwiftUI
import FirebaseFunctions
import FirebaseFirestore
import FirebaseFirestoreSwift
enum MobileHomeScreenCategories:String {
    case all
    case routing
    case operations
    case finance
    case managment
    case publicView
    case myCompany
    case settings
    case sales
    case marketing
}

struct MobileHome: View {
    
    @EnvironmentObject private var navigationManager: NavigationStateManager
    @EnvironmentObject private var masterDataManager : MasterDataManager
    @EnvironmentObject private var dataService: ProductionDataService
    @EnvironmentObject private var masterRoleManager: MasterRoleManager

    @StateObject private var VM : MobileHomeViewModel
    @Environment(\.scenePhase) private var phase
    @StateObject var termsTemplateVM : TermsTemplateListViewModel
    @StateObject var mobileRouteVM: MobileDailyRouteDisplayViewModel
    @StateObject var fleetVM : FleetViewModel
    @StateObject var techListVM : TechListViewModel
    @StateObject var routeBoardVM: RouteBoardViewModel
    @StateObject var customerVM: CustomerListViewModel
    @StateObject var customerProfileVM: CustomerProfileViewModel

    

    private let onInitialLoadFinished: () -> Void

    init(dataService:any ProductionDataServiceProtocol, onInitialLoadFinished: @escaping () -> Void = {}) {
        self.onInitialLoadFinished = onInitialLoadFinished
        _VM = StateObject(wrappedValue: MobileHomeViewModel(dataService: dataService))
        _mobileRouteVM = StateObject(wrappedValue: MobileDailyRouteDisplayViewModel(dataService: dataService))
        _fleetVM = StateObject(wrappedValue: FleetViewModel(dataService: dataService))
        _termsTemplateVM = StateObject(wrappedValue: TermsTemplateListViewModel(dataService: dataService))
        _techListVM = StateObject(wrappedValue: TechListViewModel(dataService: dataService))
        _routeBoardVM = StateObject(wrappedValue: RouteBoardViewModel(dataService: dataService))
        _customerVM = StateObject(wrappedValue: CustomerListViewModel(dataService: dataService))
        _customerProfileVM = StateObject(wrappedValue: CustomerProfileViewModel(dataService: dataService))

    }

    @StateObject private var roleVM = RoleViewModel()
    @StateObject private var userVM = UserViewModel()
    @StateObject private var userAccessVM = UserAccessViewModel()
    @State private var showSettings: Bool = false

    @State private var jobSettingsPicker:String = "Present"
    var body: some View {
        
            ZStack(alignment: .bottomLeading) {
            NavigationStack(path: $navigationManager.routes, root: {
                    TabView(selection: $masterDataManager.tabViewSelection) {
                        ProfileView(dataService: dataService)
                            .tabItem {
                                Label("Profile", systemImage: "person")
                            }
                            .tag("Profile")
                            //----------------------------------------
                            //Add Back in During Roll out of Phase 2
                            //----------------------------------------

                        mainDashboard
                            .tabItem {
                                Label("Dashboard", systemImage: "list.dash")
                            }
                            .tag("Dashboard")
                        if masterDataManager.messagingEnabled {
                            ChatListView(dataService: dataService)
                                .tabItem {
                                    Label("Messages", systemImage: "message")
                                }
                                .tag("Messages")
                        }
                        SettingsView(dataService: dataService)
                            .tabItem {
                                Label("Settings", systemImage: "gear")
                            }
                            .tag("Preferences")
                    }
                .navigationDestination(for: Route.self) { $0 }
            })
            .environmentObject(mobileRouteVM)
            .environmentObject(fleetVM)
            .environmentObject(termsTemplateVM)
            .environmentObject(techListVM)
            .environmentObject(routeBoardVM)
            .environmentObject(customerVM)
            .environmentObject(customerProfileVM)
                if masterDataManager.currentCompany != nil {
                routeDashboardFloatingButton
                }
            }
        .toolbar{
            ToolbarItem{
                Button(action: {
                    self.showSettings.toggle()
                }, label: {
                    Image(systemName: "gear")
                })
            }
        }
//        .navigationTitle("Mobile Home")
//        .navigationBarTitleDisplayMode(.inline)
//        .toolbarBackground(.blue)

        .task {
            defer {
                if !Task.isCancelled { onInitialLoadFinished() }
            }
            masterRoleManager.start(companyId: masterDataManager.currentCompany?.id, userId: masterDataManager.user?.id)
            await masterDataManager.loadFeatureFlags()
            
            if let company = masterDataManager.currentCompany, let user = masterDataManager.user {
                do {
                    try await userAccessVM.getAllUserAvailableCompanies(userId: user.id)
                    try await userAccessVM.getCompaniesFromAccess(accessList: userAccessVM.allAvailableAccess)
                    masterDataManager.allCompanies = userAccessVM.companies
                } catch {
                    print("Error 2 Mobile Home")
                    
                    print(error)
                }
            }
             
        }
        
        .onChange(of: masterDataManager.currentCompany?.id) { _ in
            masterDataManager.role = nil
            masterRoleManager.start(companyId: masterDataManager.currentCompany?.id, userId: masterDataManager.user?.id)
        }
        .onChange(of: masterRoleManager.role) { role in
            masterDataManager.role = role
        }
        .onDisappear(perform: {
            masterRoleManager.stop()
        })
        .onChange(of: phase) { newPhase in
            switch newPhase {
            case .background: background()
            case .active: foreground()
            default: break
            }
        }
        
        .onChange(of: navigationManager.routes,
                  perform: {
            routes in
            Task{
                if let user = masterDataManager.user,
                   let company = masterDataManager.currentCompany,
                   let selectedCategory = masterDataManager.selectedCategory,
                   
                    let route = routes.last {
                    do {
                        let routeString = convertRouteToString(route: route)
                        let itemId:String = masterDataManager.selectedID ?? ""//Developer Figure out how to get the selectedID
                        try await userVM.addRecentActivity(
                            userId: user.id,
                            recentActivity: RecentActivityModel(
                                id: routeString.rawValue+itemId,
                                companyId: company.id,
                                category: selectedCategory,
                                route: routeString,
                                itemId: itemId,
                                name: "",
                                date: Date())
                        )
                    } catch {
                        print(error)
                    }
                }
            }
        })
    }
    func background() {
        print("App Entering Background From Mobile Home")
    }
    func foreground() {
        print("App Entering Foreground From Mobile Home")
        let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
        print(timer)
    }
    private var routeDashboardFloatingButton: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)

        return Button {
            masterDataManager.tabViewSelection = "Dashboard"
            masterDataManager.mobileHomeScreen = .routing
            navigationManager.replace(stack: [Route.employeeMainDailyDisplayView(dataService: dataService)])
        } label: {
            Image(systemName: "map.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: ListActionIcon.size, height: ListActionIcon.size)
                .background(Color.accentColor, in: shape)
                .shadow(color: Color.black.opacity(0.22), radius: 10, x: 0, y: 6)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.leading, 16)
        .padding(.bottom, 72)
        .accessibilityLabel("Back to route dashboard")
    }
}

private struct MobileReimaginedMainDashboard: View {
    let dataService: any ProductionDataServiceProtocol

    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var navigationManager: NavigationStateManager
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @EnvironmentObject private var routeVM: MobileDailyRouteDisplayViewModel

    @StateObject private var repairRequestVM: RepairRequestViewModel
    @StateObject private var jobList = JobListViewModel(mode: .operations, assignedToMe: true)
    @StateObject private var alertVM: CompanyAlertViewModel
    @State private var isLoading: Bool = false
    @State private var todoWorkspace: ToDoWorkspace = .empty
    @State private var todoSnapshotGeneration = UUID()
    @State private var todoSnapshotTask: Task<Void, Never>?
    @State private var todoSnapshotError: String?
    @State private var workOfferSnapshot: MobileDashboardWorkOfferSnapshot = .empty
    @State private var workOfferSnapshotError: String?
    @State private var purchaseReconciliationPreview: MobilePurchaseReconciliationPreview = .empty
    @State private var purchaseReconciliationPreviewError: String?

    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
        _repairRequestVM = StateObject(wrappedValue: RepairRequestViewModel(dataService: dataService))
        _alertVM = StateObject(wrappedValue: CompanyAlertViewModel(dataService: dataService))
    }

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            if masterDataManager.currentCompany == nil {
                NoCompanySelectedView(dataService: dataService)
            } else {
                VStack(spacing: 0) {
                    workAreaSelector
                    selectedWorkAreaContent
                }
            }
        }
    }

    private var workAreaSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(availableWorkAreas, id: \.rawValue) { area in
                    workAreaButton(area)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .background(colorScheme == .dark ? AnyShapeStyle(Color.listColor) : AnyShapeStyle(.regularMaterial))
    }

    @ViewBuilder
    private var selectedWorkAreaContent: some View {
        switch masterDataManager.mobileHomeScreen {
        case .routing, .all:
            CompanyPermissionDestination(permissions: ["2"]) {
                MobileDashboardOverview(dataService: dataService) {
                    reimaginedDashboardOverview
                }
            }
        case .operations:
            FeatureFlaggedOperationsSectionView(dataService: dataService)
        case .sales:
            FeatureFlaggedSalesSectionView(dataService: dataService)
        case .marketing:
            FeatureFlaggedMarketingSectionView(dataService: dataService)
        case .finance:
            FeatureFlaggedFinanceSectionView(dataService: dataService)
        case .managment:
            FeatureFlaggedManagementSectionView(dataService: dataService)
        case .publicView:
            MarketPlaceView(dataService: dataService)
        case .myCompany:
            MyCompany(dataService: dataService)
        case .settings:
            FeatureFlaggedCompanySettingsSectionView(dataService: dataService)
        }
    }

    private var reimaginedDashboardOverview: some View {
        ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    heroHeader
                    quickActionsGrid
                    if shouldShowAlertsSection {
                        alertsOverviewSection
                    }
                    if masterDataManager.hasCompanyPermission("312") { todoSnapshotSection }
                    workOffersSnapshotSection
                    purchaseReconciliationSnapshotSection

                Color.clear.frame(height: 90)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .overlay(alignment: .topTrailing) {
            if isLoading { ProgressView().padding(12) }
        }
        .task(id: dashboardLoadIdentity) {
            await startDashboardListeners()
        }
        .onChange(of: masterDataManager.role) { _ in
            if let companyId = masterDataManager.currentCompany?.id {
                startTodoSnapshotListener(companyId: companyId)
            }
        }
        .onDisappear {
            repairRequestVM.removeListenerForRepairRequest()
            jobList.stop()
            stopTodoSnapshotListener()
            isLoading = false
        }
    }

    private var heroHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(greeting)
                        .font(.title3.weight(.semibold))

                    Text(masterDataManager.currentCompany?.name ?? "Drip Drop")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(weekDay(date: Date()))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.poolBlue, in: Capsule())
            }

            HStack(spacing: 10) {
                summaryMetric(
                    title: "Route",
                    value: "\(routeFinishedCount)/\(routeTotalCount)",
                    systemImage: "map",
                    tint: .poolGreen,
                    route: .employeeMainDailyDisplayView(dataService: dataService)
                )

                summaryMetric(
                    title: "Pending",
                    value: "\(pendingRepairRequests.count)",
                    systemImage: "wrench.adjustable.fill",
                    tint: .orange,
                    route: .repairRequestList(dataService: dataService)
                )

                summaryMetric(
                    title: "Jobs",
                    value: personalJobCount,
                    systemImage: "briefcase.fill",
                    tint: .poolBlue,
                    route: .jobs(dataService: dataService, assignedToMe: true)
                )
            }
        }
        .mobileMainCard(material: true)
    }

    private var alertsOverviewSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionLabel(
                title: "Alerts",
                subtitle: "\(dashboardAlerts.count) item\(dashboardAlerts.count == 1 ? "" : "s") need attention.",
                systemImage: "bell.badge.fill"
            )

            VStack(spacing: 8) {
                ForEach(dashboardAlerts) { alert in
                    NavigationLink(value: Route.companyAlerts(dataService: dataService)) {
                        alertRow(alert)
                    }
                    .buttonStyle(.plain)
                }

                NavigationLink(value: Route.companyAlerts(dataService: dataService)) {
                    HStack {
                        Text("View all alerts")
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.poolBlue)
                    .padding(.top, 2)
                }
                .buttonStyle(.plain)
            }
        }
        .mobileMainCard(background: WorkspaceRaisedCardBackground())
    }

    private var todoSnapshotSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(
                title: "Todo Snapshot",
                subtitle: "\(openTodoSnapshotItems.count) open, \(todoAttentionItems.count) need attention",
                systemImage: "checklist",
                route: .toDoList(dataService: dataService)
            )

            HStack(spacing: 8) {
                snapshotMetric(title: "Open", value: "\(openTodoSnapshotItems.count)", tint: .poolBlue)
                snapshotMetric(title: "Mine", value: "\(assignedTodoSnapshotItems.count)", tint: .poolGreen)
                snapshotMetric(title: "Attention", value: "\(todoAttentionItems.count)", tint: todoAttentionItems.isEmpty ? .gray : .orange)
            }

            if let todoSnapshotError {
                Text("Todos unavailable: \(todoSnapshotError)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .mobileMainCard(background: WorkspaceRaisedCardBackground())
    }

    private var workOffersSnapshotSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            workOffersSnapshotHeader

            LazyVGrid(columns: quickActionColumns, spacing: 8) {
                snapshotMetric(title: "Pending", value: "\(workOfferSnapshot.pendingOfferCount)", tint: .poolBlue)
                snapshotMetric(title: "Boards", value: "\(workOfferSnapshot.boardOfferCount)", tint: .poolGreen)
                snapshotMetric(title: "Current", value: "\(workOfferSnapshot.currentOfferCount)", tint: .orange)
                snapshotMetric(title: "Rejected 30d", value: "\(workOfferSnapshot.rejectedRecentOfferCount)", tint: .red)
            }

            if let workOfferSnapshotError {
                Text("Work offers unavailable: \(workOfferSnapshotError)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .mobileMainCard(background: WorkspaceRaisedCardBackground())
    }

    private var purchaseReconciliationSnapshotSection: some View {
        NavigationLink {
            MobilePurchaseReconciliationView(dataService: dataService) {
                guard let companyId = masterDataManager.currentCompany?.id,
                      let technicianId = purchaseReconciliationTechnicianId else { return }
                await loadPurchaseReconciliationPreview(companyId: companyId, technicianId: technicianId)
            }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "cart.badge.questionmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 34, height: 34)
                        .background(.thinMaterial, in: Circle())

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Reconcile Purchases")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.primary)

                        Text(purchaseReconciliationPreview.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 32, height: 32)
                        .background(.thinMaterial, in: Circle())
                }

                HStack(spacing: 8) {
                    snapshotMetric(
                        title: "Need review",
                        value: "\(purchaseReconciliationPreview.unresolvedCount)",
                        tint: purchaseReconciliationPreview.unresolvedCount > 0 ? .orange : .gray
                    )
                    snapshotMetric(
                        title: "Showing",
                        value: "Open",
                        tint: .poolGreen
                    )
                    snapshotMetric(
                        title: "Window",
                        value: "30d",
                        tint: .poolBlue
                    )
                }

                if !purchaseReconciliationPreview.recentItemNames.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(purchaseReconciliationPreview.recentItemNames, id: \.self) { name in
                            Label(name, systemImage: "shippingbox")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }

                if let purchaseReconciliationPreviewError {
                    Text("Purchases unavailable: \(purchaseReconciliationPreviewError)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
        .buttonStyle(.plain)
        .mobileMainCard(background: WorkspaceRaisedCardBackground())
    }

    @ViewBuilder
    private var workOffersSnapshotHeader: some View {
        if let companyUser = masterDataManager.companyUser {
            sectionHeader(
                title: "Work Offers",
                subtitle: workOfferSnapshot.subtitle,
                systemImage: "list.bullet.clipboard",
                route: .technicianWorkCenter(dataService: dataService, companyUser: companyUser)
            )
        } else {
            sectionLabel(
                title: "Work Offers",
                subtitle: "Connect your company user profile to see offers.",
                systemImage: "list.bullet.clipboard"
            )
        }
    }

    private func workAreaButton(_ area: MobileHomeScreenCategories) -> some View {
        let isSelected = masterDataManager.mobileHomeScreen == area

        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                masterDataManager.mobileHomeScreen = area
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: workAreaIcon(area))
                    .font(.caption.weight(.semibold))

                Text(workAreaTitle(area))
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(WorkspaceCardBackground(light: BackgroundStyle())),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSelected ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var quickActionsGrid: some View {
        LazyVGrid(columns: quickActionColumns, spacing: 10) {
            quickAction(
                title: "Shopping",
                subtitle: "Items to buy",
                systemImage: "cart",
                tint: .poolGreen,
                route: .shoppingList(dataService: dataService)
            )

            quickAction(
                title: "Repair",
                subtitle: "Create request",
                systemImage: "wrench.adjustable.fill",
                tint: .orange,
                route: .createRepairRequest(dataService: dataService)
            )

            quickAction(
                title: "Jobs",
                subtitle: "Assigned work orders",
                systemImage: "briefcase",
                tint: .poolBlue,
                route: .jobs(dataService: dataService, assignedToMe: true)
            )

            quickAction(
                title: "Create Lead",
                subtitle: "New request",
                systemImage: "person.crop.circle.badge.plus",
                tint: .poolYellow
            ) {
                CompanyLeadEditorView(dataService: dataService)
            }
        }
    }

    private func workAreaTile(_ area: MobileHomeScreenCategories) -> some View {
        Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                masterDataManager.mobileHomeScreen = area
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: workAreaIcon(area))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(workAreaTint(area))
                    .frame(width: 34, height: 34)
                    .background(workAreaTint(area).opacity(0.13), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(workAreaTitle(area))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(workAreaSubtitle(area))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.primary.opacity(0.07), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func quickAction(
        title: String,
        subtitle: String,
        systemImage: String,
        tint: Color,
        route: Route
    ) -> some View {
        NavigationLink(value: route) {
            MobileDashboardQuickActionLabel(title: title, subtitle: subtitle, systemImage: systemImage, tint: tint)
        }
        .buttonStyle(.plain)
    }

    private func quickAction<Destination: View>(
        title: String,
        subtitle: String,
        systemImage: String,
        tint: Color,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        NavigationLink(destination: destination()) {
            quickActionContent(
                title: title,
                subtitle: subtitle,
                systemImage: systemImage,
                tint: tint
            )
        }
        .buttonStyle(.plain)
    }

    private func quickActionContent(
        title: String,
        subtitle: String,
        systemImage: String,
        tint: Color
    ) -> some View {
        MobileDashboardQuickActionLabel(title: title, subtitle: subtitle, systemImage: systemImage, tint: tint)
    }

    private func sectionLabel(
        title: String,
        subtitle: String,
        systemImage: String
    ) -> some View {
        MobileDashboardSectionHeading(title: title, subtitle: subtitle, systemImage: systemImage)
    }

    private func sectionHeader(
        title: String,
        subtitle: String,
        systemImage: String,
        route: Route
    ) -> some View {
        MobileDashboardSectionHeading(title: title, subtitle: subtitle, systemImage: systemImage, route: route)
    }

    private func alertRow(_ alert: DripDropAlert) -> some View {
        let tint = alertTint(alert)

        return HStack(alignment: .top, spacing: 11) {
            statusDot(color: tint)

            VStack(alignment: .leading, spacing: 4) {
                Text(alert.displayTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if !alert.displayDescription.isEmpty {
                    Text(alert.displayDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 4) {
                Text(alert.displayCategoryTitle)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(tint)
                    .lineLimit(1)

                Text(shortDate(date: alert.date))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(tint.opacity(0.075), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func snapshotMetric(title: String, value: String, tint: Color) -> some View {
        MobileDashboardSnapshotMetric(title: title, value: value, tint: tint)
    }

    private func summaryMetric(
        title: String,
        value: String,
        systemImage: String,
        tint: Color,
        route: Route
    ) -> some View {
        MobileDashboardSummaryMetric(title: title, value: value, systemImage: systemImage, tint: tint, route: route)
    }

    private func statusDot(color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 12, height: 12)
            .frame(width: 28, height: 28)
            .background(color.opacity(0.12), in: Circle())
    }

    private func alertTint(_ alert: DripDropAlert) -> Color {
        if alert.isArchived {
            return .secondary
        }

        switch alert.displaySeverityTitle {
        case "Critical":
            return .poolRed
        case "Warning":
            return .orange
        case "Success":
            return .poolGreen
        default:
            return alert.isUnread ? .poolBlue : .secondary
        }
    }

    private var dashboardLoadIdentity: String {
        "\(masterDataManager.currentCompany?.id ?? "no-company")-\(masterDataManager.user?.id ?? "no-user")-\(masterDataManager.featureFlagsLoaded)-\(masterDataManager.isFeatureEnabled(.alertsAndNotifications))"
    }

    private var quickActionColumns: [GridItem] {
        [
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10)
        ]
    }

    private var dashboardAlerts: [DripDropAlert] {
        alertVM.alertList
            .filter { $0.needsAttention }
            .sorted { $0.date > $1.date }
            .prefix(3)
            .map { $0 }
    }

    private var shouldShowAlertsSection: Bool {
        masterDataManager.isFeatureEnabled(.alertsAndNotifications) && !dashboardAlerts.isEmpty
    }

    private var openTodoSnapshotItems: [ToDo] {
        todoWorkspace.todos.filter { $0.isOpen }
    }

    private var assignedTodoSnapshotItems: [ToDo] {
        openTodoSnapshotItems.filter { $0.isAssigned(to: todoWorkspace.userIds) }
    }

    private var todoAttentionItems: [ToDo] {
        openTodoSnapshotItems.filter { $0.needsAttention }
    }


    private var availableWorkAreas: [MobileHomeScreenCategories] {
        guard let role = masterDataManager.role else {
            return [.routing]
        }

        let orderedAreas = orderedNavigationCategories.compactMap { mobileWorkArea(for: $0) }
        let areas = [.routing] + orderedAreas.filter { $0 != .routing }
        return areas.filter { areaIsAvailable($0, role: role) }.uniqueByRawValue()
    }

    private var frontPageWorkAreas: [MobileHomeScreenCategories] {
        availableWorkAreas.filter { $0 != .routing && $0 != .all }
    }

    private var orderedNavigationCategories: [String] {
        let defaultOrder = [
            "Operations",
            "Management",
            "Finance",
            "Marketing",
            "Settings"
        ]
        let savedOrder = (masterDataManager.user?.settings?.companyNavigationCategoryOrder ?? []).compactMap { category -> String? in
            switch category {
            case "Users":
                return "Management"
            case "Routing", "Migration":
                return nil
            default:
                return category
            }
        }
        let merged = savedOrder.filter { defaultOrder.contains($0) } + defaultOrder.filter { !savedOrder.contains($0) }
        var seen: Set<String> = []

        return merged.filter { category in
            guard !seen.contains(category) else { return false }
            seen.insert(category)
            return true
        }
    }

    private func mobileWorkArea(for category: String) -> MobileHomeScreenCategories? {
        switch category {
        case "Routing":
            return .routing
        case "Operations":
            return .operations
        case "Finance":
            return .finance
        case "Marketing":
            return .marketing
        case "Management":
            return .managment
        case "Settings":
            return .settings
        default:
            return nil
        }
    }

    private func areaIsAvailable(_ area: MobileHomeScreenCategories, role: Role) -> Bool {
        switch area {
        case .all, .routing:
            return role.hasPermission("2")
        case .operations:
            return role.canAccessArea("Operations")
        case .finance:
            return role.canAccessArea("Finance")
        case .marketing:
            return masterDataManager.isFeatureEnabled(.marketing)
        case .managment:
            return role.canAccessArea("Management")
        case .publicView, .myCompany:
            return true
        case .settings:
            return role.canAccessArea("Settings")
        case .sales:
            return masterDataManager.hasCompanyPermission("400") && masterDataManager.isFeatureEnabled(.sales)
        }
    }

    private func workAreaTitle(_ area: MobileHomeScreenCategories) -> String {
        switch area {
        case .all:
            return "Dashboard"
        case .routing:
            return "Dashboard"
        case .operations:
            return "Operations"
        case .finance:
            return "Finance"
        case .managment:
            return "Management"
        case .publicView:
            return "Market"
        case .myCompany:
            return "Company"
        case .settings:
            return "Settings"
        case .sales:
            return "Sales"
        case .marketing:
            return "Marketing"
        }
    }

    private func workAreaIcon(_ area: MobileHomeScreenCategories) -> String {
        switch area {
        case .all:
            return "square.grid.2x2"
        case .routing:
            return "list.dash"
        case .operations:
            return "wrench.and.screwdriver"
        case .finance:
            return "dollarsign.circle"
        case .managment:
            return "person.3"
        case .publicView:
            return "storefront"
        case .myCompany:
            return "building.2"
        case .settings:
            return "gearshape"
        case .sales:
            return "chart.line.uptrend.xyaxis"
        case .marketing:
            return "megaphone"
        }
    }

    private func workAreaSubtitle(_ area: MobileHomeScreenCategories) -> String {
        switch area {
        case .all:
            return "Overview"
        case .routing:
            return "Today's work"
        case .operations:
            return "Jobs and work"
        case .finance:
            return "Billing"
        case .managment:
            return "Team tools"
        case .publicView:
            return "Marketplace"
        case .myCompany:
            return "Company profile"
        case .settings:
            return "Company setup"
        case .sales:
            return "Sales pipeline"
        case .marketing:
            return "Leads and public page"
        }
    }

    private func workAreaTint(_ area: MobileHomeScreenCategories) -> Color {
        switch area {
        case .all, .routing:
            return .poolGreen
        case .operations:
            return .orange
        case .finance:
            return .poolBlue
        case .managment:
            return .purple
        case .publicView, .sales, .marketing:
            return .poolYellow
        case .myCompany:
            return .teal
        case .settings:
            return .gray
        }
    }

    private var visibleRepairRequests: [RepairRequest] {
        let userId = masterDataManager.user?.id ?? ""
        return repairRequestVM.listOfContrats
            .filter { userId.isEmpty || $0.requesterId == userId }
            .sorted { $0.date > $1.date }
    }

    private var pendingRepairRequests: [RepairRequest] {
        visibleRepairRequests.filter { $0.status.isOpenWorkQueueItem }
    }

    private var personalJobCount: String {
        let regionalAccessEnabled = masterDataManager.featureFlagsLoaded && masterDataManager.isFeatureEnabled(.iosReimaginedMain)
        let sources = jobList.requiredSources(regionalAccessEnabled: regionalAccessEnabled)
        guard sources.allSatisfy({ jobList.loaded.contains($0) && jobList.errors[$0] == nil }) else { return "—" }
        return "\(jobList.displayedJobs(regionalAccessEnabled: regionalAccessEnabled).count)"
    }

    private var routeFinishedCount: Int {
        routeVM.activeRoute?.finishedStops ?? routeVM.serviceStopList.filter { $0.operationStatus == .finished }.count
    }

    private var routeTotalCount: Int {
        routeVM.activeRoute?.totalStops ?? routeVM.serviceStopList.count
    }

    private var greeting: String {
        let name = masterDataManager.user?.firstName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "Today" : "Today, \(name)"
    }

    private var listenerDateWindow: (start: Date, end: Date) {
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .year, value: -1, to: Date()) ?? Date()
        let end = calendar.date(byAdding: .year, value: 1, to: Date()) ?? Date()
        return (start, end)
    }

    private func startDashboardListeners() async {
        guard let company = masterDataManager.currentCompany,
              let user = masterDataManager.user else {
            stopTodoSnapshotListener()
            jobList.stop()
            return
        }

        isLoading = true
        routeVM.start(companyId: company.id, user: user, date: Date())
        startTodoSnapshotListener(companyId: company.id)

        let window = listenerDateWindow
        repairRequestVM.addListenerForAllRequests(
            companyId: company.id,
            status: [],
            requesterIds: [user.id],
            startDate: window.start,
            endDate: window.end
        )
        jobList.start(companyId: company.id, userId: user.id, operationsOnly: true)

        if masterDataManager.isFeatureEnabled(.alertsAndNotifications) {
            do {
                try await alertVM.getAlertsByCompany(companyId: company.id, userId: user.id)
            } catch {
                print("[MobileReimaginedMainDashboard][startDashboardListeners][alerts]")
                print(error)
            }
        }

        await loadWorkOfferSnapshot(companyId: company.id)
        if let purchaseTechnicianId = purchaseReconciliationTechnicianId {
            await loadPurchaseReconciliationPreview(companyId: company.id, technicianId: purchaseTechnicianId)
        } else {
            purchaseReconciliationPreview = .empty
            purchaseReconciliationPreviewError = "Company user profile not loaded."
        }

        isLoading = false
    }

    private func loadWorkOfferSnapshot(companyId: String) async {
        guard let companyUser = masterDataManager.companyUser else {
            workOfferSnapshot = .empty
            workOfferSnapshotError = "Company user profile not loaded."
            return
        }

        workOfferSnapshotError = nil

        do {
            let now = Date()
            let rejectedStartDate = Calendar.current.date(byAdding: .day, value: -30, to: now) ?? now

            async let directTask = dataService.fetchWorkOffersForUser(
                companyId: companyId,
                userId: companyUser.userId
            )
            async let boardTask = dataService.fetchOpenBoardWorkOffers(
                companyId: companyId,
                workerType: companyUser.workerType
            )
            async let acceptedTask = dataService.fetchAcceptedWorkOffersForUser(
                companyId: companyId,
                userId: companyUser.userId
            )

            let directOffers = try await directTask
            let boardOffers = try await boardTask
            let acceptedOffers = try await acceptedTask
            let directOfferRecords = directOffers.filter(\.isWorkOfferRecord)
            let boardOfferRecords = boardOffers.filter(\.isWorkOfferRecord)
            let acceptedOfferRecords = acceptedOffers.filter(\.isWorkOfferRecord)
            let offerRecords = directOfferRecords + boardOfferRecords + acceptedOfferRecords
            let openDirectOffers = directOfferRecords.filter {
                $0.status == .sent ||
                $0.status == .viewed ||
                $0.status == .posted
            }
            let openBoardOffers = boardOfferRecords.filter {
                $0.status == .posted ||
                $0.status == .viewed
            }
            let pendingOffers = (openDirectOffers + openBoardOffers)
                .mobileDashboardUniqueWorkOffers()
            let currentOffers = offerRecords
                .mobileDashboardUniqueWorkOffers()
                .filter {
                    (
                        $0.status == .accepted ||
                        $0.status == .scheduled ||
                        $0.status == .inProgress ||
                        $0.status == .completed
                    ) &&
                    (
                        $0.acceptedByUserId == companyUser.userId ||
                        $0.offeredToUserId == companyUser.userId
                    )
                }
            let recentRejectedOffers = (directOfferRecords + acceptedOfferRecords)
                .mobileDashboardUniqueWorkOffers()
                .filter {
                    $0.status == .rejected &&
                    ($0.rejectedAt ?? $0.createdAt) >= rejectedStartDate &&
                    (
                        $0.acceptedByUserId == companyUser.userId ||
                        $0.offeredToUserId == companyUser.userId
                    )
                }

            workOfferSnapshot = MobileDashboardWorkOfferSnapshot(
                pendingOfferCount: pendingOffers.count,
                boardOfferCount: openBoardOffers.count,
                currentOfferCount: currentOffers.count,
                rejectedRecentOfferCount: recentRejectedOffers.count
            )
        } catch {
            workOfferSnapshot = .empty
            workOfferSnapshotError = error.userFacingMessage
        }
    }

    private var purchaseReconciliationTechnicianId: String? {
        let companyUserId = masterDataManager.companyUser?.userId.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return companyUserId.isEmpty ? nil : companyUserId
    }

    private func loadPurchaseReconciliationPreview(companyId: String, technicianId: String) async {
        purchaseReconciliationPreviewError = nil
        let scopedTechnicianId = technicianId.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !scopedTechnicianId.isEmpty else {
            purchaseReconciliationPreview = .empty
            purchaseReconciliationPreviewError = "Company user profile not loaded."
            return
        }

        do {
            let window = MobilePurchaseReconciliationFilters.dateWindow(lastDays: 30)

            let snapshot = try await Firestore.firestore()
                .collection("companies")
                .document(companyId)
                .collection("purchasedItems")
                .whereField("techId", isEqualTo: scopedTechnicianId)
                .whereField("billable", isEqualTo: true)
                .whereField("invoiced", isEqualTo: false)
                .whereField("date", isGreaterThanOrEqualTo: window.start)
                .whereField("date", isLessThan: window.end)
                .order(by: "date", descending: true)
                .getDocuments()

            let candidates = snapshot.documents.compactMap(MobilePurchaseReconciliationFilters.decodePurchase)

            let purchases = try await MobilePurchaseReconciliationFilters.withoutReverseLinks(
                candidates, companyId: companyId, includeJobs: masterDataManager.hasCompanyPermission("20")
            )
            guard masterDataManager.currentCompany?.id == companyId else { return }
            purchaseReconciliationPreview = MobilePurchaseReconciliationPreview(
                unresolvedCount: purchases.count,
                oldestPurchaseDate: purchases.map(\.date).min(),
                recentItemNames: purchases.prefix(3).map { $0.name.isEmpty ? $0.venderName : $0.name }
            )
        } catch {
            purchaseReconciliationPreview = .empty
            purchaseReconciliationPreviewError = error.userFacingMessage
        }
    }

    private func startTodoSnapshotListener(companyId: String) {
        stopTodoSnapshotListener()
        guard masterDataManager.user != nil, masterDataManager.hasCompanyPermission("312") else { return }
        let token = todoSnapshotGeneration
        todoSnapshotTask = Task { @MainActor in
            do {
                let updates = try await dataService.watchCompanyTodoWorkspace(companyId: companyId)
                for try await workspace in updates {
                    guard !Task.isCancelled, todoSnapshotGeneration == token else { return }
                    todoWorkspace = workspace
                }
            } catch {
                guard !Task.isCancelled, todoSnapshotGeneration == token else { return }
                todoWorkspace = .empty
                todoSnapshotError = error.userFacingMessage
            }
        }
    }

    private func stopTodoSnapshotListener() {
        todoSnapshotGeneration = UUID()
        todoSnapshotTask?.cancel()
        todoSnapshotTask = nil
        todoWorkspace = .empty
        todoSnapshotError = nil
    }

}

private struct MobileDashboardWorkOfferSnapshot {
    let pendingOfferCount: Int
    let boardOfferCount: Int
    let currentOfferCount: Int
    let rejectedRecentOfferCount: Int

    static let empty = MobileDashboardWorkOfferSnapshot(
        pendingOfferCount: 0,
        boardOfferCount: 0,
        currentOfferCount: 0,
        rejectedRecentOfferCount: 0
    )

    var subtitle: String {
        "\(pendingOfferCount) pending, \(currentOfferCount) current, \(rejectedRecentOfferCount) rejected in 30d"
    }
}

private enum MobileDashboardMoneyFormatter {
    static func money(_ cents: Int) -> String {
        let dollars = Double(cents) / 100.0
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 2
        return formatter.string(from: NSNumber(value: dollars)) ?? "$0.00"
    }
}

private extension Array where Element == WorkOffer {
    func mobileDashboardUniqueWorkOffers() -> [WorkOffer] {
        var seen: Set<String> = []
        var result: [WorkOffer] = []

        for offer in self {
            if !seen.contains(offer.id) {
                result.append(offer)
                seen.insert(offer.id)
            }
        }

        return result
    }
}

struct FeatureFlaggedOperationsSectionView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        if masterDataManager.isFeatureEnabled(.iosReimaginedMain) {
            MobileReimaginedOperationsSectionView(dataService: dataService)
        } else {
            Operations(dataService: dataService)
        }
    }
}

struct FeatureFlaggedSalesSectionView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        if masterDataManager.isFeatureEnabled(.iosReimaginedMain) {
            MobileReimaginedSalesSectionView(dataService: dataService)
        } else {
            OwesMoneyView(dataService: dataService)
        }
    }
}

struct FeatureFlaggedMarketingSectionView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        if masterDataManager.isFeatureEnabled(.iosReimaginedMain) {
            MobileReimaginedMarketingSectionView(dataService: dataService)
        } else {
            OwesMoneyView(dataService: dataService)
        }
    }
}

struct FeatureFlaggedSalesRouteView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        if masterDataManager.isFeatureEnabled(.iosReimaginedMain) {
            MobileReimaginedSalesSectionView(dataService: dataService)
        } else {
            SalesFinanceView(dataService: dataService)
        }
    }
}

struct FeatureFlaggedFinanceSectionView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        if masterDataManager.isFeatureEnabled(.iosReimaginedMain) {
            MobileReimaginedFinanceSectionView(dataService: dataService)
        } else {
            Finance(dataService: dataService)
        }
    }
}

struct FeatureFlaggedManagementSectionView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        if masterDataManager.isFeatureEnabled(.iosReimaginedMain) {
            MobileReimaginedManagementSectionView(dataService: dataService)
        } else {
            Managment(dataService: dataService)
        }
    }
}

struct FeatureFlaggedCompanySettingsSectionView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        CompanyPermissionDestination(permissions: ["800"]) {
            if masterDataManager.isFeatureEnabled(.iosReimaginedMain) {
                MobileReimaginedCompanySettingsSectionView(dataService: dataService)
            } else {
                CompanySettings(dataService: dataService)
            }
        }
    }
}

struct MobileReimaginedOperationsSectionView: View {
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        MobileReimaginedSectionHub(
            title: "Operations",
            subtitle: "Customer work, stops, jobs, repairs, and field activity.",
            systemImage: "wrench.and.screwdriver.fill",
            tint: .orange,
            requiredPermissionId: "0",
            unavailableTitle: "No operations access.",
            unavailableMessage: "Your role does not currently include operations permissions.",
            items: [
                MobileReimaginedSectionItem(
                    title: "Customers",
                    subtitle: "Accounts and service locations",
                    systemImage: "person.2.fill",
                    tint: .poolBlue,
                    route: .customers(dataService: dataService),
                    permissionId: "10"
                ),
                MobileReimaginedSectionItem(
                    title: "Jobs",
                    subtitle: "Work orders and estimates",
                    systemImage: "briefcase.fill",
                    tint: .poolGreen,
                    route: .jobs(dataService: dataService),
                    permissionId: "20"
                ),
                MobileReimaginedSectionItem(
                    title: "Offered Work",
                    subtitle: "Offers for all technicians",
                    systemImage: "list.bullet.clipboard.fill",
                    tint: .poolBlue,
                    route: .offeredWork(dataService: dataService),
                    permissionId: "320"
                ),
                MobileReimaginedSectionItem(
                    title: "Repair Requests",
                    subtitle: "Open and pending repairs",
                    systemImage: "wrench.adjustable.fill",
                    tint: .orange,
                    route: .repairRequestList(dataService: dataService),
                    permissionId: "30"
                ),
                MobileReimaginedSectionItem(
                    title: "Service Stops",
                    subtitle: "Route stops and field work",
                    systemImage: "mappin.and.ellipse",
                    tint: .purple,
                    route: .serviceStops(dataService: dataService),
                    permissionId: "240"
                ),
                MobileReimaginedSectionItem(
                    title: "Equipment",
                    subtitle: "Installed equipment records",
                    systemImage: "spigot.fill",
                    tint: .teal,
                    route: .equipmentList(dataService: dataService),
                    permissionId: "60"
                ),
                MobileReimaginedSectionItem(
                    title: "Equipment Scanner",
                    subtitle: "Identify gear and pipe paths",
                    systemImage: "viewfinder.circle.fill",
                    tint: .poolBlue,
                    route: .poolEquipmentScanner(dataService: dataService),
                    permissionId: "60",
                    featureFlag: .poolEquipmentScanner
                ),
                MobileReimaginedSectionItem(
                    title: "Shopping List",
                    subtitle: "Company-wide materials to buy",
                    systemImage: "cart.fill",
                    tint: .poolYellow,
                    route: .companyShoppingList(dataService: dataService),
                    permissionId: "100"
                )
            ]
        )
        .environment(\.workspaceUsesRaisedPanels, true)
    }
}

struct MobileReimaginedSalesSectionView: View {
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        MobileReimaginedSectionHub(
            title: "Sales Dashboard",
            subtitle: "Billing review and customer revenue.",
            systemImage: "chart.line.uptrend.xyaxis",
            tint: .poolYellow,
            requiredPermissionId: "400",
            requiresSalesFlag: true,
            unavailableTitle: "Sales dashboard unavailable.",
            unavailableMessage: "Sales is currently off or your role does not include sales access.",
            items: [
                MobileReimaginedSectionItem(
                    title: "Finished Jobs",
                    subtitle: "Ready for billing review",
                    systemImage: "checkmark.seal.fill",
                    tint: .poolGreen,
                    route: .billingJobs(dataService: dataService),
                    permissionId: "410"
                )
            ]
        )
    }
}

struct MobileReimaginedMarketingSectionView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        MobileReimaginedSectionHub(
            title: "Marketing",
            subtitle: "Leads and your public company page.",
            systemImage: "megaphone.fill",
            tint: .poolYellow,
            requiredPermissionId: nil,
            unavailableTitle: "Marketing unavailable.",
            unavailableMessage: "Marketing is currently unavailable for this company.",
            items: marketingItems
        )
        .environment(\.workspaceUsesRaisedPanels, true)
    }

    private var marketingItems: [MobileReimaginedSectionItem] {
        [
            MobileReimaginedSectionItem(
                title: "Leads",
                subtitle: "New customer requests and follow up",
                systemImage: "person.crop.circle.badge.plus",
                tint: .poolYellow,
                route: .leads(dataService: dataService),
                permissionId: "610",
                featureFlag: .marketing
            ),
            MobileReimaginedSectionItem(
                title: "Public Page",
                subtitle: "Public company profile",
                systemImage: "storefront.fill",
                tint: .teal,
                route: publicPageRoute,
                permissionId: "640",
                featureFlag: .marketing,
                isPlaceholder: publicPageRoute == nil
            )
        ]
    }

    private var publicPageRoute: Route? {
        guard let company = masterDataManager.currentCompany else {
            return nil
        }

        return .companyPublicProfile(company: company, dataService: dataService)
    }
}

struct MobileReimaginedFinanceSectionView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        MobileReimaginedSectionHub(
            title: "Finance",
            subtitle: "Estimates, agreements, invoices, payments, billing subscriptions, and payroll.",
            systemImage: "dollarsign.circle.fill",
            tint: .poolBlue,
            requiredPermissionId: nil,
            unavailableTitle: "No finance access.",
            unavailableMessage: "Your role does not currently include finance permissions.",
            items: [
                MobileReimaginedSectionItem(
                    title: "Estimates",
                    subtitle: "Estimate list and approvals",
                    systemImage: "doc.text.magnifyingglass",
                    tint: .pink,
                    route: .estimates(dataService: dataService),
                    permissionId: "620",
                    featureFlag: .marketing
                ),
                MobileReimaginedSectionItem(
                    title: "Service Agreements",
                    subtitle: "Recurring service agreements",
                    systemImage: "doc.text.fill",
                    tint: .poolGreen,
                    route: .serviceAgreements(dataService: dataService),
                    permissionId: masterDataManager.hasCompanyPermission("404") ? "404" : "430",
                    requiresSalesFlag: true
                ),
                MobileReimaginedSectionItem(
                    title: "Finished Jobs",
                    subtitle: "Ready for billing review",
                    systemImage: "checkmark.seal.fill",
                    tint: .poolGreen,
                    route: .billingJobs(dataService: dataService),
                    permissionId: "410",
                    featureFlag: .marketing
                ),
                MobileReimaginedSectionItem(
                    title: "Product Catalog",
                    subtitle: "Products used on jobs and invoices",
                    systemImage: "shippingbox.fill",
                    tint: .poolBlue,
                    route: .genericItems(dataService: dataService),
                    permissionId: "850"
                ),
                MobileReimaginedSectionItem(
                    title: "Invoices",
                    subtitle: "Sales invoices",
                    systemImage: "receipt.fill",
                    tint: .purple,
                    route: .invoices(dataService: dataService),
                    permissionId: "400",
                    requiresSalesFlag: true
                ),
                MobileReimaginedSectionItem(
                    title: "Receipts",
                    subtitle: "Uploaded vendor receipts",
                    systemImage: "doc.richtext.fill",
                    tint: .orange,
                    route: .receipts(dataService: dataService),
                    permissionId: "100"
                ),
                MobileReimaginedSectionItem(
                    title: "Purchased Items",
                    subtitle: "Items from receipts and vendors",
                    systemImage: "cart.fill",
                    tint: .poolYellow,
                    route: .purchases(dataService: dataService),
                    permissionId: "100"
                ),
                MobileReimaginedSectionItem(
                    title: "Payment History",
                    subtitle: "Sales payment records",
                    systemImage: "creditcard.fill",
                    tint: .pink,
                    permissionId: "400",
                    requiresSalesFlag: true,
                    isPlaceholder: true
                ),
                MobileReimaginedSectionItem(
                    title: "Billing Subscriptions",
                    subtitle: "Customer billing subscriptions",
                    systemImage: "repeat.circle.fill",
                    tint: .pink,
                    route: .salesBillingSubscriptions(dataService: dataService),
                    permissionId: "400",
                    requiresSalesFlag: true
                ),
                MobileReimaginedSectionItem(
                    title: "Payroll",
                    subtitle: "Technician pay and exports",
                    systemImage: "person.crop.circle.badge.dollar",
                    tint: .poolGreen,
                    route: .payRoll(dataService: dataService),
                    permissionId: "420",
                    featureFlag: .payroll
                )
            ]
        )
        .environment(\.workspaceUsesRaisedPanels, true)
    }
}

struct MobileReimaginedManagementSectionView: View {
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        MobileReimaginedSectionHub(
            title: "Management",
            subtitle: "Work offers, routing, users, work logs, and fleet operations.",
            systemImage: "person.3.fill",
            tint: .purple,
            requiredPermissionId: "200",
            unavailableTitle: "No management access.",
            unavailableMessage: "Your role does not currently include management permissions.",
            items: [
                MobileReimaginedSectionItem(
                    title: "Work Offers",
                    subtitle: "Create offers and track outstanding work by status",
                    systemImage: "list.bullet.clipboard.fill",
                    tint: .poolBlue,
                    route: .offeredWork(dataService: dataService),
                    permissionId: "320"
                ),
                MobileReimaginedSectionItem(
                    title: "Routes",
                    subtitle: "Route teams and assignments",
                    systemImage: "map.fill",
                    tint: .poolBlue,
                    route: .routes(dataService: dataService),
                    permissionId: "230"
                ),
                MobileReimaginedSectionItem(
                    title: "Active Routes",
                    subtitle: "Internal route overview",
                    systemImage: "map.circle.fill",
                    tint: .orange,
                    route: .companyRouteOverView(dataService: dataService),
                    permissionId: "210"
                ),
                MobileReimaginedSectionItem(
                    title: "Users",
                    subtitle: "Directory and roles",
                    systemImage: "person.3.fill",
                    tint: .purple,
                    route: .users(dataService: dataService),
                    permissionId: "260"
                ),
                MobileReimaginedSectionItem(
                    title: "Work Logs",
                    subtitle: "Time and work history",
                    systemImage: "clock.arrow.circlepath",
                    tint: .teal,
                    route: .workLogList(dataService: dataService),
                    permissionId: "280"
                ),
                MobileReimaginedSectionItem(
                    title: "Vendors",
                    subtitle: "Suppliers and purchase contacts",
                    systemImage: "building.2.fill",
                    tint: .poolGreen,
                    route: .venders(dataService: dataService),
                    permissionId: "600"
                ),
                MobileReimaginedSectionItem(
                    title: "Reports",
                    subtitle: "Company reporting",
                    systemImage: "chart.bar.fill",
                    tint: .purple,
                    route: .reports(dataService: dataService),
                    permissionId: "870"
                ),
                MobileReimaginedSectionItem(
                    title: "Fleet",
                    subtitle: "Vehicles and drivers",
                    systemImage: "car.fill",
                    tint: .gray,
                    route: .fleet(dataService: dataService),
                    permissionId: "290"
                )
            ]
        )
        .environment(\.workspaceUsesRaisedPanels, true)
    }
}

struct MobileReimaginedCompanySettingsSectionView: View {
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        MobileReimaginedSectionHub(
            title: "Settings",
            subtitle: "Company setup, permissions, billing defaults, templates, and payroll setup.",
            systemImage: "gearshape.fill",
            tint: .gray,
            requiredPermissionId: "800",
            unavailableTitle: "No settings access.",
            unavailableMessage: "Your role does not currently include company settings permissions.",
            items: [
                MobileReimaginedSectionItem(
                    title: "Subscriptions",
                    subtitle: "Plan and billing status",
                    systemImage: "creditcard.fill",
                    tint: .poolBlue,
                    route: .manageSubscriptions(dataService: dataService),
                    permissionId: "890"
                ),
                MobileReimaginedSectionItem(
                    title: "Company Info",
                    subtitle: "Profile and contact details",
                    systemImage: "building.2.fill",
                    tint: .poolGreen,
                    route: .companyInfo(dataService: dataService),
                    permissionId: "810"
                ),
                MobileReimaginedSectionItem(
                    title: "Email",
                    subtitle: "Outbound email setup",
                    systemImage: "envelope.fill",
                    tint: .orange,
                    route: .emailConfiguration(dataService: dataService),
                    permissionId: "830"
                ),
                MobileReimaginedSectionItem(
                    title: "Task Groups",
                    subtitle: "Reusable task templates",
                    systemImage: "checklist",
                    tint: .teal,
                    route: .taskGroups(dataService: dataService),
                    permissionId: "820"
                ),
                MobileReimaginedSectionItem(
                    title: "Readings & Dosages",
                    subtitle: "Chemistry presets",
                    systemImage: "drop.fill",
                    tint: .poolBlue,
                    route: .readingsAndDosages(dataService: dataService),
                    permissionId: "840"
                ),
                MobileReimaginedSectionItem(
                    title: "Product Catalog",
                    subtitle: "Products used on jobs and invoices",
                    systemImage: "shippingbox.fill",
                    tint: .poolBlue,
                    route: .genericItems(dataService: dataService),
                    permissionId: "850"
                ),
                MobileReimaginedSectionItem(
                    title: "Vendor Items",
                    subtitle: "Vendor-specific purchase items",
                    systemImage: "shippingbox.fill",
                    tint: .poolYellow,
                    route: .databaseItems(dataService: dataService),
                    permissionId: "850"
                ),
                MobileReimaginedSectionItem(
                    title: "User Roles",
                    subtitle: "Permissions and access",
                    systemImage: "person.badge.key.fill",
                    tint: .purple,
                    route: .userRoles(dataService: dataService),
                    permissionId: "860"
                ),
                MobileReimaginedSectionItem(
                    title: "Job Templates",
                    subtitle: "Reusable job layouts",
                    systemImage: "doc.on.doc.fill",
                    tint: .poolGreen,
                    route: .jobTemplates(dataService: dataService),
                    permissionId: "920"
                ),
                MobileReimaginedSectionItem(
                    title: "Terms Templates",
                    subtitle: "Estimate and invoice terms",
                    systemImage: "doc.text.fill",
                    tint: .orange,
                    route: .manageTermsTemplates(dataService: dataService),
                    permissionId: "880"
                ),
                MobileReimaginedSectionItem(
                    title: "Payroll Settings",
                    subtitle: "Pay rules and defaults",
                    systemImage: "person.crop.circle.badge.dollar",
                    tint: .teal,
                    route: .payRollSettings(dataService: dataService),
                    permissionId: "420",
                    featureFlag: .payroll
                )
            ]
        )
        .environment(\.workspaceUsesRaisedPanels, true)
    }
}

private struct MobileReimaginedSectionItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color
    let route: Route?
    let permissionId: String?
    let requiresSalesFlag: Bool
    let featureFlag: FeatureFlagKey?
    let isPlaceholder: Bool

    init(
        title: String,
        subtitle: String,
        systemImage: String,
        tint: Color,
        route: Route? = nil,
        permissionId: String? = nil,
        requiresSalesFlag: Bool = false,
        featureFlag: FeatureFlagKey? = nil,
        isPlaceholder: Bool = false
    ) {
        self.id = title
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.tint = tint
        self.route = route
        self.permissionId = permissionId
        self.requiresSalesFlag = requiresSalesFlag
        self.featureFlag = featureFlag
        self.isPlaceholder = isPlaceholder
    }
}

private struct MobileReimaginedSectionHub: View {
    @Environment(\.workspaceUsesRaisedPanels) private var usesRaisedPanels
    @EnvironmentObject private var masterDataManager: MasterDataManager

    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color
    let requiredPermissionId: String?
    let requiresSalesFlag: Bool
    let unavailableTitle: String
    let unavailableMessage: String
    let items: [MobileReimaginedSectionItem]

    init(
        title: String,
        subtitle: String,
        systemImage: String,
        tint: Color,
        requiredPermissionId: String?,
        requiresSalesFlag: Bool = false,
        unavailableTitle: String,
        unavailableMessage: String,
        items: [MobileReimaginedSectionItem]
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.tint = tint
        self.requiredPermissionId = requiredPermissionId
        self.requiresSalesFlag = requiresSalesFlag
        self.unavailableTitle = unavailableTitle
        self.unavailableMessage = unavailableMessage
        self.items = items
    }

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    sectionHeader

                    if !masterDataManager.featureFlagsLoaded {
                        emptyState(
                            title: "Loading tools.",
                            message: "This section will appear shortly.",
                            systemImage: "clock"
                        )
                    } else if !isSalesFeatureAvailable {
                        emptyState(
                            title: "Sales unavailable.",
                            message: "Sales is currently unavailable for this company.",
                            systemImage: "slash.circle"
                        )
                    } else if !hasSectionAccess {
                        emptyState(
                            title: unavailableTitle,
                            message: unavailableMessage,
                            systemImage: "lock.shield"
                        )
                    } else if visibleItems.isEmpty {
                        emptyState(
                            title: "No tools available.",
                            message: "More tools appear here when your role has access.",
                            systemImage: "square.grid.2x2"
                        )
                    } else {
                        VStack(spacing: 10) {
                            ForEach(visibleItems) { item in
                                if let route = item.route, !item.isPlaceholder {
                                    NavigationLink(value: route) {
                                        sectionTile(item)
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    sectionTile(item)
                                        .accessibilityHint("Placeholder. This mobile section has not been built yet.")
                                }
                            }
                        }
                    }

                    Color.clear.frame(height: 90)
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var sectionHeader: some View {
        VStack(alignment: .leading, spacing: 12) {

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: systemImage)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(tint)
                            .frame(width: 48, height: 48)
                            .background(tint.opacity(0.14), in: Circle())
                    
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func sectionTile(_ item: MobileReimaginedSectionItem) -> some View {
        let tileTint = item.isPlaceholder ? Color.pink : item.tint
        let lightSurface = item.isPlaceholder ? AnyShapeStyle(Color.pink.opacity(0.08)) : AnyShapeStyle(.background)

        return HStack(alignment: .top, spacing: 11) {
            Image(systemName: item.systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(tileTint)
                .frame(width: 38, height: 38)
                .background(tileTint.opacity(0.13), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Text(item.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                if item.isPlaceholder {
                    Text("Needs mobile build")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.pink)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            Image(systemName: item.isPlaceholder ? "hammer.fill" : "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(item.isPlaceholder ? Color.pink : Color.secondary.opacity(0.55))
                .padding(.top, 4)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(sectionSurface(light: lightSurface), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(item.isPlaceholder ? Color.pink.opacity(0.45) : Color.primary.opacity(0.07), lineWidth: 1)
        }
    }

    private func emptyState(title: String, message: String, systemImage: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 38, height: 38)
                .background(.thinMaterial, in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
        .padding(14)
        .background(sectionSurface(light: AnyShapeStyle(.background)), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func sectionSurface(light: AnyShapeStyle) -> AnyShapeStyle {
        usesRaisedPanels ? AnyShapeStyle(WorkspaceCardBackground(light: light)) : light
    }

    private var visibleItems: [MobileReimaginedSectionItem] {
        guard masterDataManager.role != nil else { return [] }

        return items.filter { item in
            if item.isPlaceholder && !shouldShowDevelopmentPlaceholders {
                return false
            }

            let hasPermission = item.permissionId.map { masterDataManager.hasCompanyPermission($0) } ?? true
            let hasSalesFlag = !item.requiresSalesFlag || masterDataManager.isFeatureEnabled(.sales)
            let hasFeatureFlag = item.featureFlag.map { masterDataManager.isFeatureEnabled($0) } ?? true
            return hasPermission && hasSalesFlag && hasFeatureFlag
        }
    }

    private var shouldShowDevelopmentPlaceholders: Bool {
        #if DEBUG
        return AppEnvironment.current == .dev
        #else
        return false
        #endif
    }

    private var hasSectionAccess: Bool {
        guard let requiredPermissionId else {
            return true
        }

        let areas = ["0": "Operations", "200": "Management", "800": "Settings"]
        return areas[requiredPermissionId].map { masterDataManager.role?.canAccessArea($0) == true } ?? masterDataManager.hasCompanyPermission(requiredPermissionId)
    }

    private var isSalesFeatureAvailable: Bool {
        !requiresSalesFlag || masterDataManager.isFeatureEnabled(.sales)
    }
}

private enum MobilePurchaseReconciliationFilters {
    static func dateWindow(lastDays: Int, now: Date = Date()) -> (start: Date, end: Date) {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: 1 - lastDays, to: day) ?? day
        let end = calendar.date(byAdding: .day, value: 1, to: day) ?? now
        return (start, end)
    }

    static func decodePurchase(_ document: QueryDocumentSnapshot) -> PurchasedItem? {
        guard isUnresolved(document.data()), var purchase = try? document.data(as: PurchasedItem.self) else { return nil }
        purchase.id = document.documentID
        return purchase
    }

    static func isUnresolved(_ purchase: [String: Any]) -> Bool {
        let status = normalized(purchase["status"] as? String)
        let assignment = normalized(purchase["assignmentStatus"] as? String)
        let billingOwner = normalized(purchase["billingOwner"] as? String)
        let linkedFields = [
            "shoppingListItemId", "sourceShoppingListItemId", "installedShoppingListItemId",
            "partApprovalRequestId", "approvalRequestId", "customerApprovalRequestId", "partApprovalId",
            "jobId", "workOrderId", "assignedJobId", "installationJobId",
            "installationTaskId", "jobInternalId", "jobName",
            "invoiceId", "invoiceRef", "salesInvoiceId",
        ]
        return purchase["billable"] as? Bool == true && purchase["invoiced"] as? Bool != true &&
            purchase["returned"] as? Bool != true && purchase["personalPurchase"] as? Bool != true &&
            purchase["assignedToJob"] as? Bool != true &&
            !linkedFields.contains { !referenceId(purchase[$0]).isEmpty } &&
            !["personal", "job"].contains(billingOwner) &&
            !["personal", "assignedtojob", "connectedtojob"].contains(assignment) &&
            !["handledbyjob", "invoiced", "paid"].contains(normalized(purchase["jobBillingStatus"] as? String)) &&
            !["returned", "personalpurchase", "assignedtojob", "connectedtojob", "invoiced", "invoicedraft", "paid"].contains(status)
    }

    private static func referenceId(_ value: Any?) -> String {
        let identifier = value as? String ?? (value as? [String: Any])?["id"] as? String ?? ""
        return identifier.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func withoutReverseLinks(
        _ purchases: [PurchasedItem], companyId: String, includeJobs: Bool, source: FirestoreSource = .default
    ) async throws -> [PurchasedItem] {
        let company = Firestore.firestore().collection("companies").document(companyId)
        let shopping = company.collection("shoppingList")
        let fields = ["purchasedItem", "purchasedItemId", "sourcePurchasedItemId", "installedPurchasedItemId"]
        var linkedIds = Set<String>()

        for ids in purchases.map(\.id).chunked(into: 30) {
            let shoppingLinks = try await withThrowingTaskGroup(of: [String].self) { group in
                for field in fields {
                    group.addTask {
                        let snapshot = try await shopping.whereField(field, in: ids).getDocuments(source: source)
                        return snapshot.documents.compactMap { $0.data()[field] as? String }
                    }
                }
                if includeJobs {
                    for field in ["purchasedItemsIds", "purchasedItemIds"] {
                        group.addTask {
                            let snapshot = try? await company.collection("workOrders")
                                .whereField(field, arrayContainsAny: ids).getDocuments(source: source)
                            return snapshot?.documents.flatMap { $0.data()[field] as? [String] ?? [] } ?? []
                        }
                    }
                }
                var results: [String] = []
                for try await links in group { results.append(contentsOf: links) }
                return results
            }
            linkedIds.formUnion(shoppingLinks)
        }
        return purchases.filter { !linkedIds.contains($0.id) }
    }

    private static func normalized(_ value: String?) -> String {
        (value ?? "").lowercased().filter { $0.isLetter || $0.isNumber }
    }
}

private struct MobilePurchaseReconciliationPreview {
    let unresolvedCount: Int
    let oldestPurchaseDate: Date?
    let recentItemNames: [String]

    static let empty = MobilePurchaseReconciliationPreview(
        unresolvedCount: 0,
        oldestPurchaseDate: nil,
        recentItemNames: []
    )

    var subtitle: String {
        if unresolvedCount == 0 {
            return "No unlinked billable purchases in the last 30 days."
        }

        if let oldestPurchaseDate {
            return "\(unresolvedCount) unlinked billable since \(shortDate(date: oldestPurchaseDate))."
        }

        return "\(unresolvedCount) unlinked billable purchase\(unresolvedCount == 1 ? "" : "s")."
    }
}

private struct MobilePurchaseReconciliationView: View {
    let dataService: any ProductionDataServiceProtocol
    let onSaved: () async -> Void

    @EnvironmentObject private var masterDataManager: MasterDataManager
    @State private var lookbackDays = 30
    @State private var purchases: [PurchasedItem] = []
    @State private var selectedPurchase: PurchasedItem?
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var successMessage: String?
    @State private var loadRequestId = UUID()
    @State private var resolvedIds: Set<String> = []
    @State private var resolvedScope = ""
    @State private var presentedPurchaseId: String?

    private var technicianId: String {
        masterDataManager.companyUser?.userId.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private var scope: String {
        "\(masterDataManager.currentCompany?.id ?? "")-\(technicianId)"
    }

    private var loadIdentity: String { "\(scope)-\(lookbackDays)" }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                header
                if let successMessage {
                    PurchaseReconciliationNotice(
                        message: successMessage, systemImage: "checkmark.circle.fill", tone: .emerald
                    )
                }
                if let loadError {
                    PurchaseReconciliationNotice(
                        message: loadError, systemImage: "exclamationmark.circle", tone: .rose
                    )
                }
                if isLoading {
                    ProgressView("Loading purchases…")
                        .frame(maxWidth: .infinity)
                        .padding()
                } else if purchases.isEmpty && loadError == nil {
                    ContentUnavailableView("You’re caught up", systemImage: "checkmark.circle",
                                           description: Text("No purchases need review in this date range."))
                }
                ForEach(purchases) { purchase in
                    Button {
                        presentedPurchaseId = purchase.id
                        selectedPurchase = purchase
                    } label: {
                        WorkspaceSettingsRow(
                            title: purchase.name.isEmpty ? "Unnamed purchase" : purchase.name,
                            systemImage: "cart",
                            subtitle: purchase.reconciliationSubtitle
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoading || loadError != nil)
                }
            }
            .padding(14)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Reconcile Purchases")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadIdentity) {
            if resolvedScope != scope {
                resolvedScope = scope
                resolvedIds = []
                presentedPurchaseId = nil
            }
            purchases = []
            successMessage = nil
            await loadData()
        }
        .refreshable { await loadData() }
        .sheet(item: $selectedPurchase, onDismiss: {
            let purchaseId = presentedPurchaseId
            presentedPurchaseId = nil
            if let purchaseId, !resolvedIds.contains(purchaseId) {
                Task { await refreshPurchaseAfterDetails(purchaseId) }
            }
        }) { purchase in
            MobilePurchaseReconciliationDetailSheet(dataService: dataService, purchase: purchase) { action, fields in
                try await save(purchase: purchase, action: action, fields: fields)
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                reviewSummary.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                dateRangeMenu
            }
            VStack(alignment: .leading, spacing: 10) {
                reviewSummary
                dateRangeMenu
            }
        }
        .modifier(WorkspacePanelSurface())
    }

    private var reviewSummary: some View {
        VStack(alignment: .leading, spacing: 4) {
            WorkspaceSectionHeading(title: "Needs Review", systemImage: "checklist")
                .accessibilityAddTraits(.isHeader)
            Text(purchases.count == 1 ? "1 purchase" : "\(purchases.count) purchases")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var dateRangeMenu: some View {
        Menu {
            Picker("Date range", selection: $lookbackDays) {
                ForEach([30, 60, 90, 180, 365], id: \.self) { days in
                    Text("Last \(days) days").tag(days)
                }
            }
        } label: {
            Label("Last \(lookbackDays) days", systemImage: "calendar")
                .modifier(WorkspaceControlModifier())
        }
        .accessibilityLabel("Date range, last \(lookbackDays) days")
    }

    @MainActor
    private func loadData() async {
        let requestId = UUID()
        loadRequestId = requestId
        guard let companyId = masterDataManager.currentCompany?.id, !technicianId.isEmpty else {
            purchases = []
            loadError = "Select a company with a loaded technician profile."
            isLoading = false
            return
        }
        isLoading = true
        loadError = nil
        defer { if loadRequestId == requestId { isLoading = false } }

        let window = MobilePurchaseReconciliationFilters.dateWindow(lastDays: lookbackDays)
        let technician = technicianId
        do {
            let snapshot = try await Firestore.firestore().collection("companies").document(companyId)
                .collection("purchasedItems")
                .whereField("techId", isEqualTo: technician)
                .whereField("billable", isEqualTo: true)
                .whereField("invoiced", isEqualTo: false)
                .whereField("date", isGreaterThanOrEqualTo: window.start)
                .whereField("date", isLessThan: window.end)
                .order(by: "date", descending: true)
                .getDocuments(source: .server)
            let candidates = snapshot.documents.compactMap(MobilePurchaseReconciliationFilters.decodePurchase)
            let loaded = try await MobilePurchaseReconciliationFilters.withoutReverseLinks(
                candidates, companyId: companyId, includeJobs: masterDataManager.hasCompanyPermission("20"), source: .server
            )
            guard loadRequestId == requestId, !Task.isCancelled else { return }
            purchases = loaded.filter { !resolvedIds.contains($0.id) }
        } catch {
            guard loadRequestId == requestId, !Task.isCancelled else { return }
            loadError = error.userFacingMessage
        }
    }

    @MainActor
    private func refreshPurchaseAfterDetails(_ purchaseId: String) async {
        guard let companyId = masterDataManager.currentCompany?.id else { return }
        let activeScope = scope
        do {
            let snapshot = try await Firestore.firestore()
                .collection("companies").document(companyId).collection("purchasedItems").document(purchaseId)
                .getDocument(source: .server)
            guard activeScope == scope else { return }
            if let data = snapshot.data(), MobilePurchaseReconciliationFilters.isUnresolved(data) { return }
            resolvedIds.insert(purchaseId)
            purchases.removeAll { $0.id == purchaseId }
            successMessage = "Purchase updated. Removed from Needs Review."
            await onSaved()
        } catch {
            guard activeScope == scope else { return }
            loadError = error.userFacingMessage
        }
    }

    @MainActor
    private func save(purchase: PurchasedItem, action: String, fields: [String: Any]) async throws {
        guard let companyId = masterDataManager.currentCompany?.id else {
            throw NSError(domain: "PurchaseReconciliation", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Select a company before saving."])
        }
        let payload = fields.merging([
            "companyId": companyId, "purchasedItemId": purchase.id, "action": action
        ]) { _, required in required }
        let activeScope = scope
        let response = try await Functions.functions().httpsCallable("reconcilePurchase").call(payload)
        guard activeScope == scope else { return }
        let result = response.data as? [String: Any] ?? [:]
        switch action {
        case "shopping":
            successMessage = "Shopping list item linked."
        case "job":
            let job = (result["jobName"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "job"
            successMessage = "Linked to \(job). Removed from Needs Review."
        case "approval":
            successMessage = "Pending part approval created for \(result["customerName"] as? String ?? "the customer") and linked to this purchase."
        case "split":
            successMessage = "Purchase split. Match each portion separately."
        case "personal":
            successMessage = "Marked as personal."
        default:
            successMessage = "Marked returned."
        }
        if action != "split" {
            resolvedIds.insert(purchase.id)
            purchases.removeAll { $0.id == purchase.id }
        }
        presentedPurchaseId = nil
        selectedPurchase = nil
        if action == "split" { await loadData() }
        await onSaved()
    }
}

private struct MobilePurchaseReconciliationDetailSheet: View {
    private enum Picker: String, Identifiable {
        case shopping, job, customer
        var id: String { rawValue }
    }

    private enum FieldSection: Hashable {
        case partApproval, splitPurchase
    }

    private static let approvalActionTitle = "Create linked part approval"

    let dataService: any ProductionDataServiceProtocol
    let purchase: PurchasedItem
    let onSave: (String, [String: Any]) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var picker: Picker?
    @State private var customer = MobilePurchaseReconciliationDefaults.emptyCustomer()
    @State private var job = MobilePurchaseReconciliationDefaults.emptyJob()
    @State private var requestId = UUID().uuidString
    @State private var unitPrice = ""
    @State private var splitQuantity = ""
    @State private var showingSplit = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var unitPriceCents: Int? {
        let amountText = unitPrice.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: Locale.current.decimalSeparator ?? ".", with: ".")
        guard let amount = Double(amountText), amount.isFinite, amount >= 0, amount <= 1_000_000,
              amountText.split(separator: ".", omittingEmptySubsequences: false).dropFirst().first?.count ?? 0 <= 2 else { return nil }
        return Int((amount * 100).rounded())
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView { sheetContent }
                    .onChange(of: customer.id) {
                        if !customer.id.isEmpty {
                            scroll.scrollTo(FieldSection.partApproval, anchor: .top)
                        }
                    }
                    .onChange(of: showingSplit) {
                        if showingSplit {
                            scroll.scrollTo(FieldSection.splitPurchase, anchor: .top)
                        }
                    }
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.listColor.ignoresSafeArea())
            .environment(\.workspaceUsesRaisedPanels, true)
            .disabled(isSaving)
            .navigationTitle("Reconcile purchase")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("More actions", systemImage: "ellipsis.circle") {
                        Button(Self.approvalActionTitle, systemImage: "person.crop.circle") { picker = .customer }
                        if purchase.quantity > 0.000001 {
                            Button("Split purchase", systemImage: "rectangle.split.2x1") { showingSplit = true }
                        }
                        Button("Mark personal", systemImage: "person") { save("personal") }
                        Button("Mark returned", systemImage: "arrow.uturn.backward", role: .destructive) { save("returned") }
                    }
                    .disabled(isSaving)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.disabled(isSaving)
                }
            }
            .interactiveDismissDisabled(isSaving)
            .sheet(item: $picker) { selection in
                switch selection {
                case .shopping:
                    PurchaseShoppingListPickerSheet(
                        dataService: dataService, purchaseId: purchase.id, matchingPurchase: purchase
                    ) { item in
                        save("shopping", fields: ["shoppingItemId": item.id])
                    }
                case .job:
                    NavigationStack {
                        JobPickerScreen(dataService: dataService, job: Binding(
                            get: { job },
                            set: { selection in
                                job = selection
                                if !selection.id.isEmpty { save("job", fields: ["jobId": selection.id]) }
                            }
                        ))
                    }
                case .customer:
                    NavigationStack { CustomerPickerScreen(dataService: dataService, customer: $customer) }
                }
            }
            .onAppear {
                if let rate = purchase.billingRate, rate > 0, unitPrice.isEmpty {
                    unitPrice = String(format: "%.2f", rate / 100)
                }
                if purchase.quantity > 1, splitQuantity.isEmpty { splitQuantity = "1" }
            }
        }
    }

    private var sheetContent: some View {
        VStack(spacing: 12) {
            WorkspaceIdentityHeader(
                title: purchase.name.isEmpty ? "Unnamed purchase" : purchase.name,
                eyebrow: "Purchased item",
                subtitle: purchase.reconciliationSubtitle,
                systemImage: "cart",
                compact: true
            )

            if let errorMessage {
                PurchaseReconciliationNotice(
                    message: errorMessage, systemImage: "exclamationmark.circle", tone: .rose
                )
            }
            if isSaving {
                ProgressView("Saving purchase…")
                    .modifier(WorkspacePanelSurface())
            }

            matchActions
            if !customer.id.isEmpty {
                partApproval.id(FieldSection.partApproval)
            }
            if showingSplit {
                splitPurchase.id(FieldSection.splitPurchase)
            }
            purchaseDetailsLink
        }
        .padding(14)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }

    private var matchActions: some View {
        WorkspacePanel(title: "Connect purchase", systemImage: "link") {
            Button { picker = .shopping } label: {
                Label("Match shopping list", systemImage: "cart")
            }
            .buttonStyle(WorkspaceCreatePrimaryButtonStyle())

            Button { picker = .job } label: {
                Label("Connect to a job", systemImage: "briefcase")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle())
        }
    }

    private var partApproval: some View {
        WorkspacePanel(title: "Linked part approval", systemImage: "person.crop.circle") {
            WorkspaceDetailField(
                title: "Customer",
                value: [customer.firstName, customer.lastName].filter { !$0.isEmpty }.joined(separator: " ")
            )
            Button("Change customer", systemImage: "person.crop.circle") { picker = .customer }
                .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .slate))
            WorkspaceEditField(title: "Customer unit price") {
                TextField("Customer unit price", text: $unitPrice)
                    .keyboardType(.decimalPad)
            }
            Text("The approval is linked to this purchase and stays pending until the customer approves.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button(Self.approvalActionTitle) {
                guard let unitPriceCents else { return }
                save("approval", fields: ["customerId": customer.id, "unitPriceCents": unitPriceCents])
            }
            .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
            .disabled(unitPriceCents == nil)
        }
    }

    private var splitPurchase: some View {
        let quantity = Double(splitQuantity.replacingOccurrences(of: Locale.current.decimalSeparator ?? ".", with: "."))
        return WorkspacePanel(title: "Split purchase", systemImage: "rectangle.split.2x1") {
            WorkspaceEditField(title: "Quantity to split off") {
                TextField("Quantity to split off", text: $splitQuantity)
                    .keyboardType(.decimalPad)
            }
            Text("Match each portion to its own shopping item, job, or customer after splitting.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Save split") {
                if let quantity { save("split", fields: ["quantity": quantity]) }
            }
            .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
            .disabled((quantity ?? 0) <= 0 || (quantity ?? 0) >= purchase.quantity)
        }
    }

    private var purchaseDetailsLink: some View {
        NavigationLink {
            PurchaseDetailView(purchase: purchase, dataService: dataService, onLinkJob: { job in
                try await onSave("job", ["jobId": job.id])
            })
        } label: {
            Label("Purchase details", systemImage: "doc.text")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .slate))
    }

    @MainActor
    private func save(_ action: String, fields: [String: Any] = [:]) {
        guard !isSaving else { return }
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                try await onSave(action, fields.merging(["requestId": requestId]) { value, _ in value })
            } catch {
                errorMessage = error.userFacingMessage
                job = MobilePurchaseReconciliationDefaults.emptyJob()
            }
        }
    }
}

private extension PurchasedItem {
    var reconciliationSubtitle: String {
        [venderName, shortDate(date: date), "Qty \(quantityString)"]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

private struct PurchaseReconciliationNotice: View {
    let message: String
    let systemImage: String
    let tone: WorkspaceTone

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        Label(message, systemImage: systemImage)
            .font(.subheadline)
            .foregroundStyle(tone.foreground(in: colorScheme))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(tone.background(in: colorScheme), in: shape)
            .overlay { shape.strokeBorder(tone.border(in: colorScheme), lineWidth: 1) }
    }
}

private enum MobilePurchaseReconciliationDefaults {
    static func emptyCustomer() -> Customer {
        Customer(
            id: "",
            firstName: "",
            lastName: "",
            email: "",
            billingAddress: Address(streetAddress: "", city: "", state: "", zip: "", latitude: 0, longitude: 0),
            active: true,
            displayAsCompany: false,
            hireDate: Date(),
            billingNotes: "",
            linkedInviteId: UUID().uuidString
        )
    }

    static func emptyJob() -> Job {
        Job(
            id: "",
            internalId: "",
            type: "",
            dateCreated: Date(),
            description: "",
            operationStatus: .estimatePending,
            billingStatus: .draft,
            customerId: "",
            customerName: "",
            serviceLocationId: "",
            serviceStopIds: [],
            laborContractIds: [],
            adminId: "",
            adminName: "",
            rate: 0,
            laborCost: 0,
            otherCompany: false,
            receivedLaborContractId: "",
            receiverId: "",
            senderId: "",
            dateEstimateAccepted: nil,
            estimateAcceptedById: nil,
            estimateAcceptType: nil,
            estimateAcceptedNotes: nil,
            invoiceDate: nil,
            invoiceRef: nil,
            invoiceType: nil,
            invoiceNotes: nil
        )
    }
}

private extension Array where Element == ShoppingListItem {
    func uniqueByShoppingItemId() -> [ShoppingListItem] {
        var seen: Set<String> = []

        return filter { item in
            guard !seen.contains(item.id) else { return false }
            seen.insert(item.id)
            return true
        }
    }
}

private extension Array where Element == MobileHomeScreenCategories {
    func uniqueByRawValue() -> [Element] {
        var seen: Set<String> = []

        return filter { element in
            guard !seen.contains(element.rawValue) else { return false }
            seen.insert(element.rawValue)
            return true
        }
    }
}

struct MobileHome_Previews: PreviewProvider {
    static let dataService = MockDataService()
    static var previews: some View {
        MobileHome(dataService: dataService)
    }
    
}
extension MobileHome {
    var mainDashboard: some View {
        Group {
            if masterDataManager.isFeatureEnabled(.iosReimaginedMain) {
                MobileReimaginedMainDashboard(dataService: dataService)
            } else {
                legacyMainDashboard
            }
        }
    }

    private var legacyMainDashboard: some View {
        ZStack{
            Color.listColor.ignoresSafeArea()
            VStack{
                if masterDataManager.currentCompany == nil {
                    NoCompanySelectedView(dataService:dataService)
                } else {
                    header
                    if masterDataManager.mobileHomeScreen == .routing || masterDataManager.mobileHomeScreen == .all {
                        MobileDashboardOverview(dataService: dataService) {
                            screens
                        }
                    } else {
                        ScrollView {
                            screens
                        }
                    }
                    Spacer()
                }
            }
        }
    }
    var header: some View {
        ZStack{
            if let role = masterDataManager.role {
                    HStack(spacing: 10){
                        VStack{
                            HStack{
                                if let selectedCompany = masterDataManager.currentCompany{
                                    Text("\(selectedCompany.name)")
                                        .bold()
                                        .fontDesign(.monospaced)
                                    Spacer()
                                }
                            }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack{
                                    /*
                                     Roll Out In Update 3.1
                                    Button(action: {
                                        masterDataManager.mobileHomeScreen = .all
                                    }, label: {
                                        if masterDataManager.mobileHomeScreen == .all {
                                            HStack{
                                                Text("Dashboard")
                                            }
                                     .frame(minWidth: 50)
                                            .modifier(BlueButtonModifier())
                                            .bold()
                                        } else {
                                            HStack{
                                                Text("Dashboard")
                                            }
                                            
                                     .frame(minWidth: 50)
                                            .modifier(ListButtonModifier())
                                        }
                                    })
                                     */
                                    Button(action: {
                                        masterDataManager.mobileHomeScreen = .routing
                                    }, label: {
                                        if masterDataManager.mobileHomeScreen == .routing {
                                            HStack{
                                                Text("Dashboard")
                                            }
                                            .modifier(EditButtonModifier())
                                            .bold()
                                        } else {
                                            HStack{
                                                Text("Dashboard")
                                            }
                                            .font(.subheadline.weight(.semibold))
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 12)
                                            .background(WorkspaceCardBackground(light: Color.poolWhite), in: RoundedRectangle(cornerRadius: 12))
                                            .foregroundStyle(.primary)
                                            .bold()
                                        }
                                    })
                                    if role.permissionIdList.contains("0") {
                                        Button(action: {
                                            masterDataManager.mobileHomeScreen = .operations
                                        }, label: {
                                            if masterDataManager.mobileHomeScreen == .operations {
                                                HStack{
                                                    Text("Operations")
                                                }
                                                .modifier(EditButtonModifier())
                                                .bold()
                                            } else {
                                                HStack{
                                                    Text("Operations")
                                                }
                                                .font(.subheadline.weight(.semibold))
                                                .padding(.horizontal, 16)
                                                .padding(.vertical, 12)
                                                .background(WorkspaceCardBackground(light: Color.poolWhite), in: RoundedRectangle(cornerRadius: 12))
                                                .foregroundStyle(.primary)
                                                .bold()
                                            }
                                        })
                                    }
                                    if role.permissionIdList.contains("400") {
                                        if role.permissionIdList.contains("200") {
                                            Button(action: {
                                                masterDataManager.mobileHomeScreen = .managment
                                            }, label: {
                                                if masterDataManager.mobileHomeScreen == .managment {
                                                    HStack{
                                                        Text("Management")
                                                    }
                                                    .modifier(EditButtonModifier())
                                                    .bold()
                                                } else {
                                                    HStack{
                                                        Text("Management")
                                                    }
                                                    .font(.subheadline.weight(.semibold))
                                                    .padding(.horizontal, 16)
                                                    .padding(.vertical, 12)
                                                    .background(WorkspaceCardBackground(light: Color.poolWhite), in: RoundedRectangle(cornerRadius: 12))
                                                    .foregroundStyle(.primary)
                                                    .bold()
                                                }
                                            })
                                        }
                                        if masterDataManager.isFeatureEnabled(.sales) {
                                            Button(action: {
                                                masterDataManager.mobileHomeScreen = .sales
                                            }, label: {
                                                if masterDataManager.mobileHomeScreen == .sales {
                                                    HStack{
                                                        Text("Sales")
                                                    }
                                                    .modifier(EditButtonModifier())
                                                    .bold()
                                                } else {
                                                    HStack{
                                                        Text("Sales")
                                                    }
                                                    .font(.subheadline.weight(.semibold))
                                                    .padding(.horizontal, 16)
                                                    .padding(.vertical, 12)
                                                    .background(WorkspaceCardBackground(light: Color.poolWhite), in: RoundedRectangle(cornerRadius: 12))
                                                    .foregroundStyle(.primary)
                                                    .bold()
                                                }
                                            })
                                        }
//  MARK:                                         Update 2.1: Finance

                                        if role.permissionIdList.contains("200") {
                                            
                                            Button(action: {
                                                masterDataManager.mobileHomeScreen = .finance
                                            }, label: {
                                                if masterDataManager.mobileHomeScreen == .finance {
                                                    HStack{
                                                        Text("Finance")
                                                    }
                                                    .modifier(EditButtonModifier())
                                                    .bold()
                                                } else {
                                                    HStack{
                                                        Text("Finance")
                                                    }
                                                    .font(.subheadline.weight(.semibold))
                                                    .padding(.horizontal, 16)
                                                    .padding(.vertical, 12)
                                                    .background(WorkspaceCardBackground(light: Color.poolWhite), in: RoundedRectangle(cornerRadius: 12))
                                                    .foregroundStyle(.primary)
                                                    .bold()
                                                }
                                            })
                                        }
                                    }
                                    
                                    if role.permissionIdList.contains("800") {
                                        Button(action: {
                                            masterDataManager.mobileHomeScreen = .settings
                                        }, label: {
                                            if masterDataManager.mobileHomeScreen == .settings {
                                                HStack{
                                                    Text("Company Settings")
                                                }
                                                .modifier(EditButtonModifier())
                                                .bold()
                                            } else {
                                                HStack{
                                                    Text("Company Settings")
                                                }
                                                .font(.subheadline.weight(.semibold))
                                                .padding(.horizontal, 16)
                                                .padding(.vertical, 12)
                                                .background(WorkspaceCardBackground(light: Color.poolWhite), in: RoundedRectangle(cornerRadius: 12))
                                                .foregroundStyle(.primary)
                                                .bold()
                                            }
                                        })
                                    }
                                
                                    // Also At Marketing Things
                                    
                                    //----------------------------------------
                                    //Add Back in During Roll out of Phase 2
                                    //----------------------------------------
                                
                                    //                                VStack{
                                    //                                    HStack{
                                    //                                        Text("1")
                                    //                                            .font(.footnote)
                                    //                                            .foregroundColor(Color.clear)
                                    //                                    }
                                    //                                    Button(action: {
                                    //                                        screen = .publicView
                                    //                                    }, label: {
                                    //                                        HStack{
                                    //                                            Text("Market Place")
                                    //                                        }
                                    //                                        .frame(minWidth: 50,maxHeight: 30)
                                    //                                        .font(.footnote)
                                    //                                        .foregroundColor(Color.poolWhite)
                                    //                                        .padding(10)
                                    //                                        .background(screen == .publicView ? Color.poolBlue : Color.darkGray)
                                    //                                        .frame(minWidth: 50,maxHeight: 30)
                                    //                                        .clipShape(Capsule())
                                    //
                                    //                                    })
                                    //                                }
                                    //                                .padding(.leading,5)
                                
                                }
//                                .font(.footnote)
                                .lineLimit(1)
//                                .padding(EdgeInsets(top: 5, leading: 5, bottom: 5, trailing: 0))
                            }
                            .overlay(
                                HStack{
                                    LinearGradient(colors: [
                                        Color.listColor,
                                        Color.listColor.opacity(0.5),
                                        Color.clear
                                    ],
                                       startPoint: .leading,
                                       endPoint: .trailing)
                                    .frame(width: 10)
                                    Spacer()
                                }
                            )
                        }
                    }
                    .padding(EdgeInsets(top: 0, leading: 5, bottom: 0, trailing: 0))
                
            }
            else {
                Text("No Role Selected")
            }
        }
        .frame(height: 100)
//        .background(Color.listColor)
        .padding(.leading,8)
    }
    var all: some View {
        VStack{
            Text("All")
        }
    }
    var screens: some View {
        VStack{
            
            switch masterDataManager.mobileHomeScreen {
            case .all:
                All(dataService: dataService)
                
            case .routing:
                CompanyRoutingView(dataService: dataService)
                
            case .operations :
                Operations(dataService: dataService)
                
            case .sales:
                OwesMoneyView(dataService: dataService)

            case .marketing:
                CompanyLeadsView(dataService: dataService)
                
            case .finance :
                Finance(dataService: dataService)
                
            case .managment :
                Managment(dataService: dataService)
                
            case .publicView:
                MarketPlaceView(dataService: dataService)
                
            case .myCompany:
                MyCompany(dataService: dataService)
                
            case .settings:
                CompanySettings(dataService: dataService)
            }
        }
    }
}
