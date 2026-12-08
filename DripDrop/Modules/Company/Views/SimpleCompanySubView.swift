//
//  SimpleCompanySubView.swift
//  DripDrop
//
//  Created by Michael Espineli on 11/30/25.
//

import SwiftUI

struct SimpleCompanySubView: View {
    let company: Company

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            WorkspacePanel(title: "Contact Details", systemImage: "person.crop.rectangle") {
                WorkspaceDetailField(title: "Email", value: company.email)
                WorkspaceDetailField(title: "Phone Number", value: company.phoneNumber)
                WorkspaceDetailField(title: "Date Created", value: fullDate(date: company.dateCreated))
                WorkspaceDetailField(title: "Verified", value: company.verified ? "Yes" : "No")
            }

            WorkspacePanel(title: "Service Area & Offerings", systemImage: "map") {
                WorkspaceDetailField(title: "Services Offered", value: company.serviceLabels.joined(separator: " • "))
                WorkspaceDetailField(title: "ZIP Codes", value: company.serviceZipCodes.joined(separator: ", "))
            }

            WorkspacePanel(title: "Website & Yelp", systemImage: "link") {
                externalLink("Website", value: company.websiteURL)
                externalLink("Yelp", value: company.yelpURL)
            }
        }
    }

    @ViewBuilder
    private func externalLink(_ title: String, value: String) -> some View {
        WorkspaceDetailField(title: title, value: value)
        if let url = URL(string: value), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) {
            Link(destination: url) {
                Label("Open \(title)", systemImage: "arrow.up.right")
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle())
        }
    }
}

#Preview {
    SimpleCompanySubView(company: MockDataService.mockCompany)
}
