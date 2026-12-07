//
//  RouteBoardViewModel.swift
//  DripDrop
//
//  Created by Michael Espineli on 2/7/26.
//
import Foundation

enum PlannedRouteAssignmentMode {
    case route
    case merge
    case stop

    var title: String {
        switch self {
        case .route:
            return "Assign Whole Route"
        case .merge:
            return "Merge Route"
        case .stop:
            return "Assign RSS"
        }
    }

    var saveTitle: String {
        switch self {
        case .route:
            return "Assign Route"
        case .merge:
            return "Merge Route"
        case .stop:
            return "Assign RSS"
        }
    }
}

@MainActor
final class RouteBoardViewModel: ObservableObject {

    @Published private(set) var companyUsers: [CompanyUser] = []
    @Published private(set) var recurringRoutes: [RecurringRoute] = []
    @Published private(set) var recurringStops: [RecurringServiceStop] = []
    
    @Published var isInitialLoading: Bool = true
    @Published var isLoading: Bool = false

    //Alerts
    @Published var showAlert:Bool = false
    @Published var alertMessage:String = "Error"
    
    //For editing
    @Published var selectedRoute: RecurringRoute? = nil
    @Published var selectedRecurringServiceStop: RecurringServiceStop? = nil

    @Published var editRoute: Bool = false
    @Published var editRecurringServiceStop: Bool = false
    
    @Published var showReassignRoute: Bool = false
    @Published var showModifyRoute: Bool = false
    @Published var showDelete: Bool = false
    @Published var selectedDay: DaysOfWeek? = nil
    @Published var selectedTech: CompanyUser? = nil

    @Published var showDeleteRSS: Bool = false
    @Published var showModifyRSS: Bool = false
    @Published var showAssignmentSheet: Bool = false
    @Published var assignmentMode: PlannedRouteAssignmentMode = .route
    @Published var assignmentDay: DaysOfWeek = .monday
    @Published var assignmentTechId: String = ""
    @Published var assignmentDestinationRouteId: String = ""
    @Published var expandedRouteId: String? = nil
    @Published var searchText: String = ""
    
    //For New Route
    @Published private(set) var currentSelectedRoute: RecurringRoute? = nil
    @Published var newRouteRecurringStops: [RecurringServiceStop] = []
    @Published var showCustomerPicker: Bool = false
    
    @Published var newSelectedDay: DaysOfWeek = .monday

    @Published var description:String = ""
    @Published var startDate:Date = Date()
    @Published var endDate:Date = Date()
    
    @Published var noEndDate:Bool = true
    @Published var standardFrequencyType:LaborContractFrequency = .weekly
    @Published var showCustomerSheet:Bool = false
    @Published var editorTechnicianId = ""
    @Published private(set) var editorRouteConflict = false
    @Published private(set) var unavailableEditorStopCount = 0

    private var editorOriginalStopIds = Set<String>()
    private var newRouteId = ""
    private var listenerGeneration = UUID()
    private var receivedRouteSnapshot = false
    private var receivedStopSnapshot = false
    private var receivedUserSnapshot = false

