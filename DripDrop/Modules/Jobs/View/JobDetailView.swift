//
//  JobDetailView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 12/30/23.
//
//
//DEVELOPER NOTES - I ADDED UPDATES TO THE FIRST PAGE (INFO) I NEED TO ADD UPDATES TO CUSTOMER, PARTS, SCHEDULE


import SwiftUI
import PhotosUI
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage
import AVKit
import UniformTypeIdentifiers

struct JobDetailView: View {
    init(job:Job,dataService:any ProductionDataServiceProtocol){
        _VM = StateObject(wrappedValue: JobDetailViewModel(dataService: dataService))
        
        _job = State(wrappedValue: job)
    }
    
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataService : ProductionDataService
    @EnvironmentObject var masterDataManager : MasterDataManager

    @StateObject var VM : JobDetailViewModel

    @State var job:Job

    @State var view:String = "Plans"

    @State private var showAdminSelector: Bool = false
    @State private var showOperationStatusSelector: Bool = false
    @State private var showBillingStatusSelector: Bool = false
    
    @State private var showSaveJobAsTemplateSheet: Bool = false
    @State private var showDuplicateJobSheet: Bool = false
    
    @State private var showBillingActionsSheet: Bool = false
    @State private var showCommentsSheet: Bool = false
    @State private var showHistorySheet = false
    @State private var initialLoadError: String?
    @State private var showJobCloseout = false
    @State private var plannedVisitToSchedule: JobPlannedServiceStop?

        //Body Of Water

    @State var jobTemplate:JobTemplate = JobTemplate(companyId: "", name: "", createdByUserId: "")
    @State var serviceStopTemplate:ServiceStopTemplate = ServiceStopTemplate(id: "", name: "", type: "", typeImage: "", dateCreated: Date(), color: "")
    
    @State var description:String = ""
    
    @State var operationStatus:JobOperationStatus = .estimatePending
    
    @State var billingStatus:JobBillingStatus = .draft

    private var jobDeleteLocked: Bool {
        job.operationStatus == .finished || VM.operationStatus == .finished
    }
    
    @State var admin:CompanyUser = CompanyUser(id: "", userId: "", userName: "", roleId: "", roleName: "", dateCreated: Date(), status: .active, workerType: .contractor)
    @State var tech:DBUser = DBUser(id: "",email:"",firstName: "",lastName: "", exp: 0,recentlySelectedCompany: "")
    
    
//    @State var installationParts:[WODBItem] = []
//    @State var installationPart:WODBItem = WODBItem(id: "", name: "", quantity: 0, cost: 0, genericItemId: "")
//    @State var showInstallationParts:Bool = false
//    @State var pvcParts:[WODBItem] = []
//    @State var pvcPart:WODBItem = WODBItem(id: "", name: "", quantity: 0, cost: 0, genericItemId: "")
//    @State var showpvcParts:Bool = false
//    @State var electricalParts:[WODBItem] = []
//    @State var electricalPart:WODBItem = WODBItem(id: "", name: "", quantity: 0, cost: 0, genericItemId: "")
//    @State var showelectricalParts:Bool = false
//    @State var chemicals:[WODBItem] = []
//    @State var chemical:WODBItem = WODBItem(id: "", name: "", quantity: 0, cost: 0, genericItemId: "")
//    @State var showchemicals:Bool = false
//    @State var miscParts:[WODBItem] = []
//    @State var miscPart:WODBItem = WODBItem(id: "", name: "", quantity: 0, cost: 0, genericItemId: "")
//    @State var showmiscParts:Bool = false
    
    
    @State var rate: Int = 0
    @State var laborCost:String = "0"
    @State var showCustomerSelector:Bool = false
    @State var showPurchasedItemSelector:Bool = false
    
    
    @State var showBodyOfWaterSheet:Bool = false
    
    @State var showTreeSheet:Bool = false
    @State var showBushSheet:Bool = false
    @State var showDeleteConfirmation:Bool = false
    @State private var pendingDeleteConfirmation: Bool = false

        //Service Stop
    @State var showAddNewServiceStop:Bool = false
    @State var serviceDate:Date = Date()
    @State var includeReadings:Bool = false
    @State var includeDosages:Bool = false
    @State var checkList:[String] = []
    @State var duration:String = "0"
    @State var serviceStopDescription:String = "0"
    
    @State var serviceStopList:[ServiceStop] = []
    @State var isLoading:Bool = false
    
    @State var bodyOfWaterPicker:Bool = false
    @State var equipmentPicker:Bool = false
    @State var showCostBreakDown:Bool = false
    

    @State var showDeletePartConfirmation:Bool = false
    @State var partToDelete:WODBItem = WODBItem(id: "", name: "", quantity: 0, cost: 0, genericItemId: "")
    @State var categoryToDeleteFrom:String = ""
    @State var showInfoOptions:Bool = false
    @State private var isSavingJobInfo = false

    private var isEditingJobInfo: Bool {
        VM.isEdit && (view == "Plans" || view == "Overview")
    }

    private func beginEditingJobInfo() {
        guard masterDataManager.hasCompanyPermission("24") else { return }
        view = "Plans"
        resetEditInfoFields()
        VM.isEdit = true
    }

    var body: some View {
        ZStack{
            Color.listColor.ignoresSafeArea()
            VStack(spacing: 0){
                if !VM.isEdit {
                    jobDetailSummaryHeader
                        .padding(.horizontal, 14)
                        .padding(.top, 10)

                    jobDetailTabs
                        .padding(.vertical, 8)

                    if let message = initialLoadError {
                        detailLoadNotice(message)
                    } else if !VM.detailLoadIssues.isEmpty {
                        detailLoadNotice("Could not load \(VM.detailLoadIssues.joined(separator: ", ")).")
                    }
                } else if !isEditingJobInfo {
                // Other tabs keep their own editing controls.
                HStack {
                    Spacer()
                    Text("Editing")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer()
                }
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.poolGreen.opacity(0.95))
                )
                .padding(.horizontal, 12)
                .padding(.top, 6)
            }

                switch view {
                case "Plans", "Overview":
                    if VM.isEdit {
                        editInfo
                    } else {
                        info
                    }

                case "Planned":
                    jobPlanView

                case "Tasks":
                    if VM.isEdit {
                        editTaskView
                    } else {
                        taskView
                    }

                case "Materials", "Purchases":
                    if VM.isEdit {
                        editShoppingListView
                    } else {
                        shoppingListView
                    }

                case "Actual", "Offers", "Schedule":
                    actualWorkView
                case "Photos":
                    if let company = masterDataManager.currentCompany {
                        JobPhotosView(
                            companyId: company.id, job: job, dataService: dataService,
                            canUpload: canAddJobPhoto(company: company)
                        )
                        .id("\(company.id)/\(job.id)")
                    }
                    
                case "Billing":
                    billingView
                default:
                    info
                }
            }
        }

        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if !isEditingJobInfo {
                    commentsToolbarButton
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if !isEditingJobInfo {
                    Button {
                        showHistorySheet = true
                    } label: {
                        Label("View job history", systemImage: "clock.arrow.circlepath")
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if !VM.isEdit, (view == "Plans" || view == "Overview"), masterDataManager.hasCompanyPermission("24") {
                    WorkspaceEditButton(action: beginEditingJobInfo)
                }
            }
        }
        .navigationBarBackButtonHidden(isSavingJobInfo)
        .sheet(isPresented: $VM.isPresentServiceStop, onDismiss: {
            plannedVisitToSchedule = nil
            VM.scheduledServiceStopToEdit = nil
            Task { await loadDetails(refreshJob: true) }
        }) {
            if let currentCompany = masterDataManager.currentCompany {
                ScheduleServiceStopView(
                    dataService: dataService,
                    companyId: currentCompany.id,
                    job: job,
                    customerId: job.customerId,
                    customerName: job.customerName,
                    serviceLocationId: job.serviceLocationId,
                    description: job.description,
                    jobTaskList: VM.jobTaskList,
                    plannedServiceStops: VM.plannedServiceStops,
                    editingServiceStop: VM.scheduledServiceStopToEdit,
                    preselectedPlannedVisit: plannedVisitToSchedule,
                    serviceStopTypeUseCase: .jobVisit
                )
                .presentationDetents([.medium, .large])
            } else {
                Text("Missing company.")
                    .presentationDetents([.medium])
            }
        }
        .alert("Delete Scheduled Stop?", isPresented: $VM.showDeleteScheduledServiceStopConfirmation) {
            Button("Delete", role: .destructive) {
                Task {
                    guard let currentCompany = masterDataManager.currentCompany,
                          let serviceStop = VM.scheduledServiceStopToDelete else {
                        return
                    }

                    do {
                        try await VM.deleteScheduledServiceStopFromJob(
                            companyId: currentCompany.id,
                            jobId: job.id,
                            serviceStop: serviceStop
                        )

                        try await VM.onLoad(
                            companyId: currentCompany.id,
                            serviceLocationId: job.serviceLocationId,
                            job: job
                        )
                    } catch {
                        print("[][delete scheduled service stop] Error \(error)")
                        VM.alertMessage = "Could not delete scheduled service stop."
                        VM.showAlert = true
                    }

                    VM.scheduledServiceStopToDelete = nil
                }
            }

            Button("Cancel", role: .cancel) {
                VM.scheduledServiceStopToDelete = nil
            }
        } message: {
            Text("This deletes the scheduled stop and releases its selected job tasks back to Draft.")
        }

        .alert(VM.alertMessage, isPresented: $VM.showAlert) {
            Button("OK", role: .cancel) { }
        }
        .sheet(isPresented: $showJobCloseout) {
            if let companyId = masterDataManager.currentCompany?.id {
                JobCloseoutSheet(companyId: companyId, job: job, dataService: dataService, onComplete: {
                    showJobCloseout = false
                    Task { await loadDetails(refreshJob: true) }
                })
            }
        }
        .sheet(isPresented: $showCommentsSheet) {
            NavigationStack {
                commentsView
                    .navigationTitle("Job Comments")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") {
                                showCommentsSheet = false
                            }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showHistorySheet) {
            NavigationStack {
                historyView
                    .navigationTitle("Job History")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { showHistorySheet = false }
                        }
                    }
                    .task {
                        await VM.loadHistory(companyId: masterDataManager.currentCompany?.id ?? "", jobId: job.id)
                    }
            }
        }
        .task(id: masterDataManager.currentCompany?.id) {
            resetEditInfoFields()
            await loadDetails()
        }
        .alert("Delete Job?", isPresented: $showDeleteConfirmation) {
            Button("Delete", role: .destructive) {
                Task {
                    guard !jobDeleteLocked else {
                        VM.alertMessage = "Finished jobs cannot be deleted."
                        VM.showAlert = true
                        return
                    }

                    guard let company = masterDataManager.currentCompany else {
                        VM.alertMessage = "Missing Company"
                        VM.showAlert = true
                        return
                    }

                    do {
                        try await VM.delete(
                            companyId: company.id,
                            jobId: job.id,
                            serviceStopIds: job.serviceStopIds,
                            laborContractIds: job.laborContractIds
                        )

                        VM.alertMessage = "Deleted"
                        VM.showAlert = true
                        dismiss()
                    } catch {
                        print(error)
                        VM.alertMessage = (error as? LocalizedError)?.errorDescription ?? error.userFacingMessage
                        VM.showAlert = true
                    }
                }
            }
            .disabled(jobDeleteLocked)

            Button("Cancel", role: .cancel) { }
        } message: {
            Text(jobDeleteLocked
                ? "Finished jobs cannot be deleted."
                : "This will delete this job and related records. This cannot be undone.")
        }
        .onChange(of: showBillingActionsSheet) { isShowing in
            guard !isShowing, pendingDeleteConfirmation else { return }

            pendingDeleteConfirmation = false

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                VM.alertMessage = "Are you sure you want to delete this job?"
                showDeleteConfirmation = true
            }
        }
    }

    private func loadDetails(refreshJob: Bool = false) async {
        guard let company = masterDataManager.currentCompany else { return }
        do {
            if refreshJob {
                let updatedJob = try await dataService.getWorkOrderById(companyId: company.id, workOrderId: job.id)
                try Task.checkCancellation()
                job = updatedJob
            }
            try await VM.onLoad(companyId: company.id, serviceLocationId: job.serviceLocationId, job: job)
            initialLoadError = nil
        } catch is CancellationError {
            return
        } catch {
            initialLoadError = error.userFacingMessage
        }
    }
}

