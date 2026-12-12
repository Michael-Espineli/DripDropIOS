import SwiftUI

struct RouteVehicleOption: Decodable, Identifiable {
    let selection: String
    let label: String
    let previousMileage: Double?
    static let noVehicle = Self(selection: "none", label: "No Vehicle", previousMileage: nil)

    var id: String { selection }
    var isPersonal: Bool { selection == "personal" }
}

struct RouteVehicleChoices: Decodable {
    let options: [RouteVehicleOption]
    let selectionLocked: Bool
    let canEditPersonalVehicle: Bool
    let personalAllowed: Bool
    let companyAllowed: Bool
    let personalVehicle: PersonalVehicle?
}

extension ActiveRoute {
    var routeVehicleSelection: String {
        if vehicleSource == "Personal" { return "personal" }
        return vehicalId.isEmpty ? "" : "fleet:" + vehicalId
    }
}

extension PersonalVehicle {
    @MainActor
    func saveForRoutes(companyId: String) async throws -> PersonalVehicle {
        let fields = try JSONSerialization.jsonObject(with: JSONEncoder().encode(self))
        let result = try await FunctionsManager.shared.technicianWorkflow("updateRouteMileage", payload: [
            "companyId": companyId, "action": "savePersonalVehicle", "personalVehicle": fields
        ])
        guard let vehicle = result["personalVehicle"] else { throw FireBaseRead.unableToRead }
        return try JSONDecoder().decode(PersonalVehicle.self, from: JSONSerialization.data(withJSONObject: vehicle))
    }
}

struct RouteVehicleField: View {
    @ObservedObject var viewModel: MobileDailyRouteDisplayViewModel
    let route: ActiveRoute
    let dataService: any ProductionDataServiceProtocol
    @State private var pickingVehicle = false

    private var title: String {
        if let choice = viewModel.selectedRouteVehicle { return choice.label }
        if let label = route.vehicleLabel, !label.isEmpty { return label }
        return route.routeVehicleSelection.isEmpty ? "Choose Vehicle (Optional)" : "Assigned Vehicle"
    }

    var body: some View {
        Button {
            pickingVehicle = true
        } label: {
            HStack {
                Label(title, systemImage: "car")
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
        }
        .disabled(viewModel.isChangingRouteState)
        .sheet(isPresented: $pickingVehicle) {
            VehicalPickerView(viewModel: viewModel, route: route, dataService: dataService)
        }
    }
}

struct VehicalPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @ObservedObject var viewModel: MobileDailyRouteDisplayViewModel
    let route: ActiveRoute
    let dataService: any ProductionDataServiceProtocol
    @State private var search = ""
    @State private var editingPersonalVehicle = false
    @State private var addingCompanyVehicle = false

    private var choices: RouteVehicleChoices? { viewModel.routeVehicleChoices }
    private var selected: String { viewModel.selectedRouteVehicle?.selection ?? route.routeVehicleSelection }

