//
//  ServiceStopTaskView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 3/18/24.
//

import Foundation
import SwiftUI

enum ServiceStopContinuationGate {
    case startRoute
    case startServiceStop

    var title: String {
        switch self {
        case .startRoute:
            return "Start Route to Continue"
        case .startServiceStop:
            return "Start Service Stop to Continue"
        }
    }
}

enum ServiceStopTaskAddScope: String, CaseIterable, Identifiable {
    case currentStop
    case nextStop
    case allFutureStops

    var id: String { rawValue }

    var title: String {
        switch self {
        case .currentStop:
            return "Current Stop"
        case .nextStop:
            return "Next Stop"
        case .allFutureStops:
            return "All Future Stops"
        }
    }

    var subtitle: String {
        switch self {
        case .currentStop:
            return "Adds this task to the stop you are working now."
        case .nextStop:
            return "Adds a one-off task to the next generated stop."
        case .allFutureStops:
            return "Adds this task to the recurring template and future scheduled stops."
        }
    }
}

extension ActiveRouteStatus {
    var requiresStartToContinueServiceStopWork: Bool {
        switch self {
        case .didNotStart, .onBreak, .traveling, .finished:
            return true
        case .inProgress:
            return false
        }
    }
}

struct ServiceStopContinuationBanner: View {
    let title: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Divider()
                .opacity(0.35)

            Button(action: action) {
                HStack(spacing: 10) {
                    Image(systemName: "play.fill")
                        .font(.caption.weight(.bold))

                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)

                    Spacer(minLength: 8)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 12)
            .background(.regularMaterial)
        }
    }
}

