//
//  AddNewRepairRequest.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 1/8/24.
//

import PhotosUI
import SwiftUI
import Darwin

struct AddNewRepairRequest: View {
    private enum Field {
        case description, customerNote
    }

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var masterDataManager: MasterDataManager
    @EnvironmentObject var dataService: ProductionDataService

    @StateObject var VM: AddRepairRequestViewModel

    @Binding var isPresented: Bool
    @State var customer: Customer?
    private let initialCustomerId: String?
    private let initialServiceLocationId: String?
    private let initialEquipment: Equipment?
    private let initialDescription: String?

    init(
        dataService: any ProductionDataServiceProtocol,
        isPresented: Binding<Bool>,
        customer: Customer?,
        customerId: String? = nil,
        serviceLocationId: String? = nil,
        equipment: Equipment? = nil,
        description: String? = nil
    ) {
        _VM = StateObject(wrappedValue: AddRepairRequestViewModel(dataService: dataService))
        _isPresented = isPresented
        _customer = State(wrappedValue: customer)
        self.initialCustomerId = customerId
        self.initialServiceLocationId = serviceLocationId
        self.initialEquipment = equipment
        self.initialDescription = description
    }

    @FocusState private var focusedField: Field?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                headerCard
                customerCard
                photosCard
                descriptionCard
                customerNoteCard
            }
            .padding(14)
            .disabled(VM.screenLoading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomActionBar }
        .interactiveDismissDisabled(VM.screenLoading)
        .navigationTitle("Add Repair Request")
        .navigationBarTitleDisplayMode(.inline)
        .alert(VM.alertMessage, isPresented: $VM.showAlert) {
            Button("OK", role: .cancel) { }
        }
        .task {
            print("")
            print("On Load Add Repair Request")

            do {
                if let company = masterDataManager.currentCompany {
                    try await VM.onLoad(companyId: company.id, customer: customer)
                    try await applyInitialCustomerContext(companyId: company.id)
                    try await applyInitialEquipmentContext(companyId: company.id)
                }
            } catch {
                print("Error - onLoad - [AddNewRepairRequest]")
            }
        }
        .onChange(of: VM.selectedCustomer) { cus in
            if cus.id == "" { return }

            Task {
                do {
                    if let company = masterDataManager.currentCompany {
                        try await VM.onChangeCustomer(companyId: company.id, cus)
                    }
                } catch {
                    print("[AddNewRepairRequest][onChange(of: VM.selectedCustomer] Error \(error)")
                }
            }
        }
        .onChange(of: VM.selectedLocation) { loc in
            Task {
                do {
                    if let company = masterDataManager.currentCompany {
                        try await VM.onChangeLocation(companyId: company.id, loc)
                    }
                } catch {
                    print("[AddNewRepairRequest][onChange(of: VM.selectedLocation] Error \(error)")
                }
            }
        }
    }

    func repairRequestSheetPresentation() -> some View {
        modifier(RepairRequestSheetPresentation())
    }
}

private struct RepairRequestSheetPresentation: ViewModifier {
    @State private var detent: PresentationDetent = .large

    func body(content: Content) -> some View {
        content
            .presentationDetents([.medium, .large], selection: $detent)
            .presentationDragIndicator(.visible)
            .presentationBackground(Color.listColor)
    }
}

// MARK: - Main Sections

extension AddNewRepairRequest {

