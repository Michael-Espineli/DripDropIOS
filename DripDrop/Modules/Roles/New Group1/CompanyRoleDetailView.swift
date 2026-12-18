//
//  CompanyRoleDetailView.swift
//  BuisnessSide
//
//  Created by Michael Espineli on 12/7/23.
//

import SwiftUI

@MainActor
final class CompanyRoleDetailViewModel: ObservableObject{
    let dataService:any ProductionDataServiceProtocol
    init(dataService:any ProductionDataServiceProtocol){
        self.dataService = dataService
    }
    @Published private(set) var updatedRole: Role? = nil
    @Published private(set) var isLoading: Bool = false
    private var loadId: UUID?

    let permissions = PermissionViewModel().standrdPermissions

    func getUpdatedRole(companyId: String, roleId: String) async {
        let requestId = UUID()
        loadId = requestId
        isLoading = true
        defer {
            if loadId == requestId {
                loadId = nil
                isLoading = false
            }
        }
        do {
            let currentRole = try await dataService.getSpecificRole(companyId: companyId, roleId: roleId)
            guard !Task.isCancelled, loadId == requestId else { return }
            updatedRole = currentRole
        } catch {
            if !Task.isCancelled { print("[CompanyRoleDetailViewModel][getUpdatedRole] Error: \(error)") }
        }
    }

    func applySavedRole(_ role: Role) {
        loadId = nil
        isLoading = false
        updatedRole = role
    }
}
struct CompanyRoleDetailView: View {
    private struct EditSelection: Identifiable {
        let companyId: String
        let role: Role
        var id: String { role.id }
    }
    
    init(dataService: any ProductionDataServiceProtocol, role: Role) {
        _VM = StateObject(wrappedValue: CompanyRoleDetailViewModel(dataService: dataService))
        _role = State(wrappedValue: role)
    }

    @EnvironmentObject var dataService: ProductionDataService
    @EnvironmentObject var masterDataManager: MasterDataManager

    @StateObject private var VM: CompanyRoleDetailViewModel

    @State var role: Role
    @State private var editingRole: EditSelection?

    var activeRole: Role {
        VM.updatedRole ?? role
    }

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    headerCard

                    if VM.isLoading {
                        loadingCard
                    } else {
                        roleInfoCard
                        permissionsCard
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem {
                if canEditRole, let companyId = masterDataManager.currentCompany?.id {
                    WorkspaceEditButton { editingRole = EditSelection(companyId: companyId, role: activeRole) }
                }
            }
        }
        .sheet(item: $editingRole) { selection in
            CompanyRoleEditView(dataService: dataService, companyId: selection.companyId, role: selection.role, onSaved: VM.applySavedRole)
        }
        .task(id: [masterDataManager.currentCompany?.id, role.id]) {
            guard let companyId = masterDataManager.currentCompany?.id else { return }
            await VM.getUpdatedRole(companyId: companyId, roleId: role.id)
        }
    }
}
extension CompanyRoleDetailView {

    var canEditRole: Bool {
        guard let company = masterDataManager.currentCompany else { return false }
        return masterDataManager.hasCompanyPermission("864")
            && (company.ownerId == masterDataManager.user?.id || masterDataManager.role?.canDelegate(activeRole) == true)
    }

    var headerCard: some View {
        WorkspaceIdentityHeader(
            title: activeRole.name.isEmpty ? "Unnamed Role" : activeRole.name,
            eyebrow: "Role",
            systemImage: "person.badge.key",
            compact: true
        )
    }

    var loadingCard: some View {
        VStack(spacing: 12) {
            ProgressView()

            Text("Loading role...")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    var roleInfoCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Role Details", systemImage: "info.circle")

            VStack(alignment: .leading, spacing: 8) {
                Label("Description", systemImage: "text.alignleft")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text(activeRole.description.isEmpty ? "No description provided." : activeRole.description)
                    .font(.subheadline)
                    .foregroundStyle(activeRole.description.isEmpty ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .padding(16)
        .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    var permissionsCard: some View {
        let selectedIds = Set(activeRole.effectivePermissionIds)
        let groups = PermissionSelectionHelper.categoryGroups(from: VM.permissions).filter { category in
            category.permissions.contains { selectedIds.contains($0.id) }
        }

        return LazyVStack(alignment: .leading, spacing: 14) {
            HStack {
                sectionHeader("Permissions", systemImage: "lock.shield")

                Spacer()

                Text("\(selectedIds.count)/\(VM.permissions.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(.thinMaterial, in: Capsule())
            }

            if groups.isEmpty {
                emptyState(
                    title: "No permissions assigned.",
                    message: "This role does not currently grant any catalog permissions.",
                    systemImage: "lock.slash"
                )
            } else {
                VStack(spacing: 12) {
                    ForEach(groups) { categoryGroup in
                        permissionCategoryDisplay(categoryGroup, selectedIds: selectedIds)
                    }
                }
            }
        }
        .padding(16)
        .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    func permissionCategoryDisplay(_ categoryGroup: PermissionCategoryGroup, selectedIds: Set<String>) -> some View {
        let selectedCount = categoryGroup.permissions.count { selectedIds.contains($0.id) }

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
            }

            VStack(spacing: 8) {
                ForEach(categoryGroup.groups.filter { group in
                    group.permissions.contains { selectedIds.contains($0.id) }
                }) { group in
                    permissionGroupDisplay(group, selectedIds: selectedIds)
                }
            }
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    func permissionGroupDisplay(_ group: PermissionSelectionGroup, selectedIds: Set<String>) -> some View {
        let parentSelected = selectedIds.contains(group.parent.id)
        let selectedChildren = group.children.filter { selectedIds.contains($0.id) }

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: parentSelected ? "checkmark.circle.fill" : "minus.circle.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(parentSelected ? Color.poolGreen : Color.accentColor)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 4) {
                    Text(group.parent.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    if !group.parent.description.isEmpty {
                        Text(group.parent.description)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 0)

                Text(parentSelected ? "View" : "Actions")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(parentSelected ? Color.poolGreen : Color.accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        (parentSelected ? Color.poolGreen : Color.accentColor).opacity(0.12),
                        in: Capsule()
                    )
            }

            if !selectedChildren.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(selectedChildren) { child in
                        Text(child.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                }
                .padding(.leading, 28)
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    func sectionHeader(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.headline.weight(.semibold))
            .foregroundStyle(.primary)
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
