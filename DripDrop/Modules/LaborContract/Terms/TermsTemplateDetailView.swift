//
//  LaborContractTermsDetailView.swift
//  DripDrop
//
//  Created by Michael Espineli on 7/7/24.
//

import SwiftUI

struct TermsTemplateDetailView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @State private var termsTemplate: TermsTemplate?
    @State private var terms: [ContractTerms] = []
    @State private var showingEditor = false
    @State private var isLoading = true
    @State private var loadError: String?

    private let dataService: any ProductionDataServiceProtocol
    private let termsTemplateId: String

    init(dataService: any ProductionDataServiceProtocol, termsTemplateId: String, initialTemplate: TermsTemplate? = nil) {
        self.dataService = dataService
        self.termsTemplateId = termsTemplateId
        _termsTemplate = State(initialValue: initialTemplate)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let termsTemplate {
                    WorkspaceIdentityHeader(
                        title: termsTemplate.name,
                        eyebrow: "Terms Template",
                        subtitle: termsTemplate.description,
                        systemImage: "doc.text"
                    )
                }

                WorkspacePanel(title: "Contract Terms", systemImage: "list.number") {
                    if isLoading {
                        ProgressView("Loading terms…")
                    } else if let loadError {
                        Text(loadError).font(.subheadline)
                        Button("Retry") { Task { await loadTemplate() } }
                            .buttonStyle(WorkspaceOutlinedButtonStyle())
                    } else if terms.isEmpty {
                        Text("No terms in this template.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(terms.enumerated()), id: \.element.id) { entry in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text("\(entry.offset + 1).")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text(entry.element.description)
                                    .font(.subheadline)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .modifier(WorkspaceInputSurface())
                        }
                    }
                }
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Terms Template")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if termsTemplate != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { showingEditor = true }
                        .disabled(masterDataManager.currentCompany == nil)
                }
            }
        }
        .sheet(isPresented: $showingEditor, onDismiss: {
            Task { await loadTemplate() }
        }) {
            if let termsTemplate {
                EditTermsTemplate(dataService: dataService, termsTemplate: termsTemplate)
            }
        }
        .task(id: [masterDataManager.currentCompany?.id ?? "", termsTemplateId]) { await loadTemplate() }
        .refreshable { await loadTemplate() }
    }

    private func loadTemplate() async {
        guard let companyID = masterDataManager.currentCompany?.id else {
            isLoading = false
            loadError = "Select a company to view this template."
            return
        }

        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            termsTemplate = try await dataService.getTermsTemplate(companyId: companyID, termsTemplateId: termsTemplateId)
            terms = try await dataService.getTermsByTermsTemplate(companyId: companyID, termsTemplateId: termsTemplateId)
        } catch {
            if !Task.isCancelled { loadError = error.userFacingMessage }
        }
    }
}
