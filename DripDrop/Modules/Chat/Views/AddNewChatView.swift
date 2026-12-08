    //
    //  AddNewChatView.swift
    //  ThePoolApp
    //
    //  Created by Michael Espineli on 1/8/24.
    //

import SwiftUI

struct AddNewChatView: View {
    @EnvironmentObject var masterDataManager : MasterDataManager
    @EnvironmentObject var dataService : ProductionDataService
    @Environment(\.dismiss) private var dismiss
    
    @StateObject private var chatVM : ChatViewModel
    @StateObject private var customerVM : CustomerViewModel

    
    init(dataService:any ProductionDataServiceProtocol,receivedCustomer:Customer?){
        _chatVM = StateObject(wrappedValue: ChatViewModel(dataService: dataService))
        _customerVM = StateObject(wrappedValue: CustomerViewModel(dataService: dataService))
        _receivedCustomer = State(wrappedValue: receivedCustomer)
        
    }
    @State var receivedCustomer:Customer?
    @State var chatType:String = "Customer"
    @State var message:String = ""
    @State var search:String = ""
    @State private var isSending = false
    @State private var sendError: String?
    @State private var members: [CompanyUser] = []
    @State private var selectedMember: CompanyUser?
    @State private var directoryError: String?
    @State private var loadingDirectory = true
    @State var customerList:[Customer] = []
    @State var customer:Customer = Customer(
        id: "",
        firstName: "",
        lastName: "",
        email: "",
        billingAddress: Address(
            streetAddress: "",
            city: "",
            state: "",
            zip: "",
            latitude: 0,
            longitude: 0
        ),
        active: true,
        displayAsCompany: true,
        hireDate: Date(),
        billingNotes: "",
        linkedInviteId: UUID().uuidString
    )
    
    @State private var scrollPosition: Int? = 0
    @State var scrollToBottom:Bool = true
    @State var messagesToGet:Int = 25
    
