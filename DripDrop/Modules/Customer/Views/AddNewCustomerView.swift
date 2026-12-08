//
//  AddNewCustomerView.swift
//  Pool-Sec-Mac-V2
//
//  Created by Michael Espineli on 6/24/23.
//


import SwiftUI

struct AddNewCustomerView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var customerVM: CustomerViewModel

    init(dataService: any ProductionDataServiceProtocol) {
        _customerVM = StateObject(wrappedValue: CustomerViewModel(dataService: dataService))
    }

    @State private var firstName = ""
    @State private var lastName = ""
    @State private var companyName = ""
    @State private var phoneNumber = ""
    @State private var email = ""
    @State private var displayAsCompany = false

    @State private var useDifferentBillingAddress = false
    @State private var billingAddressQuery = ""
    @State private var billingAddress: Address?
    @State private var serviceLocationAddressQuery = ""
    @State private var serviceLocationAddress: Address?

    @State private var serviceLocationMainContactNickName = "Main"
    @State private var serviceLocationMainContactGateCode = ""
    @State private var dogName = ""
    @State private var isPreText = false
    @State private var contactNotes = ""

    @State private var locationHasSeparateContact = false
    @State private var serviceLocationMainContactName = ""
    @State private var serviceLocationMainContactPhoneNumber = ""
    @State private var serviceLocationMainContactEmail = ""
    @State private var serviceLocationMainContactNotes = ""
    @FocusState private var focusedField: NewCustomerFormLabels?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "New Customer", systemImage: "person.badge.plus")
                VStack(spacing: 14) {
                    basicInfo
                    serviceLocationView
                }
                .disabled(customerVM.newCustomerSaveState != .idle)
                .onSubmit(advanceFocus)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            NewCustomerSaveControls(
                customerVM: customerVM,
                onAdd: submitCustomer,
                onCancel: { dismiss() }
            )
        }
        .interactiveDismissDisabled(customerVM.newCustomerSaveState == .saving)
        .navigationBarBackButtonHidden(customerVM.newCustomerSaveState == .saving)
    }

    private func advanceFocus() {
        switch focusedField {
        case .firstName:
            focusedField = .lastName
        case .lastName:
            focusedField = displayAsCompany ? .companyName : .phoneNumber
        case .companyName:
            focusedField = .phoneNumber
        case .phoneNumber:
            focusedField = .email
        case .email:
            focusedField = nil
        case .serviceLocationMainContactNickName:
            focusedField = .serviceLocationMainContactGateCode
        case .serviceLocationMainContactGateCode:
            focusedField = .dogName
        case .dogName:
            focusedField = .contactNotes
        case .contactNotes:
            if locationHasSeparateContact {
                focusedField = .serviceLocationMainContactName
            } else {
                submitCustomer()
            }
        case .serviceLocationMainContactName:
            focusedField = .serviceLocationMainContactPhoneNumber
        case .serviceLocationMainContactPhoneNumber:
            focusedField = .serviceLocationMainContactEmail
        case .serviceLocationMainContactEmail:
            focusedField = .serviceLocationMainContactNotes
        case .serviceLocationMainContactNotes:
            submitCustomer()
        default:
            break
        }
    }

    private func submitCustomer() {
        guard customerVM.newCustomerSaveState == .idle else { return }
        guard let companyId = masterDataManager.currentCompany?.id else {
            customerVM.showNewCustomerError("Select a company before adding a customer.")
            return
        }
        guard customerVM.validateNewCustomer(
            firstName: firstName, lastName: lastName, companyName: companyName,
            displayAsCompany: displayAsCompany, email: email
        ) else { return }
        guard let serviceLocationAddress else {
            customerVM.showNewCustomerError("Select a service location address from the search results.")
            return
        }
        guard let customerBillingAddress = useDifferentBillingAddress ? billingAddress : serviceLocationAddress else {
            customerVM.showNewCustomerError("Select a billing address from the search results.")
            return
        }

        let customerId = UUID().uuidString
        let fullName = displayAsCompany ? companyName : "\(firstName) \(lastName)"
        let contactName = locationHasSeparateContact ? serviceLocationMainContactName : fullName
        let contactPhone = locationHasSeparateContact ? serviceLocationMainContactPhoneNumber : phoneNumber
        let contactEmail = locationHasSeparateContact ? serviceLocationMainContactEmail : email
        if locationHasSeparateContact {
            guard !contactName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                customerVM.showNewCustomerError("Enter a name for the service location contact.")
                return
            }
            let trimmedEmail = contactEmail.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmedEmail.isEmpty || isValidEmail(trimmedEmail) else {
                customerVM.showNewCustomerError("Enter a valid email address for the service location contact.")
                return
            }
        }
        focusedField = nil
        customerVM.submitNewCustomer(
            companyId: companyId,
            customer: Customer(
                id: customerId,
                firstName: firstName.trimmingCharacters(in: .whitespacesAndNewlines),
                lastName: lastName.trimmingCharacters(in: .whitespacesAndNewlines),
                email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                billingAddress: customerBillingAddress,
                phoneNumber: phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines),
                active: true,
                company: companyName.trimmingCharacters(in: .whitespacesAndNewlines),
                displayAsCompany: displayAsCompany,
                hireDate: Date(),
                billingNotes: "",
                linkedInviteId: UUID().uuidString
            ),
            serviceLocation: ServiceLocation(
                id: UUID().uuidString,
                nickName: serviceLocationMainContactNickName,
                address: serviceLocationAddress,
                gateCode: serviceLocationMainContactGateCode,
                dogName: [dogName],
                estimatedTime: 15,
                mainContact: Contact(
                    id: UUID().uuidString,
                    name: contactName.trimmingCharacters(in: .whitespacesAndNewlines),
                    phoneNumber: contactPhone.trimmingCharacters(in: .whitespacesAndNewlines),
                    email: contactEmail.trimmingCharacters(in: .whitespacesAndNewlines),
                    notes: serviceLocationMainContactNotes
                ),
                notes: contactNotes,
                bodiesOfWaterId: [],
                rateType: "",
                laborType: "",
                chemicalCost: "",
                laborCost: "",
                rate: "0.0",
                customerId: customerId,
                customerName: fullName.trimmingCharacters(in: .whitespacesAndNewlines),
                preText: isPreText,
                isActive: true
            )
        )
    }

    var basicInfo: some View {
        VStack(alignment: .leading, spacing: 12){
            WorkspaceSectionHeading(title: "Customer Details", systemImage: "person")
            HStack{
                Text("First Name")
                TextField(
                    "First Name",
                    text: $firstName
                )
                .modifier(WorkspaceInputSurface())
                .focused($focusedField, equals: .firstName)
                     .submitLabel(.next)
            }
            HStack{
                Text("Last Name")
                
                TextField(
                    "Last Name",
                    text: $lastName
                )
                .modifier(WorkspaceInputSurface())
                    .focused($focusedField, equals: .lastName)
                         .submitLabel(.next)
            
            }
            Toggle("Display as Company", isOn: $displayAsCompany)
            if displayAsCompany {
                HStack{
                    Text("Company Name")
                    
                    TextField(
                        "Company Name",
                        text: $companyName
                    )
                    .modifier(WorkspaceInputSurface())
                    .focused($focusedField, equals: .companyName)
                         .submitLabel(.next)
                }
            }
     
            HStack{
                Text("Phone Number")
                TextField(
                    "Phone Number",
                    text: $phoneNumber
                )
                .modifier(WorkspaceInputSurface())
                .focused($focusedField, equals: .phoneNumber)
                     .submitLabel(.next)
                #if os(iOS)
                .keyboardType(.namePhonePad)
                #endif
            }
            HStack{
                Text("Email")
                TextField(
                    "Email",
                    text: $email
                )
                .modifier(WorkspaceInputSurface())
                .keyboardType(.emailAddress)
                .focused($focusedField, equals: .email)
                .submitLabel(.done)
            }
            Toggle(isOn: $useDifferentBillingAddress, label: {
                Text("Use Different Billing Address")
            })
            if useDifferentBillingAddress {
                AddressAutocompleteView(
                    text: $billingAddressQuery,
                    selectedAddress: $billingAddress,
                    placeholder: "Search billing address"
                )
            }
        }
        .modifier(WorkspacePanelSurface())
    }
 
    var serviceLocationView: some View {
        VStack(alignment: .leading, spacing: 16){
                
                VStack(alignment: .leading, spacing: 12){
                    WorkspaceSectionHeading(title: "Service Location", systemImage: "mappin.and.ellipse")
                    
                    AddressAutocompleteView(
                        text: $serviceLocationAddressQuery,
                        selectedAddress: $serviceLocationAddress,
                        placeholder: "Search service address"
                    )
                }
                Text("Service Location Info")
                    .font(.headline)

                VStack(spacing: 10){
                    HStack{
                        Text("Nick Name")
                        TextField(
                            "Nick Name",
                            text: $serviceLocationMainContactNickName
                        )
                        .modifier(WorkspaceInputSurface())
                        .focused($focusedField, equals: .serviceLocationMainContactNickName)
                             .submitLabel(.next)
                    }
                    HStack{
                        Text("Gate Code")
                        TextField(
                            "Gate Code",
                            text: $serviceLocationMainContactGateCode
                        )
                        .modifier(WorkspaceInputSurface())
                        .focused($focusedField, equals: .serviceLocationMainContactGateCode)
                             .submitLabel(.next)
                    }
                    HStack{
                        Text("Dog Name")
                        TextField(
                            "Dog Name",
                            text: $dogName
                        )
                        .modifier(WorkspaceInputSurface())
                        .focused($focusedField, equals: .dogName)
                             .submitLabel(.next)
                    }
                    HStack{
                        Toggle(isOn: $isPreText, label: {
                            Text("Has Pre Text")
                        })
                    }
                    HStack{
                        Text("Notes")
                        TextField(
                            "Notes",
                            text: $contactNotes
                        )
                        .modifier(WorkspaceInputSurface())
                        .focused($focusedField, equals: .contactNotes)
                             .submitLabel(locationHasSeparateContact ? .next : .done)
                    }
                }
                VStack(alignment: .leading, spacing: 10){
                    Text("Service Location Contact")
                        .font(.headline)
                    HStack{
                        Spacer()
                        Toggle(isOn: $locationHasSeparateContact, label: {
                            Text("Use Separate Contact")
                        })
                    }
                    .padding(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 10))
                    if locationHasSeparateContact {
                        HStack{
                            Text("Name")
                            TextField(
                                "Name",
                                text: $serviceLocationMainContactName
                            )
                            .modifier(WorkspaceInputSurface())
                            .focused($focusedField, equals: .serviceLocationMainContactName)
                            .submitLabel(.next)
                        }
                        HStack{
                            Text("Phone Number")
                            TextField(
                                "Phone Number",
                                text: $serviceLocationMainContactPhoneNumber
                            )
                            .modifier(WorkspaceInputSurface())
                            .keyboardType(.namePhonePad)
                            .focused($focusedField, equals: .serviceLocationMainContactPhoneNumber)
                            .submitLabel(.next)
                        }
                        HStack{
                            Text("Email")
                            TextField(
                                "Email",
                                text: $serviceLocationMainContactEmail
                            )
                            .modifier(WorkspaceInputSurface())
                            .keyboardType(.emailAddress)
                            .focused($focusedField, equals: .serviceLocationMainContactEmail)
                            .submitLabel(.next)
                        }
                        
                        HStack{
                            Text("Notes")
                            TextField(
                                "Notes",
                                text: $serviceLocationMainContactNotes
                            )
                            .modifier(WorkspaceInputSurface())
                            .focused($focusedField, equals: .serviceLocationMainContactNotes)
                            .submitLabel(.done)
                        }
                    }
                }
        }
        .modifier(WorkspacePanelSurface())
    }
}

