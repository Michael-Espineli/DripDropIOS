//
//  DosageTemplateCardView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 3/22/24.
//

import SwiftUI

struct DosageTemplateCardView: View {
    let template: SavedDosageTemplate

    var body: some View {
        let count = template.amount?.count ?? 0
        WorkspaceSettingsRow(
            title: template.name ?? "Dosage",
            systemImage: "drop.fill",
            subtitle: [template.chemType, template.UOM ?? ""].filter { !$0.isEmpty }.joined(separator: " • "),
            accessory: count == 1 ? "1 preset" : "\(count) presets",
            tone: .cyan
        )
    }
}
