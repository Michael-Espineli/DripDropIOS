//
//  TaskGroupDetailView.swift
//  DripDrop
//
//  Created by Michael Espineli on 12/8/24.
//

import SwiftUI

@MainActor
final class TaskGroupDetailViewViewModel: ObservableObject {
    let dataService: any ProductionDataServiceProtocol

    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
    }

    @Published var showNewTaskGroup: Bool = false

    @Published var name: String = ""
    @Published var description: String = ""
    @Published var previousTaskItemList: [JobTaskGroupItem] = []
    @Published private(set) var typeList: [String] = []

    @Published var taskItemList: [JobTaskGroupItem] = []
    @Published var addNewItem: Bool = false

    @Published var itemName: String = ""
    @Published var itemType: JobTaskType = .basic
    @Published var itemDescription: String = ""
    @Published var itemEstimatedTime: String = "0"

    @Published var isLoading: Bool = false
    @Published var isSubmitting: Bool = false
    @Published var showError: Bool = false
    @Published var errorMessage: String = ""
    @Published var showSuccess: Bool = false

    var canAddItem: Bool {
        !itemName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        Int(itemEstimatedTime) != nil
    }

    var canSave: Bool {
        !isSubmitting &&
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func onLoad(companyId: String, taskGroup: JobTaskGroup) {
        Task {
            do {
                isLoading = true

                self.name = taskGroup.name
                self.description = taskGroup.description
                self.typeList = JobTaskType.allCases.map(\.rawValue)

                let items = try await dataService.getAllTaskGroupItems(
                    companyId: companyId,
                    taskGroupId: taskGroup.id
                )

                self.taskItemList = items
                self.previousTaskItemList = items
                self.isLoading = false
            } catch {
                isLoading = false
                showError = true
                errorMessage = error.userFacingMessage
                print(error)
            }
        }
    }


    func validateEstimatedTime() {
        guard !itemEstimatedTime.isEmpty else { return }

        if Int(itemEstimatedTime) == nil {
            itemEstimatedTime = String(itemEstimatedTime.dropLast())
        }
    }

    func clearNewItem() {
        addNewItem = false
        itemEstimatedTime = "0"
        itemName = ""
        itemType = .basic
        itemDescription = ""
    }

    func uploadTaskItem(companyId: String, taskGroupId: String, task: JobTaskGroupItem) {
        Task {
            do {
                try await dataService.uploadNewTaskGroupItem(
                    companyId: companyId,
                    taskGroupId: taskGroupId,
                    taskGroupItem: task
                )
            } catch {
                showError = true
                errorMessage = error.userFacingMessage
                print(error)
            }
        }
    }

    func addItemToList(companyId: String, taskGroupId: String) {
        let trimmedName = itemName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDescription = itemDescription.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedName.isEmpty else {
            errorMessage = "Task name is required."
            showError = true
            return
        }

        guard let time = Int(itemEstimatedTime) else {
            errorMessage = "Estimated time must be a whole number."
            showError = true
            return
        }


        let item = JobTaskGroupItem(
            id: UUID().uuidString,
            name: trimmedName,
            type: itemType,
            description: trimmedDescription,
            estimatedTime: time
        )

        withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
            taskItemList.append(item)
            showError = false
            errorMessage = ""
            clearNewItem()
        }

        uploadTaskItem(
            companyId: companyId,
            taskGroupId: taskGroupId,
            task: item
        )

        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    func removeItem(
        _ item: JobTaskGroupItem,
        companyId: String,
        taskGroupId: String
    ) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
            taskItemList.removeAll { $0.id == item.id }
        }

        deleteTask(
            companyId: companyId,
            taskGroupId: taskGroupId,
            taskId: item.id
        )

        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    func deleteTaskGroup(
        companyId: String,
        taskGroupId: String,
        onSuccess: @escaping () -> Void
    ) {
        Task {
            do {
                isSubmitting = true

                try await dataService.deleteTaskGroup(
                    companyId: companyId,
                    taskGroupId: taskGroupId
                )

                isSubmitting = false

                #if os(iOS)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                #endif

                onSuccess()
            } catch {
                isSubmitting = false
                showError = true
                errorMessage = error.userFacingMessage
                print(error)

                #if os(iOS)
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                #endif
            }
        }
    }

    func deleteTask(companyId: String, taskGroupId: String, taskId: String) {
        Task {
            do {
                try await dataService.deleteTaskGroupItem(
                    companyId: companyId,
                    taskGroupId: taskGroupId,
                    taskId: taskId
                )
            } catch {
                showError = true
                errorMessage = error.userFacingMessage
                print(error)
            }
        }
    }

    func saveTaskGroup(
        companyId: String,
        taskGroup: JobTaskGroup,
        onSuccess: @escaping (JobTaskGroup) -> Void
    ) {
        Task {
            do {
                let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                let trimmedDescription = description.trimmingCharacters(in: .whitespacesAndNewlines)

                guard !trimmedName.isEmpty else {
                    errorMessage = "Task group name is required."
                    showError = true
                    return
                }

                isSubmitting = true
                showError = false
                errorMessage = ""
                var updatedTaskGroup = taskGroup
                updatedTaskGroup.name = trimmedName
                updatedTaskGroup.description = trimmedDescription
                updatedTaskGroup.numberOfTasks = taskItemList.count

                try await dataService.uploadNewTaskGroup(
                    companyId: companyId,
                    taskGroup: updatedTaskGroup
                )

                showSuccess = true
                isSubmitting = false

                #if os(iOS)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                #endif

                onSuccess(updatedTaskGroup)

                Task {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    showSuccess = false
                }
            } catch {
                isSubmitting = false
                showError = true
                errorMessage = error.userFacingMessage
                print(error)

                #if os(iOS)
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                #endif
            }
        }
    }
}

