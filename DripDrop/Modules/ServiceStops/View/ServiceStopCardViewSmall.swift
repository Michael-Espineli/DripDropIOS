//
//  ServiceStopCardViewSmall.swift
//  BuisnessSide
//
//  Created by Michael Espineli on 12/2/23.
//

import SwiftUI

struct ServiceStopCardViewSmall: View {
    let serviceStop: ServiceStop
    var showsDisclosureIndicator = false
    var cardBackground: AnyShapeStyle? = nil

    var body: some View {
        WorkspaceStatusCard(
            title: serviceStop.displayCustomerName(),
            systemImage: serviceStop.typeImage,
            status: status.title,
            tone: status.tone,
            showsDisclosureIndicator: showsDisclosureIndicator,
            cardBackground: cardBackground
        ) {
            Text(fullDateAndDay(date: serviceStop.serviceDate))
            Text("Tech: \(serviceStop.tech)")
        }
    }

    private var status: (title: String, tone: WorkspaceTone) {
        switch serviceStop.operationStatus {
        case .finished:
            ("Finished", .emerald)
        case .notFinished:
            ("Pending", .amber)
        case .skipped:
            ("Skipped", .slate)
        }
    }
}
