//
//  ServiceStopListView.swift
//  BuisnessSide
//
//  Created by Michael Espineli on 12/2/23.
//

import SwiftUI

struct ServiceStopListView: View{
    //Environment
    @EnvironmentObject var masterDataManager : MasterDataManager
    @EnvironmentObject var dataService: ProductionDataService

    //View Models
    @StateObject private var serviceStopVM : ServiceStopsViewModel
    @StateObject private var customerVM: CustomerViewModel
    @StateObject private var settingsVM = SettingsViewModel(dataService: ProductionDataService())

    init(dataService:any ProductionDataServiceProtocol){
        _serviceStopVM = StateObject(wrappedValue: ServiceStopsViewModel(dataService: dataService))
        _customerVM = StateObject(wrappedValue: CustomerViewModel(dataService: dataService))
    }
    //Variables Received
    //Variables for Use
    @State private var serviceStops:[ServiceStop] = []
    
    @State private var startDate: Date = Date()
    @State private var endDate: Date = Date()
    @State var workOrderType:String = "All"

    @State private var showFilters: Bool = false
    @State private var isPresented: Bool = false
    @State private var editing: Bool = false
    @State private var isLoading: Bool = false
    @State var searchTerm:String = ""
    @State private var nav: Bool = false
    @State var showActive:Bool = true
    
    @State var showAlert:Bool = false
    @State var alertMessage:String = ""
    
    @State var showSearch:Bool = false
    @State var showAddNew:Bool = false
    
    var body: some View{
        ZStack{
            Color.listColor.ignoresSafeArea()
            list
            icons
        }
        .navigationTitle("Service Stops")
        .task {
            //Add Subscriber
            do {
                if let company = masterDataManager.currentCompany {
                    try await settingsVM.getWorkOrderTemplates(companyId: company.id)
                    try await serviceStopVM.getServiceStopsBetweenDatesAndByType(companyId: company.id, startDate: startDate, endDate: endDate, workOrderType: workOrderType)
                    serviceStops = serviceStopVM.serviceStops
                }
            } catch {
                print("[ServiceStopListView][task]\(error)")
                alertMessage = "Unable to get Service Stops"
                showAlert = true
            }
        }
        .alert(alertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) { }
        }
        .onChange(of: searchTerm){ term in
            if term == "" {
                serviceStops = serviceStopVM.serviceStops
            } else {
                serviceStopVM.filterServiceStopList(filterTerm: term, serviceStoplist: serviceStopVM.serviceStops)
                serviceStops = serviceStopVM.serviceStopsFilterd
            }
        }
    }
    
}

extension ServiceStopListView {
    var icons: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Spacer()

            ListActionDock {
                Button { showFilters.toggle() } label: {
                    ListActionIcon(.filter, isSelected: showFilters || hasCustomStopFilters, title: "Filter Service Stops")
                }
                .sheet(isPresented: $showFilters, onDismiss: {
                    Task { await reloadFilteredStops() }
                }) {
                    stopFilters
                }

                Button { showAddNew.toggle() } label: {
                    ListActionIcon(.add, title: "Add Service Stop")
                }
                .sheet(isPresented: $showAddNew, onDismiss: {
                    Task { await reloadFilteredStops() }
                }) {
                    AddNewServiceStop(dataService: dataService)
                }

                Button { showSearch.toggle() } label: {
                    ListActionIcon(.search, isSelected: showSearch)
                }
            }

            if showSearch {
                ListActionSearchField(prompt: "Search service stops", text: $searchTerm)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var stopFilters: some View {
        let typeTitle = workOrderType == "All" ? "All types" : workOrderType

        return DripDropFilterSheet(
            title: "Service Stop Filters",
            isPresented: $showFilters,
            isResetDisabled: !hasCustomStopFilters,
            onReset: resetStopFilters
        ) {
            DripDropFilterSummaryCard(
                title: typeTitle == "All types" ? "All service stop types" : typeTitle,
                subtitle: "\(shortDate(date: startDate)) – \(shortDate(date: endDate))",
                systemImage: "calendar.badge.checkmark",
                tint: .orange
            )

            DripDropFilterDateRange(startDate: $startDate, endDate: $endDate)

            DripDropFilterSection(title: "Service Stop", systemImage: "checklist", tint: .orange) {
                DripDropFilterMenuRow(title: "Work Order Type", selectionTitle: typeTitle, systemImage: "tag", tint: .orange) {
                    Picker("Work Order Type", selection: $workOrderType) {
                        Text("All types").tag("All")
                        ForEach(settingsVM.jobTemplates) { template in
                            Text(template.name).tag(template.name)
                        }
                    }
                    .pickerStyle(.inline)
                }
            }
        }
    }

    private var hasCustomStopFilters: Bool {
        workOrderType != "All" || !Calendar.current.isDateInToday(startDate) || !Calendar.current.isDateInToday(endDate)
    }

    private func resetStopFilters() {
        let today = Date()
        startDate = today
        endDate = today
        workOrderType = "All"
    }

    private func reloadFilteredStops() async {
        guard let company = masterDataManager.currentCompany else { return }
        do {
            try await serviceStopVM.getServiceStopsBetweenDatesAndByType(
                companyId: company.id, startDate: startDate, endDate: endDate, workOrderType: workOrderType
            )
            serviceStops = serviceStopVM.serviceStops
            if !searchTerm.isEmpty {
                serviceStopVM.filterServiceStopList(filterTerm: searchTerm, serviceStoplist: serviceStops)
                serviceStops = serviceStopVM.serviceStopsFilterd
            }
        } catch {
            alertMessage = "Unable to get Service Stops"
            showAlert = true
        }
    }

    var list: some View {
        let cardBackground = AnyShapeStyle(WorkspaceRaisedCardBackground())

        return ScrollView {
            if serviceStops.isEmpty {
                Button {
                    showAddNew.toggle()
                } label: {
                    Text("Add First Service Stop")
                        .modifier(AddButtonModifier())
                }
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(serviceStops) { serviceStop in
                        if UIDevice.isIPhone {
                            NavigationLink(value: Route.serviceStop(serviceStop: serviceStop, dataService: dataService)) {
                                ServiceStopCardViewSmall(
                                    serviceStop: serviceStop,
                                    showsDisclosureIndicator: true,
                                    cardBackground: cardBackground
                                )
                            }
                        } else {
                            Button {
                                masterDataManager.selectedID = serviceStop.id
                                masterDataManager.selectedServiceStops = serviceStop
                            } label: {
                                ServiceStopCardViewLarge(serviceStop: serviceStop, cardBackground: cardBackground)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
                .padding(.bottom, showSearch ? 224 : 176)
            }
        }
        .padding(14)
    }
}
