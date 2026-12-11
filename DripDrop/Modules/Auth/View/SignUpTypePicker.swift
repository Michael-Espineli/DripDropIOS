//
//  SignUpTypePicker.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 12/12/23.
//

import SwiftUI

struct SignUpTypePicker: View {
    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        SignUpPage(title: "Sign Up", systemImage: "person.badge.plus") {
            NavigationLink {
                IndustryTypePicker(dataService: dataService)
            } label: {
                WorkspaceSettingsRow(title: "Set Up a Company", systemImage: "building.2",
                                     subtitle: "Create a login and a company workspace.")
            }
            .buttonStyle(.plain)

            NavigationLink {
                TechSignUpView(dataService: dataService)
            } label: {
                WorkspaceSettingsRow(title: "Create an Account Only", systemImage: "person.crop.circle",
                                     subtitle: "Go to the Tech Hub. You can create or join a company later.")
            }
            .buttonStyle(.plain)
        }
    }
}