@MainActor
final class ServiceStopTaskViewModel: ObservableObject {
    let dataService: any ProductionDataServiceProtocol

    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
    }

    @Published var showAlert: Bool = false
    @Published var alertMessage: String = ""

    @Published var showAddCurrentStopTask: Bool = false
    @Published var showAddNextRecurringStopTask: Bool = false
    @Published var showAddTaskScopeDialog: Bool = false
    @Published var showAddRepairRequest: Bool = false

    @Published var pendingCurrentStopTasks: [JobTaskGroupItem] = []
    @Published var pendingNextRecurringStopTasks: [JobTaskGroupItem] = []

    @Published var isSavingNewTask: Bool = false
    @Published var showAttachJobTasks: Bool = false
    @Published var attachableJobTasks: [JobTask] = []
    @Published var selectedAttachJobTaskIds: Set<String> = []
    @Published var selectedAddTaskScope: ServiceStopTaskAddScope = .currentStop

    func finishServiceStopTask(
        companyId: String,
        serviceStop: ServiceStop,
        task: ServiceStopTask,
        status: JobTaskStatus
    ) async throws {
        try await saveTaskStatus(companyId: companyId, serviceStop: serviceStop, task: task, status: status)
        let historyCompanyId = jobTaskCompanyId(companyId: companyId, serviceStop: serviceStop)

        if status == .finished {
            // Maintenance/repair history is recovered by server task triggers.
            // Replacement installation still uses the existing native workflow.
            if task.type == .replace {
                try await EquipmentTaskHistoryService(dataService: dataService)
                    .recordServiceStopTaskCompletion(
                        companyId: historyCompanyId,
                        serviceStop: serviceStop,
                        task: task
                    )
            }

            try await BodyOfWaterTaskHistoryService(dataService: dataService)
                .recordServiceStopTaskCompletion(
                    companyId: historyCompanyId,
                    serviceStop: serviceStop,
                    task: task
                )
        }
    }

    func unfinishServiceStopTask(
        companyId: String,
        serviceStop: ServiceStop,
        task: ServiceStopTask,
        status: JobTaskStatus
    ) async throws {
        try await saveTaskStatus(companyId: companyId, serviceStop: serviceStop, task: task, status: status)
    }

    private func saveTaskStatus(
        companyId: String,
        serviceStop: ServiceStop,
        task: ServiceStopTask,
        status: JobTaskStatus
    ) async throws {
        // Confirm the canonical job task first. Its server trigger can recover
        // the scheduled copy if the second write is interrupted.
        let jobId = serviceStop.jobId.trimmingCharacters(in: .whitespacesAndNewlines)
        let jobTaskId = task.jobTaskId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !jobId.isEmpty && !jobTaskId.isEmpty {
            try await dataService.updateJobTaskStatus(
                companyId: jobTaskCompanyId(companyId: companyId, serviceStop: serviceStop),
                jobId: jobId,
                taskId: jobTaskId,
                status: status
            )
        }
        try await dataService.updateServiceStopTaskStatus(
            companyId: companyId,
            serviceStopId: serviceStop.id,
            taskId: task.id,
            status: status
        )
    }

    private func jobTaskCompanyId(companyId: String, serviceStop: ServiceStop) -> String {
        if serviceStop.otherCompany, let mainCompanyId = serviceStop.mainCompanyId {
            return mainCompanyId
        }

        return companyId
    }

    func loadAttachableJobTasks(
        companyId: String,
        serviceStop: ServiceStop,
        currentTasks: [ServiceStopTask]
    ) async throws {
        guard !serviceStop.jobId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            attachableJobTasks = []
            selectedAttachJobTaskIds = []
            return
        }

        let jobCompanyId = jobTaskCompanyId(companyId: companyId, serviceStop: serviceStop)
        let jobTasks = try await dataService.getJobTasks(
            companyId: jobCompanyId,
            jobId: serviceStop.jobId
        )
        let currentJobTaskIds = Set(currentTasks.compactMap { task in
            task.jobTaskId.isEmpty ? nil : task.jobTaskId
        })

        attachableJobTasks = jobTasks.filter { task in
            guard !currentJobTaskIds.contains(task.id) else { return false }
            guard task.status != .finished else { return false }

            let assignedStopId = task.serviceStopId.id.trimmingCharacters(in: .whitespacesAndNewlines)
            return assignedStopId.isEmpty || assignedStopId == serviceStop.id
        }
        selectedAttachJobTaskIds = []
    }

    func attachSelectedJobTasksToCurrentStop(
        companyId: String,
        serviceStop: ServiceStop,
        taskList: Binding<[ServiceStopTask]>
    ) {
        guard !selectedAttachJobTaskIds.isEmpty else { return }

        Task {
            do {
                isSavingNewTask = true

                let jobCompanyId = jobTaskCompanyId(companyId: companyId, serviceStop: serviceStop)
                let job = try await dataService.getWorkOrderById(
                    companyId: jobCompanyId,
                    workOrderId: serviceStop.jobId
                )
                let selectedTasks = attachableJobTasks.filter { selectedAttachJobTaskIds.contains($0.id) }
                var newStopTasks: [ServiceStopTask] = []

                for jobTask in selectedTasks {
                    let stopTask = makeServiceStopTask(
                        from: jobTask,
                        serviceStop: serviceStop,
                        jobInternalId: job.internalId
                    )

                    try await dataService.uploadServiceStopTask(
                        companyId: companyId,
                        serviceStopId: serviceStop.id,
                        task: stopTask
                    )

                    try dataService.updateJobTaskWorkerId(
                        companyId: jobCompanyId,
                        jobId: serviceStop.jobId,
                        taskId: jobTask.id,
                        workerId: serviceStop.techId
                    )
                    try dataService.updateJobTaskWorkerName(
                        companyId: jobCompanyId,
                        jobId: serviceStop.jobId,
                        taskId: jobTask.id,
                        workerName: serviceStop.tech
                    )
                    try dataService.updateJobTaskWorkerType(
                        companyId: jobCompanyId,
                        jobId: serviceStop.jobId,
                        taskId: jobTask.id,
                        workerType: .employee
                    )
                    try dataService.updateJobTaskServiceStopId(
                        companyId: jobCompanyId,
                        jobId: serviceStop.jobId,
                        taskId: jobTask.id,
                        serviceStopId: IdInfo(id: serviceStop.id, internalId: serviceStop.internalId)
                    )
                    try await dataService.updateJobTaskStatus(
                        companyId: jobCompanyId,
                        jobId: serviceStop.jobId,
                        taskId: jobTask.id,
                        status: .scheduled
                    )

                    newStopTasks.append(stopTask)
                }

                withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
                    taskList.wrappedValue.append(contentsOf: newStopTasks)
                }

                attachableJobTasks.removeAll { selectedAttachJobTaskIds.contains($0.id) }
                selectedAttachJobTaskIds = []
                showAttachJobTasks = false
                isSavingNewTask = false

                #if os(iOS)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                #endif
            } catch {
                isSavingNewTask = false
                alertMessage = error.userFacingMessage
                showAlert = true
                print(error)

                #if os(iOS)
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                #endif
            }
        }
    }
    func addPendingTasksToCurrentServiceStop(
        companyId: String,
        serviceStop: ServiceStop,
        taskList: Binding<[ServiceStopTask]>
    ) {
        guard !isSavingNewTask, !pendingCurrentStopTasks.isEmpty else { return }
        isSavingNewTask = true
        Task {
            defer { isSavingNewTask = false }
            do {
                for item in pendingCurrentStopTasks {
                    let task = Self.makeServiceStopTask(
                        from: item,
                        serviceStop: serviceStop,
                        workerType: .notAssigned,
                        id: "comp_ss_task_" + item.id
                    )
                    try await dataService.createRouteStopTask(companyId: companyId, stop: serviceStop, task: task)
                    if !taskList.wrappedValue.contains(where: { $0.id == task.id }) {
                        taskList.wrappedValue.append(task)
                    }
                    pendingCurrentStopTasks.removeAll { $0.id == item.id }
                }

                #if os(iOS)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                #endif
            } catch {
                alertMessage = error.userFacingMessage
                showAlert = true
                #if os(iOS)
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                #endif
            }
        }
    }
    func addPendingTasksToNextStop(
        companyId: String,
        serviceStop: ServiceStop
    ) {
        guard !isSavingNewTask, !pendingNextRecurringStopTasks.isEmpty else { return }
        guard !serviceStop.recurringServiceStopId.isEmpty else { return }

        isSavingNewTask = true
        let scope = selectedAddTaskScope
        Task {
            do {

                let futureStops = try await dataService
                    .getAllServiceStopsByRecurringServiceStopIdAfterDate(
                        companyId: companyId,
                        recurringServiceStopId: serviceStop.recurringServiceStopId,
                        date: serviceStop.serviceDate
                    )
                    .filter {
                        $0.id != serviceStop.id && $0.serviceDate > serviceStop.serviceDate &&
                        $0.operationStatus == .notFinished && $0.startTime == nil && $0.endTime == nil &&
                        $0.serviceLocationId == serviceStop.serviceLocationId
                    }
                    .sorted { $0.serviceDate < $1.serviceDate }

                guard scope != .nextStop || !futureStops.isEmpty else {
                    throw NSError(
                        domain: "ServiceStopTaskViewModel",
                        code: 404,
                        userInfo: [NSLocalizedDescriptionKey: "No future service stops were found for this recurring stop."]
                    )
                }

                let targetStops: [ServiceStop]

                switch scope {
                case .currentStop:
                    targetStops = []
                case .nextStop:
                    targetStops = Array(futureStops.prefix(1))
                case .allFutureStops:
                    targetStops = futureStops
                }

                for item in pendingNextRecurringStopTasks {
                    let recurringTask: RecurringServiceStopTask?

                    if scope == .allFutureStops {
                        let task = makeRecurringServiceStopTask(from: item)
                        try await dataService.uploadRecurringServiceStopTask(
                            companyId: companyId,
                            recurringServiceStopId: serviceStop.recurringServiceStopId,
                            task: task
                        )
                        recurringTask = task
                    } else {
                        recurringTask = nil
                    }

                    for futureStop in targetStops {
                        let serviceStopTask = Self.makeServiceStopTask(
                            from: item,
                            serviceStop: futureStop,
                            workerType: .notAssigned,
                            recurringServiceStopTaskId: recurringTask?.id ?? "",
                            id: "comp_ss_task_" + item.id
                        )

                        try await dataService.createRouteStopTask(
                            companyId: companyId,
                            stop: futureStop,
                            task: serviceStopTask
                        )
                    }
                }

                pendingNextRecurringStopTasks = []
                isSavingNewTask = false

                #if os(iOS)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                #endif
            } catch {
                isSavingNewTask = false
                alertMessage = error.userFacingMessage
                showAlert = true
                print(error)

                #if os(iOS)
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                #endif
            }
        }
    }

    func makeRecurringServiceStopTask(from item: JobTaskGroupItem) -> RecurringServiceStopTask {
        RecurringServiceStopTask(
            id: "comp_rss_task_" + item.id,
            name: item.name,
            description: item.description,
            type: item.type,
            estimatedTime: item.estimatedTime,
            status: .unassigned,
            isTaskGroup: false,
            taskGroupId: "",
            taskGroupTaskId: "",
            bodyOfWaterId: item.bodyOfWaterId
        )
    }

    static func makeServiceStopTask(
        from item: JobTaskGroupItem,
        serviceStop: ServiceStop,
        workerId: String = "",
        workerType: WorkerTypeEnum = .employee,
        workerName: String = "",
        recurringServiceStopTaskId: String = "",
        id: String = "comp_ss_task_" + UUID().uuidString
    ) -> ServiceStopTask {
        ServiceStopTask(
            id: id,
            name: item.name,
            type: item.type,
            status: .scheduled,
            contractedRate: 0,
            estimatedTime: item.estimatedTime,
            customerApproval: false,
            actualTime: 0,
            workerId: workerId,
            workerType: workerType,
            workerName: workerName,
            laborContractId: serviceStop.laborContractId,
            serviceStopId: IdInfo(
                id: serviceStop.id,
                internalId: serviceStop.internalId
            ),
            jobId: IdInfo(
                id: serviceStop.jobId,
                internalId: ""
            ),
            recurringServiceStopId: IdInfo(
                id: serviceStop.recurringServiceStopId,
                internalId: ""
            ),
            jobTaskId: "",
            recurringServiceStopTaskId: recurringServiceStopTaskId,
            equipmentId: "",
            serviceLocationId: serviceStop.serviceLocationId,
            bodyOfWaterId: item.bodyOfWaterId ?? "",
            shoppingListItemId: ""
        )
    }

    func makeServiceStopTask(
        from jobTask: JobTask,
        serviceStop: ServiceStop,
        jobInternalId: String
    ) -> ServiceStopTask {
        ServiceStopTask(
            id: "comp_ss_task_" + UUID().uuidString,
            name: jobTask.name,
            type: jobTask.type,
            status: .scheduled,
            contractedRate: 0,
            estimatedTime: jobTask.estimatedTime,
            customerApproval: jobTask.customerApproval,
            actualTime: jobTask.actualTime,
            workerId: serviceStop.techId,
            workerType: .employee,
            workerName: serviceStop.tech,
            laborContractId: serviceStop.laborContractId,
            serviceStopId: IdInfo(
                id: serviceStop.id,
                internalId: serviceStop.internalId
            ),
            jobId: IdInfo(
                id: serviceStop.jobId,
                internalId: jobInternalId
            ),
            recurringServiceStopId: IdInfo(
                id: serviceStop.recurringServiceStopId,
                internalId: ""
            ),
            jobTaskId: jobTask.id,
            recurringServiceStopTaskId: "",
            equipmentId: jobTask.equipmentId,
            serviceLocationId: serviceStop.serviceLocationId,
            bodyOfWaterId: jobTask.bodyOfWaterId,
            shoppingListItemId: jobTask.dataBaseItemId
        )
    }
}

