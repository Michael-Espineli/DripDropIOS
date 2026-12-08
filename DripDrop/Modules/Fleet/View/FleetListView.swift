//
//  FleetListView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 1/21/24.
//

import SwiftUI

struct FleetListView: View {
    @EnvironmentObject var masterDataManager: MasterDataManager
    @EnvironmentObject var dataService : ProductionDataService
    @EnvironmentObject var fleetVM : FleetViewModel

    init(dataService:ProductionDataService){
    }
    @State var showSearch:Bool = false
    @State var searchTerm:String = ""
    @State var showAddVehical:Bool = false
    @State private var showFilters: Bool = false
    @State private var selectedType: VehicalType?
    @State private var selectedStatus: VehicalStatus?

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()
            list
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Fleet")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showFilters) { fleetFilterSheet }
        .sheet(isPresented: $showAddVehical, onDismiss: {
            Task {
                if let company = masterDataManager.currentCompany {
                    do {
                        try await fleetVM.getFleetList(companyId: company.id)
                    } catch {
                        print("Fleet Error")
                        print(error)
                    }
                }
            }
        }) {
            AddNewVehical(dataService: dataService)
        }
        .onAppear(perform: {
            fleetVM.onLoadVehicalList(companyId: masterDataManager.currentCompany?.id)
        })
        .onDisappear(perform: {
            fleetVM.stop()
        })
//        .task {
//            if let company = masterDataManager.currentCompany {
//                do {
//                    try await fleetVM.getFleetList(companyId: company.id)
//                } catch {
//                    print("Fleet Error")
//                    print(error)
//                }
//            }
//        }
    }
}

struct FleetListView_Previews: PreviewProvider {
    static let dataService = ProductionDataService()

    static var previews: some View {
        FleetListView(dataService: dataService)
    }
}
extension FleetListView {
    var list: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                fleetHeader

                if fleetVM.listOfVehicals.isEmpty {
                    emptyState(
                        title: "No vehicles yet",
                        message: "Add the first vehicle to start tracking fleet mileage and trip history.",
                        buttonTitle: "Add First Vehicle"
                    )
                } else if filteredVehicals.isEmpty {
                    emptyState(
                        title: "No matches",
                        message: "Try a different search, type, or status filter.",
                        buttonTitle: "Clear Filters",
                        action: clearFilters
                    )
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(filteredVehicals) { vehical in
                            vehicleRow(vehical)
                        }
                    }
                }
            }
            .padding(14)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if showSearch {
                ListActionSearchField(prompt: "Search nickname, plate, make, model", text: $searchTerm)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.listColor)
            }
        }
        .listActionDock {
            Button { showFilters = true } label: {
                ListActionIcon(.filter, isSelected: showFilters || hasVehicleFilters, title: "Filter Fleet")
            }
            Button { showAddVehical.toggle() } label: {
                ListActionIcon(.add, title: "Add Vehicle")
            }
            Button {
                withAnimation(.snappy) { showSearch.toggle() }
            } label: {
                ListActionIcon(.search, isSelected: showSearch || !searchTerm.isEmpty)
            }
        }
    }

    var filteredVehicals: [Vehical] {
        let needle = searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return fleetVM.listOfVehicals
            .filter { vehical in
                let matchesSearch = needle.isEmpty || [
                    vehical.nickName,
                    vehical.vehicalType.rawValue,
                    vehical.year,
                    vehical.make,
                    vehical.model,
                    vehical.color,
                    vehical.plate,
                    vehical.status.rawValue
                ].contains { value in
                    value.lowercased().contains(needle)
                }

                let matchesType = selectedType == nil || vehical.vehicalType == selectedType
                let matchesStatus = selectedStatus == nil || vehical.status == selectedStatus

                return matchesSearch && matchesType && matchesStatus
            }
            .sorted {
                if $0.status != $1.status {
                    return $0.status.rawValue < $1.status.rawValue
                }

                return $0.nickName.localizedCaseInsensitiveCompare($1.nickName) == .orderedAscending
            }
    }

    var fleetHeader: some View {
        WorkspacePanel(title: "Vehicles", systemImage: "car.2.fill") {
            HStack(spacing: 8) {
                summaryMetric("Showing", count: filteredVehicals.count, tint: .poolBlue)
                summaryMetric("Active", count: fleetVM.listOfVehicals.filter { $0.status == .active }.count, tint: .poolGreen)
                summaryMetric("Retired", count: fleetVM.listOfVehicals.filter { $0.status == .retired }.count, tint: .orange)
            }
        }
    }

    private var fleetFilterSheet: some View {
        DripDropFilterSheet(
            title: "Fleet Filters",
            isPresented: $showFilters,
            isResetDisabled: !hasVehicleFilters,
            onReset: resetVehicleFilters
        ) {
            DripDropFilterSummaryCard(
                title: "\(filteredVehicals.count) vehicles showing",
                subtitle: "\(selectedType?.rawValue ?? "All types") • \(selectedStatus?.rawValue ?? "All statuses")",
                systemImage: "car.2.fill",
                tint: .orange
            )

            DripDropFilterSection(title: "Vehicle", systemImage: "car", tint: .orange) {
                DripDropFilterMenuRow(title: "Type", selectionTitle: selectedType?.rawValue ?? "All types", systemImage: "tag") {
                    Picker("Vehicle Type", selection: $selectedType) {
                        Text("All types").tag(VehicalType?.none)
                        ForEach(VehicalType.allCases, id: \.self) { type in
                            Text(type.rawValue).tag(VehicalType?.some(type))
                        }
                    }
                    .pickerStyle(.inline)
                }

                DripDropFilterMenuRow(title: "Status", selectionTitle: selectedStatus?.rawValue ?? "All statuses", systemImage: "checklist", tint: .orange) {
                    Picker("Status", selection: $selectedStatus) {
                        Text("All statuses").tag(VehicalStatus?.none)
                        ForEach(VehicalStatus.allCases, id: \.self) { status in
                            Text(status.rawValue).tag(VehicalStatus?.some(status))
                        }
                    }
                    .pickerStyle(.inline)
                }
            }
        }
    }

    private var hasVehicleFilters: Bool { selectedType != nil || selectedStatus != nil }

    func vehicleRow(_ vehical: Vehical) -> some View {
        Group {
            if UIDevice.isIPhone {
                NavigationLink(value: Route.vehicalDetailView(vehical:vehical,dataService: dataService), label: {
                    VehicleCardView(vehical: vehical)
                })
            } else {
                Button(action: {
                    masterDataManager.selectedCategory = .fleet
                    masterDataManager.selectedVehical = vehical
                }, label: {
                    VehicleCardView(vehical: vehical)
                })
            }
        }
        .buttonStyle(.plain)
    }

    func summaryMetric(_ title: String, count: Int, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(count.formatted())
                .font(.headline.weight(.semibold))
                .foregroundStyle(tint)
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    func emptyState(
        title: String,
        message: String,
        buttonTitle: String,
        action: (() -> Void)? = nil
    ) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "car.2")
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(Color.poolBlue)
                .frame(width: 64, height: 64)
                .background(Color.poolBlue.opacity(0.10), in: Circle())

            Text(title)
                .font(.headline.weight(.semibold))

            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button(buttonTitle) {
                if let action {
                    action()
                } else {
                    showAddVehical.toggle()
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .modifier(WorkspacePanelSurface())
    }

    func clearFilters() {
        searchTerm = ""
        resetVehicleFilters()
    }

    private func resetVehicleFilters() {
        selectedType = nil
        selectedStatus = nil
    }
}
