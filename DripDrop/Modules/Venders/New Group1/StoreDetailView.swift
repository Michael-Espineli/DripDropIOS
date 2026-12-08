//
//  StoreDetailView.swift
//  Pool-Sec-Mac-V2
//
//  Created by Michael Espineli on 7/28/23.
//

import SwiftUI
import MapKit

struct StoreDetailView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var storeVM = StoreViewModel()
    @State private var isLoading = false
    @State private var hasError = false

    let store: Vender

    private var locality: String {
        [store.address.city, store.address.state, store.address.zip]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WorkspaceIdentityHeader(
                    title: store.name.flatMap { $0.isEmpty ? nil : $0 } ?? "Unnamed vendor",
                    eyebrow: "Vendor",
                    subtitle: locality,
                    systemImage: "storefront"
                )
                purchaseSummary
                location
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Vendor Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem {
                NavigationLink {
                    EditStoreView()
                } label: {
                    Label("Edit Vendor", systemImage: "pencil")
                }
            }
        }
        .task(id: [masterDataManager.currentCompany?.id ?? "", store.id]) {
            guard let companyID = masterDataManager.currentCompany?.id else { return }
            isLoading = true
            hasError = false
            defer { isLoading = false }

            do {
                try await storeVM.getStoreInfo(companyId: companyID, vender: store)
            } catch {
                if !Task.isCancelled { hasError = true }
            }
        }
    }

    private var purchaseSummary: some View {
        WorkspacePanel(title: "Purchasing Summary", systemImage: "cart") {
            if isLoading {
                ProgressView("Loading vendor totals…")
            } else if hasError {
                Label("Vendor totals are unavailable.", systemImage: "exclamationmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .topLeading)], alignment: .leading, spacing: 12) {
                    WorkspaceDetailField(title: "Money Spent", value: storeVM.moneySpentAtVender.map { PurchaseMoneyFormatter.string(fromStoredCents: $0) } ?? "")
                    WorkspaceDetailField(title: "Items Purchased", value: storeVM.itemsPurchasedAtVender.map { $0.formatted() } ?? "")
                    WorkspaceDetailField(title: "Database Items", value: storeVM.dataBaseItemsAtVender.map { $0.formatted() } ?? "")
                }
            }

            WorkspaceDetailField(title: "Vendor ID", value: store.id)
        }
    }

    private var location: some View {
        WorkspacePanel(title: "Location & Contact", systemImage: "mappin.and.ellipse") {
            WorkspaceDetailField(
                title: "Address",
                value: [store.address.streetAddress, locality].filter { !$0.isEmpty }.joined(separator: ", ")
            )

            if let phone = store.phoneNumber, !phone.isEmpty {
                WorkspaceDetailField(title: "Phone", value: phone)
            }
            if let email = store.email, !email.isEmpty {
                WorkspaceDetailField(title: "Email", value: email)
            }

            if store.address.latitude != 0 || store.address.longitude != 0 {
                BackGroundMapView(coordinates: CLLocationCoordinate2D(
                    latitude: store.address.latitude,
                    longitude: store.address.longitude
                ))
                .frame(height: 180)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }
}
