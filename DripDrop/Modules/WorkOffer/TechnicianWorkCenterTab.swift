//
//  TechnicianWorkCenterTab.swift
//  DripDrop
//
//  Created by Michael Espineli on 5/23/26.
//


//
//  TechnicianWorkCenterView.swift
//  DripDrop
//

import SwiftUI
import MapKit

enum TechnicianWorkCenterTab: String, CaseIterable, Identifiable {
    case discover = "Pending"
    case available = "Boards"
    case current = "Current"
    case previous = "Previous"

    var id: String { rawValue }
}

enum WorkOfferReviewSwipeAction {
    case review, pass, none

    static func resolve(horizontal: CGFloat, vertical: CGFloat) -> Self {
        if vertical < -60 && abs(vertical) > abs(horizontal) * 1.2 { return .review }
        guard abs(horizontal) > abs(vertical) * 1.2 else { return .none }
        if horizontal > 110 { return .review }
        if horizontal < -110 { return .pass }
        return .none
    }
}

@MainActor
final class TechnicianWorkCenterViewModel: ObservableObject {

    @Published var acceptedUserOffers: [WorkOffer] = []
    @Published var directOffers: [WorkOffer] = []
    @Published var boardOffers: [WorkOffer] = []

    @Published var selectedTab: TechnicianWorkCenterTab = .discover

    @Published var isLoading: Bool = false
    @Published var isSaving: Bool = false

    @Published var showAlert: Bool = false
    @Published var alertMessage: String = ""
    @Published private var skippedBoardOfferIds: Set<String> = []

    let companyUser: CompanyUser
    let dataService: any ProductionDataServiceProtocol

    private var hasLoaded = false

    init(
        companyUser: CompanyUser,
        dataService: any ProductionDataServiceProtocol
    ) {
        self.companyUser = companyUser
        self.dataService = dataService
    }
    
    var discoveryOffers: [WorkOffer] {
        (openDirectOffers + openBoardOffers)
            .filter { !skippedBoardOfferIds.contains($0.id) }
            .uniqueById()
            .sorted { ($0.proposedStartDate ?? $0.createdAt) < ($1.proposedStartDate ?? $1.createdAt) }
    }
    
    var acceptedOffersReadyForSelfScheduling: [WorkOffer] {
        acceptedOffers
            .filter {
                $0.status == .accepted &&
                $0.serviceStopId.isEmpty &&
                $0.allowsTechnicianSelfScheduling == true
            }
            .sorted { ($0.acceptedAt ?? $0.createdAt) > ($1.acceptedAt ?? $1.createdAt) }
    }
    
    var openDirectOffers: [WorkOffer] {
        directOffers
            .filter(\.isWorkOfferRecord)
            .filter {
                $0.status == .sent ||
                $0.status == .viewed ||
                $0.status == .posted
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    var acceptedOffers: [WorkOffer] {
        let allOffers = (directOffers + boardOffers + acceptedUserOffers)
            .filter(\.isWorkOfferRecord)

        return allOffers
            .filter { $0.isCurrentWork(for: companyUser.userId) }
            .uniqueById()
            .sorted { $0.createdAt > $1.createdAt }
    }

    var openBoardOffers: [WorkOffer] {
        boardOffers
            .filter(\.isWorkOfferRecord)
            .filter {
                $0.status == .posted ||
                $0.status == .viewed
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    var previousOffers: [WorkOffer] {
        (directOffers + boardOffers + acceptedUserOffers)
            .filter(\.isWorkOfferRecord)
            .filter { $0.isPreviousWork(for: companyUser.userId) }
            .uniqueById()
            .sorted { $0.workOfferHistoryDate > $1.workOfferHistoryDate }
    }

    var directOfferCount: Int {
        openDirectOffers.count
    }

    var boardOfferCount: Int {
        openBoardOffers.count
    }

    var acceptedOfferCount: Int {
        acceptedOffers.count
    }

    func load(companyId:String, forceRefresh: Bool = false) async {
        guard forceRefresh || !hasLoaded else { return }

        isLoading = true
        defer {
            isLoading = false
            hasLoaded = true
        }

        do {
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

            directOffers = (try await directTask)
                .filter(\.isWorkOfferRecord)
            let fetchedBoardOffers = try await boardTask
            boardOffers = fetchedBoardOffers
                .filter(\.isWorkOfferRecord)
            acceptedUserOffers = (try await acceptedTask)
                .filter(\.isWorkOfferRecord)
        } catch {
            alertMessage = "Could not load work offers. \(error.userFacingMessage)"
            showAlert = true
        }
        
    }

    func acceptOffer(companyId:String, _ offer: WorkOffer, stopIds: [String] = []) async -> WorkOfferStatus? {
        guard !isSaving else { return nil }

        isSaving = true
        defer { isSaving = false }

        do {
            let result = try await FunctionsManager.shared.manageWork(companyId: companyId, offerId: offer.id, action: "accept", extra: ["claimId":UUID().uuidString, "revision":offer.revision ?? 1, "stopIds":stopIds])

            await load(companyId:companyId,forceRefresh: true)
            return WorkOfferStatus(rawValue: result["status"] as? String ?? "") ?? .accepted
        } catch {
            alertMessage = "Could not accept work. \(error.userFacingMessage)"
            return nil
        }
    }

    func rejectOffer(
        companyId:String,
        _ offer: WorkOffer,
        reason: String
    ) async -> Bool {
        guard !isSaving else { return false }

        isSaving = true
        defer { isSaving = false }

        do {
            try await dataService.rejectWorkOffer(
                companyId: companyId,
                workOfferId: offer.id,
                rejectedByUserId: companyUser.userId,
                rejectedByUserName: companyUser.userName,
                reason: reason
            )

            await load(companyId: companyId, forceRefresh: true)
            return true
        } catch {
            alertMessage = "Could not reject work. \(error.userFacingMessage)"
            return false
        }
    }

    func skipBoardOffer(_ offer: WorkOffer) {
        skippedBoardOfferIds.insert(offer.id)
    }
}

struct TechnicianWorkCenterView: View {
    @EnvironmentObject var masterDataManager: MasterDataManager
    @StateObject private var viewModel: TechnicianWorkCenterViewModel
    @State private var showSwipeReview: Bool = false
    @State private var reviewStartingOfferId: String?
    @State private var reviewBoardOnly = false

    private var reviewOffers: [WorkOffer] {
        let offers = reviewBoardOnly ? viewModel.openBoardOffers : viewModel.discoveryOffers
        guard let first = offers.first(where: { $0.id == reviewStartingOfferId }) else { return offers }
        return [first] + offers.filter { $0.id != first.id }
    }

    init(
        companyUser: CompanyUser,
        dataService: any ProductionDataServiceProtocol
    ) {
        _viewModel = StateObject(
            wrappedValue: TechnicianWorkCenterViewModel(
                companyUser: companyUser,
                dataService: dataService
            )
        )
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                headerPanel
                workTabs
                selectedContent
                Color.clear.frame(height: 90)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
        }
        .background(Color.listColor.ignoresSafeArea())
        .navigationTitle("Work Offered")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let currentCompany = masterDataManager.currentCompany {
                await viewModel.load(companyId: currentCompany.id)
            }
        }
        .refreshable {
            if let currentCompany = masterDataManager.currentCompany {
                    await viewModel.load(companyId:currentCompany.id, forceRefresh: true)
            }
        }
        .overlay {
            if viewModel.isLoading {
                ProgressView("Loading work...")
                    .padding()
                    .background(.thinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .alert("My Work", isPresented: $viewModel.showAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(viewModel.alertMessage)
        }
        .fullScreenCover(isPresented: $showSwipeReview) {
            if let currentCompany = masterDataManager.currentCompany {
                NavigationStack {
                    TechnicianOfferSwipeReviewView(
                        offers: reviewOffers,
                        companyUser: viewModel.companyUser,
                        dataService: viewModel.dataService,
                        isSaving: viewModel.isSaving,
                        acceptAction: { offer, stopIds in
                            await viewModel.acceptOffer(companyId: currentCompany.id, offer, stopIds: stopIds)
                        },
                        rejectAction: { offer, reason in
                            await viewModel.rejectOffer(
                                    companyId: currentCompany.id,
                                    offer,
                                    reason: reason
                            )
                        },
                        skipAction: { offer in
                            viewModel.skipBoardOffer(offer)
                        },
                        onChanged: {
                            Task { await viewModel.load(companyId: currentCompany.id, forceRefresh: true) }
                        }
                    )
                }
            } else {
                ContentUnavailableView(
                    "Company Unavailable",
                    systemImage: "building.2",
                    description: Text("Select a company before reviewing jobs.")
                )
            }
        }
    }

    private var headerPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "tray.full")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.poolBlue)
                    .frame(width: 38, height: 38)
                    .background(Color.poolBlue.opacity(0.12), in: Circle())

                VStack(alignment: .leading, spacing: 5) {
                    Text("Work Offered")
                        .font(.title2.weight(.bold))

                    Text("Find work that fits your route.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    Task {
                        if let currentCompany = masterDataManager.currentCompany {
                            await viewModel.load(companyId: currentCompany.id, forceRefresh: true)
                        }
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.bold))
                        .frame(width: 36, height: 36)
                        .background(.thinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isLoading)
            }

            HStack(spacing: 8) {
                Label("\(viewModel.directOfferCount) direct", systemImage: "paperplane")
                Label("\(viewModel.boardOfferCount) board", systemImage: "list.bullet.clipboard")
                Label("\(viewModel.acceptedOfferCount) current", systemImage: "briefcase")
                Spacer(minLength: 0)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var workTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(TechnicianWorkCenterTab.allCases) { tab in
                    workSummaryTabButton(for: tab)
                }
            }
        }
    }

