import SwiftUI

struct TaskGroupDetailView: View {
    let dataService: any ProductionDataServiceProtocol

    @EnvironmentObject private var masterDataManager: MasterDataManager
    @Environment(\.dismiss) private var dismiss
    @State private var group: JobTaskGroup
    @State private var tasks: [JobTaskGroupItem] = []
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var showEdit = false
    @State private var editIncludesTasks = false
    @State private var deletedGroupCompanyID: String?

    private var canEditLoadedGroup: Bool {
        masterDataManager.hasCompanyPermission("824") && !isLoading && loadError == nil
    }

    private var canOpenEditor: Bool {
        canEditLoadedGroup || (masterDataManager.hasCompanyPermission("826") &&
            (!masterDataManager.hasCompanyPermission("824") || loadError != nil))
    }

    init(dataService: any ProductionDataServiceProtocol, taskGroup: JobTaskGroup) {
        self.dataService = dataService
        _group = State(initialValue: taskGroup)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WorkspaceIdentityHeader(title: group.name, eyebrow: "Task Group", systemImage: "checklist")
                WorkspacePanel(title: "Group Details", systemImage: "folder") {
                    WorkspaceDetailField(title: "Name", value: group.name)
                    WorkspaceDetailField(title: "Description", value: group.description)
                }
                WorkspacePanel(title: "Tasks", systemImage: "checklist") {
                    if isLoading {
                        ProgressView("Loading tasks…")
                    } else if let loadError {
                        Text(loadError).foregroundStyle(.secondary)
                    } else if tasks.isEmpty {
                        Text("No tasks yet.").foregroundStyle(.secondary)
                    } else {
                        ForEach(tasks) { task in TaskGroupItemSummary(task: task) }
                    }
                }
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Task Group Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if canOpenEditor, masterDataManager.currentCompany != nil {
                    WorkspaceEditButton {
                        editIncludesTasks = canEditLoadedGroup
                        showEdit = true
                    }
                }
            }
        }
        .sheet(isPresented: $showEdit, onDismiss: finishEditing) {
            if let companyID = masterDataManager.currentCompany?.id {
                EditTaskGroupView(dataService: dataService, companyID: companyID, group: group, tasks: tasks,
                                  allowsEdits: editIncludesTasks) { updated, updatedTasks in
                    guard masterDataManager.currentCompany?.id == companyID else { return }
                    group = updated
                    tasks = updatedTasks
                    if masterDataManager.selectedTaskGroup?.id == updated.id { masterDataManager.selectedTaskGroup = updated }
                } onDeleted: {
                    deletedGroupCompanyID = companyID
                }
            }
        }
        .onChange(of: masterDataManager.currentCompany?.id) { _, _ in showEdit = false }
        .task(id: masterDataManager.currentCompany?.id) { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        guard let companyID = masterDataManager.currentCompany?.id else { return }
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            let updated = try await dataService.getAllTaskGroupById(companyId: companyID, taskGroupId: group.id)
            let items = try await dataService.getAllTaskGroupItems(companyId: companyID, taskGroupId: group.id)
            guard !Task.isCancelled, masterDataManager.currentCompany?.id == companyID else { return }
            group = updated
            tasks = items
        } catch {
            if !Task.isCancelled { loadError = error.userFacingMessage }
        }
    }

    private func finishEditing() {
        guard let companyID = deletedGroupCompanyID else { return }
        deletedGroupCompanyID = nil
        guard masterDataManager.currentCompany?.id == companyID else { return }
        if masterDataManager.selectedTaskGroup?.id == group.id { masterDataManager.selectedTaskGroup = nil }
        if UIDevice.isIPhone { dismiss() }
    }
}

private struct TaskGroupItemSummary: View {
    let task: JobTaskGroupItem
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(task.name).font(.subheadline.weight(.semibold))
            Text("\(task.type.rawValue) • \(task.estimatedTime) min")
                .font(.caption).foregroundStyle(.secondary)
            if !task.description.isEmpty {
                Text(task.description).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(WorkspaceInputSurface())
    }
}

private struct EditTaskGroupView: View {
    let dataService: any ProductionDataServiceProtocol
    let companyID: String
    let group: JobTaskGroup
    let originalTasks: [JobTaskGroupItem]
    let allowsEdits: Bool
    let onSaved: (JobTaskGroup, [JobTaskGroupItem]) -> Void
    let onDeleted: () -> Void

    @EnvironmentObject private var masterDataManager: MasterDataManager
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var description: String
    @State private var tasks: [JobTaskGroupItem]
    @State private var addingTask = false
    @State private var taskName = ""
    @State private var taskDescription = ""
    @State private var minutes = "0"
    @State private var taskType: JobTaskType = .basic
    @State private var isSaving = false
    @State private var isDeleting = false
    @State private var showDelete = false
    @State private var showError = false
    @State private var errorTitle = ""
    @State private var errorMessage = ""

