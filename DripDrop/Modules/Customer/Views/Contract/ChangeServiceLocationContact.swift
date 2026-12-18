//
//  ChangeServiceLocationContact.swift
//  DripDrop
//
//  Created by Michael Espineli on 6/30/24.
//

import SwiftUI

struct ChangeServiceLocationContact: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var viewModel: ChangeContactViewModel

    private let dataService: any ProductionDataServiceProtocol
    private let serviceLocation: ServiceLocation
    private let onContactChanged: (Contact) -> Void

    @State private var showAddContact = false
    @State private var isLoading = false
    @State private var loadError: String?
    @State private var savingContactID: Contact.ID?
    @State private var saveError = ""
    @State private var showSaveError = false

    init(
        dataService: any ProductionDataServiceProtocol,
        serviceLocation: ServiceLocation,
        onContactChanged: @escaping (Contact) -> Void
    ) {
        self.dataService = dataService
        self.serviceLocation = serviceLocation
        self.onContactChanged = onContactChanged
        _viewModel = StateObject(wrappedValue: ChangeContactViewModel(dataService: dataService))
    }

    private var availableContacts: [Contact] {
        viewModel.contactList.filter { $0.id != serviceLocation.mainContact.id }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(
                    title: "Change Contact",
                    systemImage: "person.crop.circle",
                    subtitle: serviceLocation.nickName
                )
                WorkspacePanel(title: "Current Contact", systemImage: "person.crop.circle.badge.checkmark") {
                    ContactInfo(contact: serviceLocation.mainContact)
                }
                WorkspacePanel(title: "Saved Contacts", systemImage: "person.2") {
                    if isLoading {
                        ProgressView("Loading contacts…")
                            .font(.subheadline)
                    } else if let loadError {
                        Text(loadError)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("Retry", systemImage: "arrow.clockwise") {
                            Task { await loadContacts() }
                        }
                        .buttonStyle(WorkspaceOutlinedButtonStyle())
                    } else if availableContacts.isEmpty {
                        Text("No other contacts saved for this customer.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(availableContacts) { contact in
                            contactButton(contact)
                        }
                    }
                }
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: savingContactID == nil ? { dismiss() } : nil) {
                Button {
                    showAddContact = true
                } label: {
                    Label("Add Contact", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(WorkspaceOutlinedButtonStyle())
                .disabled(isLoading || savingContactID != nil || masterDataManager.currentCompany == nil)
            }
        }
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(savingContactID != nil)
        .task { await loadContacts() }
        .refreshable { await loadContacts() }
        .sheet(isPresented: $showAddContact, onDismiss: {
            Task { await loadContacts() }
        }) {
            AddNewContact(dataService: dataService, serviceLocation: serviceLocation)
        }
        .alert("Couldn’t update contact", isPresented: $showSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError)
        }
    }

    private func contactButton(_ contact: Contact) -> some View {
        Button {
            Task { await selectContact(contact) }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                ContactInfo(contact: contact)

                if savingContactID == contact.id {
                    ProgressView()
                } else {
                    Image(systemName: "arrow.right.circle")
                        .font(.headline)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 24)
            .modifier(WorkspaceInputSurface())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Set as the main contact for this location")
        .disabled(savingContactID != nil)
    }

    private func loadContacts() async {
        guard !isLoading, savingContactID == nil, let companyID = masterDataManager.currentCompany?.id else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            try await viewModel.getCustomerContacts(
                companyId: companyID,
                customerId: serviceLocation.customerId,
                serviceLocationId: serviceLocation.id
            )
            loadError = nil
        } catch {
            loadError = error.userFacingMessage
        }
    }

    private func selectContact(_ contact: Contact) async {
        guard !isLoading, savingContactID == nil, let companyID = masterDataManager.currentCompany?.id else { return }
        savingContactID = contact.id
        defer { savingContactID = nil }

        do {
            try await viewModel.changeServiceLocationContact(
                companyId: companyID,
                serviceLocationId: serviceLocation.id,
                contact: contact
            )
            dismiss()
            onContactChanged(contact)
        } catch {
            saveError = error.userFacingMessage
            showSaveError = true
        }
    }
}