struct ServiceStopTaskView: View {
    init(
        dataService: any ProductionDataServiceProtocol,
        taskList: Binding<[ServiceStopTask]>,
        serviceStopId: String,
        presentedStop: ServiceStop? = nil,
        bodiesOfWater: [BodyOfWater] = [],
        isLoadingTasks: Bool = false,
        onPartApprovalCreated: @escaping () async -> Void = {}
    ) {
        _VM = StateObject(wrappedValue: ServiceStopTaskViewModel(dataService: dataService))
        self._taskList = taskList
        _serviceStopId = State(wrappedValue: serviceStopId)
        self.presentedStop = presentedStop
        self.bodiesOfWater = bodiesOfWater
        self.isLoadingTasks = isLoadingTasks
        self.onPartApprovalCreated = onPartApprovalCreated
    }

    @EnvironmentObject var dataService: ProductionDataService
    @EnvironmentObject var masterDataService: MasterDataManager
    @EnvironmentObject var navigationManager: NavigationStateManager
    @EnvironmentObject private var vm: MobileDailyRouteDisplayViewModel

    @StateObject var VM: ServiceStopTaskViewModel

    @State var serviceStopId: String
    @State private var showJobMaterials = false
    @State private var showShoppingItemSheet: Bool = false
    @State private var showPartApprovalSheet: Bool = false
    @Binding var taskList: [ServiceStopTask]
    let presentedStop: ServiceStop?
    let bodiesOfWater: [BodyOfWater]
    let isLoadingTasks: Bool
    let onPartApprovalCreated: () async -> Void

