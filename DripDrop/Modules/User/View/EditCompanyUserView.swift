//
//  EditCompanyUserView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 5/19/24.
//

import SwiftUI

struct EditCompanyUserView: View {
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
                    canSave: hasChanges && masterDataManager.currentCompany != nil,
                    cancel: { dismiss() }
                ) {
                    Task { await saveChanges() }
                }
            }
        }
        .interactiveDismissDisabled(isSaving)
        .task {
            if let company = masterDataManager.currentCompany{
                do {
                    try await VM.onFirstLoad(companyId: company.id,userId:companyUser.userId)
                } catch {
                    print("")
                    print("Edit Tech View Error")
                    print(error)
                    print("")

                }
            }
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

                    Picker("Role", selection: $selectedRoleId) {
                        if !VM.roleList.contains(where: { $0.id == companyUser.roleId }) {
                            Text(companyUser.roleName.isEmpty ? "Pick Role" : companyUser.roleName)
                                .tag(companyUser.roleId)
                        }
                        ForEach(VM.roleList) { role in
                            Text(role.name).tag(role.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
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

    private var userInfoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Profile", systemImage: "person.text.rectangle")
                .font(.headline.weight(.semibold))

            if let dbuser = VM.user {
                profileRow(title: "Email", value: dbuser.email, systemImage: "envelope")
                profileRow(title: "Bio", value: dbuser.bio ?? "No bio provided.", systemImage: "text.alignleft")
                profileRow(title: "Phone", value: "+(619)490-6830", systemImage: "phone")
            } else {
                Text("Profile details will appear after the user loads.")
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
        guard !isSaving, hasChanges, let company = masterDataManager.currentCompany else { return }
        isSaving = true
        defer { isSaving = false }

        do {
            let savedUser = try await VM.updateCompanyUser(
                companyId: company.id,
                user: companyUser,
                role: VM.roleList.first { $0.id == selectedRoleId },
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
