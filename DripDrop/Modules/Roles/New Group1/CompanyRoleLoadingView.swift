//
//  CompanyRoleLoadingView.swift
//  DripDrop
//
//  Created by Michael Espineli on 7/4/24.
//

import SwiftUI

struct CompanyRoleLoadingView: View {
    private enum LoadState {
        case loading
        case loaded(Role, companyId: String)
        case failed(String)
    }

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var dataService: ProductionDataService
    @EnvironmentObject private var masterDataManager: MasterDataManager

    let roleId: String
    @State private var loadState: LoadState = .loading
    @State private var retryId = UUID()

    var body: some View {
        Group {
            if case let .loaded(role, companyId) = loadState, masterDataManager.currentCompany?.id == companyId {
                CompanyRoleEditView(dataService: dataService, companyId: companyId, role: role)
            } else {
                VStack(spacing: 14) {
                    WorkspaceCreateHeader(title: "Edit Role", systemImage: "person.badge.key")
                    if case let .failed(message) = loadState {
                        ContentUnavailableView {
                            Label("Role Unavailable", systemImage: "exclamationmark.circle")
                        } description: {
                            Text(message)
                        } actions: {
                            Button("Try Again") { retryId = UUID() }
                        }
                        .modifier(WorkspacePanelSurface())
                    } else {
                        ProgressView("Loading role…")
                            .modifier(WorkspacePanelSurface())
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(Color.listColor.ignoresSafeArea())
                .environment(\.workspaceUsesRaisedPanels, true)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    WorkspaceCreateActionBar(cancel: { dismiss() }) { EmptyView() }
                }
            }
        }
        .task(id: [masterDataManager.currentCompany?.id, roleId, retryId.uuidString]) { await loadRole() }
    }

    private func loadRole() async {
        guard let companyId = masterDataManager.currentCompany?.id, !roleId.isEmpty else {
            loadState = .failed("Select a company and role to continue.")
            return
        }
        loadState = .loading
        do {
            let role = try await dataService.getSpecificRole(companyId: companyId, roleId: roleId)
            guard !Task.isCancelled, masterDataManager.currentCompany?.id == companyId else { return }
            loadState = .loaded(role, companyId: companyId)
        } catch {
            guard !Task.isCancelled, masterDataManager.currentCompany?.id == companyId else { return }
            loadState = .failed(error.userFacingMessage)
        }
    }
}

#Preview {
    CompanyRoleLoadingView(roleId: "")
        .environmentObject(ProductionDataService())
        .environmentObject(MasterDataManager(dataService: MockDataService()))
}
