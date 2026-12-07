//
//  ReadingTemplateCardView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 3/22/24.
//

import SwiftUI

struct ReadingTemplateCardView: View {
    let template: SavedReadingsTemplate

    var body: some View {
        WorkspaceSettingsRow(
            title: template.name,
            systemImage: "drop",
            subtitle: [template.chemType, template.UOM].filter { !$0.isEmpty }.joined(separator: " • "),
            accessory: template.amount.count == 1 ? "1 preset" : "\(template.amount.count) presets"
        )
    }
}
