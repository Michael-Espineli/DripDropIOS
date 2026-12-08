//
//  TechListView.swift
//  BuisnessSide
//
//  Created by Michael Espineli on 12/6/23.
//

import SwiftUI

private enum UserDirectoryFilter: String, CaseIterable {
    case active = "Active"
    case pending = "Pending"

    var systemImage: String {
        switch self {
        case .active: "person.crop.circle.badge.checkmark"
        case .pending: "envelope.badge"
        }
    }

    var tint: Color {
        switch self {
        case .active: .poolGreen
        case .pending: .orange
        }
    }
}

struct TechListView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @EnvironmentObject var masterDataManager: MasterDataManager
    @EnvironmentObject var dataService: ProductionDataService
    @EnvironmentObject var VM: TechListViewModel

    init(dataService: any ProductionDataServiceProtocol) {
    }

    @State private var showAddUserSheet = false
    @State private var selected: UserDirectoryFilter = .active
    @State private var searchTerm = ""
    @FocusState private var searchField: Bool

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.listColor.ignoresSafeArea()

            VStack(spacing: 0) {
                directoryHeader

                statusFilterRail
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)

                if !searchTerm.isEmpty || searchField {
                    searchBar
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                }

                directoryList
            }

            if UIDevice.isIPhone {
                userActionDock
            }
        }
        .navigationTitle("Users")
        .sheet(isPresented: $showAddUserSheet) {
            AddUserSheet(dataService: dataService)
        }
        .onAppear {
            VM.onFirstLoad(companyId: masterDataManager.currentCompany?.id)
        }
        .onDisappear {
            VM.stop()
        }
        .onChange(of: selected) { status in
            Task {
                await reloadDirectory(for: status)
            }
        }
        .toolbar {
            if !UIDevice.isIPhone {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        Task { await reloadDirectory(for: selected) }
                    } label: {
                        ListActionIcon(.refresh)
                    }
                    .buttonStyle(.plain)

                    Button(action: addUser) {
                        ListActionIcon(.add, title: "Add User")
                    }
                    .buttonStyle(.plain)

                    Button {
                        searchField.toggle()
                    } label: {
                        ListActionIcon(.search, isSelected: searchField || !searchTerm.isEmpty)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct AddUserSheet: View {
    private enum InviteMethod {
        case withApp
        case withoutApp
    }

    let dataService: any ProductionDataServiceProtocol

    @Environment(\.dismiss) private var dismiss
    @State private var inviteMethod: InviteMethod?
    @State private var detent: PresentationDetent = .medium

    var body: some View {
        Group {
            switch inviteMethod {
            case .withApp:
                InviteExistingTechView(dataService: dataService)
            case .withoutApp:
                InviteNewTechView()
            case nil:
                methodChooser
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
    }

    private var methodChooser: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                WorkspaceCreateHeader(title: "Add User", systemImage: "person.badge.plus")

                Button {
                    select(.withApp)
                } label: {
                    WorkspaceSettingsRow(
                        title: "With the app",
                        systemImage: "person.crop.circle.badge.checkmark",
                        subtitle: "Find their DripDrop account by email."
                    )
                }
                .buttonStyle(.plain)

                Button {
                    select(.withoutApp)
                } label: {
                    WorkspaceSettingsRow(
                        title: "Without the app",
                        systemImage: "envelope.badge",
                        subtitle: "Create an invitation using their name and email.",
                        tone: .emerald
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: { dismiss() }) {
                EmptyView()
            }
        }
    }

    private func select(_ method: InviteMethod) {
        inviteMethod = method
        detent = .large
    }
}

extension TechListView {
    private func addUser() {
        searchField = false
        showAddUserSheet = true
    }

    private var directoryHeader: some View {
        let metricsLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "person.2.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.poolBlue)
                    .frame(width: 48, height: 48)
                    .background(Color.poolBlue.opacity(0.14), in: Circle())
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Users")
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)

                    Text(directorySubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            metricsLayout {
                MobileDashboardSnapshotMetric(title: "Showing", value: visibleCount(for: selected).formatted(), tint: .poolBlue)
                MobileDashboardSnapshotMetric(title: "Active", value: VM.companyUsers.count.formatted(), tint: UserDirectoryFilter.active.tint)
                MobileDashboardSnapshotMetric(title: "Pending", value: VM.pendingInviteList.count.formatted(), tint: UserDirectoryFilter.pending.tint)
            }
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var statusFilterRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(UserDirectoryFilter.allCases, id: \.self) { filter in
                    Button {
                        selected = filter
                    } label: {
                        WorkspaceFilterChip(
                            title: filter.rawValue,
                            systemImage: filter.systemImage,
                            count: visibleCount(for: filter),
                            tint: filter.tint,
                            isSelected: selected == filter
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("User status")
    }

    private var directoryList: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 10) {
                switch selected {
                case .pending:
                    if filteredPendingInvites.isEmpty {
                        emptyState
                    } else {
                        ForEach(filteredPendingInvites) { invite in
                            NavigationLink(value: Route.inviteDetailView(dataService: dataService, invite: invite)) {
                                InviteCardView(invite: invite)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                case .active:
                    if filteredCompanyUsers.isEmpty {
                        emptyState
                    } else {
                        ForEach(filteredCompanyUsers) { user in
                            if UIDevice.isIPhone {
                                NavigationLink(value: Route.companyUserDetailView(user: user, dataService: dataService)) {
                                    CompanyUserCardView(dataService: dataService, companyUser: user)
                                }
                                .buttonStyle(.plain)
                            } else {
                                Button {
                                    masterDataManager.selectedCompanyUser = user
                                } label: {
                                    CompanyUserCardView(dataService: dataService, companyUser: user)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Color.clear.frame(height: 120)
            }
            .padding(.horizontal, 14)
            .padding(.top, 4)
        }
        .refreshable {
            await reloadDirectory(for: selected)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            TextField("Search users", text: $searchTerm)
                .focused($searchField, equals: true)
                .submitLabel(.search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            if !searchTerm.isEmpty {
                Button {
                    searchTerm = ""
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(.thinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .font(.subheadline)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 11) {
                Image(systemName: selected == .pending ? "envelope.badge" : "person.crop.circle.badge.questionmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 38, height: 38)
                    .background(.thinMaterial, in: Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(searchTerm.isEmpty ? "No \(selected.rawValue.lowercased()) users found." : "No matches found.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text(searchTerm.isEmpty ? "Use the add action to invite a user." : "Try a different name, role, company, or status.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()
            }

            if searchTerm.isEmpty {
                Button(action: addUser) {
                    HStack {
                        Image(systemName: "plus")
                        Text("Invite User")
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(Color.poolGreen, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var userActionDock: some View {
        ListActionDock {
            Button {
                Task { await reloadDirectory(for: selected) }
            } label: {
                ListActionIcon(.refresh)
            }

            Button(action: addUser) {
                ListActionIcon(.add, title: "Add User")
            }

            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                    searchField.toggle()
                }
            } label: {
                ListActionIcon(.search, isSelected: searchField || !searchTerm.isEmpty)
            }
        }
    }

    private var filteredCompanyUsers: [CompanyUser] {
        let query = searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let users = VM.companyUsers.sorted { $0.userName.localizedCaseInsensitiveCompare($1.userName) == .orderedAscending }

        guard !query.isEmpty else { return users }

        return users.filter { user in
            [
                user.userName,
                user.roleName,
                user.status.rawValue,
                user.workerType.rawValue,
                user.linkedCompanyName ?? "",
                companyUserVehicleLabel(user)
            ]
            .joined(separator: " ")
            .lowercased()
            .contains(query)
        }
    }

    private var filteredPendingInvites: [Invite] {
        let query = searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let invites = VM.pendingInviteList.sorted {
            "\($0.firstName) \($0.lastName)".localizedCaseInsensitiveCompare("\($1.firstName) \($1.lastName)") == .orderedAscending
        }

        guard !query.isEmpty else { return invites }

        return invites.filter { invite in
            [
                invite.firstName,
                invite.lastName,
                invite.email,
                invite.roleName,
                invite.workerType.rawValue,
                invite.displayStatus
            ]
            .joined(separator: " ")
            .lowercased()
            .contains(query)
        }
    }

    private func visibleCount(for filter: UserDirectoryFilter) -> Int {
        switch filter {
        case .active: filteredCompanyUsers.count
        case .pending: filteredPendingInvites.count
        }
    }

    private var directorySubtitle: String {
        if searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return selected == .pending ? "Invitations awaiting a response." : "Active company users and their roles."
        }

        return "Search results for \"\(searchTerm)\"."
    }

    private func companyUserVehicleLabel(_ user: CompanyUser) -> String {
        switch user.normalizedRouteVehicleAccess {
        case "personal":
            return "Personal vehicle"
        case "both":
            return "Company or personal"
        default:
            return "Company vehicle"
        }
    }

    @MainActor
    private func reloadDirectory(for status: UserDirectoryFilter) async {
        guard let company = masterDataManager.currentCompany else { return }

        do {
            switch status {
            case .pending:
                try await VM.getPendingInvites(companyId: company.id)
            case .active:
                try await VM.getActiveCompanyUsers(companyId: company.id)
            }
        } catch {
            print("Error refreshing directory")
            print(error)
        }
    }
}

struct TechListView_Previews: PreviewProvider {
    static var previews: some View {
        TechListView(dataService: MockDataService())
    }
}
