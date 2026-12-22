//
//  ChatListView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 1/8/24.
//

import SwiftUI

struct ChatListView: View {
    @State var showNewChatSheet:Bool = false
    @EnvironmentObject var masterDataManager : MasterDataManager
    @EnvironmentObject var dataService: ProductionDataService
    @EnvironmentObject var navigationManager: NavigationStateManager

    @StateObject private var chatVM : ChatViewModel
    
    init(dataService:any ProductionDataServiceProtocol){
        _chatVM = StateObject(wrappedValue: ChatViewModel(dataService: dataService))
    }
    @State var searchTerm:String = ""
    @State private var showsSearch = false
    @State private var companyInbox = false
    @State private var unansweredOnly = false

    private var canReview: Bool {
        masterDataManager.currentCompany != nil && masterDataManager.role?.canViewOtherMessages == true
    }

    private var scope: String {
        "\(masterDataManager.user?.id ?? "")/\(masterDataManager.currentCompany?.id ?? "")/\(canReview)"
    }

    private var visibleChats: [Chat] {
        guard let uid = masterDataManager.user?.id else { return [] }
        let company = masterDataManager.currentCompany?.id ?? ""
        return chatVM.listOfChats.filter { chat in
            if companyInbox {
                return canReview && chat.companyIds == Set([company]) &&
                    chat.audienceKind == "external" && chat.visibility != .companyToCompany
            }
            return chat.participantIds.contains(uid) || (canReview && chat.companyIds.contains(company))
        }
    }

    private func needsReply(_ chat: Chat) -> Bool {
        chat.companyIdsWhoHaveNotRead?.contains(masterDataManager.currentCompany?.id ?? "") == true
    }
    
    private var filteredChats: [Chat] {
        let rows = visibleChats.filter { !companyInbox || !unansweredOnly || needsReply($0) }
        if searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return rows }
        let lower = searchTerm.lowercased()
        return rows.filter { chat in
            if chat.participants.contains(where: { $0.userName.lowercased().contains(lower) }) { return true }
            // Match by other participant name (derive from participants)
            let currentUserId = masterDataManager.user?.id
            let title = chat.displayTitle(currentUserId: currentUserId).lowercased()
            if title.contains(lower) { return true }
            // Fallback: search in last message
            if chat.lastMessage.lowercased().contains(lower) { return true }
            if chat.contextLinks?.contains(where: { $0.title.lowercased().contains(lower) || $0.type.displayName.lowercased().contains(lower) }) == true { return true }
            return false
        }
    }
    
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.listColor.ignoresSafeArea()
            VStack(spacing: 0) {
                messagesHeader
                if showsSearch {
                    ListActionSearchField(prompt: "Search messages", text: $searchTerm)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                }
                list
            }
            composeDock
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle(companyInbox ? "Company inbox" : "Messages")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: scope) {
            chatVM.removeListenerForChats()
            if !canReview { companyInbox = false }
            if let user = masterDataManager.user {
                chatVM.addListenerForVisibleChats(
                    userId: user.id,
                    companyId: masterDataManager.currentCompany?.id,
                    includeCompanyWideMessages: masterDataManager.role?.canViewOtherMessages == true
                )
            } else{
                print("No User")
            }
        }
        
        .onChange(of: masterDataManager.selectedID, perform: { id in
            if let selectedId = id {
                if let company = masterDataManager.currentCompany {
                    Task{
                        do {
                            try await chatVM.getSpecificChat(companyId: company.id, contractId: selectedId)
                            masterDataManager.selectedChat = chatVM.chat
                            print("Successfully Got Chat - Detail View")
                            
                        } catch {
                            print("Failed to Get Chat")
                        }
                    }
                }
            }
        })
        .onDisappear(perform: {
            chatVM.removeListenerForChats()
            
        })
    }
}

