//
//  InviteNewTechView.swift
//  BuisnessSide
//
//  Created by Michael Espineli on 12/7/23.
//

import SwiftUI

struct InviteNewTechView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @Environment(\.dismiss) private var dismiss
    @StateObject private var inviteVM = InviteViewModel()
    @StateObject private var roleVM = RoleViewModel()

    @State private var firstName = ""
    @State private var lastName = ""
    @State private var email = ""
    @State private var selectedRoleID = ""
    @State private var inviteCode = UUID().uuidString
    @State private var isLoadingRoles = true
    @State private var isSending = false
    @State private var showError = false
    @State private var errorMessage = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "Invite User", systemImage: "person.badge.plus", subtitle: "Without the app")

                WorkspacePanel(title: "User Details", systemImage: "person.crop.rectangle") {
                    TextField("First name", text: $firstName)
                        .textContentType(.givenName)
                        .modifier(WorkspaceInputSurface())
                    TextField("Last name", text: $lastName)
                        .textContentType(.familyName)
                        .modifier(WorkspaceInputSurface())
                    TextField("Email", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .modifier(WorkspaceInputSurface())
                }

                UserInviteAccessPanel(
                    roles: roleVM.roleList,
                    isLoading: isLoadingRoles,
                    selectedRoleID: $selectedRoleID
                )
                UserInviteCodePanel(code: inviteCode)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .disabled(isSending)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: isSending ? nil : { dismiss() }) {
                UserInviteSubmitButton(isSending: isSending, canSend: canSend, action: sendInvite)
            }
        }
        .interactiveDismissDisabled(isSending)
        .task(id: masterDataManager.currentCompany?.id) {
            await loadRoles()
        }
        .alert("Couldn’t Invite User", isPresented: $showError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(errorMessage)
        }
    }

    private var canSend: Bool {
        masterDataManager.currentCompany != nil && !isLoadingRoles &&
            !selectedRoleID.isEmpty && [firstName, lastName, email].allSatisfy {
                !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
    }

    private func loadRoles() async {
        selectedRoleID = ""
        isLoadingRoles = true
        defer { isLoadingRoles = false }
        guard let company = masterDataManager.currentCompany else { return }

        do {
            try await roleVM.getAllCompanyRoles(companyId: company.id)
            selectedRoleID = roleVM.roleList.last?.id ?? ""
        } catch {
            errorMessage = error.userFacingMessage
            showError = true
        }
    }

    private func sendInvite() {
        guard canSend, !isSending, let company = masterDataManager.currentCompany,
              let role = roleVM.roleList.first(where: { $0.id == selectedRoleID }) else { return }
        isSending = true

        Task {
            defer { isSending = false }
            do {
                try await inviteVM.createInvite(invite: Invite(
                    id: inviteCode,
                    userId: "",
                    firstName: firstName.trimmingCharacters(in: .whitespacesAndNewlines),
                    lastName: lastName.trimmingCharacters(in: .whitespacesAndNewlines),
                    email: email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                    companyName: company.name,
                    companyId: company.id,
                    roleId: role.id,
                    roleName: role.name,
                    status: InviteStatusValue.pending.rawValue,
                    workerType: .employee,
                    currentUser: false
                ))
                dismiss()
            } catch {
                errorMessage = error.userFacingMessage
                showError = true
            }
        }
    }
}

struct UserInviteAccessPanel: View {
    let roles: [Role]
    let isLoading: Bool
    @Binding var selectedRoleID: String
    var workerType: Binding<WorkerTypeEnum>? = nil

    var body: some View {
        WorkspacePanel(title: "Company Access", systemImage: "person.badge.key") {
            if isLoading {
                ProgressView("Loading roles…")
            } else if roles.isEmpty {
                Text("No company roles are available.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                LabeledContent("Role") {
                    Picker("Role", selection: $selectedRoleID) {
                        ForEach(roles) { role in
                            Text(role.name).tag(role.id)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                .modifier(WorkspaceInputSurface())
            }

            if let workerType {
                LabeledContent("Worker Type") {
                    Picker("Worker Type", selection: workerType) {
                        Text(WorkerTypeEnum.employee.rawValue).tag(WorkerTypeEnum.employee)
                        Text(WorkerTypeEnum.contractor.rawValue).tag(WorkerTypeEnum.contractor)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                .modifier(WorkspaceInputSurface())
            } else {
                LabeledContent("Worker Type", value: WorkerTypeEnum.employee.rawValue)
                    .modifier(WorkspaceInputSurface())
            }
        }
    }
}

struct UserInviteCodePanel: View {
    let code: String

    var body: some View {
        WorkspacePanel(title: "Invite Code", systemImage: "key") {
            Text(code)
                .font(.footnote.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(WorkspaceInputSurface())
        }
    }
}

struct UserInviteSubmitButton: View {
    let isSending: Bool
    let canSend: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if isSending {
                HStack(spacing: 8) {
                    ProgressView().tint(.white)
                    Text("Sending…")
                }
            } else {
                Label("Send Invite", systemImage: "paperplane")
            }
        }
        .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
        .disabled(isSending || !canSend)
    }
}
