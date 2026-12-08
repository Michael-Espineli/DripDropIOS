//
//  CompanyRoleEditView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 1/3/24.
//

import SwiftUI

struct CompanyRoleEditView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var masterDataManager: MasterDataManager

    @StateObject var permissionVM = PermissionViewModel()
    @StateObject var roleVM = RoleViewModel()

    @State var role: Role

    init(dataService: any ProductionDataServiceProtocol, role: Role) {
        _role = State(wrappedValue: role)
    }

    @State var selectedPermissionList: [String] = []
    @State var name: String = ""
    @State var description: String = ""
    @State private var isSaving = false
    @State var showAlert: Bool = false
    @State var alertMessage: String = ""

    @FocusState private var focusedField: String?

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    headerCard
                    roleDetailsCard
                    permissionsCard
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .disabled(isSaving)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceEditActions(isSaving: isSaving, canSave: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                 cancel: { dismiss() }, save: saveRole)
        }
        .interactiveDismissDisabled(isSaving)
        .navigationTitle("Edit Role")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            selectedPermissionList = PermissionSelectionHelper.normalizeSelection(
                role.permissionIdList,
                permissions: editablePermissions
            )
            name = role.name
            description = role.description
        }
        .alert(alertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) { }
        }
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

    var permissionsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                sectionHeader("Permissions", systemImage: "lock.shield")

                Spacer()

                Text("\(selectedPermissionList.count)/\(editablePermissions.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(.thinMaterial, in: Capsule())
            }

            ForEach(permissionCategoryGroups) { categoryGroup in
                permissionCategorySection(categoryGroup)
            }
        }
        .modifier(WorkspacePanelSurface())
    }

    private var editablePermissions: [PermissionModel] {
        let allPermissions = permissionVM.standrdPermissions
        if let company = masterDataManager.currentCompany, company.ownerId == masterDataManager.user?.id {
            return allPermissions
        }
        return allPermissions.filter { permission in
            var candidate = role
            candidate.permissionIdList = [permission.id]
            return masterDataManager.role?.canDelegate(candidate) == true
        }
    }

    var permissionCategoryGroups: [PermissionCategoryGroup] {
        PermissionSelectionHelper.categoryGroups(from: editablePermissions)
    }

    func permissionCategorySection(_ categoryGroup: PermissionCategoryGroup) -> some View {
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

                Button {
                    selectedPermissionList = PermissionSelectionHelper.toggleCategory(
                        categoryGroup,
                        selectedIds: selectedPermissionList,
                        permissions: editablePermissions
                    )
                } label: {
                    Label(
                        state == .selected ? "Clear" : "All",
                        systemImage: state == .selected ? "xmark.circle" : "checkmark.circle"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(state == .selected ? .secondary : Color.accentColor)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(.thinMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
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
                                allPermissions: editablePermissions,
                                showsCategory: false
                            )

                            if !group.children.isEmpty {
                                VStack(spacing: 8) {
                                    ForEach(group.children) { child in
                                        PermissionSelectorView(
                                            permission: child,
                                            listOfPermissions: $selectedPermissionList,
                                            allPermissions: editablePermissions,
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
        guard !isSaving, let company = masterDataManager.currentCompany,
              masterDataManager.hasCompanyPermission("864") else { return }
        let isOwner = company.ownerId == masterDataManager.user?.id
        guard isOwner || masterDataManager.role?.canDelegate(role) == true else { return }
        var updated = role
        updated.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.description = description
        guard !updated.name.isEmpty else { return }
        updated.permissionIdList = PermissionSelectionHelper.normalizeSelection(selectedPermissionList, permissions: editablePermissions)
        guard isOwner || masterDataManager.role?.canDelegate(updated) == true else {
            alertMessage = "You don’t have permission to assign this role name or its selected permissions."
            showAlert = true
            return
        }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await roleVM.updateRole(companyId: company.id, role: updated)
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