extension JobDetailView {
    private func detailLoadNotice(_ message: String) -> some View {
        HStack {
            Text(message)
                .font(.caption)
            Spacer()
            Button("Retry") { Task { await loadDetails() } }
                .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
    }

    private func jobWebURL(section: String) -> URL? {
        guard !job.id.isEmpty, !job.id.contains("/") else { return nil }
        let base = AppEnvironment.current == .dev ? "https://the-pool-app-dev.web.app" : "https://dripdrop-poolapp.com"
        return URL(string: base)?
            .appendingPathComponent("company/jobs/detail")
            .appendingPathComponent(job.id)
            .appendingPathComponent(section)
    }

    private var jobDetailSummaryHeader: some View {
        WorkspaceIdentityHeader(
            title: job.type.isEmpty ? "Job" : job.type,
            eyebrow: job.internalId.isEmpty ? "Job Details" : job.internalId,
            subtitle: job.customerName,
            systemImage: "briefcase",
            compact: true
        )
    }

    private var jobDetailTabs: some View {
        WorkspaceDetailTabBar {
            ForEach(["Plans", "Planned", "Actual", "Photos", "Billing"], id: \.self) { option in
                jobDetailTabButton(option)
            }
        }
    }

    private func canAddJobPhoto(company: Company) -> Bool {
        guard let userId = masterDataManager.user?.id else { return false }
        let role = masterDataManager.role
        return company.ownerId == userId || job.createdByUserId == userId ||
            role?.effectivePermissionIds.contains("20") == true ||
            ["owner", "admin", "manager"].contains(role?.name.lowercased() ?? "")
    }

    private func jobDetailTabButton(_ option: String) -> some View {
        let isSelected = jobDetailTabIsSelected(option)

        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                view = option
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: jobDetailTabIcon(option))
                Text(jobDetailTabTitle(option))
            }
            .modifier(WorkspaceDetailTabStyle(isSelected: isSelected))
        }
        .buttonStyle(.plain)
    }

    private func jobDetailTabTitle(_ option: String) -> String {
        switch option {
        case "Plans": return "Overview"
        case "Planned": return "Job Plan"
        case "Actual": return "Schedule & Work"
        case "Materials": return "Products"
        case "Photos": return "Photos & Videos"
        default: return option
        }
    }

    private func jobDetailTabIsSelected(_ option: String) -> Bool {
        if view == option {
            return true
        }

        switch option {
        case "Plans":
            return view == "Overview"
        case "Planned":
            return ["Tasks", "Materials"].contains(view)
        case "Actual":
            return ["Offers", "Schedule", "Purchases"].contains(view)
        default:
            return false
        }
    }

    private var commentsToolbarButton: some View {
        Button {
            showCommentsSheet = true
        } label: {
            Label("Comments", systemImage: "text.bubble.fill")
                .labelStyle(.iconOnly)
                .frame(minWidth: 44, minHeight: 44)
                .overlay(alignment: .topTrailing) {
                    if openJobCommentCount > 0 {
                        Text(openJobCommentCount > 99 ? "99+" : "\(openJobCommentCount)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Color.orange, in: Capsule())
                            .accessibilityHidden(true)
                    }
                }
        }
        .tint(jobDetailCommentsTint)
        .accessibilityLabel("Job comments")
        .accessibilityValue(Text(jobCommentAccessibilityLabel))
        .accessibilityHint("Opens comments for this job")
    }

    private var openJobCommentCount: Int {
        VM.comments.filter { !$0.resolved }.count
    }

    private var jobCommentAccessibilityLabel: String {
        let totalCount = VM.comments.count

        if VM.commentsLoading && totalCount == 0 {
            return "Job comments loading"
        }

        return "\(totalCount) job comments, \(openJobCommentCount) open"
    }

    private var jobDetailCommentsTint: Color {
        openJobCommentCount > 0 ? .orange : .poolBlue
    }

    private func jobDetailTabIcon(_ option: String) -> String {
        switch option {
        case "Plans": return "square.grid.2x2.fill"
        case "Planned": return "checklist"
        case "Overview": return "doc.text.fill"
        case "Tasks": return "checklist"
        case "Offers": return "paperplane.fill"
        case "Schedule": return "calendar"
        case "Materials": return "cart.fill"
        case "Actual": return "hammer.fill"
        case "Photos": return "photo.on.rectangle"
        case "Billing": return "creditcard.fill"
        default: return "square.grid.2x2.fill"
        }
    }

    // MARK: info
    var info: some View {
        JobDashboardView(
            job: job,
            summary: VM.dashboardSummary(for: job),
            healthReport: VM.workflowHealthReport(for: job),
            planOptions: VM.planOptions,
            serviceLocation: VM.serviceLocation,
            sourceRepairRequest: VM.sourceRepairRequest,
            dataService: dataService,
            operationStatus: VM.operationStatus,
            billingStatus: VM.billingStatus,
            onNavigateToHealthIssue: { destination in
                view = destination
            },
            onGoToPlan: {
                view = "Planned"
            },
            onGoToOffers: {
                view = "Offers"
            },
            onGoToSchedule: {
                view = "Schedule"
            },
            onGoToActual: {
                view = "Actual"
            },
            onGoToMaterials: {
                view = "Materials"
            },
            onGoToBilling: {
                view = "Billing"
            },
            onEditInfo: beginEditingJobInfo,
            onSendEstimate: {
                if usesJobEstimatePricing {
                    view = "Billing"
                    return
                }
                Task {
                    do {
                        if let company = masterDataManager.currentCompany {
                            try await VM.sendEstiamteToCustomer(
                                companyId: company.id,
                                job: job
                            )
                            
                            VM.alertMessage = "Estimate Sent To Customer"
                            VM.showAlert = true
                        }
                    } catch {
                        print("[][sendEstimate dashboard] Error \(error)")
                    }
                }
            },
            onMarkAccepted: {
                if usesJobEstimatePricing {
                    view = "Billing"
                    return
                }
                VM.isPresentingMarkEstiamteAsAccepted = true
            },
            onMarkInvoiced: {
                if usesJobEstimatePricing {
                    view = "Billing"
                    return
                }
                if VM.billingStatus == .invoiced {
                    Task {
                        do {
                            if let company = masterDataManager.currentCompany,
                               VM.invoiceType == .manual {
                                try await VM.markJobAsNotInvoiced(
                                    companyId: company.id,
                                    job: job
                                )
                            }
                        } catch {
                            print("[][mark not invoiced dashboard] Error \(error)")
                        }
                    }
                } else {
                    VM.isPresentingMarkJobAsInvoiced = true
                }
            },
            onToggleFinished: {
                Task {
                    do {
                        if let company = masterDataManager.currentCompany {
                            if VM.operationStatus == .finished {
                                try await VM.markJobAsUnFinished(
                                    companyId: company.id,
                                    job: job
                                )
                            } else {
                                showJobCloseout = true
                            }
                        }
                    } catch {
                        print("[][toggle finished dashboard] Error \(error)")
                    }
                }
            }
        )
        .sheet(isPresented: $VM.isPresentingMarkEstiamteAsAccepted) {
            manualEstimateAcceptInfo
        }
        .sheet(isPresented: $VM.isPresentingMarkJobAsInvoiced) {
            manualInvoicedInfo
        }
        
        .safeAreaInset(edge: .bottom) {
            infoBottomBar
        }
    }
    private var infoBottomBar: some View {
        HStack(spacing: 12) {
//            Button {
//                showBillingActionsSheet = true
//            } label: {
//                Label("Actions", systemImage: "ellipsis.circle")
//                    .font(.subheadline.weight(.semibold))
//                    .frame(maxWidth: .infinity)
//                    .padding(.vertical, 12)
//                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
//            }
//            .buttonStyle(.plain)

            Button {
                view = "Planned"
            } label: {
                Label("Planned", systemImage: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(.regularMaterial)
//        .sheet(isPresented: $showBillingActionsSheet) {
//            billingActionsSheet
//                .presentationDetents([.medium, .large])
//        }
    }

    var jobPlanView: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let url = jobWebURL(section: "create-plans") {
                    Link(destination: url) {
                        Label("Open Plan Editor on Web", systemImage: "arrow.up.right.square")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .blue))
                }

                plannedServicesCard
                plannedServiceStopsCard

                VStack(alignment: .leading, spacing: 12) {
                    Button {
                        view = "Tasks"
                    } label: {
                        JobDashboardNavigationRow(
                            title: "Tasks",
                            subtitle: "\(VM.jobTaskList.count) tasks",
                            systemImage: "checklist"
                        )
                    }
                    .buttonStyle(.plain)

                    Button {
                        view = "Materials"
                    } label: {
                        JobDashboardNavigationRow(
                            title: "Products",
                            subtitle: "\(VM.shoppingItemList.count) planned products",
                            systemImage: "cart"
                        )
                    }
                    .buttonStyle(.plain)
                }
                .basicCard()
            }
            .padding([.horizontal, .bottom], 14)
        }
        .refreshable { await loadDetails() }
        .sheet(isPresented: $VM.isAddPlannedServiceStop, onDismiss: {
            if let company = masterDataManager.currentCompany {
                Task {
                    do {
                        try await VM.reloadPlannedServiceStops(
                            companyId: company.id,
                            jobId: job.id
                        )
                    } catch {
                        print("[][reloadPlannedServiceStops] Error \(error)")
                    }
                }
            }
        }) {
            if let company = masterDataManager.currentCompany {
                AddJobPlannedServiceStopView(
                    companyId: company.id,
                    jobId: job.id,
                    jobTasks: VM.jobTaskList,
                    existingPlannedStops: VM.plannedServiceStops,
                    dataService: dataService,
                    onSaved: {
                        Task {
                            do {
                                try await VM.reloadPlannedServiceStops(
                                    companyId: company.id,
                                    jobId: job.id
                                )
                            } catch {
                                print("[][planned stop saved reload] Error \(error)")
                            }
                        }
                    }
                )
                .presentationDetents([.medium, .large])
            } else {
                Text("Missing company.")
                    .presentationDetents([.medium])
            }
        }
        .alert("Delete Planned Stop?", isPresented: $VM.showDeletePlannedServiceStopConfirmation) {
            Button("Delete", role: .destructive) {
                Task {
                    do {
                        guard let company = masterDataManager.currentCompany,
                              let plannedStop = VM.plannedServiceStopToDelete else {
                            return
                        }

                        try await VM.deletePlannedServiceStop(
                            companyId: company.id,
                            plannedStop: plannedStop
                        )

                        VM.plannedServiceStopToDelete = nil
                    } catch {
                        print("[][delete planned stop] Error \(error)")
                    }
                }
            }

            Button("Cancel", role: .cancel) {
                VM.plannedServiceStopToDelete = nil
            }
        } message: {
            Text("This only removes the planned visit. It does not delete scheduled service stops or tasks.")
        }
    }

    private var plannedServicesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Services", systemImage: "wrench.and.screwdriver")
            if VM.laborLineItems.isEmpty {
                Text("No services added.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(VM.laborLineItems) { line in
                    JobDashboardDetailRow(
                        title: line.name ?? line.catalogItemName ?? "Service",
                        value: JobDashboardMoneyFormatter.money(line.priceCents)
                    )
                }
            }
        }
        .basicCard()
    }

    var historyView: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                sectionHeader("History", systemImage: "clock.arrow.circlepath")
                Text("Created \(job.dateCreated.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .background(Color.listColor)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if VM.historyLoading {
                        ProgressView("Loading job history…")
                    } else if let error = VM.historyError {
                        Text(error).font(.subheadline).foregroundStyle(.secondary)
                        Button("Retry") {
                            Task { await VM.loadHistory(companyId: masterDataManager.currentCompany?.id ?? "", jobId: job.id) }
                        }
                    } else if VM.historyEvents.isEmpty {
                        Text("No history has been recorded for this job.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        ForEach(VM.historyEvents) { event in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(event.eventType ?? "Job Updated")
                                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Text(event.title ?? event.eventType ?? "Job updated")
                                    .font(.headline)
                                Text(event.actorDisplayName).font(.subheadline)
                                if let date = event.timestamp {
                                    Text(date.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption).foregroundStyle(.secondary)
                                } else {
                                    Text("Time not recorded").font(.caption).foregroundStyle(.secondary)
                                }
                                if let description = event.description, !description.isEmpty {
                                    Text(description).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(14)
            }
            .refreshable { await VM.loadHistory(companyId: masterDataManager.currentCompany?.id ?? "", jobId: job.id) }
        }
    }

    var editInfo: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()
            
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    WorkspaceCreateHeader(title: "Edit Job", systemImage: "briefcase", subtitle: job.customerName.isEmpty ? job.internalId : job.customerName)
                    editInfoDetailsCard
                    editInfoStatusCard
                    editInfoPricingCard
                    editInfoDescriptionCard
                    
                    if job.otherCompany {
                        editInfoExternalCompanyCard
                    }
                    

                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .disabled(isSavingJobInfo)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            editInfoBottomBar
        }
    }
    
    private var editInfoDetailsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            JobEditSectionHeader(
                title: "Job Details",
                systemImage: "doc.text"
            )
            
            JobEditInfoReadOnlyRow(
                title: "Date Created",
                value: fullDate(date: job.dateCreated),
                systemImage: "calendar"
            )
            
            JobEditInfoReadOnlyRow(
                title: "Customer",
                value: job.customerName,
                systemImage: "person"
            )
            
            if let location = VM.serviceLocation {
                JobEditInfoReadOnlyRow(
                    title: "Service Address",
                    value: location.address.streetAddress,
                    systemImage: "mappin.and.ellipse"
                )
            }
            
            pickerButtonRow(
                title: "Admin / Owner",
                value: selectedAdminId(admin).isEmpty ? "Select Admin" : "\(admin.userName) \(admin.roleName)",
                systemImage: "person.crop.circle",
                isSelected: !selectedAdminId(admin).isEmpty
            ) {
                showAdminSelector.toggle()
            }
            .sheet(isPresented: $showAdminSelector) {
                CompanyUserPicker(
                    dataService: dataService,
                    companyUser: $admin
                )
            }
        }
        .basicCard()
    }
    
    private var editInfoStatusCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            JobEditSectionHeader(
                title: "Workflow Status",
                systemImage: "flag"
            )

            pickerButtonRow(
                title: "Operation",
                value: operationStatus.rawValue,
                systemImage: operationStatusIcon(operationStatus),
                isSelected: true
            ) {
                showOperationStatusSelector.toggle()
            }
            .sheet(isPresented: $showOperationStatusSelector) {
                JobOperationStatusSelectorSheet(
                    selectedStatus: $operationStatus,
                    onSelect: { selectedStatus in
                        operationStatus = selectedStatus
                        applyBillingSuggestionForOperation(selectedStatus)
                        showOperationStatusSelector = false
                    }
                )
                .presentationDetents([.medium, .large])
            }

            pickerButtonRow(
                title: "Billing",
                value: billingStatus.rawValue,
                systemImage: billingStatusIcon(billingStatus),
                isSelected: true
            ) {
                showBillingStatusSelector.toggle()
            }
            .sheet(isPresented: $showBillingStatusSelector) {
                JobBillingStatusSelectorSheet(
                    selectedStatus: $billingStatus,
                    onSelect: { selectedStatus in
                        billingStatus = selectedStatus
                        applyOperationSuggestionForBilling(selectedStatus)
                        showBillingStatusSelector = false
                    }
                )
                .presentationDetents([.medium, .large])
            }

            Text("Tap a status to choose from the full lifecycle. Selecting one status can suggest the matching status in the other workflow.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .basicCard()
    }
    
    private var editInfoPricingCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                JobEditSectionHeader(
                    title: "Pricing & Planned Cost",
                    systemImage: "dollarsign.circle"
                )
                
                Spacer()
                
                Button {
                    useSuggestedEstimateRate()
                } label: {
                    Text("Use Estimate")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            
            VStack(alignment: .leading, spacing: 8) {
                Text("Customer Price")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                
                MoneyTextField(cents: $rate)
            }
            .padding(12)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            
            VStack(alignment: .leading, spacing: 8) {
                Text("Company labor budget")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                MoneyTextField(cents: laborCostCentsBinding)
                
                Button {
                    laborCost = String(VM.plannedTotalLaborCents)
                } label: {
                    Label("Use Planned Labor Total", systemImage: "arrow.down.circle")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                
                Text("This is the planned labor snapshot saved on the job. The Actual tab compares this against generated payroll.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            
            Divider().opacity(0.18)
            
            VStack(spacing: 10) {
                JobEditInfoMoneyRow(
                    title: "Planned Stop Labor",
                    cents: VM.plannedServiceStopLaborCents
                )


                JobEditInfoMoneyRow(
                    title: "Planned Total Labor",
                    cents: VM.plannedTotalLaborCents
                )

                JobEditInfoMoneyRow(
                    title: "Planned Materials",
                    cents: VM.plannedMaterialCostCents
                )

                JobEditInfoMoneyRow(
                    title: "Actual Labor",
                    cents: VM.actualLaborTotalCents
                )

                JobEditInfoMoneyRow(
                    title: "Actual Materials",
                    cents: VM.actualPurchasedMaterialCostCents
                )

                JobEditInfoMoneyRow(
                    title: "Projected Profit",
                    cents: projectedEditProfitCents,
                    valueIsWarning: projectedEditProfitCents < 0
                )
            }
        }
        .basicCard()
    }
    
    private var editInfoDescriptionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            JobEditSectionHeader(
                title: "Description",
                systemImage: "text.alignleft"
            )
            
            TextField(
                "Describe the work, customer concern, or estimate notes...",
                text: $description,
                axis: .vertical
            )
            .lineLimit(6, reservesSpace: true)
            .modifier(PlainTextFieldModifier())
            
            Text("Use this as the high-level job description. Task-level details should stay in the Tasks tab.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .basicCard()
    }
    
    @ViewBuilder
    private var editInfoExternalCompanyCard: some View {
        if let currentCompany = masterDataManager.currentCompany,
           currentCompany.id == job.receiverId {
            VStack(alignment: .leading, spacing: 12) {
                JobEditSectionHeader(
                    title: "External Company",
                    systemImage: "building.2"
                )
                
                if let otherCompany = VM.senderCompany {
                    CompanyCardView(company: otherCompany)
                }
                
                if let laborContract = VM.laborContract {
                    NavigationLink(
                        value: Route.laborContractDetailView(
                            dataService: dataService,
                            contract: laborContract
                        )
                    ) {
                        JobEditNavigationRow(
                            title: "Labor Contract Details",
                            subtitle: "View the original external work agreement.",
                            systemImage: "doc.text"
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .basicCard()
        }
    }
    
    private var editInfoBottomBar: some View {
        WorkspaceEditActions(isSaving: isSavingJobInfo, cancel: {
            resetEditInfoFields()
            VM.isEdit = false
        }) { Task { await saveEditInfoChanges() } }
    }

    private func selectedAdminId(_ companyUser: CompanyUser) -> String {
        companyUser.userId.isEmpty ? companyUser.id : companyUser.userId
    }

    private func applyJobAdmin(_ sourceJob: Job) {
        admin.id = sourceJob.adminId
        admin.userId = sourceJob.adminId
        admin.userName = sourceJob.adminName
    }
    
    private func saveEditInfoChanges() async {
        guard !isSavingJobInfo, masterDataManager.hasCompanyPermission("24") else { return }
        guard let company = masterDataManager.currentCompany else {
            VM.alertMessage = "Missing Company"
            VM.showAlert = true
            return
        }
        
        isSavingJobInfo = true
        defer { isSavingJobInfo = false }
        do {
            let adminId = selectedAdminId(admin)
            let hasChanges =
            adminId != job.adminId ||
            admin.userName != job.adminName ||
            jobTemplate.name != job.type ||
            operationStatus != job.operationStatus ||
            billingStatus != job.billingStatus ||
            job.rate != rate ||
            laborCost != String(job.laborCost) ||
            description != job.description
            
            guard hasChanges else {
                VM.alertMessage = "No Change Made"
                VM.showAlert = true
                return
            }
            
            let reviewCompletion = operationStatus == .finished && job.operationStatus != .finished
            try await VM.updateJobInfo(
                companyId: company.id,
                updatingJob: job,
                admin: admin,
                jobTemplate: jobTemplate,
                operationStatus: reviewCompletion ? job.operationStatus : operationStatus,
                billingStatus: billingStatus,
                rate: rate,
                laborCost: laborCost,
                description: description
            )
            
            VM.isEdit = false
            await loadDetails(refreshJob: true)
            if reviewCompletion { showJobCloseout = true }
        } catch {
            print("[][Error Updating Job] Error: \(error)")
            VM.alertMessage = "Could not update job info."
            VM.showAlert = true
        }
    }
    
    private func resetEditInfoFields() {
        applyJobAdmin(job)
        
        jobTemplate.name = job.type
        
        operationStatus = job.operationStatus
        billingStatus = job.billingStatus
        rate = job.rate
        laborCost = String(job.laborCost)
        description = job.description
    }
    
    private func useSuggestedEstimateRate() {
        let plannedLabor = laborCostCentsBinding.wrappedValue > 0
        ? laborCostCentsBinding.wrappedValue
        : VM.plannedTotalLaborCents

        let plannedMaterialsPrice = VM.plannedMaterialPriceCents

        let suggested = (Double(plannedLabor) * 2.4 + Double(plannedMaterialsPrice)).rounded()
        if let suggestedRate = Int(exactly: suggested) {
            rate = max(0, suggestedRate)
        }
    }
    
    var taskHeaderCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Task List")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)
                    
                    Text("Plan expected visits, tasks, and reusable task groups before scheduling work.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                
                Spacer()
                
                Text("\(VM.jobTaskList.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.thinMaterial, in: Capsule())
            }
            
            HStack(spacing: 8) {
                Label("\(VM.jobTaskList.count) Tasks", systemImage: "checklist")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.thinMaterial, in: Capsule())
                
                if !job.internalId.isEmpty {
                    Label(job.internalId, systemImage: "number")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(.thinMaterial, in: Capsule())
                }
                
                Spacer()
            }
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
    
    var taskListCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                sectionHeader("Tasks", systemImage: "checklist")
                
                Spacer()
                
                Text("\(VM.jobTaskList.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(.thinMaterial, in: Capsule())
            }
            
            if VM.jobTaskList.isEmpty {
                emptyTaskState
            } else {
                VStack(spacing: 8) {
                    ForEach(VM.jobTaskList) { task in
                        JobTaskCardView(
                            dataService: dataService,
                            jobId: job.id,
                            jobTask: task
                        )
                    }
                }
            }
        }
        .padding(16)
        .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
    
    var addTaskActionsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Add Work", systemImage: "plus.circle")
            
            Button {
                VM.isAddTask.toggle()
            } label: {
                addTaskActionLabel(
                    title: "New Task",
                    subtitle: "Add a single custom task to this job.",
                    systemImage: "checkmark.circle"
                )
            }
            .buttonStyle(.plain)
            
            Button {
                VM.isAddTaskGroup.toggle()
            } label: {
                addTaskActionLabel(
                    title: "Task Group",
                    subtitle: "Add a reusable group of tasks to this job.",
                    systemImage: "square.stack.3d.up"
                )
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
    
    func addTaskActionLabel(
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
        .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
    
    var taskBottomActionBar: some View {
        VStack(spacing: 0) {
            Divider()
                .opacity(0.35)
            
            HStack(spacing: 12) {
                Button {
                    VM.isEdit = true
                } label: {
                    Label("Edit", systemImage: "square.and.pencil")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                
                Button {
                    view = "Actual"
                } label: {
                    Label("Schedule & Work", systemImage: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 12)
            .background(.regularMaterial)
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
            
            Text("Add a task or task group to build this job’s scope.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
    
    func sectionHeader(_ title: String, systemImage: String) -> some View {
        WorkspaceSectionHeading(title: title, systemImage: systemImage)
    }
    var taskView: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()
            
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    taskHeaderCard
                    taskListCard
                    addTaskActionsCard
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 20)
            }
        }
        .safeAreaInset(edge: .bottom) {
            taskBottomActionBar
        }
        .sheet(isPresented: $VM.isAddTask, onDismiss: {
            if let company = masterDataManager.currentCompany {
                VM.onDismissAddTaskSheet(
                    companyId: company.id,
                    serviceLocationId: job.serviceLocationId,
                    jobId: job.id
                )
            }
        }) {
            AddNewTaskToJob(
                dataService: dataService,
                jobId: job.id,
                taskTypes: VM.taskTypes,
                customerId: job.customerId,
                serviceLocationId: job.serviceLocationId
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $VM.isAddTaskGroup, onDismiss: {
            if let company = masterDataManager.currentCompany {
                VM.addNewTasks(companyId: company.id, jobId: job.id)
                VM.onDismissAddTaskSheet(
                    companyId: company.id,
                    serviceLocationId: job.serviceLocationId,
                    jobId: job.id
                )
            }
        }) {
            TaskGroupPickerView(
                dataService: dataService,
                tasks: $VM.taskGroupItems
            )
        }
    }
    var editTaskView: some View {
        ZStack{
            ScrollView {
                VStack(alignment: .center,spacing: 8){
                    Text("Task List")
                        .font(.headline)
                        .sheet(item: $VM.editTaskItem, onDismiss: {
                                //Get updated Task List Item List
                            if let company = masterDataManager.currentCompany {
                                VM.onDismissAddTaskSheet(companyId: company.id, serviceLocationId: job.serviceLocationId, jobId: job.id)
                            }
                            
                        }) { item in
                            EditTaskView(dataService: dataService, task: item)
                        }
                    ForEach(VM.jobTaskList){ task in
                        HStack{
                            Button(action: {
                                VM.editTaskItem = task
                            }, label: {
                                Image(systemName: "square.and.pencil")
                                    .modifier(SubmitButtonModifier())
                            })
                            .padding(4)
                            JobTaskCardView(dataService: dataService, jobId: job.id, jobTask: task)
                            Button(action: {
                                if let currentCompany = masterDataManager.currentCompany {
                                    VM.deleteJobTaskItem(companyId: currentCompany.id, jobId: job.id, task: task)
                                    VM.onDismissAddTaskSheet(companyId: currentCompany.id, serviceLocationId: job.serviceLocationId, jobId: job.id)
                                }
                            }, label: {
                                Image(systemName: "trash.fill")
                                    .modifier(DismissButtonModifier())
                            })
                            .padding(4)
                        }
                    }
                }
                .padding(5)
            }
            VStack{
                Spacer()
                HStack{
                    Button(action: {
                        VM.isEdit.toggle()
                    }, label: {
                        Text("Save")
                            .modifier(SubmitButtonModifier())
                    })
                    Spacer()
                    Button(action: {
                        VM.isEdit.toggle()
                    }, label: {
                        Text("Cancel")
                            .modifier(DeleteButtonModifier())
                    })
                }
                .padding(.horizontal,8)
            }
        }
        .ddBottomBar()
    }
    
    var editShoppingListView: some View {
        ZStack{
            ScrollView {
                VStack(alignment: .leading,spacing: 8){
                    Text("Shopping List")
                        .sheet(item: $VM.editShoppingItem, onDismiss: {
                                //Get updated shopping List Item List
                            if let currentCompany = masterDataManager.currentCompany {
                                VM.onDismissAddShoppingListItem(companyId: currentCompany.id, serviceLocationId: job.serviceLocationId, jobId: job.id)
                            }
                        }) { item in
                            EditShoppingListItem(dataService: dataService, item: item)
                        }
                    ForEach(VM.shoppingItemList){ item in
                        HStack{
                            Button(action: {
                                VM.editShoppingItem = item
                            }, label: {
                                Image(systemName: "square.and.pencil")
                                    .modifier(SubmitButtonModifier())
                            })
                            .padding(4)
                            
                            ShoppingListItemCardView(dataService: dataService, shoppingListItem: item)
                            Button(action: {
                                if let currentCompany = masterDataManager.currentCompany {
                                    VM.onDismissAddShoppingListItem(companyId: currentCompany.id, serviceLocationId: job.serviceLocationId, jobId: job.id)
                                    
                                    VM.deleteShoppingListItem(companyId: currentCompany.id, jobId: job.id, item: item)
                                }
                            }, label: {
                                Image(systemName: "trash.fill")
                                    .modifier(DismissButtonModifier())
                            })
                            .padding(4)
                        }
                    }
                }
                .padding(5)
            }
            VStack{
                Spacer()
                HStack{
                    Button(action: {
                        VM.isEdit = true
                    }, label: {
                        Text("Edit")
                            .modifier(SubmitButtonModifier())
                    })
                    Spacer()
                    Button(action: {
                        VM.isEdit.toggle()
                    }, label: {
                        Text("Cancel")
                            .modifier(DeleteButtonModifier())
                    })
                }
                .padding(.horizontal,8)
            }
        }
        .ddBottomBar()
    }
    
    var review: some View {
        ZStack{
            ScrollView {
            }
            VStack{
                Spacer()
                HStack{
                    Spacer()
                    Button(action: {
                        if jobDeleteLocked {
                            VM.alertMessage = "Finished jobs cannot be deleted."
                            VM.showAlert = true
                        } else {
                            showDeleteConfirmation.toggle()
                        }
                    }, label: {
                        Text("Delete")
                            .modifier(DismissButtonModifier())
                    })
                    .disabled(jobDeleteLocked)
                }
            }
        }
        .ddBottomBar()
    }
    var manualEstimateAcceptInfo: some View {
            ZStack {
                Color.listColor.ignoresSafeArea()
                ScrollView(showsIndicators:false){
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text("Accept Estimate")
                                        .font(.title3.weight(.semibold))

                                    Text("\(job.internalId) • \(job.customerName)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                Image(systemName: "checkmark.circle")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 36, height: 36)
                                    .background(.thinMaterial, in: Circle())
                            }

                            Text("Record when the estimate was accepted and who approved it. This moves the job billing workflow forward.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .basicCard()

                        VStack(alignment: .leading, spacing: 14) {
                            Label("Acceptance Details", systemImage: "doc.text")
                                .font(.headline.weight(.semibold))

                            VStack(alignment: .leading, spacing: 8) {
                                Text("Date Accepted")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)

                                DatePicker(
                                    "Date Accepted",
                                    selection: $VM.estiamtedAcceptedDate,
                                    displayedComponents: .date
                                )
                                .datePickerStyle(.compact)
                                .labelsHidden()
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(12)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                            VStack(alignment: .leading, spacing: 8) {
                                Text("Who Accepted / Notes")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)

                                TextField(
                                    "Example: Customer approved by phone",
                                    text: $VM.estimateAcceptedNotes,
                                    axis: .vertical
                                )
                                .lineLimit(3, reservesSpace: true)
                                .modifier(PlainTextFieldModifier())

                                Text("Add the customer name, approval method, or any internal note you want saved with this acceptance.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(12)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .basicCard()

                        Color.clear.frame(height: 90)
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                }
            }
            .navigationTitle("Estimate Accepted")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        VM.isPresentingMarkEstiamteAsAccepted = false
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 12) {
                    Button {
                        Task {
                            do {
                                print("[JobDetailView][basicCard][markEstimateAsAccepted] 1")
                                guard let company = masterDataManager.currentCompany else {
                                    VM.alertMessage = "Missing Company"
                                    VM.showAlert = true
                                    return
                                }
                                print("[JobDetailView][basicCard][markEstimateAsAccepted] 2")

                                guard !VM.estimateAcceptedNotes
                                    .trimmingCharacters(in: .whitespacesAndNewlines)
                                    .isEmpty else {
                                    VM.alertMessage = "Please provide who accepted or acceptance notes."
                                    VM.showAlert = true
                                    return
                                }
                                print("[JobDetailView][basicCard][markEstimateAsAccepted] 3")

                                try await VM.markEstimateAsAccepted(
                                    companyId: company.id,
                                    job: job,
                                    acceptedByUserId: masterDataManager.user?.id ?? "",
                                    acceptedByUserName: currentUserDisplayName
                                )

                                VM.alertMessage = "Successfully Accepted"
                                print(VM.alertMessage)
                                VM.showAlert = true
                                VM.isPresentingMarkEstiamteAsAccepted = false
                                print("[JobDetailView][basicCard][markEstimateAsAccepted] Success")
                            } catch {
                                print("")
                                print("Job - markEstimateAsAccepted - [JobDetailView]")
                                print(error)
                                print("")

                                VM.alertMessage = "Could not mark estimate as accepted."
                                VM.showAlert = true
                            }
                        }
                    } label: {
                        Label("Mark Accepted", systemImage: "checkmark.circle")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        VM.isPresentingMarkEstiamteAsAccepted = false
                    } label: {
                        Label("Cancel", systemImage: "xmark.circle")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(.regularMaterial)
            }
        
    }
    
    var manualInvoicedInfo: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Mark Job Invoiced")
                                    .font(.title3.weight(.semibold))

                                Text("\(job.internalId) • \(job.customerName)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Image(systemName: "doc.badge.plus")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 36, height: 36)
                                .background(.thinMaterial, in: Circle())
                        }

                        Text("Record the invoice reference and notes for this job. This marks the job billing status as invoiced.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .basicCard()

                    VStack(alignment: .leading, spacing: 14) {
                        Label("Invoice Details", systemImage: "doc.text")
                            .font(.headline.weight(.semibold))

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Invoice Reference")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            TextField(
                                "Example: INV-1048, QuickBooks ref, or manual receipt number",
                                text: $VM.invoiceRef
                            )
                            .textInputAutocapitalization(.characters)
                            .modifier(PlainTextFieldModifier())

                            Text("Use the invoice number, QuickBooks reference, or any payment record you want tied to this job.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Invoice Notes")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            TextField(
                                "Optional notes...",
                                text: $VM.invoiceNotes,
                                axis: .vertical
                            )
                            .lineLimit(4, reservesSpace: true)
                            .modifier(PlainTextFieldModifier())

                            Text("Add payment method, customer communication, or internal billing notes.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .basicCard()

                    VStack(alignment: .leading, spacing: 12) {
                        Label("Billing Snapshot", systemImage: "dollarsign.circle")
                            .font(.headline.weight(.semibold))
                        if let status = VM.billingStatus {
                            JobManualInvoiceSummaryRow(
                                title: "Current Billing Status",
                                value: status.rawValue
                            )
                        }
                        JobManualInvoiceSummaryRow(
                            title: "Customer Price",
                            value: JobManualInvoiceMoneyFormatter.money(job.rate)
                        )

                        JobManualInvoiceSummaryRow(
                            title: "Planned Labor",
                            value: JobManualInvoiceMoneyFormatter.money(job.laborCost)
                        )

                        Text("This is a manual invoice record. Full customer billing and payment collection can be built on top of this later.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                    .basicCard()

                    Color.clear.frame(height: 90)
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
            }
        }
        .navigationTitle("Invoice Job")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    VM.isPresentingMarkJobAsInvoiced = false
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                Button {
                    Task {
                        do {
                            guard let company = masterDataManager.currentCompany else {
                                VM.alertMessage = "Missing Company"
                                VM.showAlert = true
                                return
                            }

                            guard VM.billingStatus != .invoiced &&
                                    VM.billingStatus != .paid &&
                                    VM.billingStatus != .comped else {
                                VM.alertMessage = "This job is already invoiced, paid, or comped."
                                VM.showAlert = true
                                return
                            }

                            guard !VM.invoiceRef
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                                .isEmpty else {
                                VM.alertMessage = "Please provide an invoice reference."
                                VM.showAlert = true
                                return
                            }

                            try await VM.markJobAsInvoiced(
                                companyId: company.id,
                                job: job
                            )

                            VM.alertMessage = "Job marked as invoiced."
                            VM.showAlert = true
                            VM.isPresentingMarkJobAsInvoiced = false
                        } catch {
                            print("")
                            print("Job - markJobAsInvoiced - [JobDetailView]")
                            print(error)
                            print("")

                            VM.alertMessage = "Could not mark job as invoiced."
                            VM.showAlert = true
                        }
                    }
                } label: {
                    Label("Mark Invoiced", systemImage: "doc.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    VM.isPresentingMarkJobAsInvoiced = false
                } label: {
                    Label("Cancel", systemImage: "xmark.circle")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(.regularMaterial)
        }
        
    }
    var currentUserDisplayName: String {
        let first = masterDataManager.user?.firstName ?? ""
        let last = masterDataManager.user?.lastName ?? ""
        let fullName = "\(first) \(last)".trimmingCharacters(in: .whitespacesAndNewlines)
        
        if !fullName.isEmpty {
            return fullName
        }
        
        return masterDataManager.user?.email ?? "Admin"
    }
    
    var commentsView: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Comments")
                            .font(.title3.weight(.semibold))
                        Text("\(VM.comments.filter { !$0.resolved }.count) open")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    
                    Spacer()
                    
                    Button {
                        Task {
                            if let company = masterDataManager.currentCompany {
                                await VM.loadComments(
                                    companyId: company.id,
                                    jobId: job.id
                                )
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.body.weight(.semibold))
                            .frame(width: 36, height: 36)
                            .background(.thinMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Refresh comments")
                }
                
                Picker("Comment Filter", selection: $VM.commentFilter) {
                    ForEach(JobCommentFilter.allCases) { filter in
                        Text(filter.rawValue).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                
                VStack(alignment: .leading, spacing: 10) {
                    TextEditor(text: $VM.newComment)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 92)
                        .padding(8)
                        .background(WorkspaceCardBackground(light: Color(.secondarySystemGroupedBackground)), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                        )
                    
                    Button {
                        Task {
                            if let company = masterDataManager.currentCompany {
                                await VM.addComment(
                                    companyId: company.id,
                                    jobId: job.id,
                                    userId: masterDataManager.user?.id ?? "",
                                    userName: currentUserDisplayName
                                )
                            }
                        }
                    } label: {
                        if VM.addingComment {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        } else {
                            Label("Add Comment", systemImage: "plus.message.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                    }
                    .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .blue))
                    .disabled(
                        VM.addingComment ||
                        VM.newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        masterDataManager.currentCompany == nil
                    )
                }
                
                if VM.commentsLoading {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                    .padding(.vertical, 20)
                } else if VM.filteredComments.isEmpty {
                    ContentUnavailableView(
                        "No Comments",
                        systemImage: "text.bubble",
                        description: Text("No comments in this filter.")
                    )
                    .padding(.vertical, 24)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(VM.filteredComments) { comment in
                            jobCommentRow(comment)
                        }
                    }
                }
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
    }
    
    @ViewBuilder
    func jobCommentRow(_ comment: JobComment) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(comment.userName ?? comment.authorName ?? "Unknown")
                        .font(.subheadline.weight(.semibold))
                    Text(commentDateText(comment.date))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                Text(comment.resolved ? "Resolved" : "Open")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(comment.resolved ? Color.green : Color.orange)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 8)
                    .background(
                        Capsule()
                            .fill((comment.resolved ? Color.green : Color.orange).opacity(0.12))
                    )
            }
            
            Text(comment.comment)
                .font(.body)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            Button {
                Task {
                    if let company = masterDataManager.currentCompany {
                        await VM.setCommentResolved(
                            companyId: company.id,
                            jobId: job.id,
                            commentId: comment.id,
                            resolved: !comment.resolved
                        )
                    }
                }
            } label: {
                Label(
                    comment.resolved ? "Reopen" : "Mark Resolved",
                    systemImage: comment.resolved ? "arrow.uturn.left.circle" : "checkmark.circle"
                )
                .font(.caption.weight(.semibold))
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .slate))
        }
        .padding(14)
        .background(WorkspaceCardBackground(light: Color(.secondarySystemGroupedBackground)), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
    
    func commentDateText(_ date: Date?) -> String {
        guard let date else { return "Pending" }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
    
    var actualWorkView: some View {
        ZStack {
            if let currentCompany = masterDataManager.currentCompany {
                JobActualWorkView(
                    companyId: currentCompany.id,
                    currentUserId: masterDataManager.user?.id ?? "",
                    currentUserName: currentUserDisplayName,
                    job: job,
                    jobTasks: VM.jobTaskList,
                    serviceStops: VM.serviceStops,
                    workOffers: VM.workOffers,
                    serviceLocation: VM.serviceLocation,
                    payLineItems: VM.actualPayLineItems,
                    purchasedProductCount: VM.purchasedItems.count,
                    purchasedProductCostCents: VM.actualPurchasedMaterialCostCents,
                    dataService: dataService,
                    onGoToPurchases: { view = "Purchases" },
                    onScheduleServiceStop: { openServiceStopScheduler() },
                    onEditServiceStop: { stop in openServiceStopScheduler(editing: stop) },
                    onDeleteServiceStop: { stop in
                        VM.scheduledServiceStopToDelete = stop
                        VM.showDeleteScheduledServiceStopConfirmation = true
                    },
                    onReload: {
                        Task {
                            do { try await VM.onLoad(companyId: currentCompany.id, serviceLocationId: job.serviceLocationId, job: job) }
                            catch { VM.alertMessage = "Could not refresh job work. \(error.userFacingMessage)"; VM.showAlert = true }
                        }
                    },
                    focusedSection: view == "Schedule" ? "serviceStops" : "offers"
                )
                .refreshable {
                    do {
                        try await VM.onLoad(
                            companyId: currentCompany.id,
                            serviceLocationId: job.serviceLocationId,
                            job: job
                        )
                    } catch {
                        print("[][actualWorkView refresh] Error \(error)")
                    }
                }
            } else {
                ContentUnavailableView(
                    "Missing Company",
                    systemImage: "exclamationmark.triangle",
                    description: Text("Select a company before reviewing actual work.")
                )
            }
        }
    }

    private var replacementPartsSection: JobReplacementPartsSection? {
        guard let company = masterDataManager.currentCompany, masterDataManager.hasCompanyPermission("60") else { return nil }
        var seen = Set<String>()
        let ids = [job.equipmentId, job.companyEquipmentId].compactMap { $0 }
            + (job.equipmentIds ?? []) + (job.companyEquipmentIds ?? []) + VM.jobTaskList.map(\.equipmentId)
        let equipmentIds = ids.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
        guard !equipmentIds.isEmpty else { return nil }
        return JobReplacementPartsSection(
            dataService: dataService, companyId: company.id, equipmentIds: equipmentIds,
            canLink: masterDataManager.hasCompanyPermission("64")
        )
    }

    var shoppingListView: some View {
        ZStack {
            JobMaterialsView(
                shoppingItems: VM.shoppingItemList,
                purchasedItems: VM.purchasedItems,
                plannedMaterialCostCents: VM.plannedMaterialCostCents,
                plannedMaterialPriceCents: VM.plannedMaterialPriceCents,
                actualPurchasedMaterialCostCents: VM.actualPurchasedMaterialCostCents,
                billablePurchasedMaterialPriceCents: VM.billablePurchasedMaterialPriceCents,
                onAddShoppingItem: {
                    VM.isAddShoppingList.toggle()
                },
                onAttachPurchasedItem: {
                    VM.isPresentPurchasedItemSelector.toggle()
                },
                onEditShoppingItem: { item in
                    VM.editShoppingItem = item
                },
                onDeleteShoppingItem: { item in
                    if let currentCompany = masterDataManager.currentCompany {
                        VM.deleteShoppingListItem(
                            companyId: currentCompany.id,
                            jobId: job.id,
                            item: item
                        )
                        
                        VM.onDismissAddShoppingListItem(
                            companyId: currentCompany.id,
                            serviceLocationId: job.serviceLocationId,
                            jobId: job.id
                        )
                    }
                },
                purchasesOnly: view == "Purchases",
                replacementParts: replacementPartsSection
            )

            VStack {
                Spacer()

                HStack {
                    Button {
                        view = "Planned"
                    } label: {
                        Label("Job Plan", systemImage: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    
                    Button {
                        view = "Actual"
                    } label: {
                        Label("Schedule & Work", systemImage: "chevron.right")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(.regularMaterial)
            }
        }
        .sheet(isPresented: $VM.isAddShoppingList, onDismiss: {
            if let currentCompany = masterDataManager.currentCompany {
                VM.onDismissAddShoppingListItem(
                    companyId: currentCompany.id,
                    serviceLocationId: job.serviceLocationId,
                    jobId: job.id
                )
            }
        }) {
            AddNewShoppingListItemToJob(
                dataService: dataService,
                job: job
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $VM.isPresentPurchasedItemSelector) {
            JobPurchasedItemSelectorView(
                items: VM.availablePurchasedItems,
                categoryByPurchasedItemId: VM.availablePurchasedItemCategories,
                isLoading: VM.isLoadingAvailablePurchasedItems,
                onLoad: { startDate, endDate in
                    guard let currentCompany = masterDataManager.currentCompany else { return }
                    try await VM.loadUnassignedPurchasedItems(
                        companyId: currentCompany.id,
                        startDate: startDate,
                        endDate: endDate
                    )
                },
                onAttach: { items in
                    guard let currentCompany = masterDataManager.currentCompany else { return }
                    try await VM.attachPurchasedItemsToJob(
                        companyId: currentCompany.id,
                        job: job,
                        items: items
                    )
                    job.purchasedItemsIds = Array(Set((job.purchasedItemsIds ?? []) + items.map(\.id)))
                }
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $VM.editShoppingItem, onDismiss: {
            if let currentCompany = masterDataManager.currentCompany {
                VM.onDismissAddShoppingListItem(
                    companyId: currentCompany.id,
                    serviceLocationId: job.serviceLocationId,
                    jobId: job.id
                )
            }
        }) { item in
            EditShoppingListItem(
                dataService: dataService,
                item: item
            )
        }
    }
    
    private var usesJobEstimatePricing: Bool {
        job.jobEstimatePricing != nil || (
            !job.otherCompany && job.dateEstimateAccepted == nil &&
            (job.salesAgreementId ?? "").isEmpty && (job.salesEstimateAgreementId ?? "").isEmpty &&
            job.laborContractIds.isEmpty && (job.billingStatus == .draft || job.billingStatus == .unspecified)
        )
    }

    // MARK: billingView
    @ViewBuilder
    var billingView: some View {
        if usesJobEstimatePricing, let companyId = masterDataManager.currentCompany?.id {
            JobEstimatePricingView(companyId: companyId, job: job, webBillingURL: jobWebURL(section: "billing")) {
                await loadDetails(refreshJob: true)
            }
        } else {
            legacyBillingView
        }
    }

    private var legacyBillingView: some View {
        JobBillingView(
            job: job,
            webBillingURL: jobWebURL(section: "billing"),
            plannedLaborCents: VM.plannedTotalLaborCents,
            actualPayrollCents: VM.actualLaborTotalCents,
            plannedMaterialCostCents: VM.plannedMaterialCostCents,
            actualMaterialCostCents: VM.actualPurchasedMaterialCostCents,
            plannedMaterialPriceCents: VM.plannedMaterialPriceCents,
            billablePurchasedMaterialPriceCents: VM.billablePurchasedMaterialPriceCents,
            operationStatus: VM.operationStatus,
            billingStatus: VM.billingStatus,
            invoiceDate: VM.invoiceDate,
            invoiceRef: VM.invoiceRef,
            invoiceType: VM.invoiceType,
            invoiceNotes: VM.invoiceNotes,
            onSendEstimate: {
                Task {
                    do {
                        if let company = masterDataManager.currentCompany {
                            try await VM.sendEstiamteToCustomer(
                                companyId: company.id,
                                job: job
                            )

                            VM.alertMessage = "Estimate Sent To Customer"
                            VM.showAlert = true
                        }
                    } catch {
                        print("[][billing send estimate] Error \(error)")
                        VM.alertMessage = "Could not send estimate."
                        VM.showAlert = true
                    }
                }
            },
            onMarkEstimateAccepted: {
                VM.isPresentingMarkEstiamteAsAccepted = true
            },
            onMarkInvoiced: {
                VM.isPresentingMarkJobAsInvoiced = true
            },
            onMarkNotInvoiced: {
                Task {
                    do {
                        if let company = masterDataManager.currentCompany {
                            try await VM.markJobAsNotInvoiced(
                                companyId: company.id,
                                job: job
                            )

                            await loadDetails(refreshJob: true)
                        }
                    } catch {
                        print("[][billing mark not invoiced] Error \(error)")
                        VM.alertMessage = "Could not mark job as not invoiced."
                        VM.showAlert = true
                    }
                }
            },
            onGoToMaterials: {
                view = "Materials"
            },
            onGoToActual: {
                view = "Actual"
            }
        )
        .sheet(isPresented: $VM.isPresentingMarkEstiamteAsAccepted) {
            manualEstimateAcceptInfo
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $VM.isPresentingMarkJobAsInvoiced) {
            manualInvoicedInfo
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showSaveJobAsTemplateSheet) {
            if let company = masterDataManager.currentCompany {
                SaveJobAsTemplateSheet(
                    companyId: company.id,
                    job: job,
                    plannedServiceStops: VM.plannedServiceStops,
                    jobTasks: VM.jobTaskList,
                    shoppingItems: VM.shoppingItemList.filter { $0.materialUsageOnly != true },
                    dataService: dataService
                )
                .presentationDetents([.medium, .large])
            } else {
                Text("Missing company.")
                    .presentationDetents([.medium])
            }
        }
        .sheet(isPresented: $showDuplicateJobSheet) {
            if let company = masterDataManager.currentCompany {
                DuplicateJobSheet(
                    companyId: company.id,
                    sourceJob: job,
                    plannedServiceStops: VM.plannedServiceStops,
                    jobTasks: VM.jobTaskList,
                    shoppingItems: VM.shoppingItemList.filter { $0.materialUsageOnly != true },
                    dataService: dataService
                )
                .presentationDetents([.large])
            } else {
                Text("Missing company.")
                    .presentationDetents([.medium])
            }
        }
        .safeAreaInset(edge: .bottom) {
            billingBottomBar
        }
    }
    func pickerButtonRow(
        title: String,
        value: String,
        systemImage: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(.thinMaterial, in: Circle())
                
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    
                    Text(value)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .lineLimit(1)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }
    func workflowStatusButton(
        title: String,
        systemImage: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isSelected ? .accent : .secondary)
                    .frame(width: 30, height: 30)
                    .background(.thinMaterial, in: Circle())

                Text(title)
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(.primary)

                Spacer()

                if isSelected {
                    Text("Current")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.thinMaterial, in: Capsule())
                }
            }
            .padding(12)
            .background(
                isSelected
                ? Color.accentColor.opacity(0.12)
                : Color.primary.opacity(0.045),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(
                        isSelected ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.06),
                        lineWidth: 1
                    )
            }
        }
        .buttonStyle(.plain)
    }

    func operationStatusIcon(_ status: JobOperationStatus) -> String {
        switch status {
        case .draft:
            return "doc"
        case .estimatePending:
            return "doc.text.magnifyingglass"
        case .unscheduled:
            return "calendar.badge.exclamationmark"
        case .scheduled:
            return "calendar.badge.checkmark"
        case .inProgress:
            return "clock.arrow.circlepath"
        case .finished:
            return "checkmark.seal"
        case .waitingForParts:
            return "shippingbox"
        case .canceled:
            return "xmark.circle"
        case .unspecified:
            return "questionmark.circle"
        }
    }

    func billingStatusIcon(_ status: JobBillingStatus) -> String {
        switch status {
        case .draft:
            return "doc"
        case .estimate:
            return "paperplane"
        case .accepted:
            return "checkmark.circle"
        case .inProgress:
            return "clock"
        case .invoiced:
            return "doc.badge.plus"
        case .paid:
            return "dollarsign.circle"
        case .comped:
            return "giftcard"
        case .expired:
            return "xmark.circle"
        case .rejected:
            return "xmark.octagon"
        case .customerResolved:
            return "checkmark.circle"
        case .canceled:
            return "xmark.circle"
        case .unspecified:
            return "questionmark.circle"
        }
    }
    private func applyBillingSuggestionForOperation(_ status: JobOperationStatus) {
        switch status {
        case .draft:
            billingStatus = .draft

        case .estimatePending:
            if billingStatus == .draft {
                billingStatus = .draft
            }

        case .unscheduled:
            if billingStatus == .draft {
                billingStatus = .estimate
            }

        case .scheduled:
            if billingStatus == .draft || billingStatus == .estimate {
                billingStatus = .accepted
            }

        case .inProgress:
            if billingStatus == .draft || billingStatus == .estimate || billingStatus == .accepted {
                billingStatus = .inProgress
            }

        case .waitingForParts:
            if billingStatus == .draft || billingStatus == .estimate {
                billingStatus = .accepted
            }

        case .canceled:
            billingStatus = .canceled
        case .unspecified:
            break
        case .finished:
            if billingStatus == .draft || billingStatus == .estimate || billingStatus == .accepted {
                billingStatus = .inProgress
            }
        }
    }

    private func applyOperationSuggestionForBilling(_ status: JobBillingStatus) {
        switch status {
        case .draft:
            if operationStatus == .finished {
                operationStatus = .estimatePending
            }

        case .estimate:
            if operationStatus == .estimatePending {
                operationStatus = .unscheduled
            }

        case .accepted:
            if operationStatus == .estimatePending || operationStatus == .unscheduled {
                operationStatus = .unscheduled
            }

        case .inProgress:
            if operationStatus == .estimatePending || operationStatus == .unscheduled {
                operationStatus = .scheduled
            }

        case .invoiced:
            if operationStatus != .finished {
                operationStatus = .finished
            }

        case .paid:
            operationStatus = .finished

        case .comped, .customerResolved:
            operationStatus = .finished
        case .canceled:
            operationStatus = .canceled
        case .unspecified:
            break

        case .expired:
            if operationStatus != .finished {
                operationStatus = .estimatePending
            }
        case .rejected:
            if operationStatus != .finished {
                operationStatus = .estimatePending
            }
        }
    }
    private var laborCostCentsBinding: Binding<Int> {
        Binding(
            get: {
                Int(laborCost) ?? 0
            },
            set: { newValue in
                laborCost = String(newValue)
            }
        )
    }
    private var projectedEditProfitCents: Int {
        rate - (laborCostCentsBinding.wrappedValue + VM.plannedMaterialCostCents)
    }
    
}

private struct JobPhotosView: View {
    let companyId: String
    let job: Job
    let dataService: ProductionDataService
    let canUpload: Bool

    @State private var jobPhotos: [DripDropStoredImage] = []
    @State private var requestPhotos: [DripDropStoredImage] = []
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var openedVideo: JobVideo?
    @State private var caption = ""
    @State private var loading = true
    @State private var uploading = false
    @State private var loadError: String?
    @State private var uploadError: String?

    private var jobDocument: DocumentReference {
        Firestore.firestore().collection("companies").document(companyId).collection("workOrders").document(job.id)
    }

    var body: some View {
        List {
            Section("Job Photos") {
                if canUpload {
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Label(selectedPhoto == nil ? "Choose Photo" : "Change Selected Photo", systemImage: "photo.badge.plus")
                    }
                    .disabled(uploading)
                    if let selectedPhoto {
                        TextField("Caption (optional)", text: $caption)
                            .disabled(uploading)
                        Button(uploading ? "Adding Photo…" : "Add Photo") {
                            Task { await addPhoto(selectedPhoto) }
                        }
                        .disabled(uploading || caption.unicodeScalars.count > 250)
                    }
                }
                if let uploadError { Text(uploadError).foregroundStyle(.red) }
                if let loadError {
                    Text(loadError).foregroundStyle(.red)
                    Button("Retry") { Task { await loadPhotos() } }
                }
                if loading {
                    ProgressView()
                } else if !jobPhotos.isEmpty {
                    DripDropStoredImageRow(images: jobPhotos)
                } else if loadError == nil {
                    Text("No photos have been added to this job.").foregroundStyle(.secondary)
                }
            }
            if !requestPhotos.isEmpty {
                Section("From the Repair Request") {
                    DripDropStoredImageRow(images: requestPhotos)
                }
            }
            if canUpload {
                JobVideosSection(jobDocument: jobDocument, openedVideo: $openedVideo)
            }
        }
        .task { await loadPhotos() }
        .refreshable { await loadPhotos() }
        .sheet(item: $openedVideo) { video in
            JobVideoPlayback(video: video, path: "\(jobDocument.path)/videos/\(video.uploadedBy)/\(video.id)/video.mp4")
        }
    }

    private func object(uploader: String, photoId: String) -> StorageReference {
        Storage.storage().reference(withPath: "\(jobDocument.path)/photos/\(uploader)/\(photoId)")
    }

    private func loadPhotos() async {
        defer { loading = false }
        if let saved = job.repairRequestPhotos {
            requestPhotos = saved
        } else if let id = job.sourceRepairRequestId, !id.isEmpty, !id.contains("/") {
            let db = Firestore.firestore()
            let source = job.repairRequestSourcePath == "homeowner"
                ? db.collection("homeownerRepairRequests")
                : db.collection("companies").document(companyId).collection("repairRequests")
            if let document = try? await source.document(id).getDocument(),
               let rows = document.data()?["photoUrls"] as? [Any] {
                var seen = Set<String>()
                requestPhotos = rows.compactMap { row in
                    let fields = row as? [String: Any]
                    guard let url = (row as? String) ?? (fields?["imageURL"] as? String) ?? (fields?["url"] as? String),
                          URL(string: url)?.scheme?.lowercased() == "https", seen.insert(url).inserted else { return nil }
                    return DripDropStoredImage(description: fields?["description"] as? String ?? "", imageURL: url)
                }
            }
        }

        do {
            let snapshot = try await jobDocument.collection("photos").order(by: "createdAt", descending: true).getDocuments()
            var images: [DripDropStoredImage] = []
            var failed = false
            for document in snapshot.documents {
                let fields = document.data()
                guard let uploader = fields["uploadedBy"] as? String,
                      let url = try? await object(uploader: uploader, photoId: document.documentID).downloadURL() else {
                    failed = true
                    continue
                }
                images.append(DripDropStoredImage(id: document.documentID, description: fields["caption"] as? String ?? "", imageURL: url.absoluteString))
            }
            jobPhotos = images
            loadError = failed ? "Some job photos could not be opened." : nil
        } catch {
            loadError = "Could not load job photos. \(error.userFacingMessage)"
        }
    }

    private func addPhoto(_ item: PhotosPickerItem) async {
        guard canUpload, !uploading, let userId = Auth.auth().currentUser?.uid else { return }
        uploading = true
        uploadError = nil
        defer { uploading = false }
        let record = jobDocument.collection("photos").document()
        let storage = object(uploader: userId, photoId: record.documentID)
        var fileSaved = false
        do {
            guard let original = try await item.loadTransferable(type: Data.self), let image = UIImage(data: original) else {
                throw URLError(.cannotDecodeContentData)
            }
            let data = try dataService.uploadJPEGData(for: image)
            let metadata = StorageMetadata()
            metadata.contentType = "image/jpeg"
            _ = try await storage.putDataAsync(data, metadata: metadata)
            fileSaved = true
            try await record.setData([
                "caption": caption.trimmingCharacters(in: .whitespacesAndNewlines),
                "uploadedBy": userId,
                "createdAt": FieldValue.serverTimestamp()
            ])
            selectedPhoto = nil
            caption = ""
            await loadPhotos()
        } catch {
            if fileSaved { try? await storage.delete() }
            uploadError = "Could not add this photo. \(error.userFacingMessage)"
        }
    }
}

private struct JobVideo: Identifiable {
    let id: String
    let uploadedBy: String
    let caption: String
    let durationMillis: Int
}

private struct JobVideoFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let source = received.file
            let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(source.pathExtension)
            try FileManager.default.copyItem(at: source, to: target)
            return JobVideoFile(url: target)
        }
    }
}

private struct JobVideosSection: View {
    let jobDocument: DocumentReference
    @Binding var openedVideo: JobVideo?

    @State private var videos: [JobVideo] = []
    @State private var pickedVideo: PhotosPickerItem?
    @State private var caption = ""
    @State private var progress: Double?
    @State private var loadError: String?
    @State private var uploadError: String?
    @State private var loading = true

    var body: some View {
        Section("Job Videos") {
            Text("Staff only · Up to 30 seconds").font(.footnote).foregroundStyle(.secondary)
            PhotosPicker(selection: $pickedVideo, matching: .videos, preferredItemEncoding: .current) {
                Label(pickedVideo == nil ? "Choose Video" : "Change Selected Video", systemImage: "video.badge.plus")
            }
            .disabled(progress != nil)
            if let pickedVideo {
                TextField("Video caption (optional)", text: $caption).disabled(progress != nil)
                Button("Add Video") { Task { await add(pickedVideo) } }
                    .disabled(progress != nil || caption.unicodeScalars.count > 250)
            }
            if let progress {
                if progress >= 1 {
                    ProgressView("Preparing video…")
                } else {
                    ProgressView("Uploading video…", value: progress)
                }
            }
            if let uploadError { Text(uploadError).foregroundStyle(.red) }
            if let loadError {
                Text(loadError).foregroundStyle(.red)
                Button("Retry Job Videos") { Task { await loadVideos() } }
            }
            if loading {
                ProgressView()
            } else if videos.isEmpty && loadError == nil {
                Text("No videos have been added to this job.").foregroundStyle(.secondary)
            }
            ForEach(videos) { video in
                let folder = "\(jobDocument.path)/videos/\(video.uploadedBy)/\(video.id)"
                Button {
                    openedVideo = video
                } label: {
                    JobVideoRow(video: video, previewPath: "\(folder)/preview.jpg")
                }
                .buttonStyle(.plain)
                .accessibilityLabel(video.caption.isEmpty ? "Play job video" : "Play video: \(video.caption)")
            }
        }
        .task { await loadVideos() }
    }

    private func loadVideos() async {
        defer { loading = false }
        do {
            let snapshot = try await jobDocument.collection("videos").order(by: "createdAt", descending: true).getDocuments()
            videos = snapshot.documents.compactMap { document in
                let fields = document.data()
                guard let uploader = fields["uploadedBy"] as? String,
                      let duration = fields["durationMillis"] as? Int else { return nil }
                return JobVideo(id: document.documentID, uploadedBy: uploader, caption: fields["caption"] as? String ?? "", durationMillis: duration)
            }
            loadError = nil
        } catch {
            loadError = "Could not load job videos. \(error.userFacingMessage)"
        }
    }

    private func add(_ item: PhotosPickerItem) async {
        guard progress == nil, let uid = Auth.auth().currentUser?.uid else { return }
        progress = 0
        uploadError = nil
        defer { progress = nil }
        let videoId = jobDocument.collection("videos").document().documentID
        let source = Storage.storage().reference(withPath: "\(jobDocument.path)/videoUploads/\(uid)/\(videoId)")
        do {
            guard let clip = try await item.loadTransferable(type: JobVideoFile.self) else {
                uploadError = "Choose a playable video."
                return
            }
            defer { try? FileManager.default.removeItem(at: clip.url) }
            let duration = try await AVURLAsset(url: clip.url).load(.duration).seconds
            guard duration.isFinite, duration > 0, duration <= 30 else {
                uploadError = "Choose a video that is 30 seconds or shorter."
                return
            }
            let fileSize = try clip.url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard fileSize > 0, fileSize <= 60 * 1024 * 1024 else {
                uploadError = "Choose a video up to 60 MB."
                return
            }
            let metadata = StorageMetadata()
            metadata.customMetadata = ["caption": caption.trimmingCharacters(in: .whitespacesAndNewlines)]
            switch clip.url.pathExtension.lowercased() {
            case "mov": metadata.contentType = "video/quicktime"
            case "webm": metadata.contentType = "video/webm"
            default: metadata.contentType = "video/mp4"
            }
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let task = source.putFile(from: clip.url, metadata: metadata) { _, error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume() }
                }
                task.observe(.progress) { snapshot in
                    let fraction = snapshot.progress?.fractionCompleted ?? 0
                    Task { @MainActor in
                        if let progress, fraction > progress { self.progress = fraction }
                    }
                }
            }
            progress = 1
            let status = jobDocument.collection("videoUploads").document(videoId)
            for _ in 0..<60 {
                let record = try await status.getDocument(source: .server).data()
                switch record?["state"] as? String {
                case "ready":
                    pickedVideo = nil
                    caption = ""
                    await loadVideos()
                    return
                case "failed":
                    uploadError = record?["message"] as? String ?? "Could not process this video."
                    return
                default:
                    try await Task.sleep(for: .seconds(2))
                }
            }
            uploadError = "This video is still processing. Return to the gallery to check it."
        } catch {
            uploadError = "Could not add this video. \(error.userFacingMessage)"
        }
    }
}

private struct JobVideoRow: View {
    let video: JobVideo
    let previewPath: String
    @State private var thumbnail: UIImage?

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Rectangle().fill(.secondary.opacity(0.15))
                if let thumbnail {
                    Image(uiImage: thumbnail).resizable().scaledToFill()
                }
                Image(systemName: "play.circle.fill").foregroundStyle(.white).shadow(radius: 2)
            }
            .frame(width: 84, height: 52)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading) {
                Text(video.caption.isEmpty ? "Job video" : video.caption)
                Text("\((video.durationMillis + 999) / 1000)s").font(.caption).foregroundStyle(.secondary)
            }
        }
        .task(id: previewPath) {
            if let data = try? await Storage.storage().reference(withPath: previewPath).data(maxSize: 1024 * 1024) {
                thumbnail = UIImage(data: data)
            }
        }
    }
}

private struct JobVideoPlayback: View {
    let video: JobVideo
    let path: String
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var localFile: URL?
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            VStack {
                if let player {
                    VideoPlayer(player: player)
                    if !video.caption.isEmpty { Text(video.caption).padding() }
                } else if let failure {
                    Text(failure).padding()
                } else {
                    ProgressView("Loading video…")
                }
            }
            .navigationTitle("Job Video")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Close") { dismiss() } }
        }
        .task {
            do {
                let data = try await Storage.storage().reference(withPath: path).data(maxSize: 15 * 1024 * 1024)
                try Task.checkCancellation()
                let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("mp4")
                try data.write(to: url, options: [.atomic, .completeFileProtection])
                localFile = url
                try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
                player = AVPlayer(url: url)
                player?.play()
            } catch {
                failure = "Could not open this video. \(error.userFacingMessage)"
            }
        }
        .onDisappear {
            player?.pause()
            player = nil
            if let localFile { try? FileManager.default.removeItem(at: localFile) }
        }
    }
}

private extension View {
    func ddCard() -> some View {
        self
            .padding(12)
            .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.primary.opacity(0.07), lineWidth: 1)
            )
    }

    func ddBottomBar() -> some View {
        self
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    Color.black.opacity(0.02)
                }
                .ignoresSafeArea(edges: .bottom)
            )
            .overlay(Divider().opacity(0.12), alignment: .top)
    }
}

