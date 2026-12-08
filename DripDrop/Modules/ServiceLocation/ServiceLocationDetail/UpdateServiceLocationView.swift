import SwiftUI

struct EditServiceLocationView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var serviceLocationVM: ServiceLocationViewModel

    private let original: ServiceLocation
    private let onSave: (ServiceLocation) -> Void
    private let onDelete: (String) -> Void
    @State private var location: ServiceLocation
    @State private var latitude: String
    @State private var longitude: String
    @State private var estimatedTime: String
    @State private var cleanupLinkedRecords = false
    @State private var isRecalculating = false
    @State private var isSaving = false
    @State private var showDelete = false

    init(dataService: any ProductionDataServiceProtocol, serviceLocation: ServiceLocation,
         onSave: @escaping (ServiceLocation) -> Void = { _ in }, onDelete: @escaping (String) -> Void = { _ in }) {
        original = serviceLocation
        self.onSave = onSave
        self.onDelete = onDelete
        _serviceLocationVM = StateObject(wrappedValue: ServiceLocationViewModel(dataService: dataService))
        _location = State(initialValue: serviceLocation)
        _latitude = State(initialValue: String(serviceLocation.address.latitude))
        _longitude = State(initialValue: String(serviceLocation.address.longitude))
        _estimatedTime = State(initialValue: serviceLocation.estimatedTime.map(String.init) ?? "")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "Edit Service Location", systemImage: "mappin.and.ellipse", subtitle: original.nickName)
                addressCard
                contactCard
                accessCard
                WorkspacePanel(title: "Notes", systemImage: "note.text") {
                    TextField("Location notes", text: Binding(get: { location.notes ?? "" }, set: { location.notes = $0 }), axis: .vertical)
                        .lineLimit(3...6)
                        .modifier(WorkspaceInputSurface())
                }
                if masterDataManager.hasCompanyPermission("46") {
                    Button("Delete Service Location", systemImage: "trash", role: .destructive) { showDelete = true }
                        .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .rose))
                }
            }
            .padding(14)
            .disabled(isSaving)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceEditActions(isSaving: isSaving, canSave: !isRecalculating && masterDataManager.hasCompanyPermission("44"),
                                 cancel: { dismiss() }) { Task { await save() } }
        }
        .interactiveDismissDisabled(isSaving)
        .alert(serviceLocationVM.alertMessage, isPresented: $serviceLocationVM.showAlert) {
            Button("OK", role: .cancel) {}
        }
        .confirmationDialog("Delete this service location?", isPresented: $showDelete, titleVisibility: .visible) {
            Button("Delete Service Location", role: .destructive) { Task { await deleteLocation() } }
        } message: {
            Text("This removes the location and its linked bodies of water, equipment, and service stops.")
        }
    }

    private var addressCard: some View {
        WorkspacePanel(title: "Address", systemImage: "mappin.and.ellipse") {
            WorkspaceEditField(title: "Nickname") { TextField("Location nickname", text: $location.nickName) }
            WorkspaceEditField(title: "Street Address") { TextField("Street address", text: $location.address.streetAddress) }
            WorkspaceEditField(title: "City") { TextField("City", text: $location.address.city) }
            HStack(alignment: .top, spacing: 10) {
                WorkspaceEditField(title: "State") { TextField("State", text: $location.address.state) }
                WorkspaceEditField(title: "ZIP Code") { TextField("ZIP code", text: $location.address.zip).keyboardType(.numberPad) }
            }
            DisclosureGroup("Map Coordinates") {
                VStack(alignment: .leading, spacing: 10) {
                    WorkspaceEditField(title: "Latitude") { TextField("Latitude", text: $latitude).keyboardType(.numbersAndPunctuation) }
                    WorkspaceEditField(title: "Longitude") { TextField("Longitude", text: $longitude).keyboardType(.numbersAndPunctuation) }
                }
                .padding(.top, 10)
            }
            .font(.subheadline)
            Button(isRecalculating ? "Finding Coordinates…" : "Recalculate Coordinates", systemImage: "location") {
                Task { await recalculateCoordinates() }
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle())
            .disabled(isRecalculating)
        }
    }

    private var contactCard: some View {
        WorkspacePanel(title: "Contact Info", systemImage: "person.text.rectangle") {
            WorkspaceEditField(title: "Name") { TextField("Contact name", text: $location.mainContact.name) }
            WorkspaceEditField(title: "Phone") { TextField("Phone number", text: $location.mainContact.phoneNumber).keyboardType(.phonePad) }
            WorkspaceEditField(title: "Email") {
                TextField("Email address", text: $location.mainContact.email)
                    .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
            }
            WorkspaceEditField(title: "Contact Notes") {
                TextField("Contact notes", text: Binding(get: { location.mainContact.notes ?? "" },
                                                       set: { location.mainContact.notes = $0 }), axis: .vertical)
                    .lineLimit(2...4)
            }
        }
    }

    private var accessCard: some View {
        WorkspacePanel(title: "Property Access", systemImage: "door.left.hand.open") {
            WorkspaceEditField(title: "Gate Code") { TextField("Gate code", text: $location.gateCode) }
            WorkspaceEditField(title: "Estimated Time (Minutes)") { TextField("Minutes", text: $estimatedTime).keyboardType(.numberPad) }
            if let dogs = location.dogName, !dogs.isEmpty {
                WorkspaceDetailField(title: "Dogs", value: dogs.joined(separator: ", "))
            }
            Toggle("Requires Pre-Service Text", isOn: Binding(get: { location.preText ?? false }, set: { location.preText = $0 }))
            Toggle("Active Service Location", isOn: $location.isActive)
            if !location.isActive {
                Toggle(isOn: $cleanupLinkedRecords) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Clean Up Linked Records")
                        Text("Marks linked bodies of water and equipment inactive and deletes linked service stops.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func recalculateCoordinates() async {
        guard !isRecalculating else { return }
        isRecalculating = true
        let address = location.address
        defer { isRecalculating = false }
        let query = [address.streetAddress, address.city, address.state, address.zip].joined(separator: " ")
        do {
            let coordinate = try await getCoordinate(from: query)
            if address == location.address {
                latitude = String(coordinate.latitude)
                longitude = String(coordinate.longitude)
            }
        } catch { showError(error.userFacingMessage) }
    }

    private func save() async {
        guard !isSaving, !isRecalculating, masterDataManager.hasCompanyPermission("44"),
              let companyID = masterDataManager.currentCompany?.id else { return }
        let minutes = estimatedTime.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let lat = Double(latitude), lat.isFinite, (-90...90).contains(lat),
              let lon = Double(longitude), lon.isFinite, (-180...180).contains(lon),
              minutes.isEmpty ? original.estimatedTime == nil : (Int(minutes) ?? -1) >= 0 else {
            showError("Enter valid map coordinates and a nonnegative estimated time.")
            return
        }
        var updated = location
        updated.address = Address(streetAddress: location.address.streetAddress, city: location.address.city,
            state: location.address.state, zip: location.address.zip, latitude: lat, longitude: lon)
        updated.estimatedTime = Int(minutes)
        isSaving = true
        defer { isSaving = false }
        do {
            try await serviceLocationVM.updateCustomerServiceLocation(companyId: companyID, customerId: original.customerId,
                serviceLocation: updated, originalServiceLocation: original, cleanupLinkedRecords: cleanupLinkedRecords)
            onSave(updated)
            dismiss()
        } catch { showError(error.userFacingMessage) }
    }

    private func deleteLocation() async {
        guard !isSaving, masterDataManager.hasCompanyPermission("46"), let companyID = masterDataManager.currentCompany?.id else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await serviceLocationVM.deleteLocationAndWait(companyId: companyID, locationId: original.id)
            onDelete(original.id)
            dismiss()
        } catch { showError(error.userFacingMessage) }
    }

    private func showError(_ message: String) {
        serviceLocationVM.alertMessage = message
        serviceLocationVM.showAlert = true
    }
}