struct TaskGroupDetailView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @Environment(\.dismiss) private var dismiss
    @StateObject private var VM: TaskGroupDetailViewViewModel
    @State private var taskGroup: JobTaskGroup

    init(dataService: any ProductionDataServiceProtocol, taskGroup: JobTaskGroup) {
        _VM = StateObject(wrappedValue: TaskGroupDetailViewViewModel(dataService: dataService))
        _taskGroup = State(wrappedValue: taskGroup)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WorkspaceIdentityHeader(
                    title: taskGroup.name,
                    eyebrow: "Task Group",
                    systemImage: "checklist"
                )

                if VM.isLoading {
                    ProgressView("Loading tasks…")
                } else {
                    details
                    tasks
                    actions
                }

                if VM.showSuccess {
                    Label("Task group saved.", systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .navigationTitle("Task Group Details")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let companyID = masterDataManager.currentCompany?.id {
                VM.onLoad(companyId: companyID, taskGroup: taskGroup)
            }
        }
        .onChange(of: VM.itemEstimatedTime) { _ in VM.validateEstimatedTime() }
        .alert("Task Group", isPresented: $VM.showError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(VM.errorMessage)
        }
    }

    private var details: some View {
        WorkspacePanel(title: "Group Details", systemImage: "folder") {
            field("Name") {
                TextField("Task group name", text: $VM.name)
            }
            field("Description") {
                TextField("Optional description", text: $VM.description, axis: .vertical)
                    .lineLimit(2...6)
            }
        }
    }

    private var tasks: some View {
        WorkspacePanel(title: "Tasks", systemImage: "checklist") {
            if VM.taskItemList.isEmpty {
                Text("No tasks yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(VM.taskItemList) { item in
                taskRow(item)
            }
            if VM.addNewItem {
                newTask
            } else {
                Button {
                    VM.addNewItem = true
                } label: {
                    Label("New Task", systemImage: "plus")
                }
                .buttonStyle(WorkspaceOutlinedButtonStyle())
            }
        }
    }

    private var newTask: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()

            WorkspaceSectionHeading(title: "New Task", systemImage: "plus.circle")
            field("Task Name") {
                TextField("Task name", text: $VM.itemName)
            }
            Picker("Task Type", selection: $VM.itemType) {
                ForEach(JobTaskType.allCases, id: \.self) { type in
                    Text(type.rawValue).tag(type)
                }
            }
            .pickerStyle(.menu)

            field("Description") {
                TextField("Optional task notes", text: $VM.itemDescription, axis: .vertical)
                    .lineLimit(2...5)
            }
            field("Estimated Minutes") {
                TextField("0", text: $VM.itemEstimatedTime)
                    .keyboardType(.numberPad)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { newTaskActions }
                VStack(alignment: .leading, spacing: 8) { newTaskActions }
            }
        }
    }

    @ViewBuilder
    private var newTaskActions: some View {
        Button("Cancel") { VM.clearNewItem() }
            .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .slate))
        Button {
            guard let companyID = masterDataManager.currentCompany?.id else { return }
            VM.addItemToList(companyId: companyID, taskGroupId: taskGroup.id)
        } label: {
            Label("Add Task", systemImage: "plus")
        }
        .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .emerald))
        .disabled(!VM.canAddItem || VM.isSubmitting)
    }

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { actionButtons }
            VStack(alignment: .leading, spacing: 8) { actionButtons }
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        Button {
            guard let companyID = masterDataManager.currentCompany?.id else { return }
            VM.saveTaskGroup(companyId: companyID, taskGroup: taskGroup) { taskGroup = $0 }
        } label: {
            Label(VM.isSubmitting ? "Saving…" : "Save Task Group", systemImage: "checkmark")
        }
        .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .emerald))
        .disabled(!VM.canSave)

        Button(role: .destructive) {
            guard let companyID = masterDataManager.currentCompany?.id else { return }
            VM.deleteTaskGroup(companyId: companyID, taskGroupId: taskGroup.id) {
                if masterDataManager.selectedTaskGroup?.id == taskGroup.id {
                    masterDataManager.selectedTaskGroup = nil
                }
                dismiss()
            }
        } label: {
            Label("Delete Task Group", systemImage: "trash")
        }
        .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .rose))
        .disabled(VM.isSubmitting)
    }

    private func taskRow(_ item: JobTaskGroupItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                    .font(.subheadline.weight(.semibold))
                Text("\(item.type.rawValue) • \(item.estimatedTime) min")
                    .font(.caption)
                    .foregroundStyle(Color.primary.opacity(0.72))
                if !item.description.isEmpty {
                    Text(item.description)
                        .font(.caption)
                        .foregroundStyle(Color.primary.opacity(0.72))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(role: .destructive) {
                guard let companyID = masterDataManager.currentCompany?.id else { return }
                VM.removeItem(item, companyId: companyID, taskGroupId: taskGroup.id)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .rose))
            .accessibilityLabel("Remove \(item.name)")
        }
        .modifier(WorkspaceInputSurface())
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.medium))
            content()
                .modifier(WorkspaceInputSurface())
        }
    }
}