    var body: some View {
        NavigationStack {
            List {
                if let error = viewModel.routeVehicleError {
                    Text(error).foregroundStyle(.red)
                    Button("Retry") { Task { await viewModel.loadRouteVehicles(route) } }
                } else if let choices {
                    if choices.selectionLocked {
                        Text("This route already has mileage for its assigned vehicle.")
                            .foregroundStyle(.secondary)
                    }
                    if !choices.selectionLocked && !selected.isEmpty {
                        optionRow(.noVehicle)
                    }
                    Section("Company Fleet") {
                        ForEach(choices.options.filter { !$0.isPersonal && matchesSearch($0) }) { option in
                            optionRow(option)
                        }
                        if choices.companyAllowed && !choices.selectionLocked && masterDataManager.hasCompanyPermission("292") {
                            Button("Add Company Vehicle") { addingCompanyVehicle = true }
                        }
                    }
                    Section("My Personal Vehicle") {
                        ForEach(choices.options.filter { $0.isPersonal && matchesSearch($0) }) { option in
                            optionRow(option)
                        }
                        if choices.canEditPersonalVehicle {
                            Button(choices.personalVehicle == nil ? "Add Personal Vehicle" : "Edit Personal Vehicle") {
                                editingPersonalVehicle = true
                            }
                            if !choices.personalAllowed {
                                Text("Company settings allow fleet vehicles for this route.").foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    ProgressView("Loading vehicles…")
                }
            }
            .searchable(text: $search, prompt: "Search vehicles")
            .navigationTitle("Route Vehicle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $editingPersonalVehicle) {
            PersonalVehicleEditorSheet(initialVehicle: choices?.personalVehicle) { vehicle in
                guard let companyId = viewModel.mileageDraftCompanyId, companyId == masterDataManager.currentCompany?.id else {
                    throw FireBaseRead.unableToRead
                }
                let saved = try await vehicle.saveForRoutes(companyId: companyId)
                if masterDataManager.currentCompany?.id == companyId, var member = masterDataManager.companyUser {
                    member.personalVehicle = saved
                    masterDataManager.companyUser = member
                }
                await viewModel.loadRouteVehicles(route, selectPersonal: true)
            }
        }
        .sheet(isPresented: $addingCompanyVehicle, onDismiss: {
            Task { await viewModel.loadRouteVehicles(route) }
        }) {
            AddNewVehical(dataService: dataService)
        }
    }

    private func matchesSearch(_ option: RouteVehicleOption) -> Bool {
        search.isEmpty || option.label.localizedCaseInsensitiveContains(search)
    }

    private func optionRow(_ option: RouteVehicleOption) -> some View {
        Button {
            viewModel.selectRouteVehicle(option, for: route)
            dismiss()
        } label: {
            HStack {
                Text(option.label)
                Spacer()
                if let mileage = option.previousMileage {
                    Text(mileage.formatted() + " mi").foregroundStyle(.secondary)
                }
                if option.selection == selected { Image(systemName: "checkmark") }
            }
        }
    }
}

struct PersonalVehicleEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    
    let onSave: (PersonalVehicle) async throws -> Void
    private let initialMileage: Double?
    @State private var isSaving = false
    @State private var saveError: String?
    
    @State private var nickName: String
    @State private var vehicalType: VehicalType
    @State private var year: String
    @State private var make: String
    @State private var model: String
    @State private var color: String
    @State private var plate: String
    @State private var miles: String
    
    init(
        initialVehicle: PersonalVehicle?,
        onSave: @escaping (PersonalVehicle) async throws -> Void
    ) {
        self.onSave = onSave
        self.initialMileage = initialVehicle?.miles
        _nickName = State(initialValue: initialVehicle?.nickName ?? "")
        _vehicalType = State(initialValue: VehicalType(rawValue: initialVehicle?.vehicalType ?? "") ?? .car)
        _year = State(initialValue: initialVehicle?.year ?? "")
        _make = State(initialValue: initialVehicle?.make ?? "")
        _model = State(initialValue: initialVehicle?.model ?? "")
        _color = State(initialValue: initialVehicle?.color ?? "")
        _plate = State(initialValue: initialVehicle?.plate ?? "")
        _miles = State(initialValue: initialVehicle?.miles.map { String($0) } ?? "")
    }
    
    private var canSave: Bool {
        let hasName = [make, model, plate, nickName].contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let hasValidMileage = miles.isEmpty || Double(miles).map { $0.isFinite && $0 >= 0 } == true
        return hasName && hasValidMileage
    }
    
    var body: some View {
        NavigationStack {
            Form {
                if let saveError {
                    Text(saveError).foregroundStyle(.red)
                }
                Section("Vehicle") {
                    TextField("Nickname", text: $nickName)
                    Picker("Type", selection: $vehicalType) {
                        ForEach(VehicalType.allCases, id: \.self) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }
                    TextField("Year", text: $year)
                        .keyboardType(.numberPad)
                    TextField("Make", text: $make)
                    TextField("Model", text: $model)
                    TextField("Color", text: $color)
                    TextField("Plate", text: $plate)
                        .textInputAutocapitalization(.characters)
                    TextField("Current mileage", text: $miles)
                        .keyboardType(.decimalPad)
                }
            }
            .navigationTitle("Personal Vehicle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isSaving)
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving..." : "Save") {
                        Task {
                            isSaving = true
                            defer { isSaving = false }
                            do {
                                try await onSave(PersonalVehicle(
                                    nickName: nickName.trimmingCharacters(in: .whitespacesAndNewlines),
                                    vehicalType: vehicalType.rawValue,
                                    year: year.trimmingCharacters(in: .whitespacesAndNewlines),
                                    make: make.trimmingCharacters(in: .whitespacesAndNewlines),
                                    model: model.trimmingCharacters(in: .whitespacesAndNewlines),
                                    color: color.trimmingCharacters(in: .whitespacesAndNewlines),
                                    plate: plate.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
                                    miles: Double(miles) == initialMileage ? nil : Double(miles)
                                ))
                                dismiss()
                            } catch {
                                saveError = error.userFacingMessage
                            }
                        }
                    }
                    .disabled(!canSave || isSaving)
                }
            }
        }
    }
}
