//
//  ToDoDetailView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 3/28/24.
//

import SwiftUI
import FirebaseFirestore

struct ToDoDetailView: View {
    @EnvironmentObject var masterDataManager: MasterDataManager

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @StateObject var toDoVM : ToDoViewModel
    private let todoId: String?
    private let dataService: any ProductionDataServiceProtocol
    
    init(dataService:any ProductionDataServiceProtocol, todoId: String? = nil){
        self.todoId = todoId
        self.dataService = dataService
        _toDoVM = StateObject(wrappedValue: ToDoViewModel(dataService: dataService))
    }
    
    @State private var alertMessage: String = ""
    @State private var showAlert: Bool = false
    @State private var showDeleteConfirmation: Bool = false
    @State private var status: toDoStatus = .toDo
    @State private var description: String = ""
    @State private var title: String = ""
    @State private var isSaving: Bool = false
    @State private var isAddingCustomerNote: Bool = false
    @State private var customerNoteMessage: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if toDoVM.isLoading && currentTodo == nil {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                        .modifier(WorkspacePanelSurface())
                } else if let toDo = currentTodo {
                    WorkspaceIdentityHeader(
                        title: toDo.title,
                        eyebrow: toDo.issueKey,
                        subtitle: boardLabel(for: toDo),
                        systemImage: "checklist",
                        compact: true
                    )
                    statusCard(toDo)
                    editorCard
                    if linkedCustomerId(for: toDo) != nil {
                        customerNoteActionCard(toDo)
                    }
                    metadataCard(toDo)
                } else {
                    emptyState
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Todo Details")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadIdentity) {
            await loadTodo()
        }
        .alert(isPresented:$showDeleteConfirmation) {
            Alert(
                title: Text("Delete todo?"),
                message: Text("This removes the todo item from the shared board."),
                primaryButton: .destructive(Text("Delete")) {
                    Task {
                        await deleteTodo()
                    }
                },
                secondaryButton: .cancel()
            )
        }
        .alert(alertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) { }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    Task {
                        await saveTodo()
                    }
                } label: {
                    if isSaving {
                        ProgressView()
                    } else {
                        Image(systemName: "square.and.arrow.down")
                    }
                }
                .accessibilityLabel("Save Todo")
                .disabled(currentTodo == nil || isSaving)

                Button(role: .destructive) {
                    showDeleteConfirmation = true
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel("Delete Todo")
                .disabled(!canDeleteTodo || isSaving)
            }
        }
    }
}

private extension ToDoDetailView {
    var currentTodo: ToDo? {
        toDoVM.selectedToDo ?? (todoId == nil ? masterDataManager.selectedToDo : nil)
    }

    var canDeleteTodo: Bool {
        guard let userId = masterDataManager.user?.id, let todo = currentTodo else { return false }
        return todo.assignedByUserId == userId || (todo.boardShared && todo.createdByUserId == userId)
    }

    var loadIdentity: String {
        "\(masterDataManager.currentCompany?.id ?? "no-company")-\(masterDataManager.user?.id ?? "no-user")-\(todoId ?? masterDataManager.selectedToDo?.id ?? "no-todo")"
    }

    func loadTodo() async {
        guard let company = masterDataManager.currentCompany else { return }

        do {
            if let todoId {
                try await toDoVM.readToDo(companyId: company.id, toDoId: todoId)
                applyFormValues(from: toDoVM.selectedToDo)
            } else {
                applyFormValues(from: masterDataManager.selectedToDo)
            }
        } catch {
            alertMessage = error.userFacingMessage
            showAlert = true
        }
    }

    func applyFormValues(from toDo: ToDo?) {
        guard let toDo else { return }
        status = toDo.status
        title = toDo.title
        description = toDo.description
    }

    func saveTodo() async {
        guard let company = masterDataManager.currentCompany, let toDo = currentTodo else { return }
        isSaving = true
        defer { isSaving = false }

        do {
            try await toDoVM.updateToDoWithValidation(
                companyId: company.id,
                title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                status: status,
                description: description.trimmingCharacters(in: .whitespacesAndNewlines),
                dateFinished: status == .finished ? Date() : nil,
                linkedCustomerId: toDo.linkedCustomerId,
                linkedJobId: toDo.linkedJobId,
                assignedTechId: toDo.assignedToUserId,
                toDo: toDo
            )

            if let todoId = todoId ?? currentTodo?.id {
                try await toDoVM.readToDo(companyId: company.id, toDoId: todoId)
                applyFormValues(from: toDoVM.selectedToDo)
            }

            alertMessage = "Todo updated."
            showAlert = true
        } catch {
            alertMessage = error.userFacingMessage
            showAlert = true
        }
    }

    func deleteTodo() async {
        guard let company = masterDataManager.currentCompany, let toDo = currentTodo else { return }

        do {
            try await toDoVM.deleteToDoItem(companyId: company.id, toDoId: toDo.id)
            dismiss()
        } catch {
            alertMessage = error.userFacingMessage
            showAlert = true
        }
    }

