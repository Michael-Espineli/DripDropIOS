//
//  NoCompanySelectedView.swift
//  DripDrop
//
//  Created by Michael Espineli on 1/27/26.
//

    //
//  NoCompanySelectedView.swift
//  DripDrop
//
//  Created by Michael Espineli on 1/27/26.
//

import SwiftUI

struct NoCompanySelectedView: View {
    init( dataService:any ProductionDataServiceProtocol){
        _VM = StateObject(wrappedValue: NoCompanySelectedViewModel(dataService: dataService))
    }
    @EnvironmentObject var masterDataManager : MasterDataManager
    @EnvironmentObject var dataService : ProductionDataService
    @StateObject private var VM : NoCompanySelectedViewModel
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspacePanel(title: "Welcome", systemImage: "drop.fill") {
                    if let user = masterDataManager.user {
                        Text("\(user.firstName) \(user.lastName)").font(.title2.weight(.semibold))
                    }
                    Text("Join or create a company to access your workspace.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                AdaptiveGrid(columns: 2, spacing: 12) {
                    NavigationLink(value: Route.browseCompanies(dataService: dataService)) {
                        WorkspaceSettingsRow(title: "Find a Company", systemImage: "briefcase", subtitle: "Browse companies or view your invitations.")
                    }
                    .buttonStyle(.plain)
                    NavigationLink(value: Route.createCompanyView(dataService: dataService)) {
                        WorkspaceSettingsRow(title: "Create Company", systemImage: "building.2", subtitle: "Set up a new company workspace.", tone: .emerald)
                    }
                    .buttonStyle(.plain)
                }
                AdaptiveGrid(columns: 2, spacing: 12) {
                    if masterDataManager.messagingEnabled {
                        RecentChatsWidgetPlaceholder(chats: VM.chats)
                    }
                    InvitesWidgetPlaceholder(invites: VM.invites)
                }
            }
            .padding(14)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Dashboard")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: masterDataManager.messagingEnabled) {
            await VM.onLoad(user: masterDataManager.user, messagingEnabled: masterDataManager.messagingEnabled)
        }
    }
}

// MARK: - Adaptive Grid Helper
struct AdaptiveGrid<Content: View>: View {
    let columns: Int
    let spacing: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        // Uses adaptive columns to mimic 1/2/3 column behavior
        let gridItems = [GridItem(.adaptive(minimum: 260), spacing: spacing)]
        LazyVGrid(columns: gridItems, spacing: spacing) {
            content
        }
    }
}

// MARK: - Placeholders for widgets and destinations
struct RecentChatsWidgetPlaceholder: View {
    @EnvironmentObject private var dataService: ProductionDataService
    let chats: [Chat]

    var body: some View {
        WorkspacePanel(title: "Recent Messages", systemImage: "bubble.left.and.bubble.right") {
            if chats.isEmpty {
                Text("No recent messages.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(chats) { chat in
                NavigationLink(value: Route.chat(chat: chat, dataService: dataService)) {
                    ChatCardViewSmall(dataService: dataService, chat: chat)
                }
                .buttonStyle(.plain)
            }
            NavigationLink("See All Messages", value: Route.chats(dataService: dataService))
        }
    }
}

struct InvitesWidgetPlaceholder: View {
    @EnvironmentObject private var dataService: ProductionDataService
    let invites: [Invite]

    var body: some View {
        WorkspacePanel(title: "Invites", systemImage: "envelope.open") {
            if invites.isEmpty {
                Text("No invitations.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(invites) { invite in
                NavigationLink(value: Route.inviteDetailView(dataService: dataService, invite: invite)) {
                    WorkspaceSettingsRow(title: invite.companyName, systemImage: "envelope", subtitle: invite.displayStatus)
                }
                .buttonStyle(.plain)
            }
            NavigationLink("See All Invites", value: Route.techInviteList(dataService: dataService))
        }
    }
}

// Destination placeholders to satisfy NavigationLinks
struct JobPostingsView: View { var body: some View { Text("Job Postings").padding() } }

#Preview {
    NoCompanySelectedView(dataService: MockDataService())
}
