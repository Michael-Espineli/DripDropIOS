//
//  CompanyRoleEditView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 1/3/24.
//

import SwiftUI

struct CompanyRoleEditView: View {
    private struct PermissionAccess: Equatable {
        let isOwner: Bool
        let actingRole: Role?
    }

    private struct PreparedPermissions: Sendable {
        let permissions: [PermissionModel]
        let hierarchy: PermissionSelectionHelper.Hierarchy
    }

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var masterDataManager: MasterDataManager

    @StateObject private var permissionVM = PermissionViewModel()

    private let dataService: any ProductionDataServiceProtocol
    let role: Role
    private let onSaved: ((Role) -> Void)?

    init(dataService: any ProductionDataServiceProtocol, companyId: String? = nil, role: Role, onSaved: ((Role) -> Void)? = nil) {
        self.dataService = dataService
        self.role = role
        self.onSaved = onSaved
        _companyId = State(initialValue: companyId)
        _name = State(initialValue: role.name)
        _description = State(initialValue: role.description)
        _selectedPermissionList = State(initialValue: role.effectivePermissionIds)
    }

    @State private var companyId: String?
    @State private var preparedPermissions: PreparedPermissions?
    @State var selectedPermissionList: [String]
    @State var name: String
    @State var description: String
    @State private var isSaving = false
    @State var showAlert: Bool = false
    @State var alertMessage: String = ""

    @FocusState private var focusedField: String?

    private var permissionAccess: PermissionAccess {
        PermissionAccess(
            isOwner: masterDataManager.currentCompany?.ownerId == masterDataManager.user?.id,
            actingRole: masterDataManager.role
        )
    }

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 14) {
                    headerCard
                    roleDetailsCard
                    if let preparedPermissions {
                        permissionsCard(preparedPermissions)
                    } else {
                        ProgressView("Loading permissions…")
                            .modifier(WorkspacePanelSurface())
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .disabled(isSaving)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceEditActions(isSaving: isSaving,
                                 canSave: preparedPermissions != nil && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                 cancel: { dismiss() }, save: saveRole)
        }
        .interactiveDismissDisabled(isSaving)
        .navigationTitle("Edit Role")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: permissionAccess) { await preparePermissions(for: permissionAccess) }
        .onChange(of: masterDataManager.currentCompany?.id) { _, activeCompanyId in
            if activeCompanyId != companyId { dismiss() }
        }
        .alert(alertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) { }
        }
    }

    private func preparePermissions(for access: PermissionAccess) async {
        guard let activeCompanyId = masterDataManager.currentCompany?.id else { return }
        if companyId == nil { companyId = activeCompanyId }
        guard companyId == activeCompanyId else { return }
        preparedPermissions = nil
        let allPermissions = permissionVM.standrdPermissions
        let permissions = access.isOwner ? allPermissions : allPermissions.filter { permission in
            var candidate = role
            candidate.permissionIdList = [permission.id]
            return access.actingRole?.canDelegate(candidate) == true
        }
        let hierarchy = await Task.detached(priority: .userInitiated) {
            PermissionSelectionHelper.Hierarchy(permissions: permissions)
        }.value
        guard !Task.isCancelled, masterDataManager.currentCompany?.id == activeCompanyId, permissionAccess == access else { return }
        selectedPermissionList = PermissionSelectionHelper.normalizeSelection(selectedPermissionList, permissions: permissions)
        preparedPermissions = PreparedPermissions(permissions: permissions, hierarchy: hierarchy)
    }
}

// MARK: - Main Sections

extension CompanyRoleEditView {

    var headerCard: some View {
        WorkspaceCreateHeader(title: "Edit Role", systemImage: "person.badge.key", subtitle: role.name)
    }

    var roleDetailsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Role Details", systemImage: "info.circle")

            textInputRow(
                title: "Name",
                systemImage: "tag",
                placeholder: "Name",
                text: $name,
                focusId: "Name"
            )