    private func applyInitialCustomerContext(companyId: String) async throws {
        guard initialEquipment == nil else { return }

        let customerId = (initialCustomerId ?? customer?.id ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !customerId.isEmpty else {
            if VM.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let initialDescription {
                VM.description = initialDescription
            }
            return
        }

        let contextCustomer: Customer
        if let customer, customer.id == customerId {
            contextCustomer = customer
        } else if VM.selectedCustomer.id == customerId {
            contextCustomer = VM.selectedCustomer
        } else {
            contextCustomer = try await dataService.getCustomerById(
                companyId: companyId,
                customerId: customerId
            )
        }

        VM.selectedCustomer = contextCustomer
        try await VM.onChangeCustomer(companyId: companyId, contextCustomer)

        let serviceLocationId = (initialServiceLocationId ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !serviceLocationId.isEmpty else {
            if VM.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let initialDescription {
                VM.description = initialDescription
            }
            return
        }

        var contextLocation = VM.serviceLocationList.first { $0.id == serviceLocationId }
        if contextLocation == nil {
            contextLocation = try? await dataService.getServiceLocationById(
                companyId: companyId,
                locationId: serviceLocationId
            )
        }

        if let contextLocation {
            VM.selectedLocation = contextLocation
            try await VM.onChangeLocation(companyId: companyId, contextLocation)
        }

        if VM.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let initialDescription {
            VM.description = initialDescription
        }
    }

    private func applyInitialEquipmentContext(companyId: String) async throws {
        guard let initialEquipment else { return }

        let contextCustomer: Customer
        if let customer, customer.id == initialEquipment.customerId {
            contextCustomer = customer
        } else {
            contextCustomer = try await dataService.getCustomerById(
                companyId: companyId,
                customerId: initialEquipment.customerId
            )
        }

        VM.selectedCustomer = contextCustomer
        try await VM.onChangeCustomer(companyId: companyId, contextCustomer)

        if let location = VM.serviceLocationList.first(where: { $0.id == initialEquipment.serviceLocationId }) {
            VM.selectedLocation = location
            try await VM.onChangeLocation(companyId: companyId, location)
        }

        if let bodyOfWater = VM.bodyOfWaterList.first(where: { $0.id == initialEquipment.bodyOfWaterId }) {
            VM.selectedBodyOfWater = bodyOfWater
        }

        VM.selectedEquipment = VM.equipmentList.first(where: { $0.id == initialEquipment.id }) ?? initialEquipment
        VM.selectedEquipmentStatus = .needsRepair

        if VM.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            VM.description = initialDescription ?? "Repair request for \(initialEquipment.name)"
        }
    }

    var headerCard: some View {
        WorkspaceCreateHeader(title: "New Repair Request", systemImage: "wrench.and.screwdriver")
    }

    var customerCard: some View {
        WorkspacePanel(title: "Request Details", systemImage: "person.text.rectangle") {
            pickerRow(
                title: "Customer",
                value: VM.selectedCustomer.id == "" ? "Select Customer" : "\(VM.selectedCustomer.firstName) \(VM.selectedCustomer.lastName)",
                systemImage: "person.crop.circle",
                isSelected: VM.selectedCustomer.id != ""
            ) {
                VM.showCustomerSelector.toggle()
            }
            .sheet(isPresented: $VM.showCustomerSelector) {
                CustomerAndLocationPicker(
                    dataService: dataService,
                    customer: $VM.selectedCustomer,
                    location: $VM.selectedLocation
                )
            }

            pickerRow(
                title: "Location",
                value: VM.selectedLocation.id == "" ? "Select Location" : VM.selectedLocation.address.streetAddress,
                systemImage: "mappin.and.ellipse",
                isSelected: VM.selectedLocation.id != ""
            ) {
                VM.showLocationSelector.toggle()
            }
            .sheet(isPresented: $VM.showLocationSelector) {
                ServiceLocationPicker(
                    dataService: dataService,
                    customerId: VM.selectedCustomer.id,
                    location: $VM.selectedLocation
                )
            }

            pickerRow(
                title: "Body Of Water",
                value: VM.selectedBodyOfWater.id == "" ? "Select Body Of Water" : VM.selectedBodyOfWater.name,
                systemImage: "drop",
                isSelected: VM.selectedBodyOfWater.id != ""
            ) {
                VM.showBodyOfWaterSelector.toggle()
            }
            .sheet(isPresented: $VM.showBodyOfWaterSelector) {
                BodyOfWaterPicker(
                    dataService: dataService,
                    serviceLocationId: VM.selectedLocation.id,
                    bodyOfWater: $VM.selectedBodyOfWater
                )
            }

            pickerRow(
                title: "Equipment",
                value: VM.selectedEquipment.id == "" ? "Select Equipment" : VM.selectedEquipment.name,
                systemImage: "wrench.and.screwdriver",
                isSelected: VM.selectedEquipment.id != ""
            ) {
                if VM.selectedLocation.id != "" {
                    VM.showEquipmentSelector.toggle()
                }
            }
            .sheet(isPresented: $VM.showEquipmentSelector) {
                EquipmentPickerByServiceLocationId(
                    dataService: dataService,
                    serviceLocationId: VM.selectedLocation.id,
                    equipment: $VM.selectedEquipment
                )
            }

            if VM.selectedEquipment.id != "" {
                pickerRow(
                    title: "Update Equipment Status",
                    value: VM.selectedEquipmentStatus?.displayName ?? "Do Not Change",
                    systemImage: "gauge.with.dots.needle.bottom.50percent",
                    isSelected: true
                ) {
                    VM.showEquipmentStatusSelector.toggle()
                }
                .sheet(isPresented: $VM.showEquipmentStatusSelector) {
                    RepairRequestEquipmentStatusPicker(
                        status: $VM.selectedEquipmentStatus
                    )
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(Color.listColor)
                }
            }
        }
    }

    var photosCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                sectionHeader("Photos", systemImage: "camera")

                Spacer()

                Text("\(VM.selectedDripDropPhotos.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(.thinMaterial, in: Capsule())
            }

            PhotoContentView(selectedImages: $VM.selectedDripDropPhotos)
        }
        .modifier(WorkspacePanelSurface())
    }

    var descriptionCard: some View {
        WorkspacePanel(title: "Description", systemImage: "text.alignleft") {
            WorkspaceEditField(title: "Priority") {
                Picker("Priority", selection: $VM.issuePriority) {
                    ForEach(JobIssuePriorityLevel.allCases) { priority in
                        Text(priority.displayName).tag(priority)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            TextField(
                "Describe what needs to be repaired",
                text: $VM.description,
                axis: .vertical
            )
            .font(.subheadline)
            .lineLimit(5, reservesSpace: true)
            .submitLabel(.return)
            .focused($focusedField, equals: .description)
            .modifier(WorkspaceInputSurface())
        }
    }

    var customerNoteCard: some View {
        WorkspacePanel(title: "Customer Note", systemImage: "text.bubble") {
            Picker("Audience", selection: $VM.customerNoteAudience) {
                ForEach(CustomerNoteAudience.allCases) { audience in
                    Label(audience.title, systemImage: audience.systemImage)
                        .tag(audience)
                }
            }
            .pickerStyle(.segmented)

            TextField(
                "Optional note for office, field, or everyone",
                text: $VM.customerNoteText,
                axis: .vertical
            )
            .font(.subheadline)
            .lineLimit(4, reservesSpace: true)
            .submitLabel(.return)
            .focused($focusedField, equals: .customerNote)
            .modifier(WorkspaceInputSurface())
        }
    }
}

// MARK: - Bottom Bar

extension AddNewRepairRequest {

    var bottomActionBar: some View {
        WorkspaceCreateActionBar(cancel: VM.screenLoading ? nil : { dismiss() }) {
            Button {
                if focusedField != nil {
                    focusedField = nil
                } else {
                    submitRepairRequest()
                }
            } label: {
                if VM.screenLoading {
                    HStack(spacing: 8) {
                        ProgressView().tint(.white)
                        Text("Submitting…")
                    }
                } else if focusedField != nil {
                    Label("Done", systemImage: "keyboard.chevron.compact.down")
                } else {
                    Label("Submit", systemImage: "checkmark")
                }
            }
            .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
            .disabled(VM.screenLoading)
        }
    }
}

// MARK: - Helpers

extension AddNewRepairRequest {

    func sectionHeader(_ title: String, systemImage: String) -> some View {
        WorkspaceSectionHeading(title: title, systemImage: systemImage)
    }

    func pickerRow(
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

    func submitRepairRequest() {
        Task {
            VM.screenLoading = true

            do {
                if let company = masterDataManager.currentCompany,
                   let user = masterDataManager.user {
                    let userFullName = "\(user.firstName) \(user.lastName)"

                    try await VM.uploadRepairRequestWithValidation(
                        companyId: company.id,
                        requesterId: user.id,
                        requesterName: userFullName
                    )

                    VM.alertMessage = "Successfully"
                    print(VM.alertMessage)
                    VM.showAlert = true

                    #if os(iOS)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    #endif

                    VM.screenLoading = false
                    dismiss()
                } else {
                    VM.alertMessage = "Add Request Error Invalid User"
                    VM.showAlert = true
                    VM.screenLoading = false
                }
            } catch RepairRequestError.invalidCustomer {
                handleSubmitError("Add Request Error Invalid Customer")
            } catch RepairRequestError.invalidUser {
                handleSubmitError("Add Request Error Invalid User")
            } catch RepairRequestError.invalidStatus {
                handleSubmitError("Add Request Error Invalid Status")
            } catch RepairRequestError.noDescription {
                handleSubmitError("Add Request Error No Description")
            } catch RepairRequestError.imagesNotLoaded {
                handleSubmitError("Add Request Error Images Not Loaded")
            } catch {
                handleSubmitError("Add Request Error Other")
                print(error)
            }
        }
    }

    func handleSubmitError(_ message: String) {
        VM.alertMessage = message
        print(VM.alertMessage)
        VM.showAlert = true
        VM.screenLoading = false

        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        #endif
    }
}

private struct RepairRequestEquipmentStatusPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var status: EquipmentStatus?

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        WorkspaceSectionHeading(title: "Equipment Status", systemImage: "gauge.with.dots.needle.33percent")
                            .accessibilityAddTraits(.isHeader)
                    }

                    Spacer()

                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 34, height: 34)
                            .background(.thinMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }
                .modifier(WorkspacePanelSurface())

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 10) {
                        statusRow(title: "Do Not Change", systemImage: "minus.circle", isSelected: status == nil) {
                            status = nil
                            dismiss()
                        }

                        ForEach(EquipmentStatus.operationalStatusCases) { option in
                            statusRow(
                                title: option.displayName,
                                systemImage: statusIcon(for: option),
                                isSelected: status == option
                            ) {
                                status = option
                                dismiss()
                            }
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
            .padding(14)
        }
        .environment(\.workspaceUsesRaisedPanels, true)
    }

    func statusRow(title: String, systemImage: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.body)
                    .foregroundStyle(isSelected ? Color.white : Color.poolGreen)
                    .frame(width: 34, height: 34)
                    .background(
                        isSelected ? Color.poolGreen : Color.poolGreen.opacity(0.12),
                        in: Circle()
                    )

                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.headline)
                        .foregroundStyle(Color.poolGreen)
                }
            }
            .modifier(WorkspacePanelSurface())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    func statusIcon(for status: EquipmentStatus) -> String {
        switch status {
        case .operational:
            return "checkmark.circle"
        case .nonoperational:
            return "xmark.circle"
        case .needsRepair:
            return "cross.case"
        case .needsMaintenance:
            return "wrench.and.screwdriver"
        case .replaced:
            return "arrow.triangle.2.circlepath"
        }
    }
}
