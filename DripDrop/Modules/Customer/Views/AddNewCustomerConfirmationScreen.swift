//
//  AddNewCustomerConfirmationScreen.swift
//  BuisnessSide
//
//  Created by Michael Espineli on 12/6/23.
//

import SwiftUI
import Contacts
struct AddNewCustomerConfirmationScreen: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var customerVM: CustomerViewModel

    private let contact: CNContact

    init(dataService: any ProductionDataServiceProtocol, contact: CNContact) {
        _customerVM = StateObject(wrappedValue: CustomerViewModel(dataService: dataService))
        self.contact = contact
    }

    @State private var firstName = ""
    @State private var lastName = ""
    @State private var companyName = ""
    @State private var email = ""
    @State private var phoneNumber = ""
    @State private var displayAsCompany = false

    @State private var billingAddressStreetAddress = ""
    @State private var billingAddressCity = ""
    @State private var billingAddressState = ""
    @State private var billingAddressZip = ""

    @State private var serviceLocationAddressStreetAddress = ""
    @State private var serviceLocationAddressCity = ""
    @State private var serviceLocationAddressState = ""
    @State private var serviceLocationAddressZip = ""
    @State private var serviceLocationMainContactName = ""
    @State private var serviceLocationMainContactPhoneNumber = ""
    @State private var serviceLocationMainContactEmail = ""
    @State private var serviceLocationMainContactNotes = ""
    @State private var serviceLocationMainContactGateCode = ""
    @State private var serviceLocationMainContactNickName = ""
    @State private var estimatedTime = "15"
    @State private var dogName = ""
    @State private var contactNotes = ""

    @FocusState private var focusedField: NewCustomerFormLabels?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Confirm Information")
                    .font(.title)
                    .bold()
                VStack(spacing: 16) {
                    basicInfo
                    Divider()
                    billingAddressView
                    Divider()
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
        .interactiveDismissDisabled(customerVM.newCustomerSaveState == .saving)
        .navigationBarBackButtonHidden(customerVM.newCustomerSaveState == .saving)
        .task {
            firstName = contact.givenName
            lastName = contact.familyName
            phoneNumber = contact.phoneNumbers.first?.value.stringValue ?? ""
            email = contact.emailAddresses.first?.value.description ?? ""

            let postalAddress = contact.postalAddresses.first?.value
            billingAddressStreetAddress = postalAddress?.street ?? ""
            billingAddressCity = postalAddress?.city ?? ""
            billingAddressState = postalAddress?.state ?? ""
            billingAddressZip = postalAddress?.postalCode ?? ""
            serviceLocationAddressStreetAddress = billingAddressStreetAddress
            serviceLocationAddressCity = billingAddressCity
            serviceLocationAddressState = billingAddressState
            serviceLocationAddressZip = billingAddressZip
            serviceLocationMainContactName = "\(firstName) \(lastName)"
            serviceLocationMainContactPhoneNumber = phoneNumber
            serviceLocationMainContactEmail = email
        }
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
            focusedField = .billingAddressStreetAddress
        case .billingAddressStreetAddress:
            focusedField = .billingAddressCity
        case .billingAddressCity:
            focusedField = .billingAddressState
        case .billingAddressState:
            focusedField = .billingAddressZip
        case .billingAddressZip:
            focusedField = .serviceLocationMainContactNickName
        case .serviceLocationMainContactNickName:
            focusedField = .serviceLocationMainContactGateCode
        case .serviceLocationMainContactGateCode:
            focusedField = .dogName
        case .dogName:
            focusedField = .estimatedTime
        case .estimatedTime:
            focusedField = .contactNotes
        case .contactNotes:
            focusedField = .serviceLocationAddressStreetAddress
        case .serviceLocationAddressStreetAddress:
            focusedField = .serviceLocationAddressCity
        case .serviceLocationAddressCity:
            focusedField = .serviceLocationAddressState
        case .serviceLocationAddressState:
            focusedField = .serviceLocationAddressZip
        case .serviceLocationAddressZip:
            focusedField = .serviceLocationMainContactName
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

        let billingFields = [billingAddressStreetAddress, billingAddressCity, billingAddressState, billingAddressZip]
        let serviceFields = [serviceLocationAddressStreetAddress, serviceLocationAddressCity, serviceLocationAddressState, serviceLocationAddressZip]
        guard billingFields.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            customerVM.showNewCustomerError("Complete the billing street address, city, state, and ZIP code.")
            return
        }
        guard serviceFields.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            customerVM.showNewCustomerError("Complete the service location street address, city, state, and ZIP code.")
            return
        }
        guard let time = Int(estimatedTime.trimmingCharacters(in: .whitespacesAndNewlines)), time > 0 else {
            customerVM.showNewCustomerError("Enter the estimated time as a positive whole number of minutes.")
            return
        }
        let locationEmail = serviceLocationMainContactEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard locationEmail.isEmpty || isValidEmail(locationEmail) else {
            customerVM.showNewCustomerError("Enter a valid email address for the service location contact.")
            return
        }

        let customerId = UUID().uuidString
        let fullName = displayAsCompany ? companyName : "\(firstName) \(lastName)"
        focusedField = nil
        customerVM.submitNewCustomer(
            companyId: companyId,
            customer: Customer(
                id: customerId,
                firstName: firstName.trimmingCharacters(in: .whitespacesAndNewlines),
                lastName: lastName.trimmingCharacters(in: .whitespacesAndNewlines),
                email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                billingAddress: Address(
                    streetAddress: billingAddressStreetAddress,
                    city: billingAddressCity,
                    state: billingAddressState,
                    zip: billingAddressZip,
                    latitude: 0,
                    longitude: 0
                ),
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
                address: Address(
                    streetAddress: serviceLocationAddressStreetAddress,
                    city: serviceLocationAddressCity,
                    state: serviceLocationAddressState,
                    zip: serviceLocationAddressZip,
                    latitude: 0,
                    longitude: 0
                ),
                gateCode: serviceLocationMainContactGateCode,
                dogName: [dogName],
                estimatedTime: time,
                mainContact: Contact(
                    id: UUID().uuidString,
                    name: serviceLocationMainContactName,
                    phoneNumber: serviceLocationMainContactPhoneNumber,
                    email: locationEmail,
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
                preText: false,
                isActive: true
            )
        )
    }

    var basicInfo: some View {
        VStack{
            HStack{
                Text("First Name")
                    .font(.headline)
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
                    .font(.headline)
                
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
                        .font(.headline)
                    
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
                    .font(.headline)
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
                    .font(.headline)
                TextField(
                    "Email",
                    text: $email
                )
                .modifier(PlainTextFieldModifier())
                .keyboardType(.emailAddress)
                .focused($focusedField, equals: .email)
                     .submitLabel(.next)
            }
        }

    }
    
    var billingAddressView: some View {
        VStack{
                //----------------------------------------
                //Add Back in During Roll out of Phase 2
                //----------------------------------------

//            AddressSearchBar(dataService: dataService, address: $testAddress)
            HStack{
                Text("Billing Address")
                    .font(.title)
                Spacer()
            }
            HStack{
                TextField(
                    "Street Address",
                    text: $billingAddressStreetAddress
                )
                .modifier(PlainTextFieldModifier())
                .focused($focusedField, equals: .billingAddressStreetAddress)
                     .submitLabel(.next)
            }
            HStack{
                TextField(
                    "City",
                    text: $billingAddressCity
                )
                .modifier(PlainTextFieldModifier())
                .focused($focusedField, equals: .billingAddressCity)
                     .submitLabel(.next)
                TextField(
                    "State",
                    text: $billingAddressState
                )
                .modifier(PlainTextFieldModifier())
                .focused($focusedField, equals: .billingAddressState)
                     .submitLabel(.next)
                TextField(
                    "Zip",
                    text: $billingAddressZip
                )
                .modifier(PlainTextFieldModifier())
                .focused($focusedField, equals: .billingAddressZip)
                .keyboardType(.decimalPad)
                .submitLabel(.next)
            }
        }
    }
    
    var serviceLocationView: some View {
        VStack{
            VStack{
                Text("Service Location Info")
                VStack{
                    HStack{
                        Text("Nick Name")
                            .font(.headline)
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
                            .font(.headline)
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
                            .font(.headline)
                        TextField(
                            "Dog Name",
                            text: $dogName
                        )
                        .modifier(PlainTextFieldModifier())
                        .focused($focusedField, equals: .dogName)
                             .submitLabel(.next)
                    }
                    HStack{
                        Text("Estimated Time")
                            .font(.headline)
                        TextField(
                            "Estimated Time",
                            text: $estimatedTime
                        )
                        .modifier(PlainTextFieldModifier())
                        .focused($focusedField, equals: .estimatedTime)
                             .submitLabel(.next)
                    }
                    HStack{
                        Text("Notes")
                            .font(.headline)
                        TextField(
                            "Notes",
                            text: $contactNotes
                        )
                        .modifier(PlainTextFieldModifier())
                        .focused($focusedField, equals: .contactNotes)
                             .submitLabel(.next)
                    }
                }
                VStack{
                    Text("Service Location")
                        .font(.title)
                    HStack{
                        Spacer()

                        Button(action: {
                            serviceLocationAddressStreetAddress = billingAddressStreetAddress
                            serviceLocationAddressCity = billingAddressCity
                            serviceLocationAddressState = billingAddressState
                            serviceLocationAddressZip = billingAddressZip
                        }, label: {
                            Text("Use Billing Address")
                        })
                        .modifier(AddButtonModifier())
                    }
                    .padding(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 10))
                    HStack{
                        TextField(
                            "Street Address",
                            text: $serviceLocationAddressStreetAddress
                        )
                        .modifier(PlainTextFieldModifier())
                        .focused($focusedField, equals: .serviceLocationAddressStreetAddress)
                             .submitLabel(.next)
                    }
                    HStack{

                        TextField(
                            "City",
                            text: $serviceLocationAddressCity
                        )
                        .modifier(PlainTextFieldModifier())
                        .focused($focusedField, equals: .serviceLocationAddressCity)
                             .submitLabel(.next)
                        TextField(
                            "State",
                            text: $serviceLocationAddressState
                        )
                        .modifier(PlainTextFieldModifier())
                        .focused($focusedField, equals: .serviceLocationAddressState)
                             .submitLabel(.next)
                        TextField(
                            "Zip",
                            text: $serviceLocationAddressZip
                        )
                        .modifier(PlainTextFieldModifier())
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .serviceLocationAddressZip)
                             .submitLabel(.next)
                    }
                }
                VStack{
                    Text("Service Location Contact")
                        .font(.headline)
                    HStack{
                        Spacer()
                        Button(action: {
                            serviceLocationMainContactName = firstName + " " + lastName
                            serviceLocationMainContactPhoneNumber = phoneNumber
                            serviceLocationMainContactEmail = email

                        }, label: {
                            Text("Use Main Contact")

                        })
                        .modifier(AddButtonModifier())
                    }
                    .padding(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 10))
                    HStack{
                        Text("Name")
                            .font(.headline)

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
                            .font(.headline)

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
                            .font(.headline)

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
                        Text("notes")
                            .font(.headline)

                        TextField(
                            "notes",
                            text: $serviceLocationMainContactNotes
                        )
                        .modifier(PlainTextFieldModifier())
                        .focused($focusedField, equals: .serviceLocationMainContactNotes)
                             .submitLabel(.done)

                    }
                }
            }
        }
    }
}
