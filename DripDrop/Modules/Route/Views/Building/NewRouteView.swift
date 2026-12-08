//
//  NewRouteView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 12/8/23.
//
//Designed to be a sheet Or FullScreen Cover Page
import SwiftUI

struct NewRouteView: View {
    init(dataService: any ProductionDataServiceProtocol, tech: CompanyUser?, day: DaysOfWeek, route: RecurringRoute? = nil) {
        self.tech = tech
        self.day = day
        self.route = route
    }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @EnvironmentObject var masterDataManager : MasterDataManager
    @EnvironmentObject var dataService: ProductionDataService
    @EnvironmentObject var routeBoardVM: RouteBoardViewModel

    let tech: CompanyUser?
    let day: DaysOfWeek
    let route: RecurringRoute?
    @State private var editorInitialized = false
    @State private var editorCompanyId: String?

    private var isEditing: Bool {
        editorInitialized ? routeBoardVM.currentSelectedRoute != nil : route != nil
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(
                    title: isEditing ? "Edit Route" : "New Route",
                    systemImage: "map",
                    subtitle: (editorInitialized ? routeBoardVM.newSelectedDay : day).rawValue
                )
                technical
                assignment
                info
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .disabled(routeBoardVM.isLoading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .overlay {
            if routeBoardVM.isLoading {
                loadingOverlay
            }
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .interactiveDismissDisabled(routeBoardVM.isLoading)
        
        .alert(routeBoardVM.alertMessage, isPresented: $routeBoardVM.showAlert) {
            Button("OK", role: .cancel) { }
        }
        .onAppear {
            guard !editorInitialized else { return }
            editorCompanyId = masterDataManager.currentCompany?.id
            routeBoardVM.beginRouteEditor(day: day, technician: tech, route: route)
            editorInitialized = true
        }
        .onChange(of: masterDataManager.currentCompany?.id) { companyId in
            if editorInitialized && companyId != editorCompanyId { dismiss() }
        }
        .onChange(of: routeBoardVM.editorTechnicianId) { _ in routeBoardVM.checkEditorAssignment() }
        .onChange(of: routeBoardVM.newSelectedDay) { _ in routeBoardVM.checkEditorAssignment() }
    }
}


extension NewRouteView {
    var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.12).ignoresSafeArea()
            VStack(spacing: 10) {
                ProgressView()
                Text("Loading…")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .modifier(WorkspacePanelSurface())
            .padding(24)
        }
    }

    @ViewBuilder
    private var actions: some View {
        if isEditing {
            WorkspaceEditActions(
                isSaving: routeBoardVM.isLoading,
                canSave: editorInitialized && routeBoardVM.canSaveRoute,
                cancel: { dismiss() },
                save: saveRoute
            )
        } else {
            WorkspaceCreateActionBar(cancel: routeBoardVM.isLoading ? nil : { dismiss() }) {
                Button(action: saveRoute) {
                    Label("Create Route", systemImage: "checkmark")
                }
                .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                .disabled(!editorInitialized || !routeBoardVM.canSaveRoute || routeBoardVM.isLoading)
            }
        }
    }

    private func saveRoute() {
        Task {
            if await routeBoardVM.submitOrUpdateRoute(companyId: editorCompanyId) {
                dismiss()
            }
        }
    }