private struct DDFieldRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.trailing)
        }
    }
}
private struct JobEditSectionHeader: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.headline.weight(.semibold))
            .foregroundStyle(.primary)
    }
}
private struct JobOperationStatusSelectorSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Binding var selectedStatus: JobOperationStatus
    let onSelect: (JobOperationStatus) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(JobOperationStatus.allCases, id: \.self) { status in
                        Button {
                            onSelect(status)
                            dismiss()
                        } label: {
                            JobStatusSelectorRow(
                                title: status.rawValue,
                                subtitle: operationStatusSubtitle(status),
                                systemImage: operationStatusIcon(status),
                                isSelected: selectedStatus == status
                            )
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Operation Status")
                } footer: {
                    Text("Operation status describes where the job is in the work lifecycle.")
                }
            }
            .navigationTitle("Operation Status")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
        }
    }

    private func operationStatusIcon(_ status: JobOperationStatus) -> String {
        switch status {
        case .draft:
            return "doc"
        case .estimatePending:
            return "doc.text.magnifyingglass"
        case .unscheduled:
            return "calendar.badge.exclamationmark"
        case .scheduled:
            return "calendar.badge.checkmark"
        case .inProgress:
            return "clock.arrow.circlepath"
        case .finished:
            return "checkmark.seal"
        case .waitingForParts:
            return "shippingbox"
        case .canceled:
            return "xmark.circle"
        case .unspecified:
            return "questionmark.circle"
        }
    }

    private func operationStatusSubtitle(_ status: JobOperationStatus) -> String {
        switch status {
        case .draft:
            return "The job is still being drafted."
        case .estimatePending:
            return "The job is still being scoped or estimated."
        case .unscheduled:
            return "The estimate or job exists, but work has not been scheduled."
        case .scheduled:
            return "Work has been scheduled on one or more service stops."
        case .inProgress:
            return "Work has started or is actively being handled."
        case .finished:
            return "The work is complete and ready for billing review."
        case .waitingForParts:
            return "Work is paused until materials or parts are available."
        case .canceled:
            return "This job has been canceled."
        case .unspecified:
            return "No operation status has been recorded."
        }
    }
}

private struct JobBillingStatusSelectorSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Binding var selectedStatus: JobBillingStatus
    let onSelect: (JobBillingStatus) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(JobBillingStatus.allCases, id: \.self) { status in
                        Button {
                            onSelect(status)
                            dismiss()
                        } label: {
                            JobStatusSelectorRow(
                                title: status.rawValue,
                                subtitle: billingStatusSubtitle(status),
                                systemImage: billingStatusIcon(status),
                                isSelected: selectedStatus == status
                            )
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Billing Status")
                } footer: {
                    Text("Billing status describes where the customer-facing money workflow stands.")
                }
            }
            .navigationTitle("Billing Status")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
        }
    }

    private func billingStatusIcon(_ status: JobBillingStatus) -> String {
        switch status {
        case .draft:
            return "doc"
        case .estimate:
            return "paperplane"
        case .accepted:
            return "checkmark.circle"
        case .inProgress:
            return "clock"
        case .invoiced:
            return "doc.badge.plus"
        case .paid:
            return "dollarsign.circle"
        case .comped:
            return "giftcard"
        case .expired:
            return "xmark.circle"
        case .rejected:
            return "xmark.octagon"
        case .customerResolved:
            return "checkmark.circle"
        case .canceled:
            return "xmark.circle"
        case .unspecified:
            return "questionmark.circle"
        }
    }

    private func billingStatusSubtitle(_ status: JobBillingStatus) -> String {
        switch status {
        case .draft:
            return "Billing has not been prepared yet."
        case .estimate:
            return "An estimate has been created or sent."
        case .accepted:
            return "The customer has accepted the estimate."
        case .inProgress:
            return "Work is underway before final invoice."
        case .invoiced:
            return "The customer has been invoiced."
        case .paid:
            return "The customer has paid."
        case .comped:
            return "The company absorbed the cost; no customer invoice is expected."
        case .expired:
            return "The estimate or billing window has expired."
        case .rejected:
            return "The customer rejected this work, but it can stay visible for follow-up."
        case .customerResolved:
            return "The customer resolved this job; no invoice is expected."
        case .canceled:
            return "Billing for this job has been canceled."
        case .unspecified:
            return "No billing status has been recorded."
        }
    }
}