    private var serviceStop: ServiceStop? {
        vm.serviceStopList.first { $0.id == serviceStopId } ?? presentedStop
    }

    private var taskWaterScopeIds: [String] {
        let usedIds = Set(taskList.map(\.bodyOfWaterId))
        let knownIds = [""] + bodiesOfWater.map(\.id)
        return knownIds.filter { usedIds.contains($0) } + usedIds.subtracting(knownIds).sorted()
    }

    private var finishedTaskCount: Int {
        taskList.filter { $0.status == .finished }.count
    }

    private var canWorkTasks: Bool {
        guard let serviceStop else { return false }
        return vm.activeRoute?.status == .inProgress && serviceStop.startTime != nil
    }

    private var continuationGate: ServiceStopContinuationGate? {
        guard let serviceStop else { return nil }

        if vm.activeRoute?.status.requiresStartToContinueServiceStopWork == true {
            return .startRoute
        }

        if serviceStop.startTime == nil {
            return .startServiceStop
        }

        return nil
    }

    private var hasRecurringServiceStop: Bool {
        guard let serviceStop else { return false }
        return !serviceStop.recurringServiceStopId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            if let serviceStop {
                List {
                    headerListRow(serviceStop: serviceStop)

                    taskSection(serviceStop: serviceStop)

                    addWorkSection(serviceStop: serviceStop)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Color.listColor)
                .disabled(false)
                .safeAreaInset(edge: .bottom) {
                    if let continuationGate {
                        actionNeededBar(message: continuationGate.title, serviceStop: serviceStop)
                    }
                }
            } else {
                missingServiceStopState
            }
        }
        .sheet(isPresented: $VM.showAddCurrentStopTask, onDismiss: {
            if let currentCompany = masterDataService.currentCompany,
               let serviceStop {
                VM.addPendingTasksToCurrentServiceStop(
                    companyId: currentCompany.id,
                    serviceStop: serviceStop,
                    taskList: $taskList
                )
            }
        }) {
            AddRecurringServiceStopTask(
                dataService: dataService,
                tasks: $VM.pendingCurrentStopTasks,
                subtitle: ServiceStopTaskAddScope.currentStop.subtitle,
                showsClearButton: false,
                bodiesOfWater: bodiesOfWater
            )
        }
        .sheet(isPresented: $VM.showAttachJobTasks) {
            if let currentCompany = masterDataService.currentCompany,
               let serviceStop {
                attachJobTasksSheet(
                    companyId: currentCompany.id,
                    serviceStop: serviceStop
                )
            }
        }
        .sheet(isPresented: $VM.showAddNextRecurringStopTask, onDismiss: {
            if let currentCompany = masterDataService.currentCompany,
               let serviceStop {
                VM.addPendingTasksToNextStop(
                    companyId: currentCompany.id,
                    serviceStop: serviceStop
                )
            }
        }) {
            AddRecurringServiceStopTask(
                dataService: dataService,
                tasks: $VM.pendingNextRecurringStopTasks,
                subtitle: VM.selectedAddTaskScope.subtitle,
                showsClearButton: false,
                bodiesOfWater: bodiesOfWater
            )
        }
        .confirmationDialog("Add Task", isPresented: $VM.showAddTaskScopeDialog, titleVisibility: .visible) {
            Button(ServiceStopTaskAddScope.currentStop.title) {
                VM.selectedAddTaskScope = .currentStop
                VM.showAddCurrentStopTask = true
            }

            if hasRecurringServiceStop && masterDataService.hasCompanyPermission("244") {
                Button(ServiceStopTaskAddScope.nextStop.title) {
                    VM.selectedAddTaskScope = .nextStop
                    VM.showAddNextRecurringStopTask = true
                }

                Button(ServiceStopTaskAddScope.allFutureStops.title) {
                    VM.selectedAddTaskScope = .allFutureStops
                    VM.showAddNextRecurringStopTask = true
                }
            }

            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Choose which service visits should include this task.")
        }
        .sheet(isPresented: $VM.showAddRepairRequest) {
            AddNewRepairRequest(
                dataService: dataService,
                isPresented: $VM.showAddRepairRequest,
                customer: nil,
                customerId: serviceStop?.customerId,
                serviceLocationId: serviceStop?.serviceLocationId
            )
            .repairRequestSheetPresentation()
        }
        .sheet(isPresented: $showJobMaterials) {
            if let serviceStop {
                JobStopMaterialsSheet(dataService: dataService, stop: serviceStop)
            }
        }
        .sheet(isPresented: $showShoppingItemSheet) {
            if let serviceStop {
                ServiceStopShoppingListItemSheet(
                    dataService: dataService,
                    serviceStop: serviceStop,
                    onCreated: {}
                )
            }
        }
        .sheet(isPresented: $showPartApprovalSheet) {
            if let serviceStop {
                ServiceStopPartApprovalSheet(
                    dataService: dataService,
                    serviceStop: serviceStop,
                    equipment: nil,
                    onCreated: onPartApprovalCreated
                )
            }
        }
        .alert(VM.alertMessage, isPresented: $VM.showAlert) {
            Button("OK", role: .cancel) { }
        }
    }}

