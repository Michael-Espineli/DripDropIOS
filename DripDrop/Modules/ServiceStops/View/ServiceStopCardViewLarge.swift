//
//  ServiceStopCardViewLarge.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 12/30/23.
//

import SwiftUI

struct ServiceStopCardViewLarge: View {
    let serviceStop: ServiceStop
    var cardBackground: AnyShapeStyle? = nil

    var body: some View {
        ServiceStopCardViewSmall(
            serviceStop: serviceStop,
            showsDisclosureIndicator: true,
            cardBackground: cardBackground
        )
    }
}
