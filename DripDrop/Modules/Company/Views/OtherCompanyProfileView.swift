//
//  OtherCompanyProfileView.swift
//  DripDrop
//
//  Created by Michael Espineli on 7/6/24.
//

import SwiftUI
import MapKit
import CoreLocation

struct OtherCompanyProfileView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var VM: OtherCompanyProfileViewModel
    @State private var isSaving = false
    @State private var actionError: String?

    private let profileCompany: Company
    private let dataService: any ProductionDataServiceProtocol

    init(dataService: any ProductionDataServiceProtocol, company: Company) {
        profileCompany = company
        self.dataService = dataService
        _VM = StateObject(wrappedValue: OtherCompanyProfileViewModel(dataService: dataService))
    }

    private var isOwnCompany: Bool { masterDataManager.currentCompany?.id == profileCompany.id }
    private var canEditProfile: Bool { isOwnCompany && masterDataManager.canEditCompanyInfo }

    private var company: Company {
        if let current = masterDataManager.currentCompany, current.id == profileCompany.id {
            return current
        }
        return profileCompany
    }

    private var savedBusiness: AssociatedBusiness? {
        let saved = masterDataManager.currentCompany == nil ? VM.savedBuisnessList : VM.buisnessList
        return saved.first { $0.companyId == company.id }
    }

    private var services: [String] {
        company.serviceLabels.sorted()
    }

    private var zipCodes: [String] {
        Array(Set(company.serviceZipCodes.filter { !$0.isEmpty })).sorted()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WorkspaceIdentityHeader(
                    title: company.name,
                    eyebrow: company.verified ? "Verified Company" : "Company Profile",
                    systemImage: "storefront",
                    imageURL: webURL(company.photoUrl ?? "")
                )

                if canEditProfile || webURL(company.websiteURL) != nil || (!isOwnCompany && masterDataManager.user != nil) {
                    contacts
                }
                servicesSection
                serviceAreaSection
                if !VM.reviews.isEmpty || VM.isLoadingReviews {
                    reviewsSection
                }
            }
            .padding(14)
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .background(Color.listColor.ignoresSafeArea())
        .navigationTitle(isOwnCompany ? "Public Page" : company.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: [masterDataManager.currentCompany?.id ?? "", masterDataManager.user?.id ?? "", company.id]) {
            guard !isOwnCompany, let user = masterDataManager.user else { return }
            do {
                if let currentCompany = masterDataManager.currentCompany {
                    try await VM.getAssociatedBuisnesses(companyId: currentCompany.id)
                } else {
                    try await VM.getSavedCompanies(userId: user.id)
                }
            } catch {
                if !Task.isCancelled { actionError = error.userFacingMessage }
            }
        }
        .task {
            await VM.loadReviewsIfNeeded()
        }
        .task(id: zipCodes) {
            await VM.geocodeServiceZipCodes(zipCodes)
        }
    }

    private var contacts: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { contactActions }
                VStack(alignment: .leading, spacing: 8) { contactActions }
            }
            if let actionError {
                Label(actionError, systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(WorkspaceTone.rose.foreground(in: colorScheme))
            }
        }
    }

    @ViewBuilder
    private var contactActions: some View {
        if canEditProfile {
            NavigationLink {
                SimpleCompanyInfoView(dataService: dataService, startEditing: true)
            } label: {
                Label("Edit Company Info", systemImage: "pencil")
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle())
        } else if !isOwnCompany, masterDataManager.user != nil {
            if masterDataManager.messagingEnabled {
                NavigationLink(value: Route.initiateChat(dataService: dataService, userId: company.id)) {
                    Label("Message", systemImage: "bubble")
                }
                .buttonStyle(WorkspaceOutlinedButtonStyle())
            }

            Button {
                Task { await toggleSavedBusiness() }
            } label: {
                Label(saveActionTitle, systemImage: savedBusiness == nil ? "bookmark" : "bookmark.fill")
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .slate))
            .disabled(isSaving)
        }

        if let url = webURL(company.websiteURL) {
            Link(destination: url) {
                Label("Website", systemImage: "arrow.up.right")
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .cyan))
        }
    }

    private var saveActionTitle: String {
        if masterDataManager.currentCompany != nil {
            return savedBusiness == nil ? "Save as Associate" : "Remove Associate"
        }
        return savedBusiness == nil ? "Save Business" : "Unsave Business"
    }

    private var servicesSection: some View {
        WorkspacePanel(title: "Services", systemImage: "checklist") {
            if services.isEmpty {
                Text("No services listed.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), alignment: .leading)], alignment: .leading, spacing: 8) {
                    ForEach(services, id: \.self) { service in
                        Label(service, systemImage: "checkmark.circle")
                            .font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .modifier(WorkspaceInputSurface())
                    }
                }
            }
        }
    }

    private var serviceAreaSection: some View {
        WorkspacePanel(title: "Service Area", systemImage: "mappin.and.ellipse") {
            if zipCodes.isEmpty {
                Text("No service ZIP codes listed.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                WorkspaceDetailField(title: "ZIP Codes", value: zipCodes.joined(separator: ", "))
                if !VM.mapLocations.isEmpty {
                    Map(coordinateRegion: $VM.mapRegion, annotationItems: VM.mapLocations) { location in
                        MapMarker(coordinate: location.coordinate, tint: .blue)
                    }
                    .frame(height: 210)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                } else if VM.geocodeError != nil {
                    Text("The map is temporarily unavailable.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var reviewsSection: some View {
        WorkspacePanel(title: "Reviews", systemImage: "star") {
            if VM.isLoadingReviews {
                ProgressView("Loading reviews…")
            }
            ForEach(VM.reviews) { review in
                VStack(alignment: .leading, spacing: 5) {
                    Text(review.reviewerName).font(.subheadline.weight(.semibold))
                    Label("\(review.rating.formatted()) out of 5", systemImage: "star.fill")
                        .foregroundStyle(WorkspaceTone.amber.foreground(in: colorScheme))
                    Text(review.description).font(.subheadline)
                    Text(review.createdAt.formatted(date: .abbreviated, time: .omitted))
                        .foregroundStyle(.secondary)
                    if review.verified {
                        Label("Verified", systemImage: "checkmark.seal")
                            .foregroundStyle(WorkspaceTone.emerald.foreground(in: colorScheme))
                    }
                }
                .font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(WorkspaceInputSurface())
            }
        }
    }

    @MainActor
    private func toggleSavedBusiness() async {
        guard !isSaving, !isOwnCompany, let user = masterDataManager.user else { return }
        let business = AssociatedBusiness(companyId: company.id, companyName: company.name)
        let existing = savedBusiness
        isSaving = true
        actionError = nil
        defer { isSaving = false }

        do {
            if let currentCompany = masterDataManager.currentCompany {
                if let existing {
                    try await VM.deleteAssociatedBusinessToCompany(companyId: currentCompany.id, businessId: existing.id)
                } else {
                    try await VM.saveAssociatedBusinessToCompany(companyId: currentCompany.id, business: business)
                }
                try await VM.getAssociatedBuisnesses(companyId: currentCompany.id)
            } else {
                if let existing {
                    try await VM.deleteAssociatedBusinessToCompany(userId: user.id, businessId: existing.id)
                } else {
                    try await VM.saveAssociatedBusinessToUser(userId: user.id, business: business)
                }
                try await VM.getSavedCompanies(userId: user.id)
            }
        } catch {
            actionError = error.userFacingMessage
        }
    }

    private func webURL(_ value: String) -> URL? {
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host != nil else { return nil }
        return url
    }
}
