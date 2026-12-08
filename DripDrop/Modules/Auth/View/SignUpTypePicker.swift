//
//  SignUpTypePicker.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 12/12/23.
//

import SwiftUI

struct SignUpTypePicker: View {
    @EnvironmentObject private var dataService: ProductionDataService

    var body: some View {
        SignUpPage(title: "Sign Up", systemImage: "person.badge.plus") {
            if UIDevice.isIPhone {
                NavigationLink {
                    TechSignUpPicker()
                } label: {
                    WorkspaceSettingsRow(title: "Individual", systemImage: "person.crop.circle")
                }
                .buttonStyle(.plain)
            } else {
                NavigationLink {
                    IndustryTypePicker(dataService: dataService)
                } label: {
                    WorkspaceSettingsRow(title: "New Company", systemImage: "building.2")
                }
                .buttonStyle(.plain)
            }
        }
    }
}
