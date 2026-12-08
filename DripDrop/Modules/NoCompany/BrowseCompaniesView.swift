//
//  BrowseCompaniesView.swift
//  DripDrop
//
//  Created by Michael Espineli on 1/27/26.
//


import SwiftUI
import FirebaseAuth

struct BrowseCompaniesView: View {
    init( dataService:any ProductionDataServiceProtocol){
        _vm = StateObject(wrappedValue: BrowseCompaniesViewModel(dataService: dataService))

    }
    @EnvironmentObject var masterDataManager : MasterDataManager
    @EnvironmentObject var dataService : ProductionDataService
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var vm : BrowseCompaniesViewModel
    
    @State private var showingFilters: Bool = false
    @State private var selectedService: String = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                WorkspaceCreateHeader(title: "Find Companies", systemImage: "building.2")
                searchBarCard

                if vm.loading {
                    skeletonGrid
                } else {
                    companiesGrid
                }
            }
            .padding(14)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { vm.onAppear(userId: masterDataManager.user?.id) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingFilters = true
                } label: {
                    ListActionIcon(.filter, isSelected: !selectedService.isEmpty)
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $showingFilters) {
            FilterSheet(selectedService: $selectedService, availableServices: Array(Set(vm.companies.flatMap { $0.services })).sorted()) {
                showingFilters = false
            } applyAction: {
                showingFilters = false
            }
            .presentationDetents([.medium, .large])
        }
        .onDisappear { vm.onDisappear() }
    }
    private var searchBarCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Search companies", text: $vm.searchTerm)
        }
        .modifier(WorkspaceInputSurface())
        .modifier(WorkspacePanelSurface())
    }

    private var columns: [GridItem] {
        [dynamicTypeSize.isAccessibilitySize ? GridItem(.flexible()) : GridItem(.adaptive(minimum: 240), spacing: 12)]
    }

    private var visibleCompanies: [Company] {
        vm.filteredCompanies.filter { selectedService.isEmpty || $0.services.contains(selectedService) }
    }

    private var skeletonGrid: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(0..<6, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 12)
                    .fill(WorkspaceCardBackground(light: Color.white))
                    .frame(height: 120)
                    .redacted(reason: .placeholder)
            }
        }
    }

    private var companiesGrid: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            if visibleCompanies.isEmpty {
                WorkspacePanel(title: "No Companies Found", systemImage: "building.2") {
                    Text("Try a different company name or service filter.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(visibleCompanies) { company in
                NavigationLink(value: Route.companyPublicProfile(company: company, dataService: dataService), label: {
                    CompanyCard(
                        company: company,
                        isSaved: vm.savedCompanyIds.contains(company.id),
                        onSaveTapped: {
                            Task {
                                if vm.savedCompanyIds.contains(company.id) {
                                    if let userId = masterDataManager.user?.id {
                                        do {
                                            try await vm.deleteSavedCompany(userId: userId, businessId: company.id)
                                        } catch {
                                            print("Failed to unsave: \(error)")
                                        }
                                    }
                                } else {
                                    vm.toggleSaveCompany(userId: masterDataManager.user?.id, company: company)
                                }
                            }
                        }
                    )
                })
                .buttonStyle(.plain)
            }
        }
    }
}

private struct CompanyCard: View {
    let company: Company
    let isSaved: Bool
    let onSaveTapped: () -> Void

    var body: some View {
        VStack {
            HStack(alignment: .top) {
                VStack{
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(company.name)
                                .font(.headline)
                        }
                        
                        Spacer()
                        Button(action: onSaveTapped) {
                            Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                                .imageScale(.large)
                                .foregroundStyle(isSaved ? .blue : .gray)
                                .padding(6)
                                .background(
                                    Circle().fill(Color.gray.opacity(0.1))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    
                    HStack(spacing: 12) {
                        avatar
                        Text(company.serviceLabels.first ?? "No industry specified")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .modifier(WorkspacePanelSurface())
    }

    private var avatar: some View {
        ZStack {
            Circle().fill(Color.gray.opacity(0.1))
            if let urlString = company.photoUrl, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                    case .success(let image):
                        image.resizable().scaledToFill()
                    case .failure:
                        Image(systemName: "building.2.crop.circle")
                            .resizable()
                            .scaledToFit()
                            .padding(8)
                            .foregroundStyle(.gray)
                    @unknown default:
                        EmptyView()
                    }
                }
            } else {
                Image(systemName: "building.2.crop.circle")
                    .resizable()
                    .scaledToFit()
                    .padding(8)
                    .foregroundStyle(.gray)
            }
        }
        .frame(width: 56, height: 56)
        .clipShape(Circle())
    }
}
private struct FilterSheet: View {
    @Binding var selectedService: String
    let availableServices: [String]
    let cancelAction: () -> Void
    let applyAction: () -> Void
    @State private var draftService = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "Company Filters", systemImage: "line.3.horizontal.decrease")
                WorkspacePanel(title: "Service", systemImage: "checklist") {
                    Picker("Service", selection: $draftService) {
                        Text("Any").tag("")
                        ForEach(availableServices, id: \.self) { svc in
                            Text(svc).tag(svc)
                        }
                    }
                    .modifier(WorkspaceInputSurface())
                }
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .onAppear { draftService = selectedService }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: cancelAction) {
                Button("Apply") {
                    selectedService = draftService
                    applyAction()
                }
                .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
            }
        }
    }
}

extension BrowseCompaniesViewModel {
    func deleteSavedCompany(userId: String, businessId: String) async throws {
        try await dataService.deleteSavedCompany(userId: userId, businessId: businessId)
        self.savedCompanyIds.remove(businessId)
    }
}

