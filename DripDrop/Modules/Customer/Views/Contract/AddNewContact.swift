//
//  AddNewContact.swift
//  DripDrop
//
//  Created by Michael Espineli on 6/30/24.
//

import SwiftUI

struct AddNewContact: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var viewModel: ChangeContactViewModel

    private let serviceLocation: ServiceLocation
    @FocusState private var focusedField: NewContactFormLabels?
    @State private var name = ""
    @State private var phoneNumber = ""
    @State private var email = ""
    @State private var notes = ""
    @State private var isSaving = false
    @State private var alertMessage = ""
    @State private var showAlert = false

    init(dataService: any ProductionDataServiceProtocol, serviceLocation: ServiceLocation) {
        self.serviceLocation = serviceLocation
        _viewModel = StateObject(wrappedValue: ChangeContactViewModel(dataService: dataService))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "Add Contact", systemImage: "person.crop.circle.badge.plus")
                WorkspacePanel(title: "Contact Details", systemImage: "person.text.rectangle") {
                    WorkspaceEditField(title: "Name") {
                        TextField("Name", text: $name)
                            .textContentType(.name)
                            .focused($focusedField, equals: .name)
                            .submitLabel(.next)
                    }
                    WorkspaceEditField(title: "Phone Number") {
                        TextField("Phone number", text: $phoneNumber)
                            .keyboardType(.phonePad)
                            .textContentType(.telephoneNumber)
                            .focused($focusedField, equals: .phoneNumber)
                            .submitLabel(.next)
                    }
                    WorkspaceEditField(title: "Email") {
                        TextField("Email address", text: $email)
                            .keyboardType(.emailAddress)
                            .textContentType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focusedField, equals: .email)
                            .submitLabel(.next)
                    }
                    WorkspaceEditField(title: "Notes") {
                        TextField("Notes", text: $notes, axis: .vertical)
                            .lineLimit(2...5)
                            .focused($focusedField, equals: .notes)
                            .submitLabel(.done)
                    }
                }
            }
            .padding(14)
            .disabled(isSaving)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: isSaving ? nil : { dismiss() }) {
                Button {
                    Task { await saveContact() }
                } label: {
                    if isSaving {
                        HStack {
                            ProgressView().tint(.white)
                            Text("Saving…")
                        }
                    } else {
                        Label("Add Contact", systemImage: "plus")
                    }
                }
                .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                .disabled(isSaving || masterDataManager.currentCompany == nil)
            }
        }
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(isSaving)
        .onSubmit {
            switch focusedField {
            case .name: focusedField = .phoneNumber
            case .phoneNumber: focusedField = .email
            case .email: focusedField = .notes
            case .notes: Task { await saveContact() }
            case nil: break
            }
        }
        .alert(alertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) {}
        }
    }

    private func saveContact() async {
        guard !isSaving, let companyID = masterDataManager.currentCompany?.id else { return }
        isSaving = true
        defer { isSaving = false }

        do {
            try await viewModel.addNewCustomerContact(
                companyId: companyID,
                customerId: serviceLocation.customerId,
                contact: Contact(id: UUID().uuidString, name: name, phoneNumber: phoneNumber, email: email, notes: notes)
            )
            focusedField = nil
            name = ""
            phoneNumber = ""
            email = ""
            notes = ""
            alertMessage = "Contact added"
        } catch {
            alertMessage = error.userFacingMessage
        }
        showAlert = true
    }
}
