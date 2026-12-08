//
//  AddNewStoreView.swift
//  Pool-Secretary-V2
//
//  Created by Michael Espineli on 5/21/23.
//

import SwiftUI

struct AddNewVenderView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var viewModel = StoreViewModel()

    @State private var name = ""
    @State private var email = ""
    @State private var phoneNumber = ""
    @State private var streetAddress = ""
    @State private var city = ""
    @State private var state = ""
    @State private var zip = ""
    @State private var isSaving = false
    @State private var showError = false
    @State private var errorMessage = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "New Vendor", systemImage: "storefront")

                WorkspacePanel(title: "Vendor Details", systemImage: "person.crop.rectangle") {
                    TextField("Vendor name", text: $name)
                        .textContentType(.organizationName)
                        .modifier(WorkspaceInputSurface())
                    TextField("Phone number", text: $phoneNumber)
                        .textContentType(.telephoneNumber)
                        .keyboardType(.phonePad)
                        .modifier(WorkspaceInputSurface())
                    TextField("Email", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .modifier(WorkspaceInputSurface())
                }

                WorkspacePanel(title: "Address", systemImage: "mappin.and.ellipse") {
                    TextField("Street address", text: $streetAddress)
                        .textContentType(.streetAddressLine1)
                        .modifier(WorkspaceInputSurface())
                    TextField("City", text: $city)
                        .textContentType(.addressCity)
                        .modifier(WorkspaceInputSurface())
                    HStack {
                        TextField("State", text: $state)
                            .textContentType(.addressState)
                            .modifier(WorkspaceInputSurface())
                        TextField("ZIP code", text: $zip)
                            .textContentType(.postalCode)
                            .keyboardType(.numbersAndPunctuation)
                            .modifier(WorkspaceInputSurface())
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .disabled(isSaving)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: isSaving ? nil : { dismiss() }) {
                Button(action: saveVendor) {
                    if isSaving {
                        HStack(spacing: 8) {
                            ProgressView().tint(.white)
                            Text("Saving…")
                        }
                    } else {
                        Label("Save Vendor", systemImage: "checkmark")
                    }
                }
                .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                .disabled(isSaving || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .interactiveDismissDisabled(isSaving)
        .alert("Couldn’t Add Vendor", isPresented: $showError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(errorMessage)
        }
    }

    private func saveVendor() {
        guard !isSaving, let company = masterDataManager.currentCompany else { return }
        isSaving = true
        Task {
            defer { isSaving = false }

            do {
                try await viewModel.addNewStore(
                    companyId: company.id,
                    store: Vender(
                        id: UUID().uuidString,
                        name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                        email: email,
                        address: Address(
                            streetAddress: streetAddress, city: city, state: state, zip: zip,
                            latitude: 0, longitude: 0
                        ),
                        phoneNumber: phoneNumber
                    )
                )
                dismiss()
            } catch {
                errorMessage = error.userFacingMessage
                showError = true
            }
        }
    }
}