struct NewCustomerSaveControls: View {
    @ObservedObject var customerVM: CustomerViewModel
    let onAdd: () -> Void
    let onCancel: () -> Void

    var body: some View {
        WorkspaceCreateActionBar(cancel: customerVM.newCustomerSaveState == .idle ? onCancel : nil) {
            if customerVM.newCustomerSaveState == .saved {
                Label("Customer added", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.poolGreen)
                    .frame(maxWidth: .infinity)

                Button("Done", action: onCancel)
                    .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
            } else {
                Button(action: onAdd) {
                    if customerVM.newCustomerSaveState == .saving {
                        HStack(spacing: 8) {
                            ProgressView().tint(.white)
                            Text("Adding Customer…")
                        }
                    } else {
                        Label("Add Customer", systemImage: "checkmark")
                    }
                }
                .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                .disabled(customerVM.newCustomerSaveState == .saving)
            }
        }
        .alert(item: $customerVM.newCustomerError) { error in
            Alert(
                title: Text("Couldn’t Add Customer"),
                message: Text(error.message),
                dismissButton: .default(Text("OK"))
            )
        }
        .onChange(of: customerVM.newCustomerSaveState) { state in
            if state == .saved {
                UIAccessibility.post(notification: .announcement, argument: "Customer added")
            }
        }
    }
}
