import SwiftUI

struct CustomerProfileEditView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @Environment(\.dismiss) private var dismiss
    @StateObject private var customerVM: CustomerViewModel

    private let customer: Customer
    @State private var firstName: String
    @State private var lastName: String
    @State private var companyName: String
    @State private var email: String
    @State private var phoneNumber: String
    @State private var displayAsCompany: Bool
    @State private var active: Bool
    @State private var billingAddress: Address?
    @State private var searchAddress = ""
    @State private var showDeleteAlert = false
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var isSaving = false

    init(dataService: any ProductionDataServiceProtocol, customer: Customer) {
        self.customer = customer
        _customerVM = StateObject(wrappedValue: CustomerViewModel(dataService: dataService))
        _firstName = State(initialValue: customer.firstName)
        _lastName = State(initialValue: customer.lastName)
        _companyName = State(initialValue: customer.company ?? "")
        _email = State(initialValue: customer.email)
        _phoneNumber = State(initialValue: customer.phoneNumber ?? "")
        _displayAsCompany = State(initialValue: customer.displayAsCompany)
        _active = State(initialValue: customer.active)
        _billingAddress = State(initialValue: customer.billingAddress)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "Edit Customer", systemImage: "person.crop.circle",
                                      subtitle: customer.displayAsCompany ? customer.company : "\(customer.firstName) \(customer.lastName)")
                WorkspacePanel(title: "Account", systemImage: "person.crop.circle.badge.checkmark") {
                    Toggle("Display as Company", isOn: $displayAsCompany)
                    if displayAsCompany {
                        WorkspaceEditField(title: "Company Name") { TextField("Company name", text: $companyName) }
                    } else {
                        WorkspaceEditField(title: "First Name") { TextField("First name", text: $firstName) }
                        WorkspaceEditField(title: "Last Name") { TextField("Last name", text: $lastName) }
                    }
                    Toggle("Active Customer", isOn: $active)
                    WorkspaceDetailField(title: "Customer Since", value: customer.hireDate.formatted(date: .abbreviated, time: .omitted))
                }
                WorkspacePanel(title: "Contact", systemImage: "person.text.rectangle") {
                    WorkspaceEditField(title: "Email") {
                        TextField("Email address", text: $email).keyboardType(.emailAddress)
                            .textContentType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    if let label = customer.phoneLabel, !label.isEmpty {
                        WorkspaceDetailField(title: "Phone Label", value: label)
                    }
                    WorkspaceEditField(title: "Phone Number") {
                        TextField("Phone number", text: $phoneNumber).keyboardType(.phonePad).textContentType(.telephoneNumber)
                    }
                }
                WorkspacePanel(title: "Billing Address", systemImage: "mappin.and.ellipse") {
                    if let billingAddress {
                        let city = [billingAddress.city, billingAddress.state, billingAddress.zip]
                            .filter { !$0.isEmpty }.joined(separator: " ")
                        WorkspaceDetailField(title: "Selected Address",
                                             value: [billingAddress.streetAddress, city].filter { !$0.isEmpty }.joined(separator: ", "))
                    }
                    AddressAutocompleteView(text: $searchAddress, selectedAddress: $billingAddress)
                }
                if masterDataManager.hasCompanyPermission("16") {
                    Button("Delete Customer", systemImage: "trash", role: .destructive) { showDeleteAlert = true }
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
            WorkspaceEditActions(isSaving: isSaving, canSave: billingAddress != nil && masterDataManager.hasCompanyPermission("14"),
                                 cancel: { dismiss() }) { Task { await save() } }
        }
        .interactiveDismissDisabled(isSaving)
        .alert(alertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) {}
        }
        .confirmationDialog("Delete this customer?", isPresented: $showDeleteAlert, titleVisibility: .visible) {
            Button("Delete Customer", role: .destructive) { Task { await deleteCustomer() } }
        }
    }

    private func save() async {
        guard !isSaving, masterDataManager.hasCompanyPermission("14"),
              let companyID = masterDataManager.currentCompany?.id, let billingAddress else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await customerVM.updateCustomerInfoWithValidation(currentCustomer: customer, companyId: companyID,
                firstName: firstName, lastName: lastName, email: email, phoneNumber: phoneNumber, company: companyName,
                displayAsCompany: displayAsCompany, billingAddress: billingAddress, active: active)
            dismiss()
        } catch {
            alertMessage = error.userFacingMessage
            showAlert = true
        }
    }

    private func deleteCustomer() async {
        guard !isSaving, masterDataManager.hasCompanyPermission("16"), let companyID = masterDataManager.currentCompany?.id else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await customerVM.deleteCustomer(companyId: companyID, customer: customer)
            masterDataManager.selectedID = ""
            masterDataManager.selectedCustomer = nil
            masterDataManager.selectedCategory = nil
            dismiss()
        } catch {
            alertMessage = error.userFacingMessage
            showAlert = true
        }
    }
}
