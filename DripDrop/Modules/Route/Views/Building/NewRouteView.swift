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
    @EnvironmentObject var masterDataManager : MasterDataManager
    @EnvironmentObject var dataService: ProductionDataService
    @EnvironmentObject var routeBoardVM: RouteBoardViewModel

    let tech: CompanyUser?
    let day: DaysOfWeek
    let route: RecurringRoute?
    @State private var editorInitialized = false
    @State private var editorCompanyId: String?
    
    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(routeBoardVM.currentSelectedRoute == nil ? "New Route" : "Edit Route")
                                .font(.title3.weight(.semibold))
                            Text(routeBoardVM.newSelectedDay.rawValue)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(action: {
                            
                            dismiss()
                            
                        }, label: {
                            Image(systemName: "xmark")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 34, height: 34)
                                .background(.thinMaterial, in: Circle())
                        })
                        .disabled(routeBoardVM.isLoading)
                    }

                    form.disabled(routeBoardVM.isLoading)
                    // Add some space so the bottom button bar doesn’t cover content
                    Color.clear.frame(height: 70)
                }
                .padding(12)
            }

            VStack {
                Spacer()
                button
            }

            if routeBoardVM.isLoading {
                loadingOverlay
            }
        }
        .foregroundColor(Color.basicFontText)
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
            .padding(16)
            .ddCard()
            .padding(24)
        }
    }

    var button: some View {
        HStack {
            Button(action: {
                Task {
                    if await routeBoardVM.submitOrUpdateRoute(companyId: editorCompanyId) {
                        dismiss()
                    }
                }
            }, label: {
                Text(routeBoardVM.currentSelectedRoute == nil ? "Submit" : "Update")
                    .frame(maxWidth: .infinity)
                    .modifier(SubmitButtonModifier())
            })
            .disabled(!routeBoardVM.canSaveRoute)
        }
        .ddBottomBar()
    }

    var form: some View {
        VStack(spacing: 12) {
            technical.ddCard()
            info.ddCard()
        }
    }

    var info: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Recurring Stops").ddSectionHeader()
                Spacer()
                if !routeBoardVM.newRouteRecurringStops.isEmpty {
                    Text("\(routeBoardVM.newRouteRecurringStops.count)")
                        .font(.caption.weight(.semibold))
                        .padding(.vertical, 6)
                        .padding(.horizontal, 10)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                }
            }

            HStack(spacing: 10) {
                Button(action: {
                    routeBoardVM.showCustomerPicker.toggle()
                }, label: {
                    Label(routeBoardVM.newRouteRecurringStops.isEmpty ? "Add First Customer" : "Add Another", systemImage: "plus.circle")
                            .frame(maxWidth: .infinity)
                            .padding(8)
                            .background(Color.poolGray.opacity(0.1))
                            .clipShape(Capsule())
                })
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
                    Button(action: {
                        routeBoardVM.showCustomerSheet.toggle()
                    }, label: {
                        
                        Label("View List", systemImage: "list.dash")
                                .frame(maxWidth: .infinity)
                                .padding(8)
                                .background(Color.poolGray.opacity(0.1))
                                .clipShape(Capsule())
                    })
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

                Spacer()
            }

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

    var technical: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Route Settings").ddSectionHeader()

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

            Text("Description")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            TextField("Description", text: $routeBoardVM.description)
                .modifier(TextFieldModifier())

            Divider().opacity(0.15)

            VStack(alignment: .leading, spacing: 10) {
                Text("Assignment").ddSectionHeader()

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

    
}

private extension View {
    func ddCard() -> some View {
        self
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.background)
                    .shadow(color: Color.darkGray.opacity(0.06), radius: 12, x: 0, y: 4)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.primary.opacity(0.12), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.10), radius: 10, x: 0, y: 6)
    }

    func ddSectionHeader() -> some View {
        self
            .font(.headline.weight(.semibold))
            .foregroundStyle(.primary)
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
