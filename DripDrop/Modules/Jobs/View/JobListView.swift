import SwiftUI

struct JobListView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @EnvironmentObject private var dataService: ProductionDataService
    @StateObject private var listVM: JobListViewModel
    private let initialMode: JobListMode
    @State private var showFilters = false
    @State private var showSearch = false
    @State private var showCreateJobOptions = false
    @State private var showCreateBlankJob = false
    @State private var showCreateFromTemplate = false

    init(dataService: any ProductionDataServiceProtocol, initialMode: JobListMode = .operations, assignedToMe: Bool = false) {
        self.initialMode = initialMode
        _listVM = StateObject(wrappedValue: JobListViewModel(mode: initialMode, assignedToMe: assignedToMe))
    }

    private var regionalAccessEnabled: Bool {
        // The web's customer-area filtering flag is also feature_flag_014.
        masterDataManager.featureFlagsLoaded && masterDataManager.isFeatureEnabled(.iosReimaginedMain)
    }

    private var displayedJobs: [Job] { listVM.displayedJobs(regionalAccessEnabled: regionalAccessEnabled) }

    private var canViewJobs: Bool { masterDataManager.hasCompanyPermission("20") }
    private var canViewFinishedJobs: Bool { masterDataManager.hasCompanyPermission("410") }
    private var finishedOnly: Bool { initialMode == .billing && !canViewJobs }

    private var requiredData: [String] {
        listVM.requiredSources(regionalAccessEnabled: regionalAccessEnabled)
    }

    private var loadError: String? {
        requiredData.compactMap { listVM.errors[$0] }.first
    }

    var body: some View {
        VStack(spacing: 0) {
            listHeader
            if masterDataManager.currentCompany == nil {
                ContentUnavailableView("Select a company", systemImage: "building.2")
            } else if let error = loadError {
                ContentUnavailableView {
                    Label("Jobs unavailable", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error)
                } actions: {
                    Button("Try again", action: reloadJobs)
                }
            } else if !masterDataManager.featureFlagsLoaded || !requiredData.allSatisfy({ listVM.loaded.contains($0) }) {
                ProgressView("Loading jobs…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        if displayedJobs.isEmpty {
                            ContentUnavailableView("No matching jobs", systemImage: "briefcase", description: Text("Try changing your filters or search."))
                        }
                        ForEach(displayedJobs) { job in
                            if finishedOnly {
                                JobCardView(job: job)
                            } else if UIDevice.isIPhone {
                                NavigationLink(value: Route.job(job: job, dataService: dataService)) {
                                    JobCardView(job: job)
                                }
                                .buttonStyle(.plain)
                            } else {
                                Button { masterDataManager.selectedJob = job } label: {
                                    JobCardView(job: job)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(14)
                }
                .refreshable { reloadJobs() }
            }
        }
        .background(Color.listColor.ignoresSafeArea())
        .navigationTitle(initialMode == .billing ? "Billable Jobs" : "Job List")
        .navigationBarTitleDisplayMode(.inline)
        .listActionDock {
            Button { showFilters = true } label: {
                ListActionIcon(.filter, isSelected: showFilters || hasCustomJobFilters, title: "Filter & Sort Jobs")
            }
            NavigationLink(value: Route.jobTemplates(dataService: dataService)) {
                ListActionIcon(.templates, title: "Job Templates")
            }
            if masterDataManager.role?.canCreateAnyJob == true {
                Button { showCreateJobOptions = true } label: {
                    ListActionIcon(.add, title: "Create Job")
                }
            }
            Button { showSearch.toggle() } label: {
                ListActionIcon(.search, isSelected: showSearch || !listVM.filters.search.isEmpty, title: "Search Jobs")
            }
        }
        .sheet(isPresented: $showFilters) { jobFilterSheet }
        .sheet(isPresented: $showCreateJobOptions) {
            createJobOptionsSheet.presentationDetents([.medium])
        }
        .sheet(isPresented: $showCreateBlankJob, onDismiss: reloadJobs) {
            AddNewJobView(dataService: dataService, customerId: nil,
                          isTechnicianCreateFlow: masterDataManager.role?.permissionIdList.contains("22") != true,
                          canScheduleServiceStopsForOthers: masterDataManager.role?.canCreateCustomJobsForOthers == true)
        }
        .sheet(isPresented: $showCreateFromTemplate, onDismiss: reloadJobs) {
            if let company = masterDataManager.currentCompany {
                JobTemplatePickerCreateJobSheet(companyId: company.id, dataService: dataService,
                    technicianCanAddOnly: masterDataManager.role?.permissionIdList.contains("22") != true,
                    isTechnicianCreateFlow: masterDataManager.role?.permissionIdList.contains("22") != true,
                    canScheduleServiceStopsForOthers: masterDataManager.role?.canCreateTemplateJobsForOthers == true)
                    .presentationDetents([.large])
            }
        }
        .task(id: "\(masterDataManager.currentCompany?.id ?? "")|\(masterDataManager.user?.id ?? "")") {
            if !masterDataManager.featureFlagsLoaded { await masterDataManager.loadFeatureFlags() }
            guard !Task.isCancelled else { return }
            reloadJobs()
        }
        .onDisappear { listVM.stop() }
        .onChange(of: canViewJobs) { _ in reloadJobs() }
        .onChange(of: canViewFinishedJobs) { allowed in
            if !allowed && listVM.filters.mode == .billing {
                listVM.filters.selectMode(.operations)
            }
        }
        .onChange(of: listVM.selectedRegionTag) { _ in listVM.saveRegionTag() }
        .onChange(of: masterDataManager.selectedID) { id in
            guard !finishedOnly, let id, let companyId = masterDataManager.currentCompany?.id else { return }
            Task {
                if let job = try? await dataService.getWorkOrderById(companyId: companyId, workOrderId: id) {
                    masterDataManager.selectedJob = job
                }
            }
        }
    }

    private var listHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showSearch {
                ListActionSearchField(prompt: "Search jobs", text: $listVM.filters.search)
            }

            Text("\(displayedJobs.count) jobs • \(adminScope)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(.regularMaterial)
    }

    private var assignedToMe: Bool {
        listVM.filters.adminFilterActive && !listVM.currentAdminIds.isEmpty && listVM.filters.adminIds == listVM.currentAdminIds
    }

    private var adminScope: String {
        if listVM.assignedToMe { return "Assigned to me" }
        if !listVM.filters.adminFilterActive { return "Company wide" }
        if assignedToMe { return "Assigned to me" }
        if listVM.filters.adminIds.isEmpty { return "No admins selected" }
        return "\(listVM.filters.adminIds.count) admins selected"
    }

    private var jobFilterSheet: some View {
        DripDropFilterSheet(title: "Job Filters", isPresented: $showFilters, isResetDisabled: !hasCustomJobFilters, onReset: resetFilters) {
            DripDropFilterSummaryCard(
                title: "\(displayedJobs.count) jobs showing",
                subtitle: "\(listVM.filters.mode.rawValue) • \(adminScope)",
                systemImage: "briefcase.fill",
                tint: .orange
            )
            presetSection
            sortSection
            prioritySection
            operationSection
            billingSection
            if !listVM.assignedToMe { adminSection }
            if regionalAccessEnabled { regionSection }
        }
    }

    private var hasCustomJobFilters: Bool {
        let filters = listVM.filters
        return filters.mode != initialMode || !filters.usesDefaultStatusesAndPriorities || filters.adminFilterActive || !filters.search.isEmpty
            || filters.sortField != .dateCreated || filters.ascending || !listVM.selectedRegionTag.isEmpty
    }

    private var presetSection: some View {
        DripDropFilterSection(title: "Preset", systemImage: "line.3.horizontal.decrease.circle", tint: .orange) {
            DripDropFilterMenuRow(title: "Job View", selectionTitle: listVM.filters.mode.rawValue, systemImage: "briefcase", tint: .orange) {
                ForEach(JobListMode.allCases.filter { mode in
                    mode == .billing ? canViewFinishedJobs : !finishedOnly
                }) { mode in
                    Button {
                        listVM.filters.selectMode(mode)
                    } label: {
                        Label(mode.rawValue, systemImage: listVM.filters.mode == mode ? "checkmark" : "circle")
                    }
                }
            }
        }
    }

    private var sortSection: some View {
        DripDropFilterSection(title: "Sort", systemImage: "arrow.up.arrow.down", tint: .poolBlue) {
            DripDropFilterMenuRow(title: "Sort by", selectionTitle: listVM.filters.sortField.rawValue, systemImage: "arrow.up.arrow.down") {
                Picker("Sort by", selection: $listVM.filters.sortField) {
                    ForEach(JobListSortField.allCases) { field in Text(field.rawValue).tag(field) }
                }
                .pickerStyle(.inline)
            }
            .onChange(of: listVM.filters.sortField) { field in listVM.filters.ascending = field.defaultsAscending }

            DripDropFilterRow(title: "Ascending", systemImage: "arrow.up") {
                Toggle("Ascending", isOn: $listVM.filters.ascending)
                    .labelsHidden()
            }
        }
    }

    private var prioritySection: some View {
        DripDropFilterSection(title: "Priority", systemImage: "exclamationmark.circle", tint: .orange) {
            let priorities = JobIssuePriorityLevel.allCases.map(\.rawValue)
            let title = selectionTitle(listVM.filters.priorities, options: priorities, all: "All priorities", empty: "None selected")
            DripDropFilterMenuRow(title: "Priority", selectionTitle: title, systemImage: "flag", tint: .orange) {
                selectionOptions(priorities, selection: $listVM.filters.priorities, all: "All priorities", clear: "Clear priorities") { value in
                    JobIssuePriorityLevel.normalized(value).label
                }
            }
        }
    }

    private var operationSection: some View {
        DripDropFilterSection(title: "Operation Status", systemImage: "checklist", tint: .orange) {
            let options = JobOperationStatus.allCases
            let title = selectionTitle(listVM.filters.operationStatuses, options: options, all: "All statuses", empty: "Any status")
            DripDropFilterMenuRow(title: "Status", selectionTitle: title, systemImage: "checklist", tint: .orange) {
                selectionOptions(options, selection: $listVM.filters.operationStatuses, all: "All statuses", clear: "Clear (any status)", label: \.rawValue)
            }
        }
    }

    private var billingSection: some View {
        DripDropFilterSection(title: "Billing Status", systemImage: "creditcard", tint: .poolGreen) {
            let options = JobBillingStatus.allCases
            let title = selectionTitle(listVM.filters.billingStatuses, options: options, all: "All statuses", empty: "Any status")
            DripDropFilterMenuRow(title: "Status", selectionTitle: title, systemImage: "creditcard", tint: .poolGreen) {
                selectionOptions(options, selection: $listVM.filters.billingStatuses, all: "All statuses", clear: "Clear (any status)", label: \.rawValue)
            }
        }
    }

    private var adminSection: some View {
        DripDropFilterSection(title: "Admins", systemImage: "person.2", tint: .poolGreen) {
            DripDropFilterMenuRow(title: "Admins", selectionTitle: adminScope, systemImage: "person.2", tint: .poolGreen) {
                Button {
                    listVM.filters.adminFilterActive = true
                    listVM.filters.adminIds = listVM.currentAdminIds
                } label: {
                    Label("Assigned to me", systemImage: assignedToMe ? "checkmark" : "person.crop.circle")
                }

                Button {
                    listVM.filters.adminFilterActive = false
                    listVM.filters.adminIds = []
                } label: {
                    Label("All admins", systemImage: listVM.filters.adminFilterActive ? "circle" : "checkmark")
                }

                ForEach(listVM.admins) { admin in
                    let selected = !listVM.filters.adminFilterActive || listVM.filters.adminIds.contains(admin.id)
                    Button {
                        let allIds = Set(listVM.admins.map(\.id))
                        var ids = listVM.filters.adminFilterActive ? listVM.filters.adminIds : allIds
                        if selected { ids.remove(admin.id) } else { ids.insert(admin.id) }
                        listVM.filters.adminIds = ids
                        listVM.filters.adminFilterActive = ids != allIds
                    } label: {
                        Label(admin.name, systemImage: selected ? "checkmark" : "circle")
                    }
                }

                Button(role: .destructive) {
                    listVM.filters.adminFilterActive = true
                    listVM.filters.adminIds = []
                } label: {
                    Label("Clear admins", systemImage: "xmark")
                }
            }
            if let error = listVM.errors["admins"] {
                Text(error).foregroundStyle(.secondary)
                Button("Try again", action: reloadJobs)
            } else if !listVM.loaded.contains("admins") {
                ProgressView("Loading admins…")
            }
        }
    }

    private var regionSection: some View {
        DripDropFilterSection(title: "Customer Area", systemImage: "tag", tint: .poolBlue) {
            let area = listVM.selectedRegionTag
            DripDropFilterMenuRow(title: "Area", selectionTitle: area.isEmpty ? "All allowed areas" : area, systemImage: "tag") {
                Picker("Area", selection: $listVM.selectedRegionTag) {
                    Text("All allowed areas").tag("")
                    ForEach(listVM.availableRegionTags, id: \.self) { tag in Text(tag).tag(tag) }
                    if !area.isEmpty && !listVM.availableRegionTags.contains(area) {
                        Text(area).tag(area)
                    }
                }
                .pickerStyle(.inline)
            }
        }
    }

    private func selectionTitle<Value: Hashable>(_ selection: Set<Value>, options: [Value], all: String, empty: String) -> String {
        if selection.isEmpty { return empty }
        if selection == Set(options) { return all }
        return "\(selection.count) selected"
    }

    @ViewBuilder
    private func selectionOptions<Value: Hashable>(
        _ options: [Value], selection: Binding<Set<Value>>, all: String, clear: String, label: @escaping (Value) -> String
    ) -> some View {
        let allValues = Set(options)
        Button {
            selection.wrappedValue = allValues
        } label: {
            Label(all, systemImage: selection.wrappedValue == allValues ? "checkmark" : "circle")
        }

        ForEach(options, id: \.self) { option in
            Button {
                if selection.wrappedValue.contains(option) {
                    selection.wrappedValue.remove(option)
                } else {
                    selection.wrappedValue.insert(option)
                }
            } label: {
                Label(label(option), systemImage: selection.wrappedValue.contains(option) ? "checkmark" : "circle")
            }
        }

        Button(role: .destructive) {
            selection.wrappedValue = []
        } label: {
            Label(clear, systemImage: selection.wrappedValue.isEmpty ? "checkmark" : "xmark")
        }
    }

    private func resetFilters() {
        listVM.filters = JobListFilters()
        listVM.filters.selectMode(initialMode)
        listVM.selectedRegionTag = ""
    }

    private func reloadJobs() {
        listVM.start(
            companyId: masterDataManager.currentCompany?.id ?? "",
            userId: masterDataManager.user?.id ?? "",
            finishedOnly: finishedOnly,
            readCustomerTags: masterDataManager.hasCompanyPermission("10"),
            readCompanyUsers: masterDataManager.hasCompanyPermission("260")
        )
    }

    // MARK: createJobOptionsSheet
    var createJobOptionsSheet: some View {
        NavigationStack {
            ZStack {
                Color.listColor.ignoresSafeArea()

                VStack(spacing: 14) {
                    WorkspaceCreateHeader(title: "Create Job", systemImage: "briefcase")

                    if masterDataManager.role?.canCreateBlankJob == true {
                        Button {
                            showCreateJobOptions = false

                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                showCreateBlankJob = true
                            }
                        } label: {
                            jobCreateOptionRow(
                                title: "Custom Job",
                                subtitle: "Build a job manually from scratch.",
                                systemImage: "doc.badge.plus"
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    if masterDataManager.role?.canCreateJobFromTemplate == true {
                        Button {
                            showCreateJobOptions = false

                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                showCreateFromTemplate = true
                            }
                        } label: {
                            jobCreateOptionRow(
                                title: "From Template",
                                subtitle: "Create a job using planned stops, tasks, materials, and pricing.",
                                systemImage: "square.stack.3d.up"
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()
                }
                .padding(14)
            }
            .navigationTitle("New Job")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        showCreateJobOptions = false
                    }
                }
            }
        }
    }
        // MARK: jobCreateOptionRow

    func jobCreateOptionRow(
        title: String,
        subtitle: String,
        systemImage: String
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 36, height: 36)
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
        .padding(14)
        .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }

}
