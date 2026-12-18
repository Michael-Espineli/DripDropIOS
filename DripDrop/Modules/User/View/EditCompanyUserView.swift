//
//  EditCompanyUserView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 5/19/24.
//

import SwiftUI

struct EditCompanyUserView: View {
    private enum RoleLoadState {
        case loading
        case loaded
        case failed(String)
    }

    @EnvironmentObject var masterDataManager : MasterDataManager
    @Environment(\.dismiss) private var dismiss

    @StateObject var VM : EditTechViewModel
    private let companyUser: CompanyUser
    private let onSave: (CompanyUser) -> Void

    init(dataService: any ProductionDataServiceProtocol, tech: CompanyUser, onSave: @escaping (CompanyUser) -> Void) {
        _VM = StateObject(wrappedValue: EditTechViewModel(dataService: dataService))
        companyUser = tech
        self.onSave = onSave
        _selectedRoleId = State(initialValue: tech.roleId)
        _status = State(initialValue: tech.status)
        _workerType = State(initialValue: tech.workerType)
    }

    @State private var selectedRoleId: String
    @State private var status: CompanyUserStatus
    @State private var workerType: WorkerTypeEnum

    @State var showAlert:Bool = false
    @State var alertMessage:String = ""
    @State private var isSaving = false
    @State private var roleLoadState = RoleLoadState.loading
    @State private var roleLoadRetry = UUID()

