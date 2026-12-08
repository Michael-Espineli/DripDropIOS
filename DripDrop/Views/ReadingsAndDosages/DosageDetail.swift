//
//  DosageDetail.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 1/23/24.
//

import SwiftUI

struct DosageDetail: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    let dataService: any ProductionDataServiceProtocol
    let dosageTemplate: SavedDosageTemplate?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let template = dosageTemplate {
                    WorkspaceIdentityHeader(
                        title: template.name ?? "Dosage",
                        eyebrow: "Dosage Template",
                        subtitle: template.chemType,
                        systemImage: "drop.fill"
                    )

                    WorkspacePanel(title: "Dosage Details", systemImage: "slider.horizontal.3") {
                        WorkspaceDetailField(title: "Unit", value: template.UOM ?? "")
                        WorkspaceDetailField(title: "Strength", value: template.strength.formatted())
                        if let rate = template.rate.flatMap(Double.init) {
                            WorkspaceDetailField(title: "Rate", value: rate.formatted(.currency(code: "USD")))
                        }
                        if let linkedItemID = template.linkedItemId, !linkedItemID.isEmpty {
                            WorkspaceDetailField(title: "Linked Item", value: linkedItemID)
                        }
                    }

                    if let companyID = masterDataManager.currentCompany?.id {
                        ChemistryPresetPanel(amounts: template.amount ?? [], unit: template.UOM ?? "") { amounts in
                            try await dataService.updateSavedDosageAmount(
                                companyId: companyID, dosageTemplateId: template.id, newArray: amounts
                            )
                        }
                        .id(template.id)
                    }
                } else {
                    ContentUnavailableView("Select a Dosage Template", systemImage: "drop.fill")
                }
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Dosage Details")
        .navigationBarTitleDisplayMode(.inline)
    }
}
