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
    @State private var showDelete = false
    @State private var deleteError: String?

    init(dataService: any ProductionDataServiceProtocol, taskGroup: JobTaskGroup) {
        self.dataService = dataService
        _group = State(initialValue: taskGroup)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WorkspaceCreateHeader(title: group.name, systemImage: "checklist")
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
                if masterDataManager.hasCompanyPermission("826") {
                    Button("Delete Task Group", systemImage: "trash", role: .destructive) { showDelete = true }
                        .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .rose))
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
                if masterDataManager.hasCompanyPermission("824"), !isLoading, loadError == nil {
                    WorkspaceEditButton { showEdit = true }
                }
            }
        }
        .sheet(isPresented: $showEdit) {
            if let companyID = masterDataManager.currentCompany?.id {
                EditTaskGroupView(dataService: dataService, companyID: companyID, group: group, tasks: tasks) { updated, updatedTasks in
                    group = updated
                    tasks = updatedTasks
                    if masterDataManager.selectedTaskGroup?.id == updated.id { masterDataManager.selectedTaskGroup = updated }
                }
            }
        }
        .task(id: masterDataManager.currentCompany?.id) { await load() }
        .refreshable { await load() }
        .confirmationDialog("Delete this task group?", isPresented: $showDelete, titleVisibility: .visible) {
            Button("Delete Task Group", role: .destructive) { Task { await delete() } }
        }
        .alert("Could Not Delete Task Group", isPresented: Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })) {
            Button("OK", role: .cancel) { deleteError = nil }
        } message: { Text(deleteError ?? "") }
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

    private func delete() async {
        guard let companyID = masterDataManager.currentCompany?.id, masterDataManager.hasCompanyPermission("826") else { return }
        do {
            try await dataService.deleteTaskGroup(companyId: companyID, taskGroupId: group.id)
            if masterDataManager.selectedTaskGroup?.id == group.id { masterDataManager.selectedTaskGroup = nil }
            dismiss()
        } catch { deleteError = error.userFacingMessage }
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
    let onSaved: (JobTaskGroup, [JobTaskGroupItem]) -> Void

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
    @State private var showError = false
    @State private var errorMessage = ""

    init(dataService: any ProductionDataServiceProtocol, companyID: String, group: JobTaskGroup, tasks: [JobTaskGroupItem],
         onSaved: @escaping (JobTaskGroup, [JobTaskGroupItem]) -> Void) {
        self.dataService = dataService
        self.companyID = companyID
        self.group = group
        self.originalTasks = tasks
        self.onSaved = onSaved
        _name = State(initialValue: group.name)
        _description = State(initialValue: group.description)
        _tasks = State(initialValue: tasks)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "Edit Task Group", systemImage: "checklist", subtitle: group.name)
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
            .padding(14)
            .disabled(isSaving)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceEditActions(isSaving: isSaving, canSave: !addingTask && !trimmed(name).isEmpty, cancel: { dismiss() }) {
                Task { await save() }
            }
        }
        .interactiveDismissDisabled(isSaving)
        .alert("Could Not Save Task Group", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage) }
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
        guard !isSaving, !trimmed(name).isEmpty, masterDataManager.currentCompany?.id == companyID,
              masterDataManager.hasCompanyPermission("824") else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let updated = try await dataService.saveTaskGroupEdits(companyId: companyID, group: group,
                name: trimmed(name), description: trimmed(description), originalTasks: originalTasks, tasks: tasks)
            onSaved(updated, tasks)
            dismiss()
        } catch {
            errorMessage = error.userFacingMessage
            showError = true
        }
    }
}
