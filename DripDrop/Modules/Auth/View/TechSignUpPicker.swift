//
//  TechSignUpPicker.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 12/14/23.
//

import SwiftUI

struct TechSignUpPicker: View {
    @EnvironmentObject private var dataService: ProductionDataService

    var body: some View {
        SignUpPage(title: "Individual Sign Up", systemImage: "person.badge.plus") {
            if UIDevice.isIPhone {
                NavigationLink {
                    TechSignUpView(dataService: dataService)
                } label: {
                    WorkspaceSettingsRow(title: "Create Account", systemImage: "person.crop.circle")
                }
                .buttonStyle(.plain)

                NavigationLink {
                    RedeemInviteCode(dataService: dataService)
                } label: {
                    WorkspaceSettingsRow(title: "Redeem Invite Code", systemImage: "ticket",
                                         subtitle: "Join a company with an invitation.")
                }
                .buttonStyle(.plain)
            }
        }
    }
}
