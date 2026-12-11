//
//  CreateCompanyView.swift
//  DripDrop
//
//  Created by Michael Espineli on 1/27/26.
//


import SwiftUI

struct CreateCompanyView: View {
    init(dataService: any ProductionDataServiceProtocol) {
        _vm = StateObject(wrappedValue: CreateCompanyViewModel(dataService: dataService))
    }
    @StateObject private var vm : CreateCompanyViewModel
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var navigationManger : NavigationStateManager
    @EnvironmentObject var dataService : ProductionDataService
    @EnvironmentObject var masterDataManager : MasterDataManager

    // If you support navigation to a dashboard, inject a callback or use a NavigationStack
    var onSuccessNavigate: ((String) -> Void)?

    // Services equivalent to your React options
    private let availableServices: [ServiceOption] = [
        .init(value: "pool_cleaning", label: "Pool Cleaning"),
        .init(value: "equipment_repair", label: "Equipment Repair"),
        .init(value: "chemical_balancing", label: "Chemical Balancing"),
        .init(value: "leak_detection", label: "Leak Detection"),
        .init(value: "pool_inspection", label: "Pool Inspection")
    ]

    @State private var showServicesPicker = false
    @State private var addressQuery = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "Create Company", systemImage: "building.2")
                Text("All companies start on the Free plan.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if !vm.errorMessage.isEmpty {
                    let succeeded = vm.errorMessage == "Successfully Created Company"
                    Label(vm.errorMessage, systemImage: succeeded ? "checkmark.circle" : "exclamationmark.circle")
                        .font(.subheadline)
                        .foregroundStyle(succeeded ? Color.poolGreen : Color.poolRed)
                        .modifier(WorkspacePanelSurface())
                }

                companyDetails
                serviceDetails
            }
            .padding(14)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
            .disabled(vm.isLoading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(vm.isLoading)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: vm.isLoading ? nil : { dismiss() }) {
                Button {
                    Task { await vm.submit(dbUser: masterDataManager.user) }
                } label: {
                    if vm.isLoading {
                        HStack {
                            ProgressView().tint(.white)
                            Text("Creating Company…")
                        }
                    } else {
                        Label("Create Company", systemImage: "plus")
                    }
                }
                .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                .disabled(vm.isLoading)
            }
        }
        .sheet(isPresented: $showServicesPicker) {
            MultiSelectServicesView(
                allOptions: availableServices,
                selected: $vm.selectedServices
            )
        }
        .onChange(of: vm.didSucceed, perform: { success in
            print("[CreateCompanyView][vm.didSucceed] Sucess")
            guard success, let id = vm.recentlySelectedCompanyId else { return }
            // Navigate or dismiss + callback
            print("[CreateCompanyView][vm.didSucceed] Sucess 2")
            onSuccessNavigate?(id)
            if let user = masterDataManager.user {
//                vm.updateRecentlySelectedCompany(user: user,companyId: id)
//                masterDataManager.currentCompany = vm.newCompany
                navigationManger.goBack()
            }
        })
//        .onChange(of: vm.didSucceed) { _, success in
//            guard success, let id = vm.recentlySelectedCompanyId else { return }
//            // Navigate or dismiss + callback
//            onSuccessNavigate?(id)
//        }
    }
    private var companyDetails: some View {
        WorkspacePanel(title: "Company Details", systemImage: "building.2") {
            WorkspaceEditField(title: "Company Name") {
                TextField("Company name", text: $vm.name)
                    .textContentType(.organizationName)
                    .textInputAutocapitalization(.words)
            }
            AddressAutocompleteView(text: $addressQuery, selectedAddress: $vm.address,
                                    placeholder: "Search company address", horizontalInset: 0, clearsSelectionOnEdit: true)
                .zIndex(1)
            WorkspaceEditField(title: "Phone Number") {
                PhoneNumberField("Phone number", text: $vm.phoneNumber, showsValidation: true)
            }
            WorkspaceEditField(title: "Email") {
                TextField("Email address", text: $vm.email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            Button("Use My Email") { vm.useUserEmail() }
                .buttonStyle(WorkspaceOutlinedButtonStyle())

            websiteField("Website URL (Optional)", binding: $vm.websiteURL, keyPath: \.websiteURL)
            websiteField("Yelp URL (Optional)", binding: $vm.yelpURL, keyPath: \.yelpURL)
        }
    }

    private var serviceDetails: some View {
        WorkspacePanel(title: "Services", systemImage: "checklist") {
            WorkspaceEditField(title: "Service ZIP Codes") {
                TextField("e.g., 90210, 10001", text: $vm.serviceZipCodes)
                    .keyboardType(.numbersAndPunctuation)
                    .accessibilityHint("Separate ZIP codes with commas.")
            }

            Button {
                showServicesPicker = true
            } label: {
                HStack {
                    Text(vm.selectedServices.isEmpty ? "Select Services" : vm.selectedServices.map(\.label).joined(separator: ", "))
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.secondary)
                }
                .modifier(WorkspaceInputSurface())
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func websiteField(_ title: String, binding: Binding<String>,
                              keyPath: ReferenceWritableKeyPath<CreateCompanyViewModel, String>) -> some View {
        WorkspaceEditField(title: title) {
            HStack(spacing: 8) {
                TextField("https://", text: binding)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)

                Button {
                    Task { await vm.paste(into: keyPath) }
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .frame(minWidth: 36, minHeight: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Paste \(title)")
            }
        }
    }

}

struct MultiSelectServicesView: View {
    let allOptions: [ServiceOption]
    @Binding var selected: [ServiceOption]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(allOptions) { option in
                    let isSelected = selected.contains(option)
                    Button {
                        if isSelected {
                            selected.removeAll { $0 == option }
                        } else {
                            selected.append(option)
                        }
                    } label: {
                        HStack {
                            Text(option.label)
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .foregroundColor(.accentColor)
                            }
                        }
                    }
                    .listRowBackground(Rectangle().fill(WorkspaceCardBackground(light: BackgroundStyle())))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.listColor.ignoresSafeArea())
            .navigationTitle("Select Services")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
