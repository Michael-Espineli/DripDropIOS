//
//  InviteExistingTechView.swift
//  DripDrop
//
//  Created by Michael Espineli on 8/24/24.
//

import SwiftUI

struct InviteExistingTechView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel: InviteExistingTechViewModel

    @State private var selectedUser: DBUser?
    @State private var selectedRoleID = ""
    @State private var workerType: WorkerTypeEnum = .employee
    @State private var inviteCode = UUID().uuidString
    @State private var isLoadingRoles = true
    @State private var isSearching = false
    @State private var lastSearch: String?
    @State private var isSending = false
    @State private var showError = false
    @State private var errorMessage = ""

    init(dataService: any ProductionDataServiceProtocol) {
        _viewModel = StateObject(wrappedValue: InviteExistingTechViewModel(dataService: dataService))
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "Invite User", systemImage: "person.badge.plus", subtitle: "With the app")
                if let selectedUser {
                    selectedUserPanel(selectedUser)
                    UserInviteAccessPanel(
                        roles: viewModel.roleList,
                        isLoading: isLoadingRoles,
                        selectedRoleID: $selectedRoleID,
                        workerType: $workerType
                    )
                    UserInviteCodePanel(code: inviteCode)
                } else {
                    searchPanel
                    searchResults
                }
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
                if selectedUser != nil {
                    UserInviteSubmitButton(
                        isSending: isSending,
                        canSend: !isLoadingRoles && !selectedRoleID.isEmpty,
                        action: sendInvite
                    )
                } else {
                    Button(action: search) {
                        if isSearching {
                            HStack(spacing: 8) {
                                ProgressView().tint(.white)
                                Text("Searching…")
                            }
                        } else {
                            Label("Search", systemImage: "magnifyingglass")
                        }
                    }
                    .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                    .disabled(isSearching || searchTerm.isEmpty)
                }
            }
        }
        .interactiveDismissDisabled(isSending)
        .task(id: masterDataManager.currentCompany?.id) {
            await loadCompanyAccess()
        }
        .alert("Couldn’t Complete Request", isPresented: $showError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(errorMessage)
        }
    }

    private var searchTerm: String {
        viewModel.searchTerm.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var searchPanel: some View {
        WorkspacePanel(title: "Find an App User", systemImage: "magnifyingglass") {
            TextField("Search by email", text: $viewModel.searchTerm)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit(search)
                .modifier(WorkspaceInputSurface())
        }
    }

    @ViewBuilder
    private var searchResults: some View {
        if lastSearch == searchTerm && !isSearching {
            WorkspacePanel(title: "Search Results", systemImage: "person.2") {
                if viewModel.userList.isEmpty {
                    Text("No users found.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(viewModel.userList) { user in
                        let isMember = viewModel.currentUsers.contains { $0.userId == user.id }
                        Button {
                            selectedUser = user
                        } label: {
                            HStack {
                                userIdentity(user)
                                Spacer(minLength: 8)
                                if isMember {
                                    Text("Already Added")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                } else {
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .modifier(WorkspaceInputSurface())
                        }
                        .buttonStyle(.plain)
                        .disabled(isMember || isLoadingRoles)
                    }
                }
            }
        }
    }

    private func userIdentity(_ user: DBUser) -> some View {
        let name = "\(user.firstName) \(user.lastName)".trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 3) {
            Text(name.isEmpty ? "App user" : name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            Text(user.email)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func selectedUserPanel(_ user: DBUser) -> some View {
        WorkspacePanel(title: "Selected User", systemImage: "person.crop.rectangle") {
            userIdentity(user)

            Button {
                selectedUser = nil
            } label: {
                Label("Change User", systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle())
        }
    }

    private func loadCompanyAccess() async {
        selectedRoleID = ""
        selectedUser = nil
        isLoadingRoles = true
        defer { isLoadingRoles = false }
        guard let company = masterDataManager.currentCompany else { return }

        do {
            try await viewModel.onLoad(companyId: company.id)
            selectedRoleID = viewModel.roleList.last?.id ?? ""
        } catch {
            showRequestError(error)
        }
    }

    private func search() {
        let term = searchTerm
        guard !term.isEmpty, !isSearching else { return }
        isSearching = true
        lastSearch = nil
        Task {
            defer { isSearching = false }
            do {
                try await viewModel.search(term: term)
                lastSearch = term
            } catch {
                showRequestError(error)
            }
        }
    }

    private func sendInvite() {
        guard !isSending, let company = masterDataManager.currentCompany, let user = selectedUser,
              let role = viewModel.roleList.first(where: { $0.id == selectedRoleID }) else { return }
        isSending = true

        Task {
            defer { isSending = false }

            do {
                try await viewModel.createInviteForExistingUser(
                    companyId: company.id,
                    invite: Invite(
                        id: inviteCode,
                        userId: user.id,
                        firstName: user.firstName,
                        lastName: user.lastName,
                        email: user.email,
                        companyName: company.name,
                        companyId: company.id,
                        roleId: role.id,
                        roleName: role.name,
                        status: InviteStatusValue.pending.rawValue,
                        workerType: workerType,
                        currentUser: true
                    )
                )
                dismiss()
            } catch {
                showRequestError(error)
            }
        }
    }

    private func showRequestError(_ error: Error) {
        errorMessage = error.userFacingMessage
        showError = true
    }
}

#Preview {
    InviteExistingTechView(dataService: MockDataService())
}
