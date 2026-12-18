//
//  NewSingleRecurringServiceStop.swift
//  DripDrop
//
//  Created by Michael Espineli on 12/7/24.
//

import SwiftUI
@MainActor
final class NewSingleRecurringServiceStopViewModel:ObservableObject{
    let dataService:any ProductionDataServiceProtocol
    init(dataService:any ProductionDataServiceProtocol){
        self.dataService = dataService
    }
    @Published var showAlert: Bool = false
    @Published private(set) var alertMessage: String = ""

    @Published private(set) var RSSList: [RecurringServiceStop] = []
    @Published private(set) var locations: [ServiceLocation] = []
    @Published var companyUsers: [CompanyUser] = []

    @Published var showSnapshot: Bool = false
    @Published var startOn: Date = Date()
    @Published var frequency: LaborContractFrequency = .weekly
    @Published var selectedDay: DaysOfWeek = .monday
    @Published var selectedUser: CompanyUser = CompanyUser(
        id: "2",
        userId: "2",
        userName: "2",
        roleId: "2",
        roleName: "2",
        dateCreated: Date(),
        status: .active,
        workerType: .employee
    )
    @Published var selectedLocation : ServiceLocation = ServiceLocation(
        id: "",
        nickName: "",
        address: Address(
            streetAddress: "",
            city: "",
            state: "",
            zip: "",
            latitude: 0,
            longitude: 0
        ),
        gateCode: "",
        mainContact: Contact(id: "", name: "", phoneNumber: "", email: "", notes: ""),
        bodiesOfWaterId: [],
        rateType: "",
        laborType: "",
        chemicalCost: "",
        laborCost: "",
        rate: "",
        customerId: "",
        customerName: "",
        isActive: true
    )
    
    @Published var showCompanyUserSelector: Bool = false
    @Published var showServiceLocationPicker: Bool = false
    @Published var showCustomTask = false
    @Published var showTaskGroup = false
    @Published var customTasks: [JobTaskGroupItem] = []
    @Published private(set) var taskBodiesOfWater: [BodyOfWater] = []
    private var taskBodyLocationId = ""

    func loadTaskBodiesOfWater(companyId: String, locationId: String) async {
        taskBodyLocationId = ""
        taskBodiesOfWater = []
        guard !locationId.isEmpty else { return }
        do {
            let bodies = try await dataService.getAllBodiesOfWaterByServiceLocationId(
                companyId: companyId, serviceLocationId: locationId
            )
            guard !Task.isCancelled, selectedLocation.id == locationId else { return }
            taskBodiesOfWater = bodies
            taskBodyLocationId = locationId
        } catch {
            guard !Task.isCancelled else { return }
            alertMessage = error.userFacingMessage
            showAlert = true
        }
    }
    @Published var groupTasks: [JobTaskGroupItem] = []
    @Published var taskGroup: JobTaskGroup?
    @Published private(set) var isSubmitting = false
    private let recurringStopId = "comp_rss_" + UUID().uuidString