            descriptionInputCard
        }
        .modifier(WorkspacePanelSurface())
    }

    private func permissionsCard(_ prepared: PreparedPermissions) -> some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            HStack {
                sectionHeader("Permissions", systemImage: "lock.shield")

                Spacer()

                Text("\(selectedPermissionList.count)/\(prepared.permissions.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(.thinMaterial, in: Capsule())
            }

            ForEach(prepared.hierarchy.categoryGroups) { categoryGroup in
                permissionCategorySection(categoryGroup, prepared: prepared)
            }
        }
        .modifier(WorkspacePanelSurface())
    }

    private func permissionCategorySection(_ categoryGroup: PermissionCategoryGroup, prepared: PreparedPermissions) -> some View {
        let state = PermissionSelectionHelper.selectionState(
            for: categoryGroup,
            selectedIds: selectedPermissionList
        )
        let selectedCount = PermissionSelectionHelper.selectedCount(
            for: categoryGroup,
            selectedIds: selectedPermissionList
        )

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(categoryGroup.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

                Text("\(selectedCount)/\(categoryGroup.permissions.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(.thinMaterial, in: Capsule())

                if state != .selected {
                    Button {
                        selectedPermissionList = PermissionSelectionHelper.setCategory(
                            categoryGroup,
                            enabled: true,
                            selectedIds: selectedPermissionList,
                            permissions: prepared.permissions
                        )
                    } label: {
                        Label("All", systemImage: "checkmark.circle")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(.thinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                if state != .empty {
                    Button {
                        selectedPermissionList = PermissionSelectionHelper.setCategory(
                            categoryGroup,
                            enabled: false,
                            selectedIds: selectedPermissionList,
                            permissions: prepared.permissions
                        )
                    } label: {
                        Label("Clear", systemImage: "xmark.circle")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(.thinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            if categoryGroup.permissions.isEmpty {
                emptyState(
                    title: "No \(categoryGroup.name) permissions.",
                    message: "Permissions for this category will show here.",
                    systemImage: "lock.slash"
                )
            } else {
                VStack(spacing: 10) {
                    ForEach(categoryGroup.groups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            PermissionSelectorView(
                                permission: group.parent,
                                listOfPermissions: $selectedPermissionList,
                                allPermissions: prepared.permissions,
                                childPermissions: prepared.hierarchy.children(for: group.parent),
                                showsCategory: false
                            )

                            if !group.children.isEmpty {
                                VStack(spacing: 8) {
                                    ForEach(group.children) { child in
                                        PermissionSelectorView(
                                            permission: child,
                                            listOfPermissions: $selectedPermissionList,
                                            allPermissions: prepared.permissions,
                                            childPermissions: prepared.hierarchy.children(for: child),
                                            showsCategory: false,
                                            isChild: true
                                        )
                                    }
                                }
                                .padding(.leading, 18)
                                .overlay(alignment: .leading) {
                                    Rectangle()
                                        .fill(Color.primary.opacity(0.10))
                                        .frame(width: 1)
                                        .padding(.vertical, 4)
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - Bottom Bar

extension CompanyRoleEditView {

    func saveRole() {
        guard !isSaving, let preparedPermissions, let companyId, let company = masterDataManager.currentCompany, company.id == companyId,
              masterDataManager.hasCompanyPermission("864") else { return }
        let isOwner = company.ownerId == masterDataManager.user?.id
        guard isOwner || masterDataManager.role?.canDelegate(role) == true else { return }
        var updated = role
        updated.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.description = description
        guard !updated.name.isEmpty else { return }
        updated.workspacePermissionsConfigured = true
        updated.permissionIdList = PermissionSelectionHelper.normalizeSelection(selectedPermissionList, permissions: preparedPermissions.permissions)
        guard isOwner || masterDataManager.role?.canDelegate(updated) == true else {
            alertMessage = "You don’t have permission to assign this role name or its selected permissions."
            showAlert = true
            return
        }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await dataService.updateRole(companyId: companyId, role: updated)
                guard masterDataManager.currentCompany?.id == companyId else { return }
                onSaved?(updated)
                dismiss()
            } catch {
                alertMessage = error.userFacingMessage
                showAlert = true
            }
        }
    }
}

// MARK: - Reusable UI

extension CompanyRoleEditView {

    func sectionHeader(_ title: String, systemImage: String) -> some View {
        WorkspaceSectionHeading(title: title, systemImage: systemImage)
    }

    func textInputRow(
        title: String,
        systemImage: String,
        placeholder: String,
        text: Binding<String>,
        focusId: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            TextField(placeholder, text: text)
                .font(.subheadline)
                .padding(12)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .focused($focusedField, equals: focusId)
                .submitLabel(.done)
        }
    }

    var descriptionInputCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Description", systemImage: "text.alignleft")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    description = ""
                } label: {
                    Text("Clear")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(.thinMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            TextField("Description", text: $description, axis: .vertical)
                .font(.subheadline)
                .lineLimit(4, reservesSpace: true)
                .padding(12)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .focused($focusedField, equals: "Description")
                .submitLabel(.return)
        }
    }

    func emptyState(title: String, message: String, systemImage: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.secondary)

            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
