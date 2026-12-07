//
//  RepairRequestCardView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 1/13/24.
//

import SwiftUI

struct RepairRequestCardView: View {
    @Environment(\.colorScheme) private var colorScheme

    let repairRequest: RepairRequest

    var body: some View {
        let priority = repairRequest.normalizedIssuePriority
        let priorityColor = priority == .critical ? WorkspaceTone.rose.foreground(in: colorScheme) : nil
        let date = repairRequest.date == .distantPast ? "No date" : fullDate(date: repairRequest.date)

        WorkspaceStatusCard(
            title: repairRequest.customerName,
            systemImage: "wrench.and.screwdriver",
            status: repairRequest.status.displayName,
            tone: statusTone
        ) {
            Text("Tech: \(repairRequest.requesterName) • \(date)")

            Text(priority.displayName)
                .fontWeight(.semibold)
                .foregroundColor(priorityColor)

            Text(repairRequest.description)
                .font(.footnote)
                .lineLimit(2)
        }
    }

    private var statusTone: WorkspaceTone {
        switch repairRequest.status {
        case .resolved:
            .emerald
        case .unresolved, .cancelled, .legacyPending, .legacyPendingCapitalized:
            .rose
        case .convertedToJob, .inprogress:
            .blue
        case .suggestedWork:
            .amber
        case .unknown:
            .slate
        }
    }
}