private struct JobStatusSelectorRow: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(isSelected ? .accent : .secondary)
                .frame(width: 32, height: 32)
                .background(.thinMaterial, in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
        .padding(.vertical, 6)
    }
}
private struct JobEditInfoReadOnlyRow: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .frame(width: 32, height: 32)
                .background(.thinMaterial, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text(value.isEmpty ? "-" : value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
        .padding(12)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct JobEditInfoMoneyRow: View {
    let title: String
    let cents: Int
    var valueIsWarning: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Spacer()

            Text(JobEditInfoMoneyFormatter.money(cents))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(valueIsWarning ? .orange : .primary)
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct JobEditNavigationRow: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .frame(width: 32, height: 32)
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
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private enum JobEditInfoMoneyFormatter {
    static func money(_ cents: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 2

        return formatter.string(from: NSNumber(value: Double(cents) / 100.0)) ?? "$0.00"
    }
}

private extension View {
    
    func basicCard() -> some View {
        self
            .padding(16)
            .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.primary.opacity(0.07), lineWidth: 1)
            )
    }
}
private struct JobManualInvoiceSummaryRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Spacer()

            Text(value.isEmpty ? "-" : value)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.trailing)
        }
    }
}

private enum JobManualInvoiceMoneyFormatter {
    static func money(_ cents: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 2

        return formatter.string(from: NSNumber(value: Double(cents) / 100.0)) ?? "$0.00"
    }
}