    func onLoad(companyId:String,customerId:String) {
        Task{
            do {
                self.companyUsers = try await dataService.getAllCompanyUsersByStatus(companyId: companyId, status: "Active")
                if !companyUsers.isEmpty  {
                    self.selectedUser = companyUsers.first!
                }
                self.locations = try await dataService.getAllCustomerServiceLocationsId(companyId: companyId, customerId: customerId)
                if !locations.isEmpty  {
                    self.selectedLocation = locations.first!
                }
            } catch {
                print(error)
            }
        }
    }
    func onChange(companyId:String) {
        Task{
            if selectedUser.id != "" {
                do {
                    self.RSSList = try await dataService.getRecurringServiceStopsByDayAndTech(companyId: companyId, techId: selectedUser.userId, day: selectedDay)
                } catch {
                    print(error)
                }
            }
        }
    }
    func submit(
        companyId: String,
        customerId: String,
        serviceStopTypeFields: ServiceStopTypeFields
    ) async -> Bool {
        guard !isSubmitting else { return false }
        guard !selectedUser.userId.isEmpty, selectedUser.userId != "2", !selectedLocation.id.isEmpty else {
            alertMessage = "Select a technician and service location."
            showAlert = true
            return false
        }

        let scopedTaskIds = Set(customTasks.compactMap(\.bodyOfWaterId).filter { !$0.isEmpty })
        if !scopedTaskIds.isEmpty &&
            (taskBodyLocationId != selectedLocation.id || !scopedTaskIds.isSubset(of: Set(taskBodiesOfWater.map(\.id)))) {
            alertMessage = "Remove or recreate tasks assigned to bodies of water at the previous location."
            showAlert = true
            return false
        }

        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let customer = try await dataService.getCustomerById(companyId: companyId, customerId: customerId)
            let name = customer.displayAsCompany ? customer.company ?? "Company Name" : "\(customer.firstName) \(customer.lastName)"
            let usesChecklist = taskGroup != nil || !customTasks.isEmpty
            let internalId: String
            if usesChecklist {
                internalId = ""
            } else {
                let count = try await dataService.getRecurringServiceStopCount(companyId: companyId)
                internalId = "RSS" + String(count)
            }
            let rss = RecurringServiceStop(
                id: recurringStopId,
                internalId: internalId,
                type: serviceStopTypeFields.type,
                typeId: serviceStopTypeFields.typeId,
                typeImage: serviceStopTypeFields.typeImage,
                customerName: name,
                customerId: customer.id,
                address: selectedLocation.address,
                tech: selectedUser.userName,
                techId: selectedUser.userId,
                dateCreated: Date(),
                startDate: startOn,
                endDate: nil,
                noEndDate: true,
                frequency: frequency,
                day: selectedDay,
                description: "",
                lastCreated: Date(),
                serviceLocationId: selectedLocation.id,
                estimatedTime: selectedLocation.estimatedTime ?? 15,
                otherCompany: false
            )
            let id = try await dataService.addNewRecurringServiceStop(
                companyId: companyId, recurringServiceStop: rss,
                taskGroupId: taskGroup?.id, customTasks: customTasks
            )
            try await ensurePlannedRouteContainsRecurringServiceStop(
                companyId: companyId, recurringServiceStop: rss, recurringServiceStopId: id ?? rss.id
            )
            return true
        } catch {
            alertMessage = error.userFacingMessage
            showAlert = true
            return false
        }
    }

    private func ensurePlannedRouteContainsRecurringServiceStop(
        companyId: String,
        recurringServiceStop: RecurringServiceStop,
        recurringServiceStopId: String
    ) async throws {
        var existingRoute = try await dataService.getSingleRouteFromTechIdAndDay(
            companyId: companyId,
            techId: recurringServiceStop.techId,
            day: recurringServiceStop.day
        )
        let alreadyRouted = existingRoute?.order.contains(where: { $0.recurringServiceStopId == recurringServiceStopId }) ?? false
        
        if alreadyRouted {
            return
        }
        
        let nextOrder = (existingRoute?.order.map(\.order).max() ?? 0) + 1
        let routeOrder = recurringRouteOrder(
            id: UUID().uuidString,
            order: nextOrder,
            recurringServiceStopId: recurringServiceStopId,
            customerId: recurringServiceStop.customerId,
            customerName: recurringServiceStop.customerName,
            locationId: recurringServiceStop.serviceLocationId
        )
        
        if var route = existingRoute {
            route.order.append(routeOrder)
            existingRoute = route
        } else {
            existingRoute = RecurringRoute(
                id: "com_rr_" + UUID().uuidString,
                tech: recurringServiceStop.tech,
                techId: recurringServiceStop.techId,
                day: recurringServiceStop.day,
                order: [routeOrder],
                description: recurringServiceStop.description
            )
        }
        
        if let route = existingRoute {
            try await dataService.uploadRoute(companyId: companyId, recurringRoute: route)
        }
    }
}
struct NewSingleRecurringServiceStop: View {
    @EnvironmentObject var dataService : ProductionDataService
    @EnvironmentObject var masterDataManager : MasterDataManager
    @StateObject var VM : NewSingleRecurringServiceStopViewModel
    @State var customerId:String
    @Environment(\.dismiss) var dismiss
    
    let serviceStopTypeUseCase: ServiceStopTypeUseCase
    
