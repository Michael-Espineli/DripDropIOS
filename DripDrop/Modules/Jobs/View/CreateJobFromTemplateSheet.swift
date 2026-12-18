//
//  CreateJobFromTemplateSheet.swift
//  DripDrop
//
//  Created by Michael Espineli on 5/24/26.
//


//
//  CreateJobFromTemplateSheet.swift
//  DripDrop
//

import SwiftUI

struct CreateJobFromTemplateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var masterDataManager: MasterDataManager

    let template: JobTemplate
    let dataService: any ProductionDataServiceProtocol

    @State private var creationId = "comp_wo_" + UUID().uuidString
    @State private var newInternalId: String = ""
    @State private var pricing = JobPricingDraft()

    @State private var selectedAdmin: CompanyUser = CompanyUser(
        id: "",
        userId: "",
        userName: "",
        roleId: "",
        roleName: "",
        dateCreated: Date(),
        status: .active,
        workerType: .employee
    )

    @State private var selectedCustomer: Customer = Customer(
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

    @State private var selectedServiceLocation: ServiceLocation = ServiceLocation(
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
        mainContact: Contact(
            id: "",
            name: "",
            phoneNumber: "",
            email: ""
        ),
        bodiesOfWaterId: [],
        rateType: "",
        laborType: "",
        chemicalCost: "",
        laborCost: "",
        rate: "",
        customerId: "",
        customerName: "",
        preText: false,
        isActive: true
    )

    @State private var showAdminSelector: Bool = false
    @State private var showCustomerSelector: Bool = false
    @State private var showServiceLocationSelector: Bool = false

    @State private var isSaving: Bool = false
    @State private var showAlert: Bool = false
    @State private var alertMessage: String = ""

    private var selectedCustomerName: String {
        let fullName = "\(selectedCustomer.firstName) \(selectedCustomer.lastName)"
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if !fullName.isEmpty {
            return fullName
        }

        return selectedCustomer.firstName
    }

    private var canSave: Bool {
        !selectedAdmin.userId.isEmpty &&
        !selectedCustomer.id.isEmpty &&
        !selectedServiceLocation.id.isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.listColor.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        headerCard
                        newJobDetailsCard
                        customerLocationCard
                        templateSnapshotCard
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
            }
            .navigationTitle("Create Job")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                bottomBar
            }
            .alert("Create Job From Template", isPresented: $showAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(alertMessage)
            }
            .task {
                guard let company = masterDataManager.currentCompany, company.id == template.companyId else { return }
                do {
                    let members = try await dataService.getAllCompanyUsersByStatus(companyId: company.id, status: "Active")
                    if selectedAdmin.id.isEmpty, let admin = defaultJobAdmin(
                        in: members, defaultAdminId: company.defaultAdminId, currentUserId: masterDataManager.user?.id,
                        ownerId: company.ownerId, currentRoleName: masterDataManager.role?.name
                    ) {
                        selectedAdmin = admin
                    }
                } catch {
                    alertMessage = error.userFacingMessage
                    showAlert = true
                }
            }
        }
    }

    private var headerCard: some View {
        WorkspaceCreateHeader(
            title: "New Job From Template",
            systemImage: template.jobTypeImage ?? "square.stack.3d.up",
            subtitle: template.name
        )
    }

    private var newJobDetailsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            JobTemplateSectionHeader(
                title: "New Job Details",
                systemImage: "doc.text"
            )
            JobPricingFields(draft: $pricing)

            VStack(alignment: .leading, spacing: 8) {
                Text("Job reference (optional)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                TextField("Optional reference", text: $newInternalId)
                    .textInputAutocapitalization(.characters)
                    .modifier(PlainTextFieldModifier())

                Text("The job number is assigned when saved. This reference is saved with the job.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            createJobPickerRow(
                title: "Admin / Owner",
                value: selectedAdmin.userId.isEmpty ? "Select Admin" : "\(selectedAdmin.userName) \(selectedAdmin.roleName)",
                systemImage: "person.crop.circle",
                isSelected: !selectedAdmin.userId.isEmpty
            ) {
                showAdminSelector = true
            }
            .sheet(isPresented: $showAdminSelector) {
                CompanyUserPicker(
                    dataService: dataService,
                    companyUser: $selectedAdmin
                )
            }
        }
        .createJobTemplateCard()
    }

    private var customerLocationCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            JobTemplateSectionHeader(
                title: "Customer & Location",
                systemImage: "mappin.and.ellipse"
            )

            createJobPickerRow(
                title: "Customer",
                value: selectedCustomer.id.isEmpty ? "Select Customer" : selectedCustomerName,
                systemImage: "person",
                isSelected: !selectedCustomer.id.isEmpty
            ) {
                showCustomerSelector = true
            }
            .sheet(isPresented: $showCustomerSelector, onDismiss: {
                if selectedServiceLocation.customerId != selectedCustomer.id {
                    selectedServiceLocation = emptyServiceLocation()
                }
            }) {
                CustomerAndLocationPicker(
                    dataService: dataService,
                    customer: $selectedCustomer,
                    location: $selectedServiceLocation
                )
            }

            createJobPickerRow(
                title: "Service Location",
                value: selectedServiceLocation.id.isEmpty ? "Select Service Location" : serviceLocationDisplayName(selectedServiceLocation),
                systemImage: "house",
                isSelected: !selectedServiceLocation.id.isEmpty
            ) {
                guard !selectedCustomer.id.isEmpty else {
                    alertMessage = "Please select a customer first."
                    showAlert = true
                    return
                }

                showServiceLocationSelector = true
            }
            .sheet(isPresented: $showServiceLocationSelector) {
                ServiceLocationPicker(
                    dataService: dataService,
                    customerId: selectedCustomer.id,
                    location: $selectedServiceLocation
                )
            }

            Text("Templates do not store customer or service location. Those are chosen here when creating a real job.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .createJobTemplateCard()
    }

    private var templateSnapshotCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            JobTemplateSectionHeader(
                title: "Template Snapshot",
                systemImage: "square.stack.3d.up"
            )

            JobTemplateDetailSummaryRow(
                title: "Template",
                value: template.name
            )

            JobTemplateDetailSummaryRow(
                title: "Default Priority",
                value: template.defaultIssuePriorityDisplayName
            )

            JobTemplateDetailMoneyRow(
                title: "Default Customer Price",
                cents: template.defaultRateCents
            )

            JobTemplateDetailMoneyRow(
                title: "Default Labor Cost",
                cents: template.defaultLaborCostCents
            )

            Text("Planned stops, template tasks, and template materials will be copied into the new job.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
        }
        .createJobTemplateCard()
    }

    private var bottomBar: some View {
        WorkspaceCreateActionBar(cancel: { dismiss() }) {
            Button {
                Task { await createJob() }
            } label: {
                if isSaving {
                    HStack(spacing: 8) {
                        ProgressView().tint(.white)
                        Text("Creating…")
                    }
                } else {
                    Label("Create Job", systemImage: "checkmark")
                }
            }
            .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
            .disabled(isSaving)
        }
    }

    private func createJob() async {
        guard let estimatePricing = pricing.terms else {
            alertMessage = "Enter valid estimate pricing."
            showAlert = true
            return
        }
        guard canSave else {
            alertMessage = "Select an admin, customer, and service location."
            showAlert = true
            return
        }

        guard let userId = masterDataManager.user?.id else {
            alertMessage = "Missing user."
            showAlert = true
            return
        }

        isSaving = true
        defer { isSaving = false }

        do {
            let service = JobTemplateWorkflowService(dataService: dataService)

            _ = try await service.createJobFromTemplate(
                companyId: template.companyId,
                templateId: template.id,
                newInternalId: newInternalId.trimmingCharacters(in: .whitespacesAndNewlines),
                creationId: creationId,
                customerId: selectedCustomer.id,
                customerName: selectedCustomerName,
                serviceLocationId: selectedServiceLocation.id,
                admin: selectedAdmin,
                createdByUserId: userId,
                estimatePricing: estimatePricing
            )

            dismiss()
        } catch {
            alertMessage = "Could not create job. \(error.userFacingMessage)"
            showAlert = true
        }
    }

    private func createJobPickerRow(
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

    private func serviceLocationDisplayName(_ location: ServiceLocation) -> String {
        if !location.nickName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return location.nickName
        }

        if !location.address.streetAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return location.address.streetAddress
        }

        return location.id
    }

    private func emptyServiceLocation() -> ServiceLocation {
        ServiceLocation(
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
            mainContact: Contact(
                id: "",
                name: "",
                phoneNumber: "",
                email: ""
            ),
            bodiesOfWaterId: [],
            rateType: "",
            laborType: "",
            chemicalCost: "",
            laborCost: "",
            rate: "",
            customerId: "",
            customerName: "",
            preText: false,
            isActive: true
        )
    }
}

private extension View {
    func createJobTemplateCard() -> some View {
        self
            .padding(16)
            .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