    var body: some View {
        NavigationStack {
            ZStack {
                Color.listColor.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        editHeaderCard
                        assignmentCard
                        userInfoCard
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                    .disabled(isSaving)
                }
            }
            .navigationTitle("Edit Team Member")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                WorkspaceEditActions(
                    isSaving: isSaving,
                    canSave: canSave,
                    cancel: { dismiss() }
                ) {
                    Task { await saveChanges() }
                }
            }
        }
        .interactiveDismissDisabled(isSaving)
        .task(id: companyUser.userId) {
            await VM.loadProfile(userId: companyUser.userId)
        }
        .task(id: [masterDataManager.currentCompany?.id, roleLoadRetry.uuidString]) {
            await loadRoles()
        }
        .alert(alertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) { }
        }
    }

    private var hasChanges: Bool {
        companyUser.roleId != selectedRoleId ||
        companyUser.status != status ||
        companyUser.workerType != workerType
    }

    private var roleOptions: [Role] {
        guard let company = masterDataManager.currentCompany, let user = masterDataManager.user else { return [] }
        if company.ownerId == user.id { return VM.roleList }
        guard companyUser.userId != user.id, let actingRole = masterDataManager.role else { return [] }
        return VM.roleList.filter { actingRole.canDelegate($0) }
    }

    private var selectedRole: Role? {
        roleOptions.first { $0.id == selectedRoleId }
    }

    private var canSave: Bool {
        hasChanges && masterDataManager.currentCompany != nil &&
            (selectedRoleId == companyUser.roleId || selectedRole != nil)
    }

    private var editHeaderCard: some View {
        HStack(alignment: .top, spacing: 12) {
            userAvatar

            VStack(alignment: .leading, spacing: 5) {
                Text(companyUser.userName.isEmpty ? "Team Member" : companyUser.userName)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Text(companyUser.roleName.isEmpty ? "No role assigned" : companyUser.roleName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text("Created \(fullDate(date: companyUser.dateCreated))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .editCompanyUserCard(light: .regularMaterial)
    }

    private var assignmentCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Role & Access", systemImage: "person.badge.key")
                .font(.headline.weight(.semibold))

            VStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Role")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    roleControl
                }
                .editCompanyUserControl()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Worker Type")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Picker("Worker Type", selection: $workerType) {
                        ForEach(WorkerTypeEnum.allCases, id: \.self) { type in
                            Text(type.rawValue.isEmpty ? "Not Assigned" : type.rawValue).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .editCompanyUserControl()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Status")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Picker("Status", selection: $status) {
                        ForEach([CompanyUserStatus.active, .pending, .past], id: \.self) { status in
                            Text(status.rawValue).tag(status)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .editCompanyUserControl()
            }
        }
        .editCompanyUserCard(light: BackgroundStyle())
    }

    @ViewBuilder
    private var roleControl: some View {
        let currentRoleName = companyUser.roleName.isEmpty ? "No role assigned" : companyUser.roleName
        let options = roleOptions

        if case .loaded = roleLoadState, options.contains(where: { $0.id != companyUser.roleId }) {
            Picker("Role", selection: $selectedRoleId) {
                if !options.contains(where: { $0.id == companyUser.roleId }) {
                    Text(currentRoleName).tag(companyUser.roleId)
                }
                ForEach(options) { role in
                    Text(role.name.isEmpty ? "Unnamed Role" : role.name).tag(role.id)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(currentRoleName)
                .font(.subheadline)

            switch roleLoadState {
            case .loading:
                ProgressView("Loading roles…")
                    .font(.caption)
            case .loaded:
                Text("No other roles are available to assign.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .failed(let message):
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Retry Roles") { roleLoadRetry = UUID() }
                    .font(.caption.weight(.semibold))
            }
        }
    }

    private func loadRoles() async {
        guard let companyId = masterDataManager.currentCompany?.id else { return }
        roleLoadState = .loading
        do {
            try await VM.loadRoles(companyId: companyId)
            roleLoadState = .loaded
        } catch {
            guard !Task.isCancelled else { return }
            roleLoadState = .failed("Couldn’t load company roles. \(error.userFacingMessage)")
        }
    }

    private var userInfoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Profile", systemImage: "person.text.rectangle")
                .font(.headline.weight(.semibold))

            if let dbuser = VM.user {
                profileRow(title: "Email", value: dbuser.email, systemImage: "envelope")
                profileRow(title: "Bio", value: dbuser.bio ?? "No bio provided.", systemImage: "text.alignleft")
                profileRow(title: "Phone", value: "+(619)490-6830", systemImage: "phone")
            } else {
                Text("Profile details are unavailable.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .editCompanyUserCard(light: BackgroundStyle())
    }

    @ViewBuilder
    private var userAvatar: some View {
        if let urlString = VM.user?.photoUrl, let url = URL(string: urlString) {
            AsyncImage(url: url) { image in
                image
                    .resizable()
                    .scaledToFill()
            } placeholder: {
                Image(systemName:"person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.secondary)
            }
            .frame(width: 58, height: 58)
            .clipShape(Circle())
        } else {
            Image(systemName:"person.crop.circle.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.secondary)
                .frame(width: 58, height: 58)
        }
    }

    private func profileRow(title: String, value: String, systemImage: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .background(.thinMaterial, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(value.isEmpty ? "-" : value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    @MainActor
    private func saveChanges() async {
        guard !isSaving, canSave, let company = masterDataManager.currentCompany else { return }
        isSaving = true
        defer { isSaving = false }

        do {
            let savedUser = try await VM.updateCompanyUser(
                companyId: company.id,
                user: companyUser,
                role: selectedRole,
                status: status,
                workerType: workerType
            )

            onSave(savedUser)
            dismiss()
        } catch {
            alertMessage = error.userFacingMessage
            showAlert = true
            print(error)
        }
    }
}

private extension View {
    func editCompanyUserCard<LightStyle: ShapeStyle>(light: LightStyle) -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                WorkspaceCardBackground(light: light),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
    }

    func editCompanyUserControl() -> some View {
        self
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct EditCompanyUserView_Previews: PreviewProvider {
    static var previews: some View {
        EditCompanyUserView(dataService: MockDataService(), tech: CompanyUser(id: "", userId: "", userName: "", roleId: "", roleName: "", dateCreated: Date(), status: .active, workerType: .contractor)) { _ in }
    }
}