    @State private var selectedCompanyServiceStopType: CompanyServiceStopType?
    init(
        dataService: any ProductionDataServiceProtocol,
        customerId:String = "",
        serviceStopTypeUseCase: ServiceStopTypeUseCase = .recurringRoute
    ) {
        _customerId = State(wrappedValue: customerId)
        _VM = StateObject(wrappedValue: NewSingleRecurringServiceStopViewModel(dataService: dataService))
        self.serviceStopTypeUseCase = serviceStopTypeUseCase
    }
    var body: some View {
        
        ZStack{
            Color.listColor.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    WorkspaceCreateHeader(title: "New Recurring Service Stop", systemImage: "calendar.badge.plus")
                    detailsCard
                    serviceStopTypeCard
                    checklistCard
                    snapshot
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
        .disabled(VM.isSubmitting)
        .interactiveDismissDisabled(VM.isSubmitting)
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: { dismiss() }) {
                submitButton
            }
        }
        .task{
            if let currentCompany = masterDataManager.currentCompany {
                VM.onLoad(companyId: currentCompany.id,customerId: customerId)
            }
        }
        .task(id: VM.selectedLocation.id) {
            if let company = masterDataManager.currentCompany {
                await VM.loadTaskBodiesOfWater(companyId: company.id, locationId: VM.selectedLocation.id)
            }
        }
        .onChange(of: VM.selectedDay, perform: { datum in
            if let currentCompany = masterDataManager.currentCompany {
                VM.onChange(companyId: currentCompany.id)
            }
        })
        .onChange(of: VM.selectedUser, perform: { datum in
            if let currentCompany = masterDataManager.currentCompany {
                VM.onChange(companyId: currentCompany.id)
            }
        })
        
        .alert(VM.alertMessage, isPresented: $VM.showAlert) {
            Button("OK", role: .cancel) { }
        }
        
        .sheet(isPresented: $VM.showCustomTask) {
            AddRecurringServiceStopTask(
                dataService: dataService,
                tasks: $VM.customTasks,
                subtitle: "Add a custom task to the recurring checklist.",
                bodiesOfWater: VM.taskBodiesOfWater
            )
        }
        .sheet(isPresented: $VM.showTaskGroup) {
            TaskGroupPickerView(dataService: dataService, tasks: $VM.groupTasks) { group in
                VM.taskGroup = group
            }
        }
        .sheet(isPresented: $VM.showCompanyUserSelector) {
            CompanyUserPicker(
                dataService: dataService,
                companyUser: $VM.selectedUser
            )
        }
        
        .sheet(isPresented: $VM.showServiceLocationPicker) {
            ServiceLocationPicker(
                dataService: dataService,
                customerId: customerId,
                location: $VM.selectedLocation
            )
        }
    }
}

#Preview {
    NewSingleRecurringServiceStop(dataService: MockDataService(),customerId: "")
}
extension NewSingleRecurringServiceStop {
    private var submitButton: some View {
        Button {
            if let currentCompany = masterDataManager.currentCompany {
                let typeFields = ServiceStopTypeResolver.serviceStopTypeFields(
                    selectedType: selectedCompanyServiceStopType,
                    useCase: serviceStopTypeUseCase
                )
                Task {
                    if await VM.submit(
                        companyId: currentCompany.id,
                        customerId: customerId,
                        serviceStopTypeFields: typeFields
                    ) {
                        dismiss()
                    }
                }
            }
        } label: {
            Label(VM.isSubmitting ? "Saving…" : "Add Recurring Stop", systemImage: "checkmark")
        }
        .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
        .disabled(VM.isSubmitting)
    }