    func boardLabel(for toDo: ToDo) -> String {
        toDo.boardName.isEmpty ? "No board" : toDo.boardName
    }

    func statusCard(_ toDo: ToDo) -> some View {
        WorkspaceStatusCard(
            title: "Status",
            systemImage: "checkmark.circle",
            status: toDo.statusLabel,
            tone: statusTone(toDo),
            showsDisclosureIndicator: false
        ) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(toDo.priorityLabel) priority")
                    .foregroundStyle(priorityTone(toDo.priority).foreground(in: colorScheme))
                Text(toDo.dueLabel)
                    .foregroundStyle(dueTone(toDo).foreground(in: colorScheme))
            }
        }
    }

    var editorCard: some View {
        WorkspacePanel(title: "Edit Todo", systemImage: "pencil") {
            WorkspaceEditField(title: "Title") {
                TextField("Title", text: $title, axis: .vertical)
                    .font(.body.weight(.semibold))
                    .textFieldStyle(.plain)
            }

            WorkspaceEditField(title: "Notes") {
                TextEditor(text: $description)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 120)
                    .accessibilityLabel("Notes")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Status")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Picker("Status", selection: $status) {
                    ForEach(toDoStatus.allCases, id: \.self) { status in
                        Text(status.title()).tag(status)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    func metadataCard(_ toDo: ToDo) -> some View {
        WorkspacePanel(title: "Details", systemImage: "info.circle") {
            WorkspaceDetailField(title: "Assignee", value: toDo.assignmentLabel(for: Set([
                masterDataManager.user?.id, masterDataManager.companyUser?.id
            ].compactMap { $0 })))
            WorkspaceDetailField(title: "Board", value: boardLabel(for: toDo))
            WorkspaceDetailField(title: "Created", value: shortDateAndTime(date: toDo.dateCreated))
            WorkspaceDetailField(title: "Updated", value: shortDateAndTime(date: toDo.updatedAt))

            if toDo.reminderEnabled {
                WorkspaceDetailField(title: "Alert", value: shortDateAndTime(date: toDo.reminderAt ?? toDo.dueAt))
            }

            if let relatedEntity = toDo.relatedEntity {
                WorkspaceDetailField(
                    title: "Linked record",
                    value: "\(relatedEntity.type): \(relatedEntity.label.isEmpty ? relatedEntity.id : relatedEntity.label)"
                )
                if !relatedEntity.id.isEmpty, let companyId = masterDataManager.currentCompany?.id,
                   (relatedEntity.type == "job" && masterDataManager.hasCompanyPermission("20"))
                    || (relatedEntity.type == "lead" && masterDataManager.hasCompanyPermission("610")) {
                    NavigationLink {
                        ToDoLinkedRecordView(record: relatedEntity, companyId: companyId, dataService: dataService)
                    } label: {
                        Label(relatedEntity.type == "job" ? "Open Job" : "Open Lead", systemImage: "arrow.up.right")
                    }
                }
            }
        }
    }

    func customerNoteActionCard(_ toDo: ToDo) -> some View {
        WorkspacePanel(title: "Customer Notes", systemImage: "text.bubble.fill") {
            Text(linkedCustomerName(for: toDo) ?? "Linked customer")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if let customerNoteMessage {
                let tone: WorkspaceTone = customerNoteMessage == "Added to customer notes." ? .emerald : .rose
                Text(customerNoteMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tone.foreground(in: colorScheme))
            }

            Button {
                Task {
                    await addTodoToCustomerNotes(toDo)
                }
            } label: {
                if isAddingCustomerNote {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else {
                    Label("Add to Customer Notes", systemImage: "plus.message.fill")
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle())
            .accessibilityLabel("Add to Customer Notes")
            .disabled(isAddingCustomerNote)
        }
    }

    func linkedCustomerId(for toDo: ToDo) -> String? {
        if let linkedCustomerId = toDo.linkedCustomerId?.trimmingCharacters(in: .whitespacesAndNewlines),
           !linkedCustomerId.isEmpty {
            return linkedCustomerId
        }

        guard let relatedEntity = toDo.relatedEntity else {
            return nil
        }

        let relatedType = relatedEntity.type
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        guard relatedType == "customer" || relatedType == "customers" else {
            return nil
        }

        let relatedId = relatedEntity.id.trimmingCharacters(in: .whitespacesAndNewlines)
        return relatedId.isEmpty ? nil : relatedId
    }

    func linkedCustomerName(for toDo: ToDo) -> String? {
        guard let relatedEntity = toDo.relatedEntity else {
            return nil
        }

        let relatedType = relatedEntity.type
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        guard relatedType == "customer" || relatedType == "customers" else {
            return nil
        }

        let label = relatedEntity.label.trimmingCharacters(in: .whitespacesAndNewlines)
        return label.isEmpty ? nil : label
    }

    var currentUserDisplayName: String {
        let first = masterDataManager.user?.firstName ?? ""
        let last = masterDataManager.user?.lastName ?? ""
        let fullName = "\(first) \(last)".trimmingCharacters(in: .whitespacesAndNewlines)

        if !fullName.isEmpty {
            return fullName
        }

        return masterDataManager.user?.email ?? "Company user"
    }

    func customerNoteText(for toDo: ToDo) -> String {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? toDo.title.trimmingCharacters(in: .whitespacesAndNewlines)
            : title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDescription = description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? toDo.description.trimmingCharacters(in: .whitespacesAndNewlines)
            : description.trimmingCharacters(in: .whitespacesAndNewlines)

        var lines = [
            "Todo \(toDo.issueKey): \(cleanTitle)",
            "Status: \(status.title())",
            "Priority: \(toDo.priorityLabel)"
        ]

        if !cleanDescription.isEmpty {
            lines.append("")
            lines.append(cleanDescription)
        }

        return lines.joined(separator: "\n")
    }

    @MainActor
    func addTodoToCustomerNotes(_ toDo: ToDo) async {
        guard let company = masterDataManager.currentCompany else {
            customerNoteMessage = "Missing company."
            return
        }

        guard let customerId = linkedCustomerId(for: toDo) else {
            customerNoteMessage = "Todo is not linked to a customer."
            return
        }

        isAddingCustomerNote = true
        defer { isAddingCustomerNote = false }

        let userId = masterDataManager.user?.id ?? toDo.createdByUserId
        let authorName = currentUserDisplayName
        let now = Date()
        let noteText = customerNoteText(for: toDo)
        let note = CustomerNote(
            storedId: "comp_cus_note_\(UUID().uuidString)",
            companyId: company.id,
            customerId: customerId,
            customerName: linkedCustomerName(for: toDo),
            userId: userId,
            userName: authorName,
            authorId: userId,
            authorName: authorName,
            note: noteText,
            comment: noteText,
            audience: .all,
            visibility: CustomerNoteAudience.all.rawValue,
            resolved: false,
            date: now,
            createdAt: now,
            updatedAt: now
        )

        do {
            try await toDoVM.dataService.uploadCustomerNote(
                companyId: company.id,
                customerId: customerId,
                note: note
            )
            customerNoteMessage = "Added to customer notes."
        } catch {
            customerNoteMessage = "Could not add customer note."
            print("[ToDoDetailView][addTodoToCustomerNotes] \(error)")
        }
    }

    var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "checklist")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.secondary)
            Text("Select a todo")
                .font(.subheadline.weight(.semibold))
            Text("Tap a todo from the snapshot or todo list to view details.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .modifier(WorkspacePanelSurface())
    }

    func statusTone(_ toDo: ToDo) -> WorkspaceTone {
        if toDo.needsAttention {
            return .amber
        }

        switch toDo.statusKey {
        case "inprogress":
            return .blue
        case "done", "finished", "complete", "completed":
            return .emerald
        default:
            return .slate
        }
    }

    func priorityTone(_ priority: String) -> WorkspaceTone {
        switch priority.lowercased() {
        case "urgent":
            return .rose
        case "high":
            return .amber
        case "low":
            return .emerald
        default:
            return .slate
        }
    }

    func dueTone(_ toDo: ToDo) -> WorkspaceTone {
        switch toDo.dueState {
        case .overdue:
            return .rose
        case .today:
            return .amber
        case .upcoming:
            return .blue
        case .complete:
            return .emerald
        case .none:
            return .slate
        }
    }
}

private struct ToDoLinkedRecordView: View {
    let record: ToDoRelatedEntity
    let companyId: String
    let dataService: any ProductionDataServiceProtocol

    @State private var job: Job?
    @State private var lead: CompanyLeadSummary?
    @State private var unavailable = false

    var body: some View {
        Group {
            if let job {
                JobDetailView(job: job, dataService: dataService)
            } else if let lead {
                CompanyLeadDetailView(dataService: dataService, lead: lead)
            } else if unavailable {
                ContentUnavailableView("Linked record unavailable", systemImage: "link")
            } else {
                ProgressView()
            }
        }
        .task {
            do {
                if record.type == "job" {
                    job = try await dataService.getWorkOrderById(companyId: companyId, workOrderId: record.id)
                } else {
                    let snapshot = try await Firestore.firestore().collection("homeownerServiceRequests")
                        .document(record.id).getDocument(source: .server)
                    let result = CompanyLeadSummary(document: snapshot)
                    if snapshot.exists && result.companyId == companyId {
                        lead = result
                    } else {
                        unavailable = true
                    }
                }
            } catch {
                unavailable = true
            }
        }
    }
}

struct ToDoDetailView_Previews: PreviewProvider {
    static let dataService = ProductionDataService()
    static var previews: some View {
        ToDoDetailView(dataService: dataService, todoId: "todo_12345")
    }
}