    let dataService: any ProductionDataServiceProtocol
    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
    }

    func start(companyId: String?) {
        guard let companyId else { return }
        let generation = UUID()
        listenerGeneration = generation
        isInitialLoading = true
        receivedRouteSnapshot = false
        receivedStopSnapshot = false
        receivedUserSnapshot = false

        dataService.addCompanyUserListener(companyId: companyId, status: "Active") { [weak self] users in
            Task { @MainActor in
                guard let self, self.listenerGeneration == generation else { return }
                self.companyUsers = users
                self.receivedUserSnapshot = true
                self.updateInitialLoading()
            }
        }
        dataService.addListenerForRecurringRoute(companyId: companyId) { [weak self] routes in
            Task { @MainActor in
                guard let self, self.listenerGeneration == generation else { return }
                self.recurringRoutes = routes
                self.receivedRouteSnapshot = true
                self.updateInitialLoading()
            }
        }
        dataService.addListenerForRecurringServiceStop(companyId: companyId) { [weak self] stops in
            Task { @MainActor in
                guard let self, self.listenerGeneration == generation else { return }
                self.recurringStops = stops
                self.receivedStopSnapshot = true
                self.updateInitialLoading()
            }
        }
    }

    private func updateInitialLoading() {
        isInitialLoading = !(receivedRouteSnapshot && receivedStopSnapshot && receivedUserSnapshot)
    }

    func stopListeners() {
        listenerGeneration = UUID()
        dataService.removeRecurringRouteListener()
        dataService.removeRecurringServiceStopListener()
        dataService.removeCompanyUserListener()
    }

    func forceRecompute(companyId: String?) {
        start(companyId: companyId)
    }

    func technician(for route: RecurringRoute) -> CompanyUser? {
        companyUsers.first { $0.userId == route.techId || $0.id == route.techId }
    }

    var isSearching: Bool {
        !normalizedSearchText.isEmpty
    }

    var visibleDays: [DaysOfWeek] {
        guard isSearching else { return DaysOfWeek.allCases }

        return DaysOfWeek.allCases.filter { day in
            recurringRoutes.contains { route in
                route.day == day && !visibleOrders(for: route).isEmpty
            }
        }
    }

    func visibleRoutes(for day: DaysOfWeek) -> [RecurringRoute] {
        recurringRoutes
            .filter { $0.day == day && (!isSearching || !visibleOrders(for: $0).isEmpty) }
            .sorted {
                let nameOrder = technicianName(for: $0).localizedCaseInsensitiveCompare(technicianName(for: $1))
                return nameOrder == .orderedSame ? $0.id < $1.id : nameOrder == .orderedAscending
            }
    }

    func stop(for recurringServiceStopId: String) -> RecurringServiceStop? {
        recurringStops.first(where: {$0.id == recurringServiceStopId})

    }
    func orderedStops(for route: RecurringRoute) -> [RecurringServiceStop] {
        route.membershipOrder.compactMap { stop(for: $0.recurringServiceStopId) }
    }

    func visibleOrders(for route: RecurringRoute) -> [recurringRouteOrder] {
        let orderedItems = route.membershipOrder
        guard isSearching else { return orderedItems }

        return orderedItems.filter { order in
            guard let stop = stop(for: order.recurringServiceStopId) else {
                return normalizedSearchValue(order.customerName).contains(normalizedSearchText)
            }

            return recurringStopMatchesSearch(stop)
        }
    }
    func toggleExpandedRoute(_ route: RecurringRoute) {
        expandedRouteId = expandedRouteId == route.id ? nil : route.id
    }
    func isExpanded(_ route: RecurringRoute) -> Bool {
        expandedRouteId == route.id
    }
    var assignmentTechOptions: [CompanyUser] {
        companyUsers.sorted { $0.userName.localizedCaseInsensitiveCompare($1.userName) == .orderedAscending }
    }
    var assignmentDestinationRoutes: [RecurringRoute] {
        recurringRoutes
            .filter { $0.id != selectedRoute?.id }
            .sorted {
                if $0.day.numberValue != $1.day.numberValue {
                    return $0.day.numberValue < $1.day.numberValue
                }

                return technicianName(for: $0)
                    .localizedCaseInsensitiveCompare(technicianName(for: $1)) == .orderedAscending
            }
    }
    var assignmentStopCount: Int {
        assignmentStopsForCurrentSelection().count
    }
    var assignmentCanSave: Bool {
        if assignmentStopCount == 0 {
            return false
        }

        switch assignmentMode {
        case .merge:
            return !assignmentDestinationRouteId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .route, .stop:
            return !assignmentTechId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
    var assignmentCurrentSummary: String {
        if assignmentMode == .stop, let stop = selectedRecurringServiceStop {
            return "\(stop.customerName) - \(stop.day.rawValue) - \(stop.tech)"
        }

        guard let route = selectedRoute else {
            return "No route selected"
        }

        return "\(route.day.rawValue) - \(technicianName(for: route)) - \(route.membershipOrder.count) stops"
    }
    func destinationRouteLabel(_ route: RecurringRoute) -> String {
        "\(route.day.rawValue) - \(technicianName(for: route)) (\(route.membershipOrder.count) stops)"
    }
    func prepareAssignment(mode: PlannedRouteAssignmentMode) {
        assignmentMode = mode

        switch mode {
        case .merge:
            assignmentDestinationRouteId = assignmentDestinationRoutes.first?.id ?? ""
        case .stop:
            assignmentDay = selectedRecurringServiceStop?.day ?? selectedDay ?? .monday
            assignmentTechId = selectedRecurringServiceStop?.techId ?? selectedTech?.userId ?? ""
            assignmentDestinationRouteId = ""
        case .route:
            assignmentDay = selectedRoute?.day ?? selectedDay ?? .monday
            assignmentTechId = selectedRoute?.techId ?? selectedTech?.userId ?? ""
            assignmentDestinationRouteId = ""
        }

        showAssignmentSheet = true
    }
    func resetAssignmentState(clearSelections: Bool = false) {
        assignmentMode = .route
        assignmentDay = .monday
        assignmentTechId = ""
        assignmentDestinationRouteId = ""

        if clearSelections {
            selectedRoute = nil
            selectedRecurringServiceStop = nil
            selectedTech = nil
            selectedDay = nil
        }
    }
    func savePlannedRouteAssignment(companyId: String?) async -> Bool {
        guard let companyId else {
            alertMessage = "Select a company before assigning routes."
            showAlert = true
            return false
        }

        let stopsToAssign = assignmentStopsForCurrentSelection()
        guard !stopsToAssign.isEmpty else {
            alertMessage = "No recurring service stops were found for this action."
            showAlert = true
            return false
        }

        if assignmentMode != .stop,
           let selectedRoute,
           stopsToAssign.count != selectedRoute.membershipOrder.count {
            alertMessage = "Some recurring service stops could not be loaded. Refresh and try again."
            showAlert = true
            return false
        }

        let destinationRoute: RecurringRoute?
        if assignmentMode == .merge {
            destinationRoute = recurringRoutes.first(where: { $0.id == assignmentDestinationRouteId })
        } else {
            destinationRoute = nil
        }
        let targetDay = destinationRoute?.day ?? assignmentDay
        let targetTechId = destinationRoute?.techId ?? assignmentTechId
        let targetTechName = destinationRoute?.tech ?? technicianName(forTechId: targetTechId)

        guard !targetTechId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            alertMessage = assignmentMode == .merge ? "Select a destination route." : "Select a technician."
            showAlert = true
            return false
        }

        isLoading = true
        defer { isLoading = false }

        do {
            try await FunctionsManager.shared.updateRecurringServiceStopsRouteAssignment(
                companyId: companyId,
                recurringServiceStops: stopsToAssign,
                targetDay: targetDay,
                targetTechId: targetTechId,
                targetTechName: targetTechName,
                destinationRouteId: destinationRoute?.id
            )

            alertMessage = assignmentMode == .merge ? "Route merged successfully." : "Recurring service stops assigned successfully."
            showAlert = true
            resetAssignmentState(clearSelections: true)
            return true
        } catch is CancellationError {
            return false
        } catch {
            alertMessage = error.userFacingMessage
            showAlert = true
            return false
        }
    }
    func beginRouteEditor(day: DaysOfWeek, technician: CompanyUser?, route: RecurringRoute?) {
        newRouteId = "com_rr_" + UUID().uuidString
        showCustomerPicker = false
        showCustomerSheet = false
        newRouteRecurringStops = []
        newSelectedDay = day
        editorTechnicianId = technician.map(technicianId(for:)) ?? ""
        startDate = Date()
        endDate = startDate
        noEndDate = true
        standardFrequencyType = .weekly
        editorRouteConflict = false
        loadEditorRoute(route)
        if route == nil { checkEditorAssignment() }
    }

    func technicianId(for technician: CompanyUser) -> String {
        technician.userId.isEmpty ? technician.id : technician.userId
    }

    func checkEditorAssignment() {
        guard currentSelectedRoute == nil else { return }
        guard let technician = companyUsers.first(where: { technicianId(for: $0) == editorTechnicianId }) else {
            editorRouteConflict = false
            return
        }
        let matches = recurringRoutes.filter {
            $0.day == newSelectedDay && !$0.techId.isEmpty && [technician.id, technician.userId].contains($0.techId)
        }
        editorRouteConflict = matches.count > 1
        if matches.count == 1, let route = matches.first {
            loadEditorRoute(route)
        }
    }

    private func loadEditorRoute(_ route: RecurringRoute?) {
        currentSelectedRoute = route
        description = route?.description ?? ""
        editorOriginalStopIds = []
        unavailableEditorStopCount = 0
        guard let route else { return }

        newSelectedDay = route.day
        let existing = orderedStops(for: route)
        editorOriginalStopIds = Set(existing.map(\.id))
        unavailableEditorStopCount = route.membershipOrder.count - existing.count
        newRouteRecurringStops = existing + newRouteRecurringStops
    }

    var canSaveRoute: Bool {
        let hasStops = !newRouteRecurringStops.isEmpty || unavailableEditorStopCount > 0
        let needsTechnician = currentSelectedRoute == nil || newRouteRecurringStops.contains {
            !editorOriginalStopIds.contains($0.id)
        }
        return hasStops && !editorRouteConflict && (!needsTechnician || !editorTechnicianId.isEmpty) && !isLoading
    }

    func submitOrUpdateRoute(companyId: String?) async -> Bool {
        guard let companyId, canSaveRoute else { return false }
        isLoading = true
        defer { isLoading = false }

        do {
            if let route = currentSelectedRoute {
                try await saveChanges(to: route, companyId: companyId)
            } else {
                try await createRoute(companyId: companyId)
            }
            return true
        } catch {
            alertMessage = error.userFacingMessage
            showAlert = true
            return false
        }
    }

    private func saveChanges(to route: RecurringRoute, companyId: String) async throws {
        let current = try await dataService.getSingleRoute(companyId: companyId, recurringRouteId: route.id)
        guard current.day == route.day, current.techId == route.techId else {
            throw NSError(domain: "PlannedRoute", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "The route assignment changed. Reopen the route before saving.",
            ])
        }

        let draftIds = Set(newRouteRecurringStops.map(\.id))
        for stop in newRouteRecurringStops where !editorOriginalStopIds.contains(stop.id) {
            try await FunctionsManager.shared.createFirstRecurringServiceStop(
                companyId: companyId, recurringServiceStop: stopForSave(stop), destinationRouteId: route.id
            )
            editorOriginalStopIds.insert(stop.id)
        }

        let removedIds = editorOriginalStopIds.subtracting(draftIds)
        for item in current.membershipOrder where removedIds.contains(item.recurringServiceStopId) {
            try await FunctionsManager.shared.deleteRecurringServiceStop(companyId: companyId, stopId: item.recurringServiceStopId)
            editorOriginalStopIds.remove(item.recurringServiceStopId)
        }

        if description != route.description {
            try await dataService.updatePlannedRouteDescription(companyId: companyId, routeId: route.id, description: description)
        }
    }

    private func createRoute(companyId: String) async throws {
        guard let technician = companyUsers.first(where: { technicianId(for: $0) == editorTechnicianId }) else {
            throw NSError(domain: "PlannedRoute", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "Select an active technician before saving.",
            ])
        }
        for stop in newRouteRecurringStops {
            try await FunctionsManager.shared.createFirstRecurringServiceStop(
                companyId: companyId, recurringServiceStop: stopForSave(stop), syncRoute: false
            )
        }
        let order = newRouteRecurringStops.enumerated().map { offset, stop in
            recurringRouteOrder(id: stop.id, order: offset + 1, recurringServiceStopId: stop.id,
                                customerId: stop.customerId, customerName: stop.customerName, locationId: stop.serviceLocationId)
        }
        let route = RecurringRoute(id: newRouteId, tech: technician.userName, techId: editorTechnicianId,
                                   day: newSelectedDay, order: order, description: description, writeMembershipAliases: true)
        try await dataService.uploadRoute(companyId: companyId, recurringRoute: route)
    }

    func removeRecurringstops(at offsets: IndexSet) {
        newRouteRecurringStops.remove(atOffsets: offsets)
    }

    func deleteRecurringRoute(companyId:String?) {
        guard let companyId else {return}
        guard let selectedTech else {return}
        guard let selectedRoute else {return}
        
        if !isLoading {
            self.isLoading = true
            Task{
                do {
                    try await self.deleteRoute(
                        companyId: companyId,
                        transitionDate: Date(),
                        route: selectedRoute
                    )
                } catch {
                    print("[][] Error \(error)")
                }
            }
            self.isLoading = false
        }
    }
    func deleteRecurringServiceStop(companyId:String?) {
        guard let companyId else {return}
        guard let selectedRecurringServiceStop else {return}
        if !isLoading {
            self.isLoading = true
            Task{
                do {
//                    try await self.deleteRecurringServiceStop(
//                        companyId: companyId,
//                        transitionDate: Date(),
//                        rss: selectedRecurringServiceStop
//                    )
                    try await FunctionsManager.shared.deleteRecurringServiceStop(companyId: companyId, stopId: selectedRecurringServiceStop.id)
                } catch {
                    print("[][] Error \(error)")
                }
            }
            self.isLoading = false
        }
    }
    private func deleteRoute(
        companyId: String,
        transitionDate:Date,
        route:RecurringRoute,
    ) async throws {
        //DEVELOPER I COULD TRY AND UPDATE RATHER THAN DELETE AND CREATE NEW
        print("    [NewRouteViewModel][modifyRecurringRouteWithVerification] End Recurring Route")
        try await dataService.endRecurringRoute(companyId: companyId, recurringRouteId: route.id, endDate: transitionDate)
        print("    [NewRouteViewModel][modifyRecurringRouteWithVerification] Make Sure to End All Recurring Service Stops After End Date")
        
        //End Each Recurring Service Stop
        for recurringStopOrder in route.order {
            
            let RSS = try await dataService.getSingleRecurringServiceStop(companyId: companyId, recurringServiceStopId: recurringStopOrder.recurringServiceStopId)
            
            try await dataService.endRecurringServiceStop(companyId: companyId, recurringServiceStopId: recurringStopOrder.recurringServiceStopId, endDate: transitionDate)
            
            //Get Each Service Stop that has this Recurring Service Stop Id after Transition Date.
            //DEVELOPER Make sure to add starting new Recurring route after new transition
            let serviceStopList = try await dataService.getAllServiceStopsByRecurringServiceStopIdAfterDate(companyId: companyId, recurringServiceStopId: recurringStopOrder.recurringServiceStopId, date: transitionDate)
            
            // Delete Each Service Stop under Recurring Service Stop
            for stop in serviceStopList {
                try await dataService.deleteServiceStop(companyId: companyId, serviceStop: stop)
            }
            try await dataService.endRecurringServiceStop(companyId: companyId, recurringServiceStopId: RSS.id, endDate: transitionDate)
        }
        
        //Create New Recurring Route
        //Maybe I change up this so it just updates instead of Deletes and redos.
        
        print("    [NewRouteViewModel][modifyRecurringRouteWithVerification] Developer Error")
        
//        try await modifyRecurringRouteHelperFunction(companyId: companyId, tech: tech, recurringStopsList: recurringStopList, job: jobTemplate, noEndDate: noEndDate, description: description, day: day, standardFrequencyType: standardFrequencyType, customFrequencyType: customFrequencyType, customFrequencyNumber: customFrequencyNumber, startDate: transitionDate, endDate: newEndDate, currentRecurringRoute: nil)
    }
    private func deleteRecurringServiceStop(
        companyId: String,
        transitionDate:Date,
        rss:RecurringServiceStop,
    ) async throws {
        
        try await dataService.endRecurringServiceStop(companyId: companyId, recurringServiceStopId: rss.id, endDate: transitionDate)
        
        //Get Each Service Stop that has this Recurring Service Stop Id after Transition Date.
        //DEVELOPER Make sure to add starting new Recurring route after new transition
        let serviceStopList = try await dataService.getAllServiceStopsByRecurringServiceStopIdAfterDate(companyId: companyId, recurringServiceStopId: rss.id, date: transitionDate)
        
        // Delete Each Service Stop under Recurring Service Stop
        for stop in serviceStopList {
            try await dataService.deleteServiceStop(companyId: companyId, serviceStop: stop)
        }
        try await dataService.endRecurringServiceStop(companyId: companyId, recurringServiceStopId: rss.id, endDate: transitionDate)
  
    }
    func addRecurringStopSelectionToNewRoute(selection: RouteRecurringStopSelection) {
        let now = Date()
        let recurringStop = RecurringServiceStop(
            id: "comp_rss_" + UUID().uuidString,
            internalId: "",
            type: selection.typeFields.type,
            typeId: selection.typeFields.typeId,
            typeImage: selection.typeFields.typeImage,
            customerName: resolvedCustomerName(selection.customer),
            customerId: selection.customer.id,
            address: selection.location.address,
            tech: "",
            techId: editorTechnicianId,
            dateCreated: now,
            startDate: startDate,
            endDate: noEndDate ? nil : endDate,
            noEndDate: noEndDate,
            frequency: standardFrequencyType,
            day: newSelectedDay,
            description: description,
            lastCreated: now,
            serviceLocationId: selection.location.id,
            estimatedTime: selection.location.estimatedTime ?? 15,
            otherCompany: false
        )
        newRouteRecurringStops.append(recurringStop)
    }

    private func stopForSave(_ draft: RecurringServiceStop) -> RecurringServiceStop {
        RecurringServiceStop(
            id: draft.id, internalId: draft.internalId, type: draft.type, typeId: draft.typeId,
            typeImage: draft.typeImage, customerName: draft.customerName, customerId: draft.customerId,
            address: draft.address, tech: "", techId: editorTechnicianId, dateCreated: draft.dateCreated,
            startDate: draft.startDate, endDate: draft.endDate, noEndDate: draft.noEndDate,
            frequency: draft.frequency, day: newSelectedDay, description: draft.description,
            lastCreated: draft.lastCreated, serviceLocationId: draft.serviceLocationId,
            estimatedTime: draft.estimatedTime, otherCompany: draft.otherCompany
        )
    }

    private func resolvedCustomerName(_ customer: Customer) -> String {
        if customer.displayAsCompany {
            return customer.company ?? "Company Name"
        }

        return "\(customer.firstName) \(customer.lastName)"
    }
    func technicianName(for route: RecurringRoute) -> String {
        technicianName(forTechId: route.techId, fallback: route.tech)
    }
    private var normalizedSearchText: String {
        normalizedSearchValue(searchText)
    }
    private func normalizedSearchValue(_ value: String) -> String {
        value
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private func recurringStopMatchesSearch(_ stop: RecurringServiceStop) -> Bool {
        let searchableValue = [
            stop.customerName,
            stop.address.streetAddress,
            stop.address.city,
            stop.address.state,
            stop.address.zip
        ]
        .map(normalizedSearchValue)
        .joined(separator: " ")

        return searchableValue.contains(normalizedSearchText)
    }
    private func technicianName(forTechId techId: String, fallback: String = "") -> String {
        companyUsers.first { $0.userId == techId || $0.id == techId }?.userName
            ?? (fallback.isEmpty ? (techId.isEmpty ? "Unassigned" : techId) : fallback)
    }
    private func assignmentStopsForCurrentSelection() -> [RecurringServiceStop] {
        switch assignmentMode {
        case .stop:
            return selectedRecurringServiceStop.map { [$0] } ?? []
        case .route, .merge:
            guard let selectedRoute else { return [] }
            return orderedStops(for: selectedRoute)
        }
    }
}