extension ChatListView {
    var list: some View {
        Group {
            if filteredChats.isEmpty {
                ScrollView(showsIndicators: false) {
                    messagesEmptyState
                        .padding(.horizontal, 14)
                        .padding(.top, 4)

                    Color.clear.frame(height: 120)
                }
                .scrollDismissesKeyboard(.interactively)
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredChats){ chat in
                            Button(action: { handleChatTap(chat) }){
                                VStack(alignment: .leading) {
                                    if companyInbox {
                                        Text(chat.participants.map(\.userName).joined(separator: " · "))
                                            .font(.caption).foregroundStyle(.secondary)
                                        if needsReply(chat) { Text("Unanswered").font(.caption.bold()).foregroundStyle(.orange) }
                                    }
                                    ChatCardViewSmall(dataService: dataService, chat: chat)
                                }
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }

                        Color.clear.frame(height: 120)
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 4)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
    }

    private var messagesHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            WorkspaceSectionHeading(title: messagesListSubtitle, systemImage: "bubble.left.and.bubble.right")

            if canReview {
                Button {
                    companyInbox.toggle()
                    unansweredOnly = false
                    searchTerm = ""
                } label: {
                    Label(companyInbox ? "Back to Messages" : "Company inbox",
                          systemImage: companyInbox ? "chevron.left" : "tray.full")
                }
            }
            if companyInbox {
                Picker("Client conversations", selection: $unansweredOnly) {
                    Text("All clients (\(visibleChats.count))").tag(false)
                    Text("Unanswered (\(visibleChats.filter(needsReply).count))").tag(true)
                }.pickerStyle(.segmented)
            } else {
                HStack(spacing: 8) {
                messagesSummaryMetric(
                    title: "Showing",
                    value: "\(filteredChats.count)",
                    tint: .poolBlue
                )

                messagesSummaryMetric(
                    title: "Unread",
                    value: "\(unreadMessagesCount)",
                    tint: .orange
                )

                messagesSummaryMetric(
                    title: "Company",
                    value: "\(companyMessagesCount)",
                    tint: .poolGreen
                )
                }
            }
        }
        .modifier(WorkspacePanelSurface())
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var messagesEmptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 11) {
                Image(systemName: searchTerm.isEmpty ? "bubble.left.and.bubble.right" : "magnifyingglass")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 38, height: 38)
                    .background(.thinMaterial, in: Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(companyInbox && unansweredOnly && searchTerm.isEmpty ? "No unanswered messages." : searchTerm.isEmpty ? "No messages yet." : "No messages found.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text(companyInbox ? "Check all clients or change your search." : searchTerm.isEmpty ? "Start a new message when you are ready." : "Try another person, message, or linked record.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()
            }

            if searchTerm.isEmpty && !companyInbox {
                Button(action: {
                    showNewChatSheet.toggle()
                }, label: {
                    HStack {
                        Image(systemName: "square.and.pencil")
                        Text("New Message")
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(Color.poolGreen, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                })
                .buttonStyle(.plain)
            }
        }
        .modifier(WorkspacePanelSurface())
    }

    private var composeDock: some View {
        ListActionDock {
            Button {
                showsSearch.toggle()
                if !showsSearch { searchTerm = "" }
            } label: {
                ListActionIcon(.search, isSelected: showsSearch, title: "Search Messages")
            }
            Button {
                showNewChatSheet = true
            } label: {
                ListActionIcon(.add, title: "New Message")
            }
        }
        .sheet(isPresented: $showNewChatSheet) {
            NavigationStack {
                AddNewChatView(dataService: dataService, receivedCustomer: nil)
            }
        }
    }

    private func messagesSummaryMetric(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.headline.weight(.bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var messagesListSubtitle: String {
        masterDataManager.currentCompany?.name ?? "Conversations"
    }

    private var unreadMessagesCount: Int {
        guard let user = masterDataManager.user else { return 0 }
        return visibleChats.filter {
            $0.isUnread(for: user.id, companyId: masterDataManager.currentCompany?.id)
        }.count
    }

    private var companyMessagesCount: Int {
        visibleChats.filter {
            switch $0.visibility ?? .direct {
            case .company, .companyInternal, .companyExternal, .companyToCompany:
                return true
            case .customer, .direct:
                return false
            }
        }.count
    }
    
    private func handleChatTap(_ chat: Chat) {
        Task {
            if let user = masterDataManager.user {
                try? await dataService.markChatAsRead(userId: user.id, companyId: masterDataManager.currentCompany?.id, chat: chat)
            }
            // Navigate by setting the selected chat in masterDataManager
            if UIDevice.isIPhone {
                navigationManager.push(to: Route.chat(chat: chat, dataService: dataService))
            } else {
                masterDataManager.selectedChat = chat
            }
        }
    }
}


struct MessagingDestination<Content: View>: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @ViewBuilder let content: () -> Content

    var body: some View {
        if masterDataManager.messagingEnabled {
            content()
        } else if !masterDataManager.featureFlagsLoaded {
            ProgressView()
        } else {
            Label("Messages are unavailable", systemImage: "message")
        }
    }
}
