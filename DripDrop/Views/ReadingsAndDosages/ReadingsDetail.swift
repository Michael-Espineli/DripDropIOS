//
//  ReadingsDetail.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 1/23/24.
//

import SwiftUI
struct ReadingsDetail: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    private let dataService: any ProductionDataServiceProtocol
    private let readingTemplate: SavedReadingsTemplate?

    init(dataService: any ProductionDataServiceProtocol, readingTempalte: SavedReadingsTemplate?) {
        self.dataService = dataService
        readingTemplate = readingTempalte
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let template = readingTemplate {
                    WorkspaceIdentityHeader(title: template.name, eyebrow: "Reading Template", subtitle: template.chemType, systemImage: "drop")

                    WorkspacePanel(title: "Reading Details", systemImage: "slider.horizontal.3") {
                        WorkspaceDetailField(title: "Unit", value: template.UOM)
                        WorkspaceDetailField(title: "Low Warning", value: template.lowWarning?.formatted() ?? "")
                        WorkspaceDetailField(title: "High Warning", value: template.highWarning?.formatted() ?? "")
                        if !template.linkedDosage.isEmpty {
                            WorkspaceDetailField(title: "Linked Dosage", value: template.linkedDosage)
                        }
                    }

                    if let companyID = masterDataManager.currentCompany?.id {
                        ChemistryPresetPanel(amounts: template.amount, unit: template.UOM) { amounts in
                            try await dataService.updateSavedReadingAmount(
                                companyId: companyID, readingTemplateId: template.id, newArray: amounts
                            )
                        }
                        .id(template.id)
                    }
                } else {
                    ContentUnavailableView("Select a Reading Template", systemImage: "drop")
                }
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Reading Details")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// Shared by reading and dosage presets so both keep server and on-screen amounts in sync.
struct ChemistryPresetPanel: View {
    @State private var amounts: [String]
    @State private var input = ""
    @State private var isSaving = false
    @State private var errorMessage: String?
    let unit: String
    let saveAmounts: ([String]) async throws -> Void

    init(amounts: [String], unit: String, saveAmounts: @escaping ([String]) async throws -> Void) {
        _amounts = State(initialValue: amounts)
        self.unit = unit
        self.saveAmounts = saveAmounts
    }

    var body: some View {
        WorkspacePanel(title: "Preset Amounts", systemImage: "list.bullet") {
            if amounts.isEmpty {
                Text("No preset amounts.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), alignment: .leading)], alignment: .leading, spacing: 8) {
                    ForEach(Array(amounts.enumerated()), id: \.offset) { entry in
                        Text(unit.isEmpty ? entry.element : "\(entry.element) \(unit)")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .modifier(WorkspaceInputSurface())
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("New Amount")
                    .font(.subheadline.weight(.medium))
                TextField(unit.isEmpty ? "Whole number" : "Whole number (\(unit))", text: $input)
                    .keyboardType(.numberPad)
                    .modifier(WorkspaceInputSurface())
                    .onSubmit { Task { await addAmount() } }
            }

            Button {
                Task { await addAmount() }
            } label: {
                Label(isSaving ? "Saving…" : "Add Amount", systemImage: "plus")
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle())
            .disabled(isSaving || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @MainActor
    private func addAmount() async {
        guard !isSaving else { return }
        let amount = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard amount.isNumber, Int(amount) != nil else {
            errorMessage = "Enter a whole number."
            return
        }

        let next = (amounts + [amount]).sorted {
            (Double($0) ?? 0) < (Double($1) ?? 0)
        }

        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await saveAmounts(next)
            amounts = next
            if input.trimmingCharacters(in: .whitespacesAndNewlines) == amount { input = "" }
        } catch {
            errorMessage = error.userFacingMessage
        }
    }
}
