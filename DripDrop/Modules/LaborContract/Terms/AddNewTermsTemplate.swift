//
//  AddNewTermsTemplate.swift
//  DripDrop
//
//  Created by Michael Espineli on 11/6/25.
//

import SwiftUI

struct AddNewTermsTemplate: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @Environment(\.dismiss) private var dismiss
    let dataService: any ProductionDataServiceProtocol

    @State private var templateID = "terms_" + UUID().uuidString
    @State private var templateName = ""
    @State private var templateDescription = ""
    @State private var terms = [ContractTerms(id: "term_" + UUID().uuidString, description: "")]
    @State private var writtenTermIDs: Set<String> = []
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    TermsTemplateEditorFields(name: $templateName, description: $templateDescription, terms: $terms)
                        .disabled(isSubmitting)

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.circle")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(14)
            }
            .background(Color.listColor.ignoresSafeArea())
            .navigationTitle("New Terms Template")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(isSubmitting)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isSubmitting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSubmitting ? "Saving…" : "Save") {
                        Task { await submitTemplate() }
                    }
                    .disabled(isSubmitting || masterDataManager.currentCompany == nil)
                }
            }
        }
    }

    @MainActor
    private func submitTemplate() async {
        guard !isSubmitting, let companyID = masterDataManager.currentCompany?.id else { return }
        let name = templateName.trimmingCharacters(in: .whitespacesAndNewlines)
        let description = templateDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let validTerms = terms.compactMap { term -> ContractTerms? in
            let text = term.description.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : ContractTerms(id: term.id, description: text)
        }

        guard !name.isEmpty else {
            errorMessage = "Enter a template name."
            return
        }
        guard !validTerms.isEmpty else {
            errorMessage = "Enter at least one contract term."
            return
        }

        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }
        do {
            try await dataService.addTermsTemplate(
                companyId: companyID, termsTemplate: TermsTemplate(id: templateID, name: name, description: description)
            )
            for term in validTerms {
                try await dataService.addTermsToTermsTemplate(companyId: companyID, termsTemplateId: templateID, terms: term)
                writtenTermIDs.insert(term.id)
            }
            for termID in writtenTermIDs.subtracting(validTerms.map(\.id)) {
                try await dataService.deleteTerms(companyId: companyID, termsTemplateId: templateID, termsId: termID)
                writtenTermIDs.remove(termID)
            }
            dismiss()
        } catch {
            errorMessage = error.userFacingMessage
        }
    }
}

struct TermsTemplateEditorFields: View {
    @Binding var name: String
    @Binding var description: String
    @Binding var terms: [ContractTerms]
    var allowEmptyTerms = false

    var body: some View {
        WorkspacePanel(title: "Template Details", systemImage: "doc.text") {
            field("Name") {
                TextField("Template name", text: $name)
                    .textInputAutocapitalization(.words)
            }
            field("Description") {
                TextField("Optional description", text: $description, axis: .vertical)
                    .lineLimit(2...6)
            }
        }

        WorkspacePanel(title: "Contract Terms", systemImage: "list.number") {
            if terms.isEmpty {
                Text("No terms yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            ForEach($terms) { $term in
                VStack(alignment: .leading, spacing: 8) {
                    field("Term") {
                        TextField("Term text", text: $term.description, axis: .vertical)
                            .lineLimit(2...7)
                    }
                    if allowEmptyTerms || terms.count > 1 {
                        Button(role: .destructive) {
                            let id = term.id
                            terms.removeAll { $0.id == id }
                        } label: {
                            Label("Remove Term", systemImage: "trash")
                        }
                        .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .rose))
                    }
                }
            }

            Button {
                terms.append(ContractTerms(id: "term_" + UUID().uuidString, description: ""))
            } label: {
                Label("Add Term", systemImage: "plus")
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle())
        }
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.medium))
            content()
                .modifier(WorkspaceInputSurface())
        }
    }
}