    private func workSummaryTabButton(for tab: TechnicianWorkCenterTab) -> some View {
        let isSelected = viewModel.selectedTab == tab

        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                viewModel.selectedTab = tab
            }
        } label: {
            HStack(spacing: 6) {
                Label(tab.rawValue, systemImage: tabIcon(for: tab)).lineLimit(1)
                Text("\(tabCount(for: tab))").monospacedDigit()
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(
                isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.background),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSelected ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(tab.rawValue), \(tabCount(for: tab))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var selectedContent: some View {
        switch viewModel.selectedTab {
        case .discover:
            discoverSection
        case .available:
            availableWorkSection
        case .current:
            currentWorkSection
        case .previous:
            previousWorkSection
        }
    }

    private var discoverSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            TechnicianWorkPanel(
                title: "Pending Offers",
                systemImage: "bolt.fill"
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    Button {
                        reviewStartingOfferId = nil
                        reviewBoardOnly = false
                        showSwipeReview = true
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "rectangle.stack.fill")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Color.poolBlue)
                                .frame(width: 38, height: 38)
                                .background(Color.poolBlue.opacity(0.12), in: Circle())

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Review Pending Offers")
                                    .font(.headline.weight(.semibold))

                                Text("Swipe through your offers. Find your next great fit.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Spacer()

                            Text("\(viewModel.discoveryOffers.count)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.poolBlue)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.poolBlue.opacity(0.12), in: Capsule())
                        }
                        .padding(14)
                        .background(Color.poolBlue.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.discoveryOffers.isEmpty || masterDataManager.currentCompany == nil)
                    .opacity(viewModel.discoveryOffers.isEmpty ? 0.6 : 1)

                    if viewModel.discoveryOffers.isEmpty {
                        ContentUnavailableView(
                            "No Pending Offers",
                            systemImage: "tray",
                            description: Text("Direct offers and eligible board work will show up here.")
                        )
                    } else {
                        VStack(spacing: 10) {
                            ForEach(viewModel.discoveryOffers.prefix(4)) { offer in
                                Button {
                                    reviewStartingOfferId = offer.id
                                    reviewBoardOnly = false
                                    showSwipeReview = true
                                } label: {
                                    TechnicianWorkOfferRow(
                                        offer: offer,
                                        rowStyle: offer.offerType == .internalBoard ? .boardPost : .directOffer
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    private var availableWorkSection: some View {
        TechnicianWorkPanel(
            title: "Work Board",
            systemImage: "list.bullet.clipboard"
        ) {
            if viewModel.openBoardOffers.isEmpty {
                ContentUnavailableView(
                    "No Board Work",
                    systemImage: "tray",
                    description: Text("Available board work will appear here for eligible technicians to pick up.")
                )
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Browse open board posts and pick up the work that fits your route.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    ForEach(viewModel.openBoardOffers) { offer in
                        Button {
                            reviewStartingOfferId = offer.id
                            reviewBoardOnly = true
                            showSwipeReview = true
                        } label: {
                            TechnicianWorkOfferRow(
                                offer: offer,
                                rowStyle: .boardPost
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var currentWorkSection: some View {
        TechnicianWorkPanel(
            title: "Current Work",
            systemImage: "briefcase"
        ) {
            if viewModel.acceptedOffers.isEmpty {
                ContentUnavailableView(
                    "No Current Work",
                    systemImage: "briefcase",
                    description: Text("Accepted and scheduled work offers will appear here.")
                )
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    if !viewModel.acceptedOffersReadyForSelfScheduling.isEmpty {
                        Text("Ready To Schedule")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        if let currentCompany = masterDataManager.currentCompany {
                            ForEach(viewModel.acceptedOffersReadyForSelfScheduling) { offer in
                                NavigationLink {
                                    offerDetailDestination(offer, canReject: false, canAccept: false)
                                } label: {
                                    TechnicianWorkOfferRow(
                                        offer: offer,
                                        rowStyle: .accepted
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    let otherAccepted = viewModel.acceptedOffers.filter { offer in
                        !viewModel.acceptedOffersReadyForSelfScheduling.contains(where: { $0.id == offer.id })
                    }

                    if !otherAccepted.isEmpty {
                        Text("Accepted Offers")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        ForEach(otherAccepted) { offer in
                            NavigationLink {
                                offerDetailDestination(
                                    offer,
                                    canReject: false,
                                    canAccept: false
                                )
                            } label: {
                                TechnicianWorkOfferRow(
                                    offer: offer,
                                    rowStyle: .accepted
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var previousWorkSection: some View {
        TechnicianWorkPanel(
            title: "Previous Offers",
            systemImage: "clock.arrow.circlepath"
        ) {
            if viewModel.previousOffers.isEmpty {
                ContentUnavailableView(
                    "No Previous Offers",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Completed, rejected, cancelled, and expired work offers will be saved here.")
                )
            } else {
                Text("Your offer history, with the most recent activity first.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                LazyVStack(spacing: 10) {
                    ForEach(viewModel.previousOffers) { offer in
                        NavigationLink {
                            offerDetailDestination(
                                offer,
                                canReject: false,
                                canAccept: false
                            )
                        } label: {
                            TechnicianWorkOfferRow(
                                offer: offer,
                                rowStyle: .previous
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func offerDetailDestination(
        _ offer: WorkOffer,
        canReject: Bool,
        canAccept: Bool
    ) -> some View {
        if let currentCompany = masterDataManager.currentCompany {
            TechnicianWorkOfferDetailView(
                offer: offer,
                companyUser: viewModel.companyUser,
                dataService: viewModel.dataService,
                canReject: canReject,
                canAccept: canAccept,
                acceptAction: { stopIds in
                    await viewModel.acceptOffer(companyId: currentCompany.id, offer, stopIds: stopIds)
                },
                rejectAction: { reason in
                    await viewModel.rejectOffer(companyId: currentCompany.id, offer, reason: reason)
                },
                onChanged: {
                    Task { await viewModel.load(companyId: currentCompany.id, forceRefresh: true) }
                }
            )
        } else {
            ContentUnavailableView(
                "Company Unavailable",
                systemImage: "building.2",
                description: Text("Select a company before opening this work offer.")
            )
        }
    }

    private func tabCount(for tab: TechnicianWorkCenterTab) -> Int {
        switch tab {
        case .discover:
            return viewModel.discoveryOffers.count
        case .available:
            return viewModel.boardOfferCount
        case .current:
            return viewModel.acceptedOfferCount
        case .previous:
            return viewModel.previousOffers.count
        }
    }

    private func tabIcon(for tab: TechnicianWorkCenterTab) -> String {
        switch tab {
        case .discover:
            return "bolt.fill"
        case .available:
            return "list.bullet.clipboard"
        case .current:
            return "briefcase"
        case .previous:
            return "clock.arrow.circlepath"
        }
    }

}

struct TechnicianWorkPanel<Content: View>: View {
    let title: String
    let systemImage: String
    private let content: () -> Content

    init(
        title: String,
        systemImage: String,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.poolBlue)
                    .frame(width: 32, height: 32)
                    .background(Color.poolBlue.opacity(0.12), in: Circle())
                Text(title)
                    .font(.headline.weight(.semibold))
            }

            content()
        }
        .technicianPanel()
    }
}

struct WorkOfferLocationHeader: View {
    let offer: WorkOffer
    var status: String? = nil

    private var location: String {
        let candidates = [offer.serviceLocationName, offer.address?.streetAddress ?? "", offer.routeName ?? "", offer.customerName]
        return candidates.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? "Location to be confirmed"
    }

    private var addressLine: String {
        guard let address = offer.address else { return "" }
        return [address.streetAddress, [address.city, address.state, address.zip]
            .filter { !$0.isEmpty }.joined(separator: " ")]
            .filter { !$0.isEmpty && $0 != location }.joined(separator: "\n")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.poolBlue)
                    .frame(width: 48, height: 48)
                    .background(Color.poolBlue.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 5) {
                    Text(offer.routeId == nil ? "WORK LOCATION" : "ROUTE COVERAGE")
                        .font(.caption2.weight(.bold))
                        .tracking(1.2)
                        .foregroundStyle(.secondary)
                    Text(location)
                        .font(.title2.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                    if !addressLine.isEmpty {
                        Text(addressLine)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }

            Divider()

            Text(offer.title.isEmpty ? "Offered Work" : offer.title)
                .font(.headline)
            if !offer.customerName.isEmpty && offer.customerName != location {
                Text(offer.customerName).font(.subheadline).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Label(offer.offerType.title, systemImage: offer.offerType.systemImage)
                    .foregroundStyle(Color.poolBlue)
                Spacer(minLength: 0)
                Text(status ?? offer.status.title)
                    .foregroundStyle(.secondary)
            }
            .font(.caption.weight(.semibold))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct WorkOfferAreaMap: View {
    let offer: WorkOffer
    let dataService: any ProductionDataServiceProtocol
    var height: CGFloat = 220
    var showsPanel = true

    @State private var coordinate: CLLocationCoordinate2D?
    @State private var isLoading = true
    @State private var showMap = false

    var body: some View {
        Group {
            if showsPanel {
                TechnicianWorkPanel(title: "Work area", systemImage: "map") {
                    mapContent
                }
            } else {
                mapContent
            }
        }
        .task(id: offer.id) { await loadArea() }
        .sheet(isPresented: $showMap) {
            NavigationStack {
                if let coordinate {
                    areaMap(coordinate, interactive: true)
                        .mapControls { MapCompass(); MapScaleView() }
                        .navigationTitle("Work area")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showMap = false }
                            }
                        }
                }
            }
            .presentationDetents([.large])
        }
    }

    @ViewBuilder private var mapContent: some View {
        if let coordinate {
            Button { showMap = true } label: {
                areaMap(coordinate, interactive: false)
                    .allowsHitTesting(false)
                    .frame(height: height)
                    .overlay(alignment: .bottomTrailing) {
                        Label("Explore map", systemImage: "arrow.up.left.and.arrow.down.right")
                            .font(.caption.weight(.semibold))
                            .padding(8)
                            .background(.regularMaterial, in: Capsule())
                            .padding(10)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: showsPanel ? 8 : 0, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Explore the work area map")
            .accessibilityHint("Opens a larger map where you can pan and zoom.")
        } else if isLoading {
            ProgressView("Finding the work area…")
                .frame(maxWidth: .infinity, minHeight: height)
        } else if !showsPanel {
            Button { Task { await loadArea() } } label: {
                Label("Retry map", systemImage: "map")
                    .font(.caption)
                    .frame(maxWidth: .infinity, minHeight: height)
            }
            .buttonStyle(.plain)
            .accessibilityHint("The map is unavailable. Try locating the work area again.")
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Label("Work area unavailable", systemImage: "map")
                    .font(.subheadline.weight(.semibold))
                Text("We couldn't locate this address. The location details above are still available.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Try again") { Task { await loadArea() } }
            }
            .frame(maxWidth: .infinity, minHeight: 140, alignment: .leading)
        }
    }

    private func areaMap(_ coordinate: CLLocationCoordinate2D, interactive: Bool) -> some View {
        Map(initialPosition: .region(MKCoordinateRegion(
            center: coordinate, latitudinalMeters: 5_000, longitudinalMeters: 5_000
        )), interactionModes: interactive ? .all : []) {
            MapCircle(center: coordinate, radius: 250)
                .foregroundStyle(Color.poolBlue.opacity(0.18))
                .stroke(Color.poolBlue, lineWidth: 2)
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
    }

    private func savedCoordinate(in address: Address?) -> CLLocationCoordinate2D? {
        guard let address else { return nil }
        let coordinate = address.coordinates
        guard CLLocationCoordinate2DIsValid(coordinate),
              !(coordinate.latitude == 0 && coordinate.longitude == 0) else { return nil }
        return coordinate
    }

    @MainActor private func loadArea() async {
        isLoading = true
        coordinate = nil
        defer { isLoading = false }

        var address = offer.address
        if let saved = savedCoordinate(in: address) { coordinate = saved; return }

        if !offer.serviceLocationId.isEmpty,
           let location = try? await dataService.getServiceLocationById(companyId: offer.companyId, locationId: offer.serviceLocationId) {
            guard !Task.isCancelled else { return }
            if let saved = savedCoordinate(in: location.address) { coordinate = saved; return }
            address = location.address
        }

        guard let address, !address.streetAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let query = [address.streetAddress, address.city, address.state, address.zip]
            .filter { !$0.isEmpty }.joined(separator: ", ")
        guard let found = try? await getCoordinate(from: query), !Task.isCancelled,
              CLLocationCoordinate2DIsValid(found) else { return }
        coordinate = found
    }
}

private extension Color {
    static var workOfferCardSurface: Color {
        Color(.systemBackground)
    }

    static var workOfferCardBase: Color {
        Color(.systemBackground)
    }

    static var workOfferInsetSurface: Color {
        Color(.tertiarySystemGroupedBackground)
    }
}

extension View {
    func workOfferSurface(tint: Color = .poolBlue) -> some View {
        self
            .background {
                Rectangle()
                    .fill(WorkspaceCardBackground(light: Color.workOfferCardSurface))
                    .overlay {
                        LinearGradient(colors: [tint.opacity(0.12), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(tint.opacity(0.2), lineWidth: 1)
            }
    }

    func technicianPanel() -> some View {
        self
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(WorkspaceCardBackground(light: Color.workOfferCardSurface), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.primary.opacity(0.07), lineWidth: 1)
            }
    }

    @ViewBuilder
    func swipeCardGesture<SwipeGesture: Gesture>(
        _ isActive: Bool,
        gesture: SwipeGesture
    ) -> some View {
        if isActive {
            self.simultaneousGesture(gesture)
        } else {
            self
        }
    }
}

struct WorkOfferActionButton: View {
    @Environment(\.isEnabled) private var isEnabled

    let title: String
    let systemImage: String
    let tint: Color
    var filled = true
    var role: ButtonRole? = nil
    var isLoading = false
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            VStack(spacing: 7) {
                ZStack {
                    Circle().fill(filled ? tint : Color.workOfferCardSurface)
                    Circle().stroke(tint.opacity(0.25), lineWidth: 1)
                    if isLoading {
                        ProgressView().tint(filled ? .white : tint)
                    } else {
                        Image(systemName: systemImage)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(filled ? .white : tint)
                    }
                }
                .frame(width: 54, height: 54)

                Text(title)
                    .font(.caption)
                    .foregroundStyle(tint)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct WorkOfferCardHeading: View {
    let offer: WorkOffer
    var compact = false

    private var location: String {
        [offer.serviceLocationName, offer.address?.streetAddress ?? "", offer.routeName ?? "", offer.customerName]
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? "Location to be confirmed"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(offer.title.isEmpty ? "Offered Work" : offer.title)
                .font(compact ? .headline : .title3.weight(.bold))
                .lineLimit(compact ? 1 : 2)
            Label(location, systemImage: "mappin.and.ellipse")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(compact ? 1 : 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WorkOfferSummaryFact: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(value, systemImage: systemImage)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WorkOfferRouteSummaryView: View {
    let offer: WorkOffer
    let summary: WorkOfferRouteSummary?
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            HStack(alignment: .top, spacing: 12) {
                WorkOfferSummaryFact(title: (summary?.timeSampleCount ?? 0) > 0 ? "Typical total time" : "Total time", value: summary?.totalTimeText ?? "Not available", systemImage: "clock")
                WorkOfferSummaryFact(title: (summary?.distanceSampleCount ?? 0) > 0 ? "Typical total distance" : "Total distance", value: summary?.totalDistanceText ?? "Not available", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
            }
            if !compact {
                if (summary?.timeSampleCount ?? 0) > 0 || (summary?.distanceSampleCount ?? 0) > 0 {
                    Text("Typical totals from recent completed runs with the same stops. Total time includes service and travel.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if summary?.totalMinutes == nil, let minutes = summary?.serviceMinutes ?? (summary == nil && offer.estimatedMinutes > 0 ? Double(offer.estimatedMinutes) : nil) {
                    Text("Service estimate: \(WorkOfferRouteSummary.duration(minutes)). Travel time is unavailable.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if (summary?.timeSampleCount ?? 0) == 0 && (summary?.distanceSampleCount ?? 0) == 0 {
                    Text("No matching completed route totals are available yet.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct TechnicianOfferSwipeReviewView: View {
    @Environment(\.dismiss) private var dismiss

    let offers: [WorkOffer]
    let companyUser: CompanyUser
    let dataService: any ProductionDataServiceProtocol
    let isSaving: Bool
    let acceptAction: (WorkOffer, [String]) async -> WorkOfferStatus?
    let rejectAction: (WorkOffer, String) async -> Bool
    let skipAction: (WorkOffer) -> Void
    let onChanged: () -> Void

    var body: some View {
        TechnicianOfferSwipeDeck(
            offers: offers,
            companyUser: companyUser,
            dataService: dataService,
            isSaving: isSaving,
            acceptAction: acceptAction,
            rejectAction: rejectAction,
            skipAction: skipAction,
            onChanged: onChanged
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.listColor.ignoresSafeArea())
        .navigationTitle("Review Offers")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") {
                    dismiss()
                }
            }
        }
    }
}

private struct TechnicianOfferSwipeDeck: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let offers: [WorkOffer]
    let companyUser: CompanyUser
    let dataService: any ProductionDataServiceProtocol
    let isSaving: Bool
    let acceptAction: (WorkOffer, [String]) async -> WorkOfferStatus?
    let rejectAction: (WorkOffer, String) async -> Bool
    let skipAction: (WorkOffer) -> Void
    let onChanged: () -> Void

    @State private var reviewedOfferIds: Set<String> = []
    @State private var reviewingOffer: WorkOffer?
    @State private var dragOffset: CGSize = .zero
    @State private var pendingRejectOffer: WorkOffer?
    @State private var rejectionReason = ""
    @State private var isProcessing = false
    @State private var actionError: String?
    @State private var acceptingCard = false

    private var remainingOffers: [WorkOffer] { offers.filter { !reviewedOfferIds.contains($0.id) } }
    private var activeOffer: WorkOffer? { remainingOffers.first }
    private var isBusy: Bool { isSaving || isProcessing }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Pending Offers (\(remainingOffers.count))")
                        .font(.subheadline.weight(.semibold))

                    Spacer()

                    if !reviewedOfferIds.isEmpty {
                        Text("\(reviewedOfferIds.count) reviewed")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Text("Swipe up or tap Review for the full offer.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            deckBody
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let activeOffer { actionBar(for: activeOffer) }
        }
        .alert("Reject Work", isPresented: rejectDialogBinding) {
            TextField("Reason (optional)", text: $rejectionReason)
            Button("Reject", role: .destructive) {
                guard let offer = pendingRejectOffer else { return }
                let reason = rejectionReason
                pendingRejectOffer = nil
                rejectionReason = ""
                Task {
                    isProcessing = true
                    let rejected = await rejectAction(offer, reason)
                    isProcessing = false
                    if rejected { advance(offer) }
                    else { actionError = "Could not reject this offer. Please try again." }
                }
            }
            Button("Keep Offer", role: .cancel) { pendingRejectOffer = nil; resetDrag() }
        } message: {
            Text("This will move the offer to Previous.")
        }
        .alert("Offer unchanged", isPresented: Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })) {
            Button("OK", role: .cancel) { actionError = nil }
        } message: { Text(actionError ?? "") }
        .sheet(item: $reviewingOffer) { offer in
            NavigationStack {
                TechnicianWorkOfferDetailView(
                    offer: offer, companyUser: companyUser,
                    dataService: dataService,
                    canReject: offer.offerType == .directUser, canAccept: true,
                    acceptAction: { stops in
                        acceptingCard = true
                        let accepted = await acceptAction(offer, stops)
                        if accepted != nil { advance(offer) }
                        return accepted
                    },
                    rejectAction: { reason in
                        acceptingCard = false
                        let rejected = await rejectAction(offer, reason)
                        if rejected { advance(offer) }
                        return rejected
                    },
                    onChanged: onChanged,
                    skipAction: {
                        advance(offer)
                        skipAction(offer)
                    }
                )
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { reviewingOffer = nil }.disabled(isSaving)
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: reviewedOfferIds.count)
    }

    @ViewBuilder private var deckBody: some View {
        if activeOffer == nil {
            ContentUnavailableView(
                reviewedOfferIds.isEmpty ? "No Offers To Review" : "You're all caught up!",
                systemImage: reviewedOfferIds.isEmpty ? "tray" : "checkmark.seal.fill",
                description: Text("New offers will appear here. Accepted work is in Current, and your offer history is in Previous.")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .technicianPanel()
        } else {
            GeometryReader { geometry in
                ZStack(alignment: .top) {
                    ForEach(Array(remainingOffers.prefix(3).enumerated()), id: \.element.id) { index, offer in
                        TechnicianOfferSwipeCard(
                            offer: offer,
                            dataService: dataService,
                            availableHeight: max(0, geometry.size.height - 24)
                        )
                        .overlay(alignment: dragOffset.width >= 0 ? .topLeading : .topTrailing) {
                            if index == 0 && abs(dragOffset.width) > 24 {
                                Text(dragOffset.width > 0 ? "LET'S GO" : (offer.offerType == .directUser ? "PASS" : "LATER"))
                                    .font(.title2.weight(.heavy))
                                    .foregroundStyle(dragOffset.width > 0 ? Color.poolGreen : Color.poolRed)
                                    .padding(12)
                                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                                    .padding(18)
                                    .opacity(min(abs(dragOffset.width) / 100, 1))
                                    .allowsHitTesting(false)
                            }
                        }
                        .offset(x: index == 0 ? dragOffset.width : 0, y: CGFloat(index) * 12 + (index == 0 ? dragOffset.height : 0))
                        .scaleEffect(index == 0 ? 1 : 1 - CGFloat(index) * 0.045)
                        .rotationEffect(.degrees(index == 0 && !reduceMotion ? Double(dragOffset.width / 24) : 0))
                        .zIndex(Double(3 - index))
                        .swipeCardGesture(index == 0 && !isBusy, gesture: dragGesture(for: offer))
                        .allowsHitTesting(index == 0 && !isBusy)
                        .accessibilityHidden(index != 0)
                        .accessibilityAction(named: "Review offer") { openDetails(offer) }
                        .accessibilityAction(named: offer.offerType == .directUser ? "Reject offer" : "Skip offer") { handleLeftAction(offer) }
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .scale(scale: 0.95).combined(with: .opacity),
                            removal: .offset(x: acceptingCard ? 500 : -500, y: 30).combined(with: .opacity)
                        ))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82), value: remainingOffers.map(\.id))
        }
    }

    private func actionBar(for offer: WorkOffer) -> some View {
        HStack(spacing: 14) {
            WorkOfferActionButton(
                title: offer.offerType == .directUser ? "Reject" : "Skip for now",
                systemImage: "xmark",
                tint: offer.offerType == .directUser ? .poolRed : .primary,
                filled: offer.offerType == .directUser,
                role: offer.offerType == .directUser ? .destructive : nil
            ) { handleLeftAction(offer) }

            WorkOfferActionButton(title: "Review", systemImage: "doc.text.magnifyingglass", tint: .poolBlue, filled: false) {
                openDetails(offer)
            }
            WorkOfferActionButton(title: "Accept", systemImage: "checkmark", tint: .poolGreen) {
                openDetails(offer)
            }
            .accessibilityHint("Opens the full offer to confirm the scope and pay before accepting.")
        }
        .disabled(isBusy)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(WorkspaceCardBackground(light: Color.workOfferCardSurface))
    }

    private var rejectDialogBinding: Binding<Bool> {
        Binding(get: { pendingRejectOffer != nil }, set: { if !$0 { pendingRejectOffer = nil; resetDrag() } })
    }

    private func dragGesture(for offer: WorkOffer) -> some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { value in
                guard !isBusy else { return }
                if abs(value.translation.width) > abs(value.translation.height) * 1.2 {
                    dragOffset = CGSize(width: value.translation.width, height: 0)
                } else if value.translation.height < 0 && abs(value.translation.height) > abs(value.translation.width) * 1.2 {
                    dragOffset = CGSize(width: 0, height: max(-60, value.translation.height * 0.25))
                } else {
                    dragOffset = .zero
                }
            }
            .onEnded { value in
                guard !isBusy else { resetDrag(); return }
                switch WorkOfferReviewSwipeAction.resolve(horizontal: value.translation.width, vertical: value.translation.height) {
                case .review: openDetails(offer)
                case .pass: handleLeftAction(offer)
                case .none: resetDrag()
                }
            }
    }

    private func openDetails(_ offer: WorkOffer) {
        guard !isBusy else { return }
        acceptingCard = false
        resetDrag()
        reviewingOffer = offer
    }

    private func handleLeftAction(_ offer: WorkOffer) {
        guard !isBusy else { return }
        acceptingCard = false
        resetDrag()
        if offer.offerType == .directUser { pendingRejectOffer = offer }
        else { advance(offer); skipAction(offer) }
    }

    private func resetDrag() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.76)) { dragOffset = .zero }
    }

    private func advance(_ offer: WorkOffer) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82)) {
            dragOffset = .zero
            _ = reviewedOfferIds.insert(offer.id)
        }
    }
}

private struct TechnicianOfferSwipeCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let offer: WorkOffer
    let dataService: any ProductionDataServiceProtocol
    let availableHeight: CGFloat
    @State private var personalPayCents: Int?
    @State private var routeSummary: WorkOfferRouteSummary?
    @State private var needsPayReview = false
    @State private var payError = false

    private var paySummary: String {
        if payError { return "Unavailable" }
        if needsPayReview { return "Needs review" }
        return personalPayCents.map(TechnicianWorkMoneyFormatter.money) ?? "Calculating…"
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geometry in
                WorkOfferAreaMap(
                    offer: offer, dataService: dataService,
                    height: max(0, geometry.size.height), showsPanel: false
                )
            }
            .frame(minHeight: 60)
            .clipped()

            summary(compact: availableHeight < 400 || dynamicTypeSize.isAccessibilitySize)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: availableHeight, alignment: .top)
        .workOfferSurface(tint: cardTint)
        .shadow(color: .black.opacity(0.1), radius: 12, x: 0, y: 8)
        .accessibilityHint("Swipe up to view the full offer, or choose Review below.")
        .task(id: "\(offer.id):\(offer.revision ?? 1)") { await loadPersonalPay() }
    }

    private func summary(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 16) {
            WorkOfferCardHeading(offer: offer, compact: compact)

            HStack(alignment: .top, spacing: 12) {
                WorkOfferSummaryFact(title: "Your estimated pay", value: paySummary, systemImage: "dollarsign.circle")
                if !offer.isRouteOffer {
                    WorkOfferSummaryFact(title: "Estimated time", value: "\(offer.estimatedMinutes) min", systemImage: "clock")
                }
            }

            if offer.isRouteOffer {
                WorkOfferRouteSummaryView(offer: offer, summary: routeSummary ?? offer.routeSummary, compact: compact)
            }

            if !compact {
                HStack {
                    Text("From \(offer.createdByUserName.isEmpty ? "Company office" : offer.createdByUserName)")
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(TechnicianWorkDateFormatter.shortDateTime(offer.sentDate))
                        .lineLimit(1)
                }
                .font(.caption2)
                .foregroundStyle(.secondary)

                Label(offer.technicianTimelineSummary, systemImage: "flag.checkered")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if payError {
                Button("Retry pay estimate") { Task { await loadPersonalPay() } }
                    .font(.caption)
            }
        }
        .padding(compact ? 8 : 16)
    }

    @MainActor private func loadPersonalPay() async {
        personalPayCents = nil
        needsPayReview = false
        payError = false
        do {
            let quote = try await FunctionsManager.shared.manageWork(companyId: offer.companyId, offerId: offer.id, action: "preview")
            guard !Task.isCancelled else { return }
            routeSummary = WorkOfferRouteSummary.decode(quote["routeSummary"])
            personalPayCents = (quote["totalCents"] as? NSNumber)?.intValue
            needsPayReview = quote["needsReview"] as? Bool ?? false
            payError = personalPayCents == nil
        } catch {
            guard !Task.isCancelled else { return }
            payError = true
        }
    }

    private var cardTint: Color { offer.offerType == .internalBoard ? .poolGreen : .poolBlue }
}

struct WorkOfferAttribution: View {
    let offer: WorkOffer

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("From \(offer.createdByUserName.isEmpty ? "Company office" : offer.createdByUserName)", systemImage: "person.crop.circle")
                .font(.subheadline.weight(.semibold))
            Label(TechnicianWorkDateFormatter.shortDateTime(offer.sentDate), systemImage: "paperplane")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TechnicianOfferFactPill: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Text(value)
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
        .padding(12)
        .background(Color.workOfferInsetSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }
}

private struct TechnicianSwipeDetailRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Spacer()

            Text(value.isEmpty ? "-" : value)
                .font(.caption.weight(.bold))
                .multilineTextAlignment(.trailing)
        }
    }
}

// MARK: - Detail

struct TechnicianWorkOfferDetailView: View {

    let offer: WorkOffer
    let companyUser: CompanyUser
    let dataService: any ProductionDataServiceProtocol

    let canReject: Bool
    let canAccept: Bool

    let acceptAction: ([String]) async -> WorkOfferStatus?
    let rejectAction: (String) async -> Bool
    var onChanged: () -> Void = {}
    var skipAction: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var quoteScope: WorkOfferScope?
    @State private var quotedRouteSummary: WorkOfferRouteSummary?
    @State private var quotedBase: Int?
    @State private var quotedBonus = 0
    @State private var quotedLines: [WorkOfferPayEstimateLine] = []
    @State private var hourlySource = ""
    @State private var quotedTotal: Int?
    @State private var quoteNeedsReview = false
    @State private var quoteError = ""
    @State private var isAccepting = false
    @State private var isRejecting = false
    @State private var isLoadingQuote = false
    @State private var quoteRequestId = UUID()
    @State private var hasLoadedQuote = false
    @State private var selectedStopIds = Set<String>()
    @State private var showRejectDialog: Bool = false
    @State private var rejectionReason: String = ""
    @State private var acceptedStatus: WorkOfferStatus?
    @State private var canEditOffer = false
    @State private var termsLocked = true
    @State private var showEditSheet = false
    @State private var showScheduleSheet = false
    @State private var showReturnDialog = false
    @State private var returnReason = ""
    @State private var showReturnError = false

    private var currentStatus: WorkOfferStatus { acceptedStatus ?? offer.technicianStatus(for: companyUser.userId) }
    private var canSchedule: Bool {
        currentStatus == .accepted && offer.serviceStopId.isEmpty &&
        offer.routeId?.isEmpty != false && offer.allowsTechnicianSelfScheduling == true
    }
    private var canReturn: Bool { [.accepted, .scheduled].contains(currentStatus) }
    private var schedulingOffer: WorkOffer {
        var value = offer
        value.status = currentStatus
        value.acceptedByUserId = companyUser.userId
        value.acceptedByUserName = companyUser.userName
        return value
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                offerHero
                statusSection
                scopeSection
                paySection
                scheduleSection
                jobSection
                notesSection
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if canAccept || canReject || canSchedule || canReturn { actionSection }
        }
        .task {
            await loadQuote()
            if let details = try? await FunctionsManager.shared.manageWork(companyId: offer.companyId, offerId: offer.id, action: "details"),
               let management = details["management"] as? [String: Any] {
                canEditOffer = management["canEdit"] as? Bool ?? false
                termsLocked = management["termsLocked"] as? Bool ?? true
            }
        }
        .navigationTitle("Work Offer")
        .navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled(isAccepting || isRejecting)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if canEditOffer {
                    Button("Edit", systemImage: "pencil") { showEditSheet = true }
                        .disabled(isAccepting || isRejecting)
                }
            }
        }
        .sheet(isPresented: $showEditSheet) {
            EditWorkOfferView(offer: offer, termsLocked: termsLocked, dataService: dataService) {
                onChanged()
                dismiss()
            }
        }
        .sheet(isPresented: $showScheduleSheet) {
            NavigationStack {
                TechnicianSelfScheduleWorkOfferView(
                    companyId: offer.companyId, companyUser: companyUser,
                    offer: schedulingOffer, dataService: dataService,
                    onScheduled: { onChanged(); dismiss() }
                )
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Schedule later") { showScheduleSheet = false }
                    }
                }
            }
        }
        .alert("Return accepted work?", isPresented: $showReturnDialog) {
            TextField("Reason (required)", text: $returnReason)
            Button("Return work", role: .destructive) { Task { await returnWork() } }
                .disabled(returnReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Keep work", role: .cancel) { }
        } message: {
            Text("Unstarted work will return to the office for reassignment. Your acceptance and reason are saved. Started work requires management review.")
        }
        .alert("Could not return work", isPresented: $showReturnError) {
            Button("OK", role: .cancel) { }
        } message: { Text(quoteError) }
        .alert("Reject Work", isPresented: $showRejectDialog) {
            TextField("Reason (optional)", text: $rejectionReason)
            Button("Reject", role: .destructive) {
                Task {
                    isRejecting = true
                    let rejected = await rejectAction(rejectionReason)
                    isRejecting = false
                    if rejected { dismiss() }
                    else { quoteError = "Could not reject this offer. Please try again." }
                }
            }
            Button("Keep Offer", role: .cancel) { }
        } message: {
            Text("This will move the offer to Previous.")
        }
    }

    private var offerHero: some View {
        VStack(spacing: 0) {
            WorkOfferAreaMap(offer: offer, dataService: dataService, height: 220, showsPanel: false)
            VStack(alignment: .leading, spacing: 16) {
                WorkOfferCardHeading(offer: offer)
                HStack(alignment: .top, spacing: 12) {
                    WorkOfferSummaryFact(
                        title: "Your estimated pay",
                        value: quotedTotal.map(TechnicianWorkMoneyFormatter.money) ?? (canAccept ? "Calculating…" : "See pay details"),
                        systemImage: "dollarsign.circle"
                    )
                    if !offer.isRouteOffer {
                        WorkOfferSummaryFact(title: "Estimated time", value: "\(offer.estimatedMinutes) min", systemImage: "clock")
                    }
                }
                if offer.isRouteOffer {
                    WorkOfferRouteSummaryView(offer: offer, summary: quotedRouteSummary ?? offer.routeSummary)
                    if isLoadingQuote { Text("Updating route totals…").font(.caption).foregroundStyle(.secondary) }
                }
                Label(offer.technicianTimelineSummary, systemImage: "flag.checkered")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                WorkOfferAttribution(offer: offer)
            }
            .padding(16)
        }
        .workOfferSurface(tint: offer.offerType == .internalBoard ? .poolGreen : .poolBlue)
    }

    private var personalClaimStatus: String { currentStatus.title }

    private var statusSection: some View {
        TechnicianWorkPanel(title: "Offer", systemImage: "person.crop.circle") {
            HStack {
                Label(offer.offerType.title, systemImage: offer.offerType.systemImage)

                Spacer()

                Text(personalClaimStatus)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(.thinMaterial, in: Capsule())
            }

            if offer.isPreviousWork(for: companyUser.userId) {
                TechnicianWorkDetailRow(title: "Last activity", value: TechnicianWorkDateFormatter.shortDateTime(offer.workOfferHistoryDate))
            }
            ForEach((offer.claims ?? []).filter { $0.workerId == companyUser.userId && $0.withdrawnAt != nil }) { claim in
                TechnicianWorkDetailRow(title: "Return reason", value: claim.withdrawalReason ?? "")
            }
        }
    }

    @MainActor private func returnWork() async {
        guard !isAccepting, !isRejecting else { return }
        isRejecting = true
        defer { isRejecting = false }
        do {
            var extra: [String: Any] = ["reason": returnReason]
            if let claim = offer.claims?.last(where: { $0.workerId == companyUser.userId && ["Accepted", "Scheduled"].contains($0.status) }) {
                extra["claimId"] = claim.id
            }
            _ = try await FunctionsManager.shared.manageWork(companyId: offer.companyId, offerId: offer.id, action: "withdraw", extra: extra)
            onChanged()
            dismiss()
        } catch {
            quoteError = "Could not return work. \(error.userFacingMessage)"
            showReturnError = true
        }
    }

    private var jobSection: some View {
        TechnicianWorkPanel(title: "Job details", systemImage: "briefcase") {
            TechnicianWorkDetailRow(title: "Title", value: offer.title)
            TechnicianWorkDetailRow(title: "Job", value: "\(offer.jobInternalId) • \(offer.jobName)")
            TechnicianWorkDetailRow(title: "Customer", value: offer.customerName)

            if !offer.serviceLocationName.isEmpty {
                TechnicianWorkDetailRow(title: "Location", value: offer.serviceLocationName)
            }

            if let address = offer.address {
                TechnicianWorkDetailRow(title: "Address", value: address.streetAddress)
            }
        }
    }

    private var scopeSection: some View {
        TechnicianWorkPanel(title: "The work", systemImage: "checklist") {
            Text(offer.workPurpose == "diagnostic" ? "Diagnostic / estimate visit" : "Perform planned work").font(.headline)
            if !offer.isRouteOffer { TechnicianWorkDetailRow(title: "Estimated Time", value: "\(offer.estimatedMinutes) min") }
            if let scope = quoteScope ?? offer.scopeSnapshot {
                scopeRows("Services", items: scope.services)
                scopeRows("Tasks", items: scope.tasks)
                scopeRows("Products", items: scope.products)
                ForEach(scope.stops) { stop in
                    if offer.routeSplitAllowed == true && canAccept {
                        Toggle(stop.name, isOn: Binding(get: { selectedStopIds.contains(stop.id) }, set: { value in
                            if value { selectedStopIds.insert(stop.id) } else { selectedStopIds.remove(stop.id) }
                            Task { await loadQuote(keepSelection: true) }
                        }))
                        .disabled(isLoadingQuote || isAccepting || isRejecting)
                    } else { Text(stop.name) }
                }
            } else {
                Text(isLoadingQuote ? "Loading detailed scope…" : "Detailed scope is unavailable. Refresh the offer to try again.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
    @ViewBuilder private func scopeRows(_ title: String, items: [WorkOfferScopeItem]) -> some View {
        if !items.isEmpty { Text(title).font(.subheadline.bold()) }
        ForEach(items) { item in
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                if let description = item.description, !description.isEmpty { Text(description).font(.caption) }
                if let quantity = item.quantity { Text("Quantity: \(quantity.formatted())").font(.caption) }
                if let equipment = item.equipmentName, !equipment.isEmpty { Text(equipment).font(.caption) }
                if let status = item.status { Text(status).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
    @MainActor private func loadQuote(keepSelection: Bool = false) async {
        let requestId = UUID()
        quoteRequestId = requestId
        isLoadingQuote = true
        defer { if quoteRequestId == requestId { isLoadingQuote = false } }

        if !canAccept {
            let terms = offer.claims?.first { $0.workerId == companyUser.userId }?.agreement ?? offer.acceptedTerms
            quotedBase = terms?.baseCents
            quotedTotal = terms?.totalCents
        }
        do {
            let preserveSelection = keepSelection && hasLoadedQuote
            let extra: [String: Any] = preserveSelection ? ["stopIds": Array(selectedStopIds)] : [:]
            let result = try await FunctionsManager.shared.manageWork(
                companyId: offer.companyId, offerId: offer.id,
                action: canAccept ? "preview" : "details", extra: extra
            )
            guard quoteRequestId == requestId else { return }
            let scope = try (result["scope"] as? [String: Any]).map {
                try JSONDecoder().decode(WorkOfferScope.self, from: JSONSerialization.data(withJSONObject: $0))
            }
            let pay = canAccept ? result : (result["pay"] as? [String: Any] ?? [:])
            let lines = try (pay["lines"] as? [[String: Any]]).map {
                try JSONDecoder().decode([WorkOfferPayEstimateLine].self, from: JSONSerialization.data(withJSONObject: $0))
            } ?? []
            quotedRouteSummary = WorkOfferRouteSummary.decode(result["routeSummary"])
            quoteScope = scope
            quotedBase = (pay["baseCents"] as? NSNumber)?.intValue ?? (canAccept ? nil : quotedBase)
            quotedTotal = (pay["totalCents"] as? NSNumber)?.intValue ?? (canAccept ? nil : quotedTotal)
            quotedBonus = (pay["incentiveCents"] as? NSNumber)?.intValue ?? 0
            quotedLines = lines
            quoteNeedsReview = pay["needsReview"] as? Bool ?? false
            hourlySource = pay["hourlyPaySource"] as? String ?? ""
            if !preserveSelection {
                selectedStopIds = Set(offer.remainingStopIds ?? scope?.stops.map(\.id) ?? [])
            }
            hasLoadedQuote = true
            quoteError = result["scopeChanged"] as? Bool == true
                ? "The job plan has changed. Confirm any additional work with management." : ""
        } catch {
            guard quoteRequestId == requestId else { return }
            quoteError = "Could not load offer details. \(error.userFacingMessage)"
        }
    }

    private func payLineDescription(_ line: WorkOfferPayEstimateLine) -> String {
        let rate = line.rateType == .percentage ? (Double(line.rateAmountCents) / 100).formatted() + "%" : TechnicianWorkMoneyFormatter.money(line.rateAmountCents)
        let suffix = line.rateType == .hourly ? "/hr" : ""
        let quantity = line.quantity.formatted() + " " + line.quantityUnit.rawValue
        let total = TechnicianWorkMoneyFormatter.money(line.totalAmountCents)
        return "\(rate)\(suffix) · \(quantity) · \(total)"
    }

    private var paySection: some View {
        TechnicianWorkPanel(title: "Your pay", systemImage: "dollarsign.circle") {
            TechnicianWorkDetailRow(title: "Pay Source", value: offer.paySource.title)

            if offer.offeredAmountCents > 0 {
                TechnicianWorkDetailRow(title: "Offered Amount", value: TechnicianWorkMoneyFormatter.money(offer.offeredAmountCents))
            }

            if let quotedTotal { TechnicianWorkDetailRow(title: "Your Pay", value: TechnicianWorkMoneyFormatter.money(quotedTotal)) }
            if let quotedBase { TechnicianWorkDetailRow(title: "Base", value: TechnicianWorkMoneyFormatter.money(quotedBase)) }
            if quotedBonus > 0 { TechnicianWorkDetailRow(title: "Incentive", value: TechnicianWorkMoneyFormatter.money(quotedBonus)) }
            if !hourlySource.isEmpty { TechnicianWorkDetailRow(title: "Hourly Time Source", value: hourlySource) }
            ForEach(quotedLines) { line in
                VStack(alignment: .leading,spacing:4) {
                    Text(line.title).font(.subheadline)
                    Text(payLineDescription(line)).font(.caption).foregroundStyle(.secondary)
                }
            }
            if isLoadingQuote {
                ProgressView("Updating pay…").font(.caption)
            }
            if quoteNeedsReview {
                Label("Management needs to review this pay before you can accept.", systemImage: "exclamationmark.circle")
                    .font(.caption).foregroundStyle(.orange)
            }
            if !quoteError.isEmpty {
                Text(quoteError).font(.caption).foregroundStyle(.red)
                Button("Refresh offer") { Task { await loadQuote(keepSelection: true) } }
                    .disabled(isLoadingQuote || isAccepting || isRejecting)
            }
            Text("Accepted rates are preserved. Fixed pay and incentives are earned once the agreed scope is complete. Hourly totals depend on recorded time.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var scheduleSection: some View {
        TechnicianWorkPanel(title: "Timeline", systemImage: "calendar") {
            if let proposedStartDate = offer.proposedStartDate {
                TechnicianWorkDetailRow(
                    title: "Available From",
                    value: TechnicianWorkDateFormatter.shortDateTime(proposedStartDate)
                )
            } else {
                TechnicianWorkDetailRow(title: "Available From", value: "-")
            }

            if let deadline = offer.workOfferDeadlineAt {
                TechnicianWorkDetailRow(
                    title: "Complete By",
                    value: TechnicianWorkDateFormatter.shortDateTime(deadline)
                )
            } else {
                TechnicianWorkDetailRow(title: "Complete By", value: "No deadline set")
            }

            if !offer.workOfferTimelineNotes.isEmpty {
                TechnicianWorkDetailRow(title: "Timeline Notes", value: offer.workOfferTimelineNotes)
            }

            if !offer.serviceStopId.isEmpty {
                TechnicianWorkDetailRow(
                    title: "Service Stop",
                    value: offer.serviceStopInternalId.isEmpty ? offer.serviceStopId : offer.serviceStopInternalId
                )
            } else if currentStatus == .accepted {
                if offer.allowsTechnicianSelfScheduling == true {
                    Button("Schedule work now") { showScheduleSheet = true }
                        .font(.caption.weight(.semibold))
                } else {
                    Text("Accepted. Waiting for admin to schedule the service stop.")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            } else {
                Text("This offer is not linked to a scheduled service stop yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
    
    @ViewBuilder
    private var notesSection: some View {
        if !offer.description.isEmpty ||
            !offer.adminNotes.isEmpty ||
            !offer.workerNotes.isEmpty ||
            !offer.rejectionReason.isEmpty {
            TechnicianWorkPanel(title: "Notes", systemImage: "text.alignleft") {
                if !offer.description.isEmpty {
                    TechnicianWorkNoteBlock(title: "Description", value: offer.description)
                }

                if !offer.adminNotes.isEmpty {
                    TechnicianWorkNoteBlock(title: "Admin Notes", value: offer.adminNotes)
                }

                if !offer.workerNotes.isEmpty {
                    TechnicianWorkNoteBlock(title: "Worker Notes", value: offer.workerNotes)
                }

                if !offer.rejectionReason.isEmpty {
                    TechnicianWorkNoteBlock(title: "Rejection / cancellation reason", value: offer.rejectionReason)
                }
            }
        }
    }

    private var actionSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 14) {
                if canReturn {
                    WorkOfferActionButton(title: "Return work", systemImage: "arrow.uturn.backward", tint: .poolRed, role: .destructive, isLoading: isRejecting) {
                        showReturnDialog = true
                    }
                    .disabled(isAccepting || isRejecting)
                } else if canReject && acceptedStatus == nil {
                    WorkOfferActionButton(title: "Reject", systemImage: "xmark", tint: .poolRed, role: .destructive, isLoading: isRejecting) {
                        showRejectDialog = true
                    }
                    .disabled(isAccepting || isRejecting)
                } else if canAccept && acceptedStatus == nil {
                    WorkOfferActionButton(title: "Skip for now", systemImage: "xmark", tint: .primary, filled: false) {
                        skipAction?()
                        dismiss()
                    }
                    .disabled(isAccepting || isRejecting)
                }
                if canSchedule {
                    WorkOfferActionButton(title: "Schedule work", systemImage: "calendar.badge.plus", tint: .poolBlue) {
                        showScheduleSheet = true
                    }
                    .disabled(isAccepting || isRejecting)
                } else if canAccept && acceptedStatus == nil {
                    WorkOfferActionButton(title: "Accept", systemImage: "checkmark", tint: .poolGreen, isLoading: isAccepting) {
                        Task {
                            isAccepting = true
                            let accepted = await acceptAction(Array(selectedStopIds))
                            isAccepting = false
                            if let accepted {
                                acceptedStatus = accepted
                                if canSchedule { showScheduleSheet = true }
                                else { dismiss() }
                            } else { quoteError = "Could not accept this work. Refresh the offer and review any changes." }
                        }
                    }
                    .disabled(isAccepting || isRejecting || isLoadingQuote || quoteNeedsReview || quotedTotal == nil || !quoteError.isEmpty || (!(quoteScope?.stops.isEmpty ?? true) && selectedStopIds.isEmpty))
                }
            }
            Text(canReturn ? "Return unstarted work to the office if you can no longer complete it." : "Review the scope and pay before accepting.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(WorkspaceCardBackground(light: Color.workOfferCardSurface))
    }

}

// MARK: - Rows

enum TechnicianWorkOfferRowStyle {
    case directOffer
    case boardPost
    case accepted
    case rejected
    case previous
}

struct TechnicianWorkOfferRow: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    private var ownClaim: WorkOfferClaim? { offer.claims?.first { $0.workerId == masterDataManager.user?.id } }
    var offer: WorkOffer
    var rowStyle: TechnicianWorkOfferRowStyle

    private var displayedStopIds: [String] {
        if let claim = ownClaim, !claim.stopIds.isEmpty { return claim.stopIds }
        return offer.remainingStopIds ?? offer.routeServiceStopIds ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: iconName)
                    .font(.body.weight(.semibold))
                    .frame(width: 34, height: 34)
                    .background(.thinMaterial, in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(offer.title)
                        .font(.subheadline.weight(.semibold))

                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                Text(offer.technicianStatus(for: masterDataManager.user?.id ?? "").title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(.thinMaterial, in: Capsule())
            }

            HStack(spacing: 10) {
                if !displayedStopIds.isEmpty {
                    Label("\(displayedStopIds.count) stop\(displayedStopIds.count == 1 ? "" : "s")", systemImage: "mappin.and.ellipse")
                } else {
                    Label("\(offer.jobTaskIds.count) task(s)", systemImage: "checklist")
                }
                if !offer.isRouteOffer { Label("\(offer.estimatedMinutes) min", systemImage: "clock") }

                if let total = ownClaim?.agreement.totalCents {
                    Label(TechnicianWorkMoneyFormatter.money(total), systemImage: "dollarsign.circle")
                } else if offer.offeredAmountCents > 0 {
                    Label(TechnicianWorkMoneyFormatter.money(offer.offeredAmountCents), systemImage: "dollarsign.circle")
                }
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
            if offer.isRouteOffer {
                WorkOfferRouteSummaryView(offer: offer, summary: Set(offer.routeSummary?.stopIds ?? []) == Set(displayedStopIds) ? offer.routeSummary : nil, compact: true)
            }

            Label(offer.technicianTimelineSummary, systemImage: "flag.checkered")
                .font(.caption2)
                .foregroundStyle(offer.workOfferDeadlineAt == nil ? .tertiary : .secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            if rowStyle == .previous {
                Text(offer.workOfferHistoryDate, format: .dateTime.month(.abbreviated).day().year())
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var iconName: String {
        switch rowStyle {
        case .directOffer:
            return "paperplane"
        case .boardPost:
            return "list.bullet.clipboard"
        case .accepted:
            return "checkmark.circle"
        case .rejected:
            return "xmark.circle"
        case .previous:
            return "clock.arrow.circlepath"
        }
    }

    private var subtitle: String {
        if let routeName = offer.routeName {
            return routeName.isEmpty ? "Route coverage" : "Route coverage · \(routeName)"
        }
        switch offer.offerType {
        case .directUser:
            return "Direct offer • \(offer.customerName)"
        case .internalBoard:
            return "Board post • \(offer.workOfferBoardDisplayName)"
        case .externalCompany:
            return offer.externalCompanyName.isEmpty ? "External company offer" : offer.externalCompanyName
        }
    }
}

struct TechnicianWorkSummaryChip: View {
    var title: String
    var value: String
    var systemImage: String

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.headline)

            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct TechnicianWorkDetailRow: View {
    var title: String
    var value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .foregroundStyle(.secondary)

            Spacer()

            Text(value.isEmpty ? "-" : value)
                .fontWeight(.semibold)
                .multilineTextAlignment(.trailing)
        }
    }
}
struct TechnicianScheduledServiceStopRow: View {
    var serviceStop: ServiceStop

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(serviceStop.internalId)
                    .font(.subheadline.weight(.semibold))

                Spacer()

                Text(serviceStop.operationStatus.rawValue)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Text(serviceStop.type.isEmpty ? "Service Stop" : serviceStop.type)
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Label(TechnicianWorkDateFormatter.shortDateTime(serviceStop.serviceDate), systemImage: "calendar")
                Spacer()
                Label("\(serviceStop.duration) min", systemImage: "clock")
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}
struct TechnicianWorkNoteBlock: View {
    var title: String
    var value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Text(value)
        }
    }
}

// MARK: - Company Offered Work

private enum CompanyOfferedWorkStatusFilter: String, CaseIterable, Identifiable {
    case outstanding = "Outstanding"
    case open = "Open"
    case ready = "Ready"
    case accepted = "Accepted"
    case scheduled = "Scheduled"
    case final = "Previous"
    case all = "All"

    var id: String { rawValue }

    func includes(_ offer: WorkOffer) -> Bool {
        switch self {
        case .outstanding:
            return !offer.status.isFinal
        case .open:
            return offer.status.isOpen
        case .ready:
            return offer.isReadyToSchedule
        case .accepted:
            return offer.status == .accepted
        case .scheduled:
            return offer.status == .scheduled ||
            offer.status == .inProgress ||
            offer.status == .completed ||
            !offer.serviceStopId.isEmpty
        case .final:
            return offer.status.isFinal
        case .all:
            return true
        }
    }
}

private enum CompanyOfferedWorkTypeFilter: String, CaseIterable, Identifiable {
    case all = "All Types"
    case direct = "Direct"
    case board = "Board"
    case external = "External"

    var id: String { rawValue }

    func includes(_ offer: WorkOffer) -> Bool {
        switch self {
        case .all:
            return true
        case .direct:
            return offer.offerType == .directUser
        case .board:
            return offer.offerType == .internalBoard
        case .external:
            return offer.offerType == .externalCompany
        }
    }
}

private enum CompanyOfferedWorkSchedulingFilter: String, CaseIterable, Identifiable {
    case all = "All Scheduling"
    case selfSchedule = "Tech Can Schedule"
    case adminSchedule = "Admin Schedules"
    case scheduled = "Scheduled"
    case unscheduled = "Unscheduled"

    var id: String { rawValue }

    func includes(_ offer: WorkOffer) -> Bool {
        switch self {
        case .all:
            return true
        case .selfSchedule:
            return offer.allowsTechnicianSelfScheduling == true
        case .adminSchedule:
            return offer.allowsTechnicianSelfScheduling != true && offer.serviceStopId.isEmpty
        case .scheduled:
            return offer.status == .scheduled ||
            offer.status == .inProgress ||
            offer.status == .completed ||
            !offer.serviceStopId.isEmpty
        case .unscheduled:
            return offer.serviceStopId.isEmpty
        }
    }
}

fileprivate struct CompanyOfferedWorkSummary {
    var total: Int
    var open: Int
    var ready: Int
    var accepted: Int
    var scheduled: Int
    var estimatedPayCents: Int
}

@MainActor
final class CompanyOfferedWorkViewModel: ObservableObject {
    @Published private(set) var offers: [WorkOffer] = []
    @Published var isLoading: Bool = false
    @Published var showAlert: Bool = false
    @Published var alertMessage: String = ""

    let dataService: any ProductionDataServiceProtocol

    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
    }

    fileprivate var summary: CompanyOfferedWorkSummary {
        CompanyOfferedWorkSummary(
            total: offers.count,
            open: offers.filter { $0.status.isOpen }.count,
            ready: offers.acceptedReadyToScheduleCount,
            accepted: offers.filter { $0.status == .accepted }.count,
            scheduled: offers.scheduledOfferCount,
            estimatedPayCents: offers.reduce(0) { $0 + $1.companyEstimatedPayCents }
        )
    }

    func load(companyId: String) async {
        isLoading = true
        defer { isLoading = false }

        do {
            offers = try await dataService.fetchAllWorkOffers(companyId: companyId)
                .sorted { $0.createdAt > $1.createdAt }
        } catch {
            offers = []
            alertMessage = "Could not load offered work. \(error.userFacingMessage)"
            showAlert = true
        }
    }
}

struct CompanyOfferedWorkView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var viewModel: CompanyOfferedWorkViewModel

    @State private var statusFilter: CompanyOfferedWorkStatusFilter = .outstanding
    @State private var typeFilter: CompanyOfferedWorkTypeFilter = .all
    @State private var schedulingFilter: CompanyOfferedWorkSchedulingFilter = .all
    @State private var workerFilter: String = "All"
    @State private var searchText: String = ""
    @State private var showSearch = false
    @State private var showFilters = false
    @State private var exactStatus = ""
    @State private var canCreateOffer = false
    @State private var showCreateOffer = false

    init(dataService: any ProductionDataServiceProtocol) {
        _viewModel = StateObject(wrappedValue: CompanyOfferedWorkViewModel(dataService: dataService))
    }

    private var workerOptions: [String] {
        let workers = viewModel.offers
            .map(\.companyOfferTargetName)
            .filter { !$0.isEmpty }
            .uniqueSorted()

        return ["All"] + workers
    }

    private var filteredOffers: [WorkOffer] {
        let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return viewModel.offers
            .filter { statusFilter.includes($0) }
            .filter { exactStatus.isEmpty || $0.status.rawValue == exactStatus }
            .filter { typeFilter.includes($0) }
            .filter { schedulingFilter.includes($0) }
            .filter {
                workerFilter == "All" ||
                $0.companyOfferTargetName == workerFilter
            }
            .filter {
                term.isEmpty ||
                $0.companyOfferSearchText.localizedCaseInsensitiveContains(term)
            }
            .sorted {
                if statusFilter == .final { return $0.workOfferHistoryDate > $1.workOfferHistoryDate }
                if statusFilter != .ready {
                    let leftReady = $0.isReadyToSchedule
                    let rightReady = $1.isReadyToSchedule
                    if leftReady != rightReady { return leftReady }
                }

                if $0.workOfferDeadlineAt != nil || $1.workOfferDeadlineAt != nil {
                    guard let leftDeadline = $0.workOfferDeadlineAt else { return false }
                    guard let rightDeadline = $1.workOfferDeadlineAt else { return true }
                    if leftDeadline != rightDeadline { return leftDeadline < rightDeadline }
                }

                return $0.createdAt > $1.createdAt
            }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 14) {
                summarySection
                offersSection
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Work Offers")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .top, spacing: 0) {
            if showSearch {
                ListActionSearchField(prompt: "Search work offers", text: $searchText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.listColor)
            }
        }
        .listActionDock {
            Button { showFilters = true } label: {
                ListActionIcon(.filter, isSelected: showFilters || hasOfferFilters, title: "Filter Work Offers")
            }

            if canCreateOffer {
                Menu {
                    Button("Job work offer", systemImage: "briefcase") { showCreateOffer = true }
                    NavigationLink(value: Route.companyRouteOverView(dataService: viewModel.dataService)) {
                        Label("Route coverage", systemImage: "map")
                    }
                } label: {
                    ListActionIcon(.add, title: "Create Work Offer")
                }
            }

            Button { showSearch.toggle() } label: {
                ListActionIcon(.search, isSelected: showSearch || !searchText.isEmpty, title: "Search Work Offers")
            }
        }
        .onChange(of: exactStatus) { value in
            if !value.isEmpty { statusFilter = .all }
        }
        .sheet(isPresented: $showFilters) { filterSheet }
        .sheet(isPresented: $showCreateOffer) {
            if let company = masterDataManager.currentCompany {
                CreateCompanyWorkOfferView(
                    companyId: company.id, currentUserId: currentUserId, currentUserName: currentUserName,
                    dataService: viewModel.dataService,
                    onCreated: {
                        showCreateOffer = false
                        statusFilter = .outstanding
                        exactStatus = ""
                        Task { await viewModel.load(companyId: company.id) }
                    }
                )
            }
        }
        .task(id: masterDataManager.currentCompany?.id) {
            canCreateOffer = false
            if let company = masterDataManager.currentCompany {
                await viewModel.load(companyId: company.id)
                if let capabilities = try? await FunctionsManager.shared.technicianWorkflow("manageTechnicianWork", payload: ["companyId": company.id, "action": "capabilities"]) {
                    canCreateOffer = capabilities["canPost"] as? Bool ?? false
                }
            }
        }
        .refreshable {
            if let company = masterDataManager.currentCompany {
                await viewModel.load(companyId: company.id)
            }
        }
        .overlay {
            if viewModel.isLoading {
                ProgressView("Loading offered work...")
                    .padding()
                    .background(.thinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .alert("Offered Work", isPresented: $viewModel.showAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(viewModel.alertMessage)
        }
    }

    private var summarySection: some View {
        WorkspacePanel(title: "Work Offers", systemImage: "tray.full") {
            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 10) {
                TechnicianWorkSummaryChip(title: "Open", value: "\(viewModel.summary.open)", systemImage: "paperplane")
                TechnicianWorkSummaryChip(title: "Ready", value: "\(viewModel.summary.ready)", systemImage: "calendar.badge.plus")
                TechnicianWorkSummaryChip(title: "Accepted", value: "\(viewModel.summary.accepted)", systemImage: "checkmark.circle")
                TechnicianWorkSummaryChip(title: "Est. Pay", value: TechnicianWorkMoneyFormatter.money(viewModel.summary.estimatedPayCents), systemImage: "dollarsign.circle")
            }
            .padding(.vertical, 4)
            Text("\(viewModel.summary.total) total offers")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var hasOfferFilters: Bool {
        statusFilter != .outstanding || !exactStatus.isEmpty || typeFilter != .all ||
            schedulingFilter != .all || workerFilter != "All"
    }

    private var offerStatusTitle: String {
        if let status = WorkOfferStatus(rawValue: exactStatus) { return status.title }
        return statusFilter.rawValue
    }

    private var filterSheet: some View {
        DripDropFilterSheet(
            title: "Work Offer Filters",
            isPresented: $showFilters,
            isResetDisabled: !hasOfferFilters,
            onReset: resetOfferFilters
        ) {
            DripDropFilterSummaryCard(
                title: "\(filteredOffers.count) offers showing",
                subtitle: "\(offerStatusTitle) • \(typeFilter.rawValue)",
                systemImage: "tray.full",
                tint: .orange
            )

            DripDropFilterSection(title: "Offer", systemImage: "checklist", tint: .orange) {
                DripDropFilterMenuRow(title: "View", selectionTitle: statusFilter.rawValue, systemImage: "tray", tint: .orange) {
                    ForEach(CompanyOfferedWorkStatusFilter.allCases) { filter in
                        Button {
                            exactStatus = ""
                            statusFilter = filter
                        } label: {
                            Label(filter.rawValue, systemImage: statusFilter == filter ? "checkmark" : "circle")
                        }
                    }
                }

                DripDropFilterMenuRow(
                    title: "Status",
                    selectionTitle: WorkOfferStatus(rawValue: exactStatus)?.title ?? "Any status",
                    systemImage: "checkmark.circle",
                    tint: .orange
                ) {
                    Picker("Status", selection: $exactStatus) {
                        Text("Any status").tag("")
                        ForEach(WorkOfferStatus.allCases, id: \.rawValue) { status in
                            Text(status.title).tag(status.rawValue)
                        }
                    }
                    .pickerStyle(.inline)
                }

                DripDropFilterMenuRow(title: "Type", selectionTitle: typeFilter.rawValue, systemImage: "tag") {
                    Picker("Type", selection: $typeFilter) {
                        ForEach(CompanyOfferedWorkTypeFilter.allCases) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }
                    .pickerStyle(.inline)
                }
            }

            DripDropFilterSection(title: "Assignment", systemImage: "person.2", tint: .poolGreen) {
                DripDropFilterMenuRow(title: "Scheduling", selectionTitle: schedulingFilter.rawValue, systemImage: "calendar") {
                    Picker("Scheduling", selection: $schedulingFilter) {
                        ForEach(CompanyOfferedWorkSchedulingFilter.allCases) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                    .pickerStyle(.inline)
                }

                DripDropFilterMenuRow(
                    title: "Worker",
                    selectionTitle: workerFilter == "All" ? "All workers" : workerFilter,
                    systemImage: "person",
                    tint: .poolGreen
                ) {
                    Picker("Worker", selection: $workerFilter) {
                        ForEach(workerOptions, id: \.self) { worker in
                            Text(worker == "All" ? "All workers" : worker).tag(worker)
                        }
                    }
                    .pickerStyle(.inline)
                }
            }
        }
    }

    private func resetOfferFilters() {
        statusFilter = .outstanding
        exactStatus = ""
        typeFilter = .all
        schedulingFilter = .all
        workerFilter = "All"
    }

    @ViewBuilder
    private var offersSection: some View {
        let offers = filteredOffers

        HStack {
            WorkspaceSectionHeading(
                title: "\(offerStatusTitle) Offers",
                systemImage: statusFilter == .final ? "clock.arrow.circlepath" : "tray"
            )
            Spacer()
            Text(offers.count.formatted())
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .modifier(WorkspacePanelSurface())

        if offers.isEmpty {
            ContentUnavailableView(
                "No Offered Work",
                systemImage: "tray",
                description: Text("No offers match the current view.")
            )
            .modifier(WorkspacePanelSurface())
        } else if let company = masterDataManager.currentCompany {
            ForEach(offers) { offer in
                NavigationLink {
                    CompanyOfferedWorkDetailLoader(
                        companyId: company.id,
                        currentUserId: currentUserId,
                        currentUserName: currentUserName,
                        offer: offer,
                        dataService: viewModel.dataService,
                        onChanged: {
                            Task {
                                await viewModel.load(companyId: company.id)
                            }
                        }
                    )
                } label: {
                    HStack(spacing: 10) {
                        CompanyOfferedWorkRow(offer: offer)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                    .modifier(WorkspacePanelSurface())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var currentUserId: String {
        masterDataManager.companyUser?.userId ??
        masterDataManager.user?.id ??
        ""
    }

    private var currentUserName: String {
        if let companyUserName = masterDataManager.companyUser?.userName,
           !companyUserName.isEmpty {
            return companyUserName
        }

        return [
            masterDataManager.user?.firstName,
            masterDataManager.user?.lastName
        ]
            .compactMap { $0 }
            .joined(separator: " ")
    }
}

private struct CompanyOfferedWorkDetailLoader: View {
    let companyId: String
    let currentUserId: String
    let currentUserName: String
    let offer: WorkOffer
    let dataService: any ProductionDataServiceProtocol
    let onChanged: () -> Void

    @State private var jobTasks: [JobTask] = []
    @State private var isLoading: Bool = false
    @State private var taskLoadError: String?

    var body: some View {
        WorkOfferDetailView(
            companyId: companyId,
            currentUserId: currentUserId,
            currentUserName: currentUserName,
            offer: offer,
            jobTasks: jobTasks,
            dataService: dataService,
            onChanged: onChanged
        )
        .task {
            await loadTasks()
        }
        .overlay(alignment: .bottom) {
            if isLoading {
                ProgressView("Loading tasks...")
                    .padding(12)
                    .background(.thinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.bottom, 12)
            } else if let taskLoadError {
                Text("Tasks unavailable: \(taskLoadError)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(10)
                    .background(.thinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.bottom, 12)
            }
        }
    }

    private func loadTasks() async {
        guard !offer.jobId.isEmpty else { return }

        isLoading = true
        defer { isLoading = false }

        do {
            jobTasks = try await dataService.getJobTasks(companyId: companyId, jobId: offer.jobId)
            taskLoadError = nil
        } catch {
            jobTasks = []
            taskLoadError = error.userFacingMessage
        }
    }
}

private struct CompanyOfferedWorkRow: View {
    let offer: WorkOffer

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: offer.offerType.systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: 34, height: 34)
                    .background(iconColor.opacity(0.12), in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(offer.title.isEmpty ? "Offered Work" : offer.title)
                        .font(.subheadline.weight(.semibold))

                    Text("\(offer.jobInternalId) • \(offer.customerName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                Text(offer.status.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(.thinMaterial, in: Capsule())
            }

            HStack(spacing: 10) {
                Label(offer.companyOfferTargetName, systemImage: "person")
                Label("\(offer.jobTaskIds.count) task(s)", systemImage: "checklist")
                Label(TechnicianWorkMoneyFormatter.money(offer.companyEstimatedPayCents), systemImage: "dollarsign.circle")
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)

            Label(offer.technicianDeadlineSummary, systemImage: "flag.checkered")
                .font(.caption2)
                .foregroundStyle(offer.workOfferDeadlineAt == nil ? .tertiary : .secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.vertical, 4)
    }

    private var iconColor: Color {
        switch offer.offerType {
        case .directUser:
            return .poolBlue
        case .internalBoard:
            return .poolGreen
        case .externalCompany:
            return .orange
        }
    }
}

private extension WorkOffer {
    var technicianDisplayPayCents: Int {
        if let estimatedPayTotalCents {
            return estimatedPayTotalCents
        }

        if offeredAmountCents > 0 {
            return offeredAmountCents
        }

        return estimatedLaborCents
    }

    var companyEstimatedPayCents: Int {
        if let estimatedPayTotalCents {
            return estimatedPayTotalCents
        }

        if offeredAmountCents > 0 {
            return offeredAmountCents
        }

        return estimatedLaborCents
    }

    var workOfferDeadlineAt: Date? {
        completionDeadlineAt ?? proposedEndDate
    }

    var workOfferTimelineNotes: String {
        timelineNotes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    var workOfferBoardDisplayName: String {
        if let boardName = boardName?.trimmingCharacters(in: .whitespacesAndNewlines),
           !boardName.isEmpty {
            return boardName
        }

        if let boardNames,
           !boardNames.isEmpty {
            return boardNames.joined(separator: ", ")
        }

        return boardVisibility.title
    }

    var technicianDeadlineSummary: String {
        guard let deadline = workOfferDeadlineAt else {
            return "No deadline"
        }

        return TechnicianWorkDateFormatter.shortDateTime(deadline)
    }

    var technicianTimelineSummary: String {
        switch (proposedStartDate, workOfferDeadlineAt) {
        case let (start?, deadline?):
            return "\(TechnicianWorkDateFormatter.shortDateTime(start)) → \(TechnicianWorkDateFormatter.shortDateTime(deadline))"
        case let (start?, nil):
            return "Starts \(TechnicianWorkDateFormatter.shortDateTime(start))"
        case let (nil, deadline?):
            return "Due \(TechnicianWorkDateFormatter.shortDateTime(deadline))"
        case (nil, nil):
            return "No timeline set"
        }
    }

    var companyOfferTargetName: String {
        if !offeredToUserName.isEmpty {
            return offeredToUserName
        }

        if !acceptedByUserName.isEmpty {
            return acceptedByUserName
        }

        if offerType == .internalBoard {
            return "Internal Board"
        }

        if !externalCompanyName.isEmpty {
            return externalCompanyName
        }

        return "Unassigned"
    }

    var companyOfferSearchText: String {
        [
            id,
            title,
            description,
            adminNotes,
            workerNotes,
            jobInternalId,
            jobName,
            customerName,
            serviceLocationName,
            serviceStopTypeName ?? "",
            status.title,
            offerType.title,
            companyOfferTargetName
        ]
            .joined(separator: " ")
            .lowercased()
    }
}

private extension Array where Element == String {
    func uniqueSorted() -> [String] {
        Array(Set(self)).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
}

// MARK: - Formatters / Helpers

enum TechnicianWorkMoneyFormatter {
    static func money(_ cents: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 2

        return formatter.string(from: NSNumber(value: Double(cents) / 100.0)) ?? "$0.00"
    }
}

enum TechnicianWorkDateFormatter {
    static func shortDateTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

private extension Array where Element == WorkOffer {
    func uniqueById() -> [WorkOffer] {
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
