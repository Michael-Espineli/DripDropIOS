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
        ZStack {
            Color(.systemGroupedBackground).ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Add Customer")
                            .font(.largeTitle)
                            .bold()
                        Text("Create the customer, first service location, contact, pool, pump, and filter.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)

                    Group {
                        basicInfo
                        serviceLocationView
                    }
                    .disabled(customerVM.newCustomerSaveState != .idle)
                    .onSubmit(advanceFocus)

                    NewCustomerSaveControls(customerVM: customerVM, onAdd: submitCustomer) {
                        dismiss()
                    }
                }
                .padding(16)
            }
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
            Text("Customer Details")
                .font(.title3)
                .bold()
            HStack{
                Text("First Name")
                TextField(
                    "First Name",
                    text: $firstName
                )
                .modifier(PlainTextFieldModifier())
                .focused($focusedField, equals: .firstName)
                     .submitLabel(.next)
            }
            HStack{
                Text("Last Name")
                
                TextField(
                    "Last Name",
                    text: $lastName
                )
                .modifier(PlainTextFieldModifier())
                    .focused($focusedField, equals: .lastName)
                         .submitLabel(.next)
            
            }
            HStack{
                Text("Display as Company")
                Spacer()
                Button(action: {
                    displayAsCompany.toggle()
                }, label: {
                    if displayAsCompany {
                        HStack{
                            Text("Company")
                            Image(systemName: "building.2.fill")
                        }
                        .padding(4)
                        .padding(.horizontal,2)
                        .background(Color.green)
                        .cornerRadius(8)
                        .foregroundColor(Color.white)
                        .padding(8)
                    } else {
                        HStack{
                            Text("Individual")
                            Image(systemName: "person.fill")
                        }
                        .padding(4)
                        .padding(.horizontal,2)
                        .background(Color.red)
                        .foregroundColor(Color.white)
                        .cornerRadius(8)
                        .padding(8)
                    }
                })
            }
            if displayAsCompany {
                HStack{
                    Text("Company Name")
                    
                    TextField(
                        "Company Name",
                        text: $companyName
                    )
                    .padding(3)
                    .background(Color.gray.opacity(0.3))
                    .cornerRadius(3)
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
                .modifier(PlainTextFieldModifier())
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
                .modifier(PlainTextFieldModifier())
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
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
 
    var serviceLocationView: some View {
        VStack(alignment: .leading, spacing: 16){
                
                VStack(alignment: .leading, spacing: 12){
                    Text("Service Location")
                        .font(.title3)
                        .bold()
                    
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
                        .modifier(PlainTextFieldModifier())
                        .focused($focusedField, equals: .serviceLocationMainContactNickName)
                             .submitLabel(.next)
                    }
                    HStack{
                        Text("Gate Code")
                        TextField(
                            "Gate Code",
                            text: $serviceLocationMainContactGateCode
                        )
                        .modifier(PlainTextFieldModifier())
                        .focused($focusedField, equals: .serviceLocationMainContactGateCode)
                             .submitLabel(.next)
                    }
                    HStack{
                        Text("Dog Name")
                        TextField(
                            "Dog Name",
                            text: $dogName
                        )
                        .modifier(PlainTextFieldModifier())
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
                        .modifier(PlainTextFieldModifier())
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
                            .modifier(PlainTextFieldModifier())
                            .focused($focusedField, equals: .serviceLocationMainContactName)
                            .submitLabel(.next)
                        }
                        HStack{
                            Text("Phone Number")
                            TextField(
                                "Phone Number",
                                text: $serviceLocationMainContactPhoneNumber
                            )
                            .modifier(PlainTextFieldModifier())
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
                            .modifier(PlainTextFieldModifier())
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
                            .modifier(PlainTextFieldModifier())
                            .focused($focusedField, equals: .serviceLocationMainContactNotes)
                            .submitLabel(.done)
                        }
                    }
                }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct NewCustomerSaveControls: View {
    @ObservedObject var customerVM: CustomerViewModel
    let onAdd: () -> Void
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if customerVM.newCustomerSaveState == .saved {
                Label("Customer added", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(Color.poolGreen)

                Button(action: onDone) {
                    Text("Done")
                        .modifier(SubmitButtonModifier())
                }
            } else {
                Button(action: onAdd) {
                    if customerVM.newCustomerSaveState == .saving {
                        HStack(spacing: 8) {
                            ProgressView()
                                .accessibilityHidden(true)
                            Text("Adding Customer…")
                        }
                        .modifier(SubmitButtonModifier())
                    } else {
                        Text("Add Customer")
                            .modifier(SubmitButtonModifier())
                    }
                }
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