    private var info: some View {
        WorkspacePanel(title: "Recurring Stops", systemImage: "mappin.and.ellipse") {
            if !routeBoardVM.newRouteRecurringStops.isEmpty {
                Text("\(routeBoardVM.newRouteRecurringStops.count) linked stops")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8))
                : AnyLayout(HStackLayout(spacing: 10))
            layout {
                Button {
                    routeBoardVM.showCustomerPicker.toggle()
                } label: {
                    Label(routeBoardVM.newRouteRecurringStops.isEmpty ? "Add First Customer" : "Add Another", systemImage: "plus.circle")
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.horizontal, 8)
                        .foregroundStyle(Color.poolBlue)
                        .background(Color.poolBlue.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $routeBoardVM.showCustomerPicker) {
                    if let editorCompanyId {
                        RouteRecurringStopPickerView(
                            dataService: dataService,
                            companyId: editorCompanyId,
                            defaultUseCase: .recurringRoute
                        ) { selection in
                            routeBoardVM.addRecurringStopSelectionToNewRoute(
                                selection: selection
                            )
                        }
                        .presentationDetents([.medium, .large])
                    } else {
                        Text("Missing company.")
                            .presentationDetents([.medium])
                    }
                }

                if !routeBoardVM.newRouteRecurringStops.isEmpty {
                    Button {
                        routeBoardVM.showCustomerSheet.toggle()
                    } label: {
                        Label("View List", systemImage: "list.dash")
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .padding(.horizontal, 8)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .sheet(isPresented: $routeBoardVM.showCustomerSheet) {
                        VStack {
                            HStack {
                                Text("Customers")
                                    .font(.headline.weight(.semibold))
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 16)

                            List {ForEach(routeBoardVM.newRouteRecurringStops) { stop in
                                HStack {
                                    Image(systemName: stop.typeImage.isEmpty ? "mappin.and.ellipse" : stop.typeImage)
                                        .frame(width: 28)

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(stop.customerName)
                                            .font(.subheadline.weight(.semibold))

                                        Text(stop.address.streetAddress)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)

                                        Text(stop.type.isEmpty ? "Recurring Route" : stop.type)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Text(stop.frequency.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .padding(.vertical, 6)
                                        .padding(.horizontal, 10)
                                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                                }
                                .padding(.vertical, 4)
                            }
                            .onDelete(perform: routeBoardVM.removeRecurringstops)
                            }
                        }
                        .presentationDetents([.medium, .large])
                    }
                }
            }
            .font(.subheadline.weight(.semibold))

            if routeBoardVM.unavailableEditorStopCount > 0 {
                Text("\(routeBoardVM.unavailableEditorStopCount) linked stops could not be loaded.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if routeBoardVM.newRouteRecurringStops.isEmpty {
                Text("Add at least one customer/location to build the route.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var technical: some View {
        WorkspacePanel(title: "Route Settings", systemImage: "calendar") {
            DatePicker(selection: $routeBoardVM.startDate, displayedComponents: .date) {
                Text("Start Date")
                    .foregroundStyle(.secondary)
            }

            Toggle("Never Ends", isOn: $routeBoardVM.noEndDate)

            if !routeBoardVM.noEndDate {
                DatePicker(selection: $routeBoardVM.endDate, displayedComponents: .date) {
                    Text("End Date")
                        .foregroundStyle(.secondary)
                }
            }

            WorkspaceEditField(title: "Description") {
                TextField("Description", text: $routeBoardVM.description)
            }
        }
    }

    private var assignment: some View {
        WorkspacePanel(title: "Assignment", systemImage: "person.crop.circle") {
            if let route = routeBoardVM.currentSelectedRoute {
                LabeledContent("Tech", value: routeBoardVM.technicianName(for: route))
                LabeledContent("Day", value: route.day.rawValue)
                Text("Use Assign Whole Route to change the technician or day.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Picker("Tech", selection: $routeBoardVM.editorTechnicianId) {
                    Text("Select Technician").tag("")
                    ForEach(routeBoardVM.companyUsers) { tech in
                        Text(tech.userName).tag(routeBoardVM.technicianId(for: tech))
                    }
                }
                .pickerStyle(.menu)

                Picker("Day", selection: $routeBoardVM.newSelectedDay) {
                    ForEach(DaysOfWeek.allCases, id: \.self) {
                        Text($0.rawValue).tag($0)
                    }
                }
                .pickerStyle(.menu)

                if routeBoardVM.editorRouteConflict {
                    Text("Multiple routes match this assignment. Open the route you want to edit from the list.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Picker("Frequency", selection: $routeBoardVM.standardFrequencyType) {
                ForEach(LaborContractFrequency.allCases, id: \.self) {
                    Text($0.rawValue).tag($0)
                }
            }
            .pickerStyle(.menu)
        }
    }
}