    private var trimmedMessage:String {
        message.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var selectedCustomerUserId:String? {
        if let linkedCustomerUserId = customer.linkedCustomerUserId?.trimmingCharacters(in: .whitespacesAndNewlines), !linkedCustomerUserId.isEmpty {
            return linkedCustomerUserId
        }
        if let linkedHomeownerUserId = customer.linkedHomeownerUserId?.trimmingCharacters(in: .whitespacesAndNewlines), !linkedHomeownerUserId.isEmpty {
            return linkedHomeownerUserId
        }
        return customer.linkedCustomerIds?.first?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var selectedCustomerName:String {
        if customer.displayAsCompany, let company = customer.company, !company.isEmpty {
            return company
        }
        let fullName = "\(customer.firstName) \(customer.lastName)".trimmingCharacters(in: .whitespacesAndNewlines)
        return fullName.isEmpty ? customer.email : fullName
    }

    private var selectedCompanyUserName:String {
        selectedMember?.userName ?? ""
    }

    private var canSendChat:Bool {
        guard masterDataManager.messagingEnabled, !isSending, !trimmedMessage.isEmpty,
              masterDataManager.currentCompany != nil, masterDataManager.user != nil else { return false }
        if chatType == "Customer" {
            guard let selectedCustomerUserId else { return false }
            return customer.id != "" && !selectedCustomerUserId.isEmpty
        }
        return selectedMember != nil
    }

    private var recipientId: String {
        chatType == "Customer" ? (selectedCustomerUserId ?? "") : (selectedMember?.userId ?? "")
    }

    private func matchingThread() async throws -> Chat? {
        guard let currentUser = masterDataManager.user,
              let company = masterDataManager.currentCompany, !recipientId.isEmpty else { return nil }
        let companyScope = masterDataManager.role?.canViewOtherMessages == true ? company.id : nil
        let chats = try await dataService.getVisibleChats(userId: currentUser.id, companyId: companyScope)
        return chats.first {
            $0.matchesRecipient(userId: currentUser.id, companyId: company.id, recipientId: recipientId,
                                targetType: chatType == "Customer" ? "customer" : "companyUser",
                                targetCustomerId: chatType == "Customer" ? customer.id : nil)
        }
    }

    @State private var existingThread: Chat?
    var body: some View {
        ZStack{
            Color.listColor.ignoresSafeArea()
            VStack(spacing: 0) {
                if selectedMember == nil && customer.id == "" {
                    ScrollView {
                        VStack(spacing: 12) {
                            composeHeader
                            chatTypePicker
                        }
                        .padding(14)
                    }
                    .scrollDismissesKeyboard(.interactively)
                } else {
                    chatPreview
                }
            }
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: isSending ? nil : { dismiss() }) {
                if selectedMember != nil || customer.id != "" {
                    sendButton
                }
            }
        }
        .interactiveDismissDisabled(isSending)
        .alert("Unable to Send", isPresented: Binding(
            get: { sendError != nil },
            set: { if !$0 { sendError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(sendError ?? "")
        }
        .task {
            do {
                if let company = masterDataManager.currentCompany {
                    do {
                        members = try await dataService.getAllCompanyUsers(companyId: company.id)
                            .filter { $0.status == .active && !$0.userId.isEmpty && $0.userId != masterDataManager.user?.id }
                            .sorted { $0.userName.localizedStandardCompare($1.userName) == .orderedAscending }
                    } catch {
                        directoryError = error.userFacingMessage
                    }
                    loadingDirectory = false
                    try await customerVM.filterAndSortSelected(companyId: company.id, filter: .active, sort: .firstNameHigh)
                    customerList = customerVM.customers
                    if let receivedCustomer {
                        customer = receivedCustomer
                    }
                }
            } catch {
                print("Error")
            }
        }
        .task(id: [chatType, customer.id, recipientId]) {
            existingThread = nil
            chatVM.removeListenerForMessages()
            guard masterDataManager.messagingEnabled else { return }
            do {
                let thread = try await matchingThread()
                guard !Task.isCancelled else { return }
                existingThread = thread
                if let thread {
                    chatVM.addListenerForAllMessages(chatId: thread.id, amount: messagesToGet)
                }
            } catch {
                guard !Task.isCancelled else { return }
                sendError = error.userFacingMessage
            }
        }
        .onDisappear { chatVM.removeListenerForMessages() }
    }
}
extension AddNewChatView {
    private var composeHeader: some View {
        WorkspaceCreateHeader(title: "New Message", systemImage: "square.and.pencil")
    }

    var chatPreview: some View {
        VStack(spacing: 0) {
            selectedRecipientHeader

            if existingThread != nil {
                messages2
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Spacer()
            }

            VStack {
                TextField("Message", text: $message, axis: .vertical)
                    .lineLimit(1...5)
                    .modifier(WorkspaceInputSurface())
                    .disabled(isSending)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
    }

    var selectedRecipientHeader: some View {
        HStack(spacing: 12) {
            Button(action: {
                selectedMember = nil
                customer.id = ""
            }, label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.poolBlue)
                    .frame(width: 38, height: 38)
                    .background(Color.poolBlue.opacity(0.13), in: Circle())
            })
            .buttonStyle(.plain)
            .accessibilityLabel("Back")

            VStack(alignment: .leading, spacing: 3) {
                Text(selectedRecipientTitle)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(existingThread == nil ? "New conversation" : "Message thread")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .modifier(WorkspacePanelSurface())
        .padding(14)
        .disabled(isSending)
    }
    var chatTypePicker: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Type", selection: $chatType) {
                Text("Company").tag("Company")
                Text("Customer").tag("Customer")
            }
            .pickerStyle(.segmented)
            .onChange(of: chatType) { _ in search = "" }

            switch chatType {
            case "Customer":
                toCustomer
            case "Company":
                toCompany
            default:
                toCustomer
            }
        }
        .modifier(WorkspacePanelSurface())
    }
    var toCustomer: some View {
        VStack(alignment: .leading, spacing: 10) {
            recipientSearchField(placeholder: "Search customers")

            Picker("Customer", selection: $customer) {
                ForEach(filteredCustomerList){ customer in
                    if customer.displayAsCompany {
                        Text("\(customer.company ?? "")").tag(customer)
                    } else {
                        Text("\(customer.firstName) \(customer.lastName)").tag(customer)
                    }
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(WorkspaceInputSurface())
        }
    }
    var toCompany: some View {
        VStack(alignment: .leading, spacing: 10) {
            recipientSearchField(placeholder: "Search company users")

            if loadingDirectory {
                ProgressView()
            } else if let directoryError {
                Text(directoryError)
            } else if filteredMembers.isEmpty {
                Text(search.isEmpty ? "No other active company members." : "No matching company members.")
            } else {
                ForEach(filteredMembers) { member in
                    Button {
                        selectedMember = member
                    } label: {
                        VStack(alignment: .leading) {
                            Text(member.userName)
                            Text(member.roleName).font(.caption).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
    private var sendButton: some View {
        Button {
            Task {
                guard canSendChat else { return }
                isSending = true
                defer { isSending = false }
                do {
                    if let thread = try await matchingThread() {
                        existingThread = thread
                        await sendMessageToExistingThread(thread)
                        return
                    }
                    guard let company = masterDataManager.currentCompany else {
                        print("No Company")
                        return
                    }
                    if let sender = masterDataManager.user {
                        let isCustomerChat = chatType == "Customer"
                        let senderName = "\(sender.firstName) \(sender.lastName)".trimmingCharacters(in: .whitespacesAndNewlines)
                        let recipientUserId = isCustomerChat ? selectedCustomerUserId ?? "" : (selectedMember?.userId ?? "")
                        let recipientName = isCustomerChat ? selectedCustomerName : selectedCompanyUserName
                        let senderParticipant = BasicUserInfo(
                            id: UUID().uuidString,
                            userId: sender.id,
                            userName: senderName,
                            userImage: sender.photoUrl ?? "",
                            companyId: company.id,
                            companyName: company.name
                        )
                        let recipientParticipant = BasicUserInfo(
                            id: UUID().uuidString,
                            userId: recipientUserId,
                            userName: recipientName,
                            userImage: "",
                            companyId: isCustomerChat ? nil : company.id,
                            companyName: isCustomerChat ? nil : company.name
                        )

                        try await chatVM.uploadChatandMessageWithValidation(
                            userId: sender.id,
                            senderName: senderName,
                            participantIds: [sender.id, recipientUserId],
                            participants: [senderParticipant, recipientParticipant],
                            companyId: company.id,
                            message: trimmedMessage,
                            mostRecentChat: Date(),
                            visibility: isCustomerChat ? .companyExternal : .companyInternal,
                            audience: isCustomerChat ? "external" : "internal",
                            targetType: isCustomerChat ? "customer" : "companyUser",
                            title: "\(recipientName) / \(company.name)",
                            customerId: isCustomerChat ? customer.id : nil,
                            customerUserId: isCustomerChat ? recipientUserId : nil,
                            customerName: isCustomerChat ? recipientName : nil,
                            companyVisibility: isCustomerChat ? "public" : nil,
                            publicToCompanyId: isCustomerChat ? company.id : nil
                        )
                        dismiss()
                    } else {
                        print("No User")
                    }
                } catch {
                    sendError = error.userFacingMessage
                }
            }
        } label: {
            if isSending {
                HStack {
                    ProgressView().tint(.white)
                    Text("Sending…")
                }
            } else {
                Label("Send", systemImage: "arrow.up")
            }
        }
        .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
        .disabled(!canSendChat)
    }

    private func recipientSearchField(placeholder: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            TextField(placeholder, text: $search)
                .submitLabel(.search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)

            if !search.isEmpty {
                Button(action: { search = "" }) {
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
        .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var filteredCustomerList: [Customer] {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !term.isEmpty else { return customerList }

        return customerList.filter { customer in
            [
                customer.firstName,
                customer.lastName,
                customer.company ?? "",
                customer.email
            ]
            .contains { $0.lowercased().contains(term) }
        }
    }

    private var filteredMembers: [CompanyUser] {
        let terms = search.split(whereSeparator: { $0.isWhitespace })
        return members.filter { member in
            let label = member.userName + " " + member.roleName
            return terms.allSatisfy { label.localizedStandardContains(String($0)) }
        }
    }

    private var selectedRecipientTitle: String {
        switch chatType {
        case "Customer":
            return selectedCustomerName
        case "Company":
            return selectedCompanyUserName.isEmpty ? "Company User" : selectedCompanyUserName
        default:
            return "Message"
        }
    }

    private func sendMessageToExistingThread(_ chat: Chat) async {
        do {
            guard !trimmedMessage.isEmpty else { return }
            guard let currentUser = masterDataManager.user else {
                print("Invalid User")
                return
            }
            let fullName = (currentUser.firstName) + " " + (currentUser.lastName)
            try await chatVM.sendNewMessage(
                userId: currentUser.id,
                senderName: fullName,
                senderCompanyId: masterDataManager.currentCompany?.id,
                senderCompanyName: masterDataManager.currentCompany?.name,
                message: trimmedMessage,
                chatId: chat.id
            )
            message = ""
        } catch {
            sendError = error.userFacingMessage
        }
    }

    var messages2: some View {
        ScrollViewReader { scrollView in
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 8) {
                    if let user = masterDataManager.user {
                        
                        ForEach(chatVM.listOfMessages) { item in
                            VStack{
                                HStack{
                                    if item.senderId == user.id {
                                        Spacer()
                                        Text("\(item.message)")
                                            .messagePreviewBubble(isCurrentUser: true)
                                    } else {
                                        
                                        Text("\(item.message)")
                                            .messagePreviewBubble(isCurrentUser: false)
                                        
                                        Spacer()
                                    }
                                    
                                }
                                if item.senderId == user.id {
                                    
                                    HStack(spacing: 6){
                                        Spacer()
                                        Text("\(item.senderName)")
                                        Text("\(fullDateAndTime(date:item.dateSent))")
                                    }
                                } else {
                                    HStack(spacing: 6){
                                        Text("\(item.senderName)")
                                        Text("\(fullDateAndTime(date:item.dateSent))")
                                        Spacer()
                                    }
                                    
                                }
                                
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 2)
                            .id(item)
                            .flippedUpsideDown()
                            
                            if item == chatVM.listOfMessages.last{
                                if chatVM.listOfMessages.count == messagesToGet {
                                    
                                    HStack{
                                        ProgressView()
                                    }
                                    .onAppear{
                                        let placeHolder = messagesToGet
                                        messagesToGet = messagesToGet + 10
                                        print("Messages to get \(messagesToGet)")
                                        print("Loading More Messages")
                                        
                                        if let chat = masterDataManager.selectedChat {
                                            chatVM.removeListenerForMessages()
                                            chatVM.addListenerForAllMessages(chatId: chat.id, amount: messagesToGet)
                                        }
                                        scrollView.scrollTo(chatVM.listOfMessages[placeHolder - 1],anchor: .bottomTrailing)
                                    }
                                    .flippedUpsideDown()
                                } else {
                                    Button(action: {
                                        if let message = previewScrollAnchorMessage {
                                            scrollView.scrollTo(message,anchor: .bottomTrailing)
                                        }
                                        
                                    }, label: {
                                        VStack(spacing: 4){
                                            Text("No More Messages")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(.secondary)
                                        }
                                    })
                                    .flippedUpsideDown()
                                }
                            }
                        }
                    }
                }
            }
            .flippedUpsideDown()
            
            .onChange(of: chatVM.listOfMessages, perform: { list in
                if list.count > 3 {
                    if let message = previewScrollAnchorMessage {
                        scrollView.scrollTo(message,anchor: .bottomTrailing)
                    }
                }
            })
        }
    }

    private var previewScrollAnchorMessage: Message? {
        guard !chatVM.listOfMessages.isEmpty else { return nil }
        let anchorIndex = chatVM.listOfMessages.index(after: chatVM.listOfMessages.startIndex)
        if chatVM.listOfMessages.indices.contains(anchorIndex) {
            return chatVM.listOfMessages[anchorIndex]
        }
        return chatVM.listOfMessages.first
    }
}

private extension Text {
    func messagePreviewBubble(isCurrentUser: Bool) -> some View {
        self
            .font(.subheadline)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(isCurrentUser ? AnyShapeStyle(Color.poolBlue) : AnyShapeStyle(WorkspaceCardBackground(light: Color(.secondarySystemBackground))), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .foregroundStyle(isCurrentUser ? Color.white : Color.primary)
            .frame(maxWidth: 300, alignment: isCurrentUser ? .trailing : .leading)
    }
}