    init(dataService: any ProductionDataServiceProtocol, companyID: String, group: JobTaskGroup, tasks: [JobTaskGroupItem],
         allowsEdits: Bool, onSaved: @escaping (JobTaskGroup, [JobTaskGroupItem]) -> Void, onDeleted: @escaping () -> Void) {
        self.dataService = dataService
        self.companyID = companyID
        self.group = group
        self.originalTasks = tasks
        self.allowsEdits = allowsEdits
        self.onSaved = onSaved
        self.onDeleted = onDeleted
        _name = State(initialValue: group.name)
        _description = State(initialValue: group.description)
        _tasks = State(initialValue: tasks)
    }

    private var canEdit: Bool { allowsEdits && masterDataManager.hasCompanyPermission("824") }
    private var canDelete: Bool { masterDataManager.hasCompanyPermission("826") }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "Edit Task Group", systemImage: "checklist", subtitle: group.name)
                if canEdit {
                    groupFields
                }
                if canDelete {
                    Button(role: .destructive) { showDelete = true } label: {
                        if isDeleting {
                            ProgressView("Deleting…")
                        } else {
                            Label("Delete Task Group", systemImage: "trash")
                        }
                    }
                    .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .rose))
                }
            }
            .padding(14)
            .disabled(isSaving || isDeleting)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if canEdit {
                WorkspaceEditActions(isSaving: isSaving, canSave: !addingTask && !trimmed(name).isEmpty, cancel: { dismiss() }) {
                    Task { await save() }
                }
                .disabled(isDeleting)
            } else {
                WorkspaceCreateActionBar(cancel: { dismiss() }) { EmptyView() }
                    .disabled(isDeleting)
            }
        }
        .interactiveDismissDisabled(isSaving || isDeleting)
        .confirmationDialog("Delete this task group?", isPresented: $showDelete, titleVisibility: .visible) {
            Button("Delete Task Group", role: .destructive) { Task { await delete() } }
            Button("Cancel", role: .cancel) { }
        }
        .alert(errorTitle, isPresented: $showError) {
            Button("OK", role: .cancel) { }
        } message: { Text(errorMessage) }
    }

    private var groupFields: some View {
        VStack(spacing: 14) {
            WorkspacePanel(title: "Group Details", systemImage: "folder") {
                WorkspaceEditField(title: "Name") { TextField("Task group name", text: $name) }
                WorkspaceEditField(title: "Description") {
                    TextField("Optional description", text: $description, axis: .vertical).lineLimit(2...6)
                }
            }
            WorkspacePanel(title: "Tasks", systemImage: "checklist") {
                ForEach(tasks) { task in
                    HStack {
                        TaskGroupItemSummary(task: task)
                        Button("Remove \(task.name)", systemImage: "trash", role: .destructive) {
                            tasks.removeAll { $0.id == task.id }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .rose))
                    }
                }
                if addingTask { taskFields } else {
                    Button("Add Task", systemImage: "plus") { addingTask = true }
                        .buttonStyle(WorkspaceOutlinedButtonStyle())
                }
            }
        }
    }

    private var taskFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            WorkspaceSectionHeading(title: "New Task", systemImage: "plus.circle")
            WorkspaceEditField(title: "Task Name") { TextField("Task name", text: $taskName) }
            Picker("Type", selection: $taskType) {
                ForEach(JobTaskType.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            WorkspaceEditField(title: "Description") { TextField("Optional notes", text: $taskDescription, axis: .vertical) }
            WorkspaceEditField(title: "Estimated Minutes") { TextField("0", text: $minutes).keyboardType(.numberPad) }
            HStack {
                Button("Cancel Task") { resetTask() }.buttonStyle(WorkspaceOutlinedButtonStyle(tone: .slate))
                Button("Add Task") {
                    guard let duration = Int(minutes), duration >= 0 else { return }
                    tasks.append(JobTaskGroupItem(id: UUID().uuidString, name: trimmed(taskName), type: taskType,
                                                  description: trimmed(taskDescription), estimatedTime: duration))
                    resetTask()
                }
                .buttonStyle(WorkspaceOutlinedButtonStyle())
                .disabled(trimmed(taskName).isEmpty || (Int(minutes) ?? -1) < 0)
            }
        }
    }

    private func resetTask() {
        taskName = ""
        taskDescription = ""
        minutes = "0"
        taskType = .basic
        addingTask = false
    }

    private func trimmed(_ value: String) -> String { value.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func save() async {
        guard !isSaving, !isDeleting, canEdit, !addingTask, !trimmed(name).isEmpty,
              masterDataManager.currentCompany?.id == companyID else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let updated = try await dataService.saveTaskGroupEdits(companyId: companyID, group: group,
                name: trimmed(name), description: trimmed(description), originalTasks: originalTasks, tasks: tasks)
            onSaved(updated, tasks)
            dismiss()
        } catch {
            errorTitle = "Could Not Save Task Group"
            errorMessage = error.userFacingMessage
            showError = true
        }
    }

    private func delete() async {
        guard !isSaving, !isDeleting, canDelete, masterDataManager.currentCompany?.id == companyID else { return }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await dataService.deleteTaskGroup(companyId: companyID, taskGroupId: group.id)
            onDeleted()
            dismiss()
        } catch {
            errorTitle = "Could Not Delete Task Group"
            errorMessage = error.userFacingMessage
            showError = true
        }
    }
}
