import SwiftUI

@MainActor
final class AddNewServiceStopViewModel: ObservableObject {
    let dataService: any ProductionDataServiceProtocol
    init(dataService: any ProductionDataServiceProtocol) { self.dataService = dataService }

    @Published var serviceDate: Date = Date()
    @Published var description: String = ""
    @Published var selectedCompanyServiceStopType: CompanyServiceStopType?
    
    @Published var selectedLocation: ServiceLocation = ServiceLocation(
        id: "",
        nickName: "",
        address: Address(streetAddress: "", city: "", state: "", zip: "", latitude: 0, longitude: 0),
        gateCode: "",
        mainContact: Contact(id: "", name: "", phoneNumber: "", email: ""),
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
    @Published var selectedCustomer: Customer = Customer(
        id: "",
        firstName: "",
        lastName: "",
        email: "",
        billingAddress: Address(
            streetAddress: "",
            city: "",
            state: "",
            zip: "",
            latitude: 0,
            longitude: 0
        ),
        active: true,
        displayAsCompany: true,
        hireDate: Date(),
        billingNotes: "",
        linkedInviteId: UUID().uuidString
    )
    @Published var showPicker: Bool = false

    @Published var jobId: String = ""

    var customerName: String {
        let name = selectedCustomer.displayName
        return name.isEmpty ? selectedLocation.customerName.trimmingCharacters(in: .whitespacesAndNewlines) : name
    }

    @Published var selectedUser: CompanyUser = CompanyUser(
        id: "",
        userId: "",
        userName: "",
        roleId: "",
        roleName: "",
        dateCreated: Date(),
        status: .active,
        workerType: .notAssigned
    )
    @Published private(set) var companyUserList: [CompanyUser] = []

    @Published var showAlert: Bool = false
    @Published var alertMessage: String = ""
    @Published var isLoading: Bool = false

    func onLoad(companyId: String) async throws {
        self.companyUserList = try await dataService.getAllCompanyUsersByStatus(companyId: companyId, status: "Active")
        if let first = companyUserList.first { self.selectedUser = first }
    }

    func createServiceStop(companyId: String) async throws {
        if isLoading { return }
        guard !selectedCustomer.id.isEmpty, !selectedLocation.id.isEmpty, !customerName.isEmpty,
              !selectedUser.userId.isEmpty else { throw FireBasePublish.unableToPublish }
        isLoading = true
        defer { isLoading = false }

        let serviceStopCount: Int = try await dataService.getServiceOrderCount(companyId: companyId)
        let internalId = "SS" + String(serviceStopCount)
        let serviceStopId = "comp_ss_" + UUID().uuidString
        let useCase = ServiceStopTypeUseCase.customerRelationship
        let typeFields = ServiceStopTypeResolver.serviceStopTypeFields(
            selectedType: selectedCompanyServiceStopType,
            useCase: useCase
        )

        var serviceStop = ServiceStop(
            id: serviceStopId,
            internalId: internalId,
            companyId: companyId,
            companyName: "",
            customerId: selectedCustomer.id,
            customerName: customerName,
            address: selectedLocation.address,
            dateCreated: Date(),
            serviceDate: serviceDate,
            duration: 0,
            estimatedDuration: 0,
            tech: selectedUser.userName,
            techId: selectedUser.userId,
            recurringServiceStopId: "",
            description: description,
            serviceLocationId: selectedLocation.id,
            typeId: typeFields.typeId,
            type: typeFields.type,
            typeImage: typeFields.typeImage,
            category: typeFields.category,
            jobId: jobId,
            operationStatus: .notFinished,
            billingStatus: .notInvoiced,
            includeReadings: true,
            includeDosages: true,
            otherCompany: false,
            laborContractId: "",
            contractedCompanyId: "",
            isInvoiced: false
        )
        serviceStop.serviceStopTypeUseCaseRawValue = useCase.rawValue
        try await dataService.uploadServiceStop(companyId: companyId, serviceStop: serviceStop)
        alertMessage = "Successfully Created Service Stop"
        showAlert = true
    }
}

struct AddNewServiceStop: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var masterDataManager: MasterDataManager
    @EnvironmentObject var dataService: ProductionDataService

    @StateObject var VM: AddNewServiceStopViewModel

    init(dataService: any ProductionDataServiceProtocol) {
        _VM = StateObject(wrappedValue: AddNewServiceStopViewModel(dataService: dataService))
    }

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    WorkspaceCreateHeader(title: "New Service Stop", systemImage: "calendar.badge.plus")
                    form
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)

            if VM.isLoading {
                ProgressView()
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: { dismiss() }) {
                Button(action: createServiceStop) {
                    Label("Create Stop", systemImage: "checkmark")
                }
                .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                .disabled(VM.isLoading)
            }
        }
        .navigationTitle("New Service Stop")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let currentCompany = masterDataManager.currentCompany {
                do { try await VM.onLoad(companyId: currentCompany.id) } catch { print(error) }
            }
        }
        .alert(VM.alertMessage, isPresented: $VM.showAlert) {
            Button("OK") { dismiss() }
        }
    }
}
extension AddNewServiceStop {
    private var form: some View {
        VStack(spacing: 14) {
            WorkspacePanel(title: "Schedule", systemImage: "calendar") {
                Picker("Employee", selection: $VM.selectedUser) {
                    Text("Select User").tag(CompanyUser(
                        id: "",
                        userId: "",
                        userName: "",
                        roleId: "",
                        roleName: "",
                        dateCreated: Date(),
                        status: .active,
                        workerType: .notAssigned
                    ))
                    ForEach(VM.companyUserList) { user in
                        Text(user.userName).tag(user)
                    }
                }
                .pickerStyle(.menu)

                DatePicker("Service Date", selection: $VM.serviceDate, in: Date()..., displayedComponents: .date)
            }

            WorkspacePanel(title: "Customer & Location", systemImage: "mappin.and.ellipse") {
                Button {
                    VM.showPicker = true
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(VM.selectedCustomer.id.isEmpty ? "Select Customer" : VM.customerName)
                                .font(.subheadline.weight(.semibold))
                            if !VM.selectedLocation.id.isEmpty {
                                Text(VM.selectedLocation.address.streetAddress)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .modifier(WorkspaceInputSurface())
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $VM.showPicker) {
                    CustomerAndLocationPicker(dataService: dataService, customer: $VM.selectedCustomer, location: $VM.selectedLocation)
                }
            }

            WorkspacePanel(title: "Stop Details", systemImage: "text.alignleft") {
                TextField("Description", text: $VM.description, axis: .vertical)
                    .lineLimit(3...6)
                    .modifier(WorkspaceInputSurface())

                if let company = masterDataManager.currentCompany {
                    CompanyServiceStopTypePickerView(
                        companyId: company.id,
                        dataService: dataService,
                        selectedType: $VM.selectedCompanyServiceStopType,
                        useCase: .customerRelationship,
                        subtitle: "Choose the pay type for this one-time stop."
                    )
                }
            }
        }
    }

    private func createServiceStop() {
        guard let company = masterDataManager.currentCompany else { return }
        Task {
            do {
                try await VM.createServiceStop(companyId: company.id)
            } catch {
                VM.alertMessage = error.userFacingMessage
                VM.showAlert = true
            }
        }
    }
}