    private var checklistCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Recurring Tasks", systemImage: "checklist")
            Button {
                VM.showTaskGroup = true
            } label: {
                Label(VM.taskGroup?.name ?? "Choose Task Group", systemImage: "square.stack.3d.up")
            }
            if VM.taskGroup != nil {
                Button("Use Company Default Tasks") {
                    VM.taskGroup = nil
                    VM.groupTasks = []
                }
                ForEach(VM.groupTasks) { task in
                    Text(task.name).font(.subheadline)
                }
            } else {
                Text("Company default tasks are selected.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            ForEach(VM.customTasks) { task in
                HStack {
                    VStack(alignment: .leading) {
                        Text(task.name).font(.subheadline)
                        Text(taskWaterScopeLabel(task.bodyOfWaterId ?? "", bodiesOfWater: VM.taskBodiesOfWater))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(role: .destructive) {
                        VM.customTasks.removeAll { $0.id == task.id }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .accessibilityLabel("Remove \(task.name)")
                }
            }
            Button {
                VM.showCustomTask = true
            } label: {
                Label("Add Custom Task", systemImage: "plus")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 8))
    }

    var snapshot : some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack{
                sectionHeader("Route Snapshot", systemImage: "list.bullet.rectangle")
                Spacer()
                Button(action: {
                    VM.showSnapshot.toggle()
                }, label: {
                    Text(VM.showSnapshot ? "Collapse" : "Expand")
                        .modifier(ListButtonModifier())
                })
            }

            if VM.showSnapshot {
                if VM.RSSList.isEmpty {
                    Text("No recurring stops on this route yet.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    LazyVStack(spacing: 8) {
                        ForEach(VM.RSSList){ rss in
                            snapshotRow(rss)
                        }
                    }
                }
            } else {
                Text("\(VM.RSSList.count) stop(s) for \(VM.selectedUser.userName) on \(VM.selectedDay.rawValue)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .modifier(WorkspacePanelSurface())
    }
}

extension NewSingleRecurringServiceStop {
    var detailsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Details", systemImage: "calendar.badge.plus")

            pickerButtonRow(
                title: "Technician",
                value: VM.selectedUser.id == "" ? "Select Technician" : "\(VM.selectedUser.userName) \(VM.selectedUser.roleName)",
                systemImage: "person.crop.circle",
                isSelected: VM.selectedUser.id != ""
            ) {
                VM.showCompanyUserSelector.toggle()
            }
            
            pickerButtonRow(
                title: "Location",
                value: VM.selectedLocation.id == "" ? "Select Location" : "\(VM.selectedLocation.nickName) - \(VM.selectedLocation.address.streetAddress)",
                systemImage: "route",
                isSelected: VM.selectedLocation.id != ""
            ) {
                VM.showServiceLocationPicker.toggle()
            }
            
            HStack(spacing: 12) {
                Image(systemName: "calendar")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(.thinMaterial, in: Circle())

                
                Picker("Pick Day", selection: $VM.selectedDay) {
                    ForEach(DaysOfWeek.allCases, id: \.self){ day in
                        Text(day.rawValue).tag(day)
                    }
                }
                .font(.subheadline.weight(.semibold))
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            
            HStack(spacing: 12) {
                Image(systemName: "calendar")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(.thinMaterial, in: Circle())

                
                Picker("Pick Frequency", selection: $VM.frequency) {
                    ForEach(LaborContractFrequency.allCases, id: \.self){ day in
                        Text(day.rawValue).tag(day)
                    }
                }
                .font(.subheadline.weight(.semibold))
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            HStack(spacing: 12) {
                Image(systemName: "calendar")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(.thinMaterial, in: Circle())

                DatePicker(
                    "Start Date",
                    selection: $VM.startOn,
                    in: Date()...,
                    displayedComponents: .date
                )
                .font(.subheadline.weight(.semibold))
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            
        }
        .modifier(WorkspacePanelSurface())
    }

    var serviceStopTypeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Pay Type", systemImage: "mappin.and.ellipse")

            if let currentCompany = masterDataManager.currentCompany {
                
                    CompanyServiceStopTypePickerView(
                        companyId: currentCompany.id,
                        dataService: VM.dataService,
                        selectedType: $selectedCompanyServiceStopType,
                        useCase: serviceStopTypeUseCase,
                        title: "Pay Type",
                        subtitle: "Payroll uses this pay type when this stop is finished."
                    )
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Missing company", systemImage: "exclamationmark.triangle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.orange)

                    Text("Company ID is required to load pay types. This stop will use a fallback pay type if scheduled.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .modifier(WorkspacePanelSurface())
    }
    
}
extension NewSingleRecurringServiceStop {
    
    func sectionHeader(_ title: String, systemImage: String) -> some View {
        WorkspaceSectionHeading(title: title, systemImage: systemImage)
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
    
    func detailDisplayRow(title: String, value: String, systemImage: String) -> some View {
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

                Text(value.isEmpty ? "-" : value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }

            Spacer()
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    func snapshotRow(_ rss: RecurringServiceStop) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: rss.typeImage.isEmpty ? "mappin.and.ellipse" : rss.typeImage)
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .background(.thinMaterial, in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(rss.customerName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(rss.address.streetAddress)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Text(rss.type.isEmpty ? "Recurring Service Stop" : rss.type)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text(rss.frequency.rawValue)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .background(Capsule().fill(Color.primary.opacity(0.08)))
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
