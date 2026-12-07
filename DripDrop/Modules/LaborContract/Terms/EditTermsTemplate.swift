//
//  EditTermsTemplate.swift
//  DripDrop
//
//  Created by Michael Espineli on 7/7/24.
//

import SwiftUI

struct EditTermsTemplate: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @Environment(\.dismiss) private var dismiss
    let dataService: any ProductionDataServiceProtocol
    let termsTemplate: TermsTemplate

    @State private var name = ""
    @State private var description = ""
    @State private var terms: [ContractTerms] = []
    @State private var originalTerms: [ContractTerms] = []
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var hasLoaded = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if isLoading {
                        ProgressView("Loading terms…")
                    } else if hasLoaded {
                        TermsTemplateEditorFields(name: $name, description: $description, terms: $terms, allowEmptyTerms: true)
                            .disabled(isSaving)
                    }

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.circle")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if !hasLoaded {
                            Button("Retry") { Task { await loadTerms() } }
                                .buttonStyle(WorkspaceOutlinedButtonStyle())
                        }
                    }
                }
                .padding(14)
            }
            .background(Color.listColor.ignoresSafeArea())
            .navigationTitle("Edit Terms Template")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(isSaving)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : "Save") { Task { await save() } }
                        .disabled(!hasLoaded || isSaving || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .task { await loadTerms() }
        }
    }

    @MainActor
    private func loadTerms() async {
        guard let companyID = masterDataManager.currentCompany?.id else {
            isLoading = false
            errorMessage = "Select a company to edit this template."
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let loaded = try await dataService.getTermsByTermsTemplate(companyId: companyID, termsTemplateId: termsTemplate.id)
            name = termsTemplate.name
            description = termsTemplate.description
            originalTerms = loaded
            terms = loaded
            hasLoaded = true
        } catch {
            errorMessage = error.userFacingMessage
        }
    }

    @MainActor
    private func save() async {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard hasLoaded, !isSaving, !title.isEmpty, let companyID = masterDataManager.currentCompany?.id else { return }
        let details = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let validTerms = terms.compactMap { term -> ContractTerms? in
            let text = term.description.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : ContractTerms(id: term.id, description: text)
        }

        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await dataService.updateTermsTemplateName(companyId: companyID, templateId: termsTemplate.id, templateName: title)
            try await dataService.updateTermsTemplateDescription(companyId: companyID, templateId: termsTemplate.id, templateDescription: details)
            for term in validTerms where !originalTerms.contains(term) {
                try await dataService.addTermsToTermsTemplate(companyId: companyID, termsTemplateId: termsTemplate.id, terms: term)
                originalTerms.removeAll { $0.id == term.id }
                originalTerms.append(term)
            }
            let removed = Set(originalTerms.map(\.id)).subtracting(validTerms.map(\.id))
            for termID in removed {
                try await dataService.deleteTerms(companyId: companyID, termsTemplateId: termsTemplate.id, termsId: termID)
                originalTerms.removeAll { $0.id == termID }
            }
            dismiss()
        } catch {
            errorMessage = error.userFacingMessage
        }
    }
}