// MARK: - Main UI
    // MARK: - Main UI

    extension ServiceStopTaskView {

        func headerListRow(serviceStop: ServiceStop) -> some View {
            headerCard(serviceStop: serviceStop)
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 4)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        }

        func headerCard(serviceStop: ServiceStop) -> some View {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Task List")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.primary)

                        Text(serviceStop.customerName)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    taskProgressBadge
                }

                progressSection
            }
            .padding(16)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }

        var taskProgressBadge: some View {
            Group {
                if isLoadingTasks && taskList.isEmpty {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.mini)

                        Text("Loading")
                            .font(.caption.weight(.semibold))
                    }
                } else {
                    Text("\(finishedTaskCount)/\(taskList.count)")
                        .font(.caption.weight(.semibold))
                }
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.thinMaterial, in: Capsule())
        }

        var progressSection: some View {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(isLoadingTasks && taskList.isEmpty ? "Loading tasks" : "Progress", systemImage: "checkmark.circle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Spacer()

                    if !(isLoadingTasks && taskList.isEmpty) {
                        Text(progressPercentText)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }

                if isLoadingTasks && taskList.isEmpty {
                    ProgressView()
                        .progressViewStyle(.linear)
                } else {
                    ProgressView(value: progressValue)
                        .progressViewStyle(.linear)
                }
            }
        }

        var progressValue: Double {
            guard !taskList.isEmpty else { return 0 }
            return Double(finishedTaskCount) / Double(taskList.count)
        }

        var progressPercentText: String {
            guard !taskList.isEmpty else { return "0%" }
            return "\(Int((progressValue * 100).rounded()))%"
        }

        func taskSection(serviceStop: ServiceStop) -> some View {
            Section {
                if isLoadingTasks && taskList.isEmpty {
                    loadingTaskState
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                } else if taskList.isEmpty {
                    emptyTaskState
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(taskWaterScopeIds, id: \.self) { bodyId in
                        Text(taskWaterScopeLabel(bodyId, bodiesOfWater: bodiesOfWater))
                            .font(.subheadline.weight(.semibold))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)

                        ForEach($taskList.filter { $0.wrappedValue.bodyOfWaterId == bodyId }) { $task in
                            ServiceStopTaskCardView(
                                dataService: dataService,
                                task: $task,
                                serviceStop: serviceStop
                            )
                            .modifier(ServiceStopTaskSwipeActions { action in
                                await saveTaskAction(action, serviceStop: serviceStop, task: $task)
                            })
                            .disabled(!canWorkTasks)
                            .opacity(canWorkTasks ? 1 : 0.55)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 4)
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        }
                    }
                }
            } header: {
                HStack {
                    sectionHeader("Tasks", systemImage: "checklist")

                    Spacer()

                    if isLoadingTasks && taskList.isEmpty {
                        ProgressView()
                            .controlSize(.mini)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(.thinMaterial, in: Capsule())
                    } else {
                        Text("\(taskList.count)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(.thinMaterial, in: Capsule())
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 4)
                .textCase(nil)
            }
        }

        func addWorkSection(serviceStop: ServiceStop) -> some View {
            Section {
                if !serviceStop.jobId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button {
                        Task {
                            if let currentCompany = masterDataService.currentCompany {
                                do {
                                    try await VM.loadAttachableJobTasks(
                                        companyId: currentCompany.id,
                                        serviceStop: serviceStop,
                                        currentTasks: taskList
                                    )
                                    VM.showAttachJobTasks = true
                                } catch {
                                    VM.alertMessage = error.userFacingMessage
                                    VM.showAlert = true
                                    print(error)
                                }
                            }
                        }
                    } label: {
                        addWorkButtonLabel(
                            title: "Attach Job Tasks",
                            subtitle: "Pull unscheduled tasks from the linked job into this stop.",
                            systemImage: "link.badge.plus"
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    taskQuickActionButton(
                        title: "Add Task",
                        systemImage: "checklist.badge.plus",
                        tint: Color.poolGreen
                    ) {
                        startAddTaskFlow()
                    }

                    if !serviceStop.jobId.isEmpty {
                        taskQuickActionButton(
                            title: "Job Work & Parts",
                            systemImage: "shippingbox",
                            tint: Color.poolGreen
                        ) {
                            showJobMaterials = true
                        }
                    }

                    taskQuickActionButton(
                        title: "Add Shopping Item",
                        systemImage: "cart.badge.plus",
                        tint: Color.poolBlue
                    ) {
                        showShoppingItemSheet = true
                    }

                    taskQuickActionButton(
                        title: "Add Repair Request",
                        systemImage: "wrench.and.screwdriver",
                        tint: Color.orange
                    ) {
                        VM.showAddRepairRequest.toggle()
                    }

                    taskQuickActionButton(
                        title: "Add Part Approval",
                        systemImage: "checkmark.seal",
                        tint: Color.poolGreen
                    ) {
                        showPartApprovalSheet = true
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

                if VM.isSavingNewTask {
                    HStack(spacing: 8) {
                        ProgressView()

                        Text("Saving task...")
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
            } header: {
                sectionHeader("Add Work", systemImage: "plus.circle")
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
                    .padding(.bottom, 4)
                    .textCase(nil)
            }
        }

        func attachJobTasksSheet(
            companyId: String,
            serviceStop: ServiceStop
        ) -> some View {
            NavigationStack {
                Group {
                    if VM.attachableJobTasks.isEmpty {
                        ContentUnavailableView(
                            "No Job Tasks",
                            systemImage: "checklist.unchecked",
                            description: Text("Every available job task is already on this stop, finished, or assigned to another stop.")
                        )
                    } else {
                        List {
                            ForEach(VM.attachableJobTasks) { task in
                                Button {
                                    if VM.selectedAttachJobTaskIds.contains(task.id) {
                                        VM.selectedAttachJobTaskIds.remove(task.id)
                                    } else {
                                        VM.selectedAttachJobTaskIds.insert(task.id)
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: VM.selectedAttachJobTaskIds.contains(task.id) ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundStyle(VM.selectedAttachJobTaskIds.contains(task.id) ? Color.poolGreen : .secondary)
                                            .frame(width: 28, height: 28)

                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(task.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)

                                            Text("\(task.type.rawValue) • \(task.status.rawValue)")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }

                                        Spacer()

                                        Text("\(task.estimatedTime) min")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .navigationTitle("Attach Job Tasks")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            VM.showAttachJobTasks = false
                        }
                    }

                    ToolbarItem(placement: .confirmationAction) {
                        Button("Attach") {
                            VM.attachSelectedJobTasksToCurrentStop(
                                companyId: companyId,
                                serviceStop: serviceStop,
                                taskList: $taskList
                            )
                        }
                        .disabled(VM.selectedAttachJobTaskIds.isEmpty || VM.isSavingNewTask)
                    }
                }
            }
        }

        var loadingTaskState: some View {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Loading tasks...")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)

                        Text("Fetching the latest task list for this service stop.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 0)
                }

                VStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { index in
                        taskLoadingRow(index: index)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }

        func taskLoadingRow(index: Int) -> some View {
            HStack(spacing: 12) {
                Circle()
                    .fill(Color.secondary.opacity(0.16))
                    .frame(width: 24, height: 24)

                VStack(alignment: .leading, spacing: 7) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.secondary.opacity(0.18))
                        .frame(width: index == 1 ? 150 : 190, height: 10)

                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.secondary.opacity(0.1))
                        .frame(width: index == 2 ? 110 : 132, height: 8)
                }

                Spacer(minLength: 8)

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.secondary.opacity(0.12))
                    .frame(width: 42, height: 18)
            }
            .padding(12)
            .background(Color.listColor.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }

        func taskQuickActionButton(
            title: String,
            systemImage: String,
            tint: Color,
            action: @escaping () -> Void
        ) -> some View {
            Button(action: action) {
                HStack(spacing: 7) {
                    Image(systemName: systemImage)
                        .font(.caption.weight(.bold))

                    Text(title)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .foregroundStyle(tint)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        }

        func addWorkButtonLabel(
            title: String,
            subtitle: String,
            systemImage: String
        ) -> some View {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 30, height: 30)
                    .background(.thinMaterial, in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }

        func startAddTaskFlow() {
            VM.selectedAddTaskScope = .currentStop

            if hasRecurringServiceStop && masterDataService.hasCompanyPermission("244") {
                VM.showAddTaskScopeDialog = true
            } else {
                VM.showAddCurrentStopTask = true
            }
        }

        var emptyTaskState: some View {
            VStack(spacing: 8) {
                Image(systemName: "checklist.unchecked")
                    .font(.title2)
                    .foregroundStyle(.secondary)

                Text("No tasks added yet.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text("Tasks for this service stop will show up here.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
            .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }

        var missingServiceStopState: some View {
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.title2)
                    .foregroundStyle(.secondary)

                Text("Service stop not found.")
                    .font(.headline)

                Text("The task list could not be loaded for this service stop.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(20)
        }
    }
// MARK: - Action Bar

extension ServiceStopTaskView {

    func actionNeededBar(message: String, serviceStop: ServiceStop) -> some View {
        ServiceStopContinuationBanner(title: message) {
            handleBlockedAction(serviceStop: serviceStop)
        }
    }

    func handleBlockedAction(serviceStop: ServiceStop) {
        if vm.activeRoute?.status.requiresStartToContinueServiceStopWork == true {
            vm.startActiveRoute(
                companyId: masterDataService.currentCompany?.id,
                companyName: masterDataService.currentCompany?.name,
                user: masterDataService.user
            )
            return
        }

        if serviceStop.startTime == nil {
            vm.startServiceStop(
                companyId: masterDataService.currentCompany?.id,
                serviceStopId: serviceStop.id,
                startTime: vm.arrivalTimeForServiceStop(serviceStop.id) ?? Date()
            )
        }
    }
}

// MARK: - Actions

extension ServiceStopTaskView {

    private func saveTaskAction(
        _ action: ServiceStopTaskSwipeAction,
        serviceStop: ServiceStop,
        task: Binding<ServiceStopTask>
    ) async {
        guard let currentCompany = masterDataService.currentCompany else { return }

        do {
            switch action {
            case .finish:
                try await VM.finishServiceStopTask(
                    companyId: currentCompany.id,
                    serviceStop: serviceStop,
                    task: task.wrappedValue,
                    status: .finished
                )
                task.wrappedValue.status = .finished
            case .unfinish:
                try await VM.unfinishServiceStopTask(
                    companyId: currentCompany.id,
                    serviceStop: serviceStop,
                    task: task.wrappedValue,
                    status: .scheduled
                )
                task.wrappedValue.status = .scheduled
            }

            #if os(iOS)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            #endif
        } catch {
            VM.alertMessage = error.userFacingMessage
            VM.showAlert = true
            print(error)

            #if os(iOS)
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            #endif
        }
    }
}

private enum ServiceStopTaskSwipeAction: CaseIterable {
    case finish
    case unfinish

    var distance: CGFloat {
        self == .finish ? 56 : 112
    }

    var title: LocalizedStringKey {
        self == .finish ? "Finish" : "Unfinish"
    }

    var symbol: String {
        self == .finish ? "checkmark.circle.fill" : "xmark"
    }

    var tint: Color {
        self == .finish ? .poolGreen : .poolRed
    }

    static func direction(for translation: CGSize) -> Self? {
        guard abs(translation.width) > abs(translation.height) * 1.25 else { return nil }
        return translation.width > 0 ? .finish : .unfinish
    }

    static func committedAction(for translation: CGSize) -> Self? {
        guard let action = direction(for: translation),
              abs(translation.width) >= action.distance
        else { return nil }
        return action
    }
}

private struct ServiceStopTaskSwipeActions: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var dragOffset: CGFloat = 0
    @State private var isSaving = false

    let perform: (ServiceStopTaskSwipeAction) async -> Void

    func body(content: Content) -> some View {
        let revealsLeadingEdge = (dragOffset > 0) == (layoutDirection == .leftToRight)

        content
            .offset(x: dragOffset)
            .background(alignment: revealsLeadingEdge ? .leading : .trailing) {
                if dragOffset != 0 {
                    let action: ServiceStopTaskSwipeAction = dragOffset > 0 ? .finish : .unfinish
                    Image(systemName: action.symbol)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(width: abs(dragOffset))
                        .frame(maxHeight: .infinity)
                        .background(action.tint)
                        .opacity(min(abs(dragOffset) / 24, 1))
                        .accessibilityHidden(true)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .animation(reduceMotion || dragOffset != 0 ? nil : .easeOut(duration: 0.18), value: dragOffset)
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 24, coordinateSpace: .global)
                    .updating($dragOffset) { value, offset, _ in
                        guard isEnabled, !isSaving,
                              let action = ServiceStopTaskSwipeAction.direction(for: value.translation)
                        else {
                            offset = 0
                            return
                        }
                        offset = min(max(value.translation.width, -action.distance), action.distance)
                    }
                    .onEnded { value in
                        guard let action = ServiceStopTaskSwipeAction.committedAction(for: value.translation) else { return }
                        run(action)
                    }
            )
            .contextMenu {
                if isEnabled && !isSaving {
                    ForEach(ServiceStopTaskSwipeAction.allCases, id: \.self) { action in
                        Button {
                            run(action)
                        } label: {
                            Label(action.title, systemImage: action.symbol)
                        }
                    }
                }
            }
            .accessibilityActions {
                if isEnabled && !isSaving {
                    ForEach(ServiceStopTaskSwipeAction.allCases, id: \.self) { action in
                        Button(action.title) { run(action) }
                    }
                }
            }
    }

    private func run(_ action: ServiceStopTaskSwipeAction) {
        guard isEnabled, !isSaving else { return }

        isSaving = true
        Task {
            defer { isSaving = false }
            await perform(action)
        }
    }
}

// MARK: - Helpers

extension ServiceStopTaskView {

    func sectionHeader(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.headline.weight(.semibold))
            .foregroundStyle(.primary)
    }
}