// MARK: Planned Service Stops
extension JobDetailView {
    var plannedServiceStopsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                sectionHeader("Planned Visits", systemImage: "calendar.badge.clock")

                Spacer()

                Text("\(VM.plannedServiceStops.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(.thinMaterial, in: Capsule())
            }

            if VM.plannedServiceStops.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "calendar.badge.plus")
                        .font(.title2)
                        .foregroundStyle(.secondary)

                    Text("No planned visits yet.")
                        .font(.subheadline.weight(.semibold))

                    Text("Add the visits you expect this job to need before scheduling real service stops.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                VStack(spacing: 8) {
                    ForEach(VM.plannedServiceStops.sorted(by: { $0.sortOrder < $1.sortOrder })) { plannedStop in
                        plannedServiceStopRow(plannedStop)
                    }
                }
            }

            Button {
                VM.isAddPlannedServiceStop = true
            } label: {
                addTaskActionLabel(
                    title: "Add Planned Visit",
                    subtitle: "Plan an expected job visit before scheduling it.",
                    systemImage: "calendar.badge.plus"
                )
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
    func plannedServiceStopRow(_ plannedStop: JobPlannedServiceStop) -> some View {
        let plannedTaskIds = Set(plannedStop.taskIds)
        let linkedTasks = VM.jobTaskList.filter { plannedTaskIds.contains($0.id) }
        let taskStopIds = Set(linkedTasks.map { $0.serviceStopId.id })
        let scheduledVisits = VM.serviceStops.filter { stop in
            guard stop.operationStatus != .skipped else { return false }
            if stop.id == plannedStop.scheduledServiceStopId || stop.plannedServiceStopId == plannedStop.id {
                return true
            }
            return (stop.plannedServiceStopId ?? "").isEmpty && taskStopIds.contains(stop.id)
        }
        let scheduledVisitIds = Set(scheduledVisits.map(\.id))
        let allTasksScheduled = !plannedTaskIds.isEmpty
            && linkedTasks.count == plannedTaskIds.count
            && linkedTasks.allSatisfy { scheduledVisitIds.contains($0.serviceStopId.id) }
        let isScheduled = allTasksScheduled || scheduledVisits.contains {
            $0.id == plannedStop.scheduledServiceStopId || $0.plannedServiceStopId == plannedStop.id
        }
        let unavailable = ["planned visits", "tasks", "service stops"]
        let canSchedule = VM.hasLoadedDetails
            && VM.detailLoadIssues.allSatisfy { !unavailable.contains($0) }
            && masterDataManager.hasCompanyPermission("242")

        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: plannedStop.serviceStopTypeImage.isEmpty ? "calendar" : plannedStop.serviceStopTypeImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 34, height: 34)
                .background(.thinMaterial, in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(plannedStop.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text("\(plannedStop.serviceStopTypeName) • \(plannedStop.estimatedMinutes) min")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let plannedLaborCostCents = plannedStop.plannedLaborCostCents,
                   plannedLaborCostCents > 0 {
                    Text("Planned labor: \(JobEditInfoMoneyFormatter.money(plannedLaborCostCents))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if !plannedStop.description.isEmpty {
                    Text(plannedStop.description)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                }

                if !plannedStop.taskIds.isEmpty {
                    Label("\(plannedStop.taskIds.count) linked task(s)", systemImage: "checklist")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if plannedStop.isCancelled {
                    Text("Cancelled").font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(scheduledVisits) { stop in
                        NavigationLink(value: Route.serviceStop(serviceStop: stop, dataService: dataService)) {
                            Label(stop.serviceDate.formatted(date: .abbreviated, time: .shortened), systemImage: "calendar.badge.checkmark")
                                .font(.caption)
                        }
                    }
                    if canSchedule && !isScheduled {
                        Button {
                            openServiceStopScheduler(plannedVisit: plannedStop)
                        } label: {
                            Label(scheduledVisits.isEmpty ? "Schedule" : "Schedule remaining tasks", systemImage: "calendar.badge.plus")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .blue))
                    }
                }
            }

            Spacer()

            Button {
                VM.plannedServiceStopToDelete = plannedStop
                VM.showDeletePlannedServiceStopConfirmation = true
            } label: {
                Image(systemName: "trash")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.red)
                    .padding(8)
                    .background(.thinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
    private func openServiceStopScheduler(
        plannedVisit: JobPlannedServiceStop? = nil,
        editing serviceStop: ServiceStop? = nil
    ) {
        let locationId = job.serviceLocationId
        guard !locationId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !locationId.contains("/") else {
            VM.alertMessage = "A service location is required to schedule this visit."
            VM.showAlert = true
            return
        }

        plannedVisitToSchedule = plannedVisit
        VM.scheduledServiceStopToEdit = serviceStop
        VM.isPresentServiceStop = true
    }

    private var billingBottomBar: some View {
        HStack(spacing: 12) {
            Button {
                view = "Actual"
            } label: {
                Label("Schedule & Work", systemImage: "chevron.left")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                showBillingActionsSheet = true
            } label: {
                Label("Actions", systemImage: "ellipsis.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                view = "Plans"
            } label: {
                Label("Overview", systemImage: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(.regularMaterial)
        .sheet(isPresented: $showBillingActionsSheet) {
            billingActionsSheet
                .presentationDetents([.medium, .large])
        }
    }
    private var billingActionsSheet: some View {
        NavigationStack {
            ZStack {
                Color.listColor.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text("Job Actions")
                                        .font(.title3.weight(.semibold))

                                    Text("\(job.internalId) • \(job.customerName)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                Image(systemName: "ellipsis.circle")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 36, height: 36)
                                    .background(.thinMaterial, in: Circle())
                            }

                            Text("Use these actions to manage billing, templates, duplication, and job cleanup.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .basicCard()

                        VStack(alignment: .leading, spacing: 12) {
                            Label("Billing", systemImage: "doc.text")
                                .font(.headline.weight(.semibold))

                            if usesJobEstimatePricing {
                                jobBillingActionRow(
                                    title: "Review Job Pricing",
                                    subtitle: "Review estimates, customer approvals, and invoices.",
                                    systemImage: "doc.text"
                                ) {
                                    showBillingActionsSheet = false
                                    view = "Billing"
                                }
                            } else {
                                jobBillingActionRow(
                                    title: "Send Estimate",
                                    subtitle: "Send or resend the customer estimate.",
                                    systemImage: "paperplane"
                                ) {
                                    showBillingActionsSheet = false

                                    Task {
                                        do {
                                            if let company = masterDataManager.currentCompany {
                                                try await VM.sendEstiamteToCustomer(
                                                    companyId: company.id,
                                                    job: job
                                                )

                                                VM.alertMessage = "Estimate Sent To Customer"
                                                VM.showAlert = true
                                            }
                                        } catch {
                                            print("[][billing actions send estimate] Error \(error)")
                                            VM.alertMessage = "Could not send estimate."
                                            VM.showAlert = true
                                        }
                                    }
                                }

                                jobBillingActionRow(
                                    title: "Mark Estimate Accepted",
                                    subtitle: "Record manual acceptance details.",
                                    systemImage: "checkmark.circle"
                                ) {
                                    showBillingActionsSheet = false
                                    VM.isPresentingMarkEstiamteAsAccepted = true
                                }

                                if VM.billingStatus == .invoiced {
                                    jobBillingActionRow(
                                        title: "Mark Not Invoiced",
                                        subtitle: "Undo manual invoiced status.",
                                        systemImage: "arrow.uturn.backward.circle"
                                    ) {
                                        showBillingActionsSheet = false

                                        Task {
                                            do {
                                                if let company = masterDataManager.currentCompany {
                                                    try await VM.markJobAsNotInvoiced(
                                                        companyId: company.id,
                                                        job: job
                                                    )
                                                }
                                            } catch {
                                                print("[][billing actions mark not invoiced] Error \(error)")
                                                VM.alertMessage = "Could not mark job as not invoiced."
                                                VM.showAlert = true
                                            }
                                        }
                                    }
                                } else {
                                    jobBillingActionRow(
                                        title: "Mark Invoiced",
                                        subtitle: "Record manual invoice reference and notes.",
                                        systemImage: "doc.badge.plus"
                                    ) {
                                        showBillingActionsSheet = false
                                        VM.isPresentingMarkJobAsInvoiced = true
                                    }
                                }
                            }
                        }
                        .basicCard()

                        VStack(alignment: .leading, spacing: 12) {
                            Label("Reuse", systemImage: "square.stack.3d.up")
                                .font(.headline.weight(.semibold))

                            jobBillingActionRow(
                                title: "Save As Template",
                                subtitle: "Save this job plan for future jobs.",
                                systemImage: "doc.badge.plus"
                            ) {
                                showBillingActionsSheet = false
                                showSaveJobAsTemplateSheet = true
                            }

                            jobBillingActionRow(
                                title: "Duplicate Job",
                                subtitle: "Create a new draft copy from this job.",
                                systemImage: "doc.on.doc"
                            ) {
                                showBillingActionsSheet = false
                                showDuplicateJobSheet = true
                            }
                        }
                        .basicCard()

                        VStack(alignment: .leading, spacing: 12) {
                            Label("Manage", systemImage: "gearshape")
                                .font(.headline.weight(.semibold))

                            jobBillingActionRow(
                                title: "Edit Job Info",
                                subtitle: "Change admin, status, price, labor snapshot, or description.",
                                systemImage: "square.and.pencil"
                            ) {
                                showBillingActionsSheet = false
                                beginEditingJobInfo()
                            }

                            jobBillingActionRow(
                                title: VM.operationStatus == .finished ? "Mark Unfinished" : "Mark Finished",
                                subtitle: VM.operationStatus == .finished ? "Move this job back out of finished status." : "Mark this job's work as finished.",
                                systemImage: VM.operationStatus == .finished ? "xmark.circle" : "checkmark.seal"
                            ) {
                                showBillingActionsSheet = false

                                Task {
                                    do {
                                        if let company = masterDataManager.currentCompany {
                                            if VM.operationStatus == .finished {
                                                try await VM.markJobAsUnFinished(
                                                    companyId: company.id,
                                                    job: job
                                                )
                                            } else {
                                                showJobCloseout = true
                                            }
                                        }
                                    } catch {
                                        print("[][billing actions toggle finished] Error \(error)")
                                        VM.alertMessage = "Could not update job status."
                                        VM.showAlert = true
                                    }
                                }
                            }

                            jobBillingDeleteActionRow(disabled: jobDeleteLocked) {
                                pendingDeleteConfirmation = true
                                showBillingActionsSheet = false
                            }
                        }
                        .basicCard()

                        Color.clear.frame(height: 28)
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                }
            }
            .navigationTitle("Actions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        showBillingActionsSheet = false
                    }
                }
            }
        }
    }
    private func jobBillingActionRow(
        title: String,
        subtitle: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 34, height: 34)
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
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func jobBillingDeleteActionRow(
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "trash")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.red)
                    .frame(width: 34, height: 34)
                    .background(.thinMaterial, in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text("Delete Job")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.red)

                    Text(disabled ? "Finished jobs cannot be deleted." : "Delete this job and related planned work.")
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
            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.55 : 1)
    }
}
