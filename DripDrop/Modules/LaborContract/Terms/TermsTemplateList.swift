//
//  LaborContractTermsList.swift
//  DripDrop
//
//  Created by Michael Espineli on 7/7/24.
//

import SwiftUI

@MainActor
final class TermsTemplateListViewModel: ObservableObject {
    private let dataService: any ProductionDataServiceProtocol
    @Published private(set) var termsTemplateList: [TermsTemplate] = []
    @Published private(set) var isLoading = true
    private var companyID: String?

    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
    }

    func onLoad(companyId: String) {
        if companyID == companyId { return }
        dataService.removeTermsTemplateListern()
        companyID = companyId
        termsTemplateList = []
        isLoading = true
        dataService.listenTermsTemplate(companyId: companyId) { [weak self] templates in
            guard let self, self.companyID == companyId else { return }
            self.termsTemplateList = templates
            self.isLoading = false
        }
    }

    func stop() {
        companyID = nil
        dataService.removeTermsTemplateListern()
    }
}

struct TermsTemplateList: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @EnvironmentObject private var VM: TermsTemplateListViewModel
    @State private var showNewTemplate = false
    @State private var searchTerm = ""
    @State private var showSearch = false
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if masterDataManager.currentCompany == nil {
                    ContentUnavailableView("Select a Company", systemImage: "building.2")
                } else if VM.isLoading {
                    ProgressView("Loading terms templates…")
                } else if filteredTemplates.isEmpty {
                    ContentUnavailableView("No Templates Found", systemImage: "doc.text")
                } else {
                    ForEach(filteredTemplates) { template in
                        NavigationLink(value: Route.termsTemplateDetailView(dataService: dataService, termsTemplate: template)) {
                            WorkspaceSettingsRow(title: template.name, systemImage: "doc.text", subtitle: template.description, tone: .amber)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if showSearch {
                ListActionSearchField(prompt: "Search terms templates", text: $searchTerm)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.listColor)
            }
        }
        .background(Color.listColor.ignoresSafeArea())
        .navigationTitle("Terms Templates")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showNewTemplate = true
                } label: {
                    ListActionIcon(.add, title: "New Terms Template")
                }
                .buttonStyle(.plain)
                .disabled(masterDataManager.currentCompany == nil)
                Button { showSearch.toggle() } label: {
                    ListActionIcon(.search, isSelected: showSearch || !searchTerm.isEmpty, title: "Search Terms Templates")
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $showNewTemplate) { AddNewTermsTemplate(dataService: dataService) }
        .task(id: masterDataManager.currentCompany?.id) {
            if let companyID = masterDataManager.currentCompany?.id {
                VM.onLoad(companyId: companyID)
            }
        }
        .onDisappear { VM.stop() }
    }

    private var filteredTemplates: [TermsTemplate] {
        let query = searchTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        return VM.termsTemplateList.filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.description.localizedCaseInsensitiveContains(query)
        }
    }
}
