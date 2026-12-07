//
//  SimpleCompanyInfoView.swift
//  DripDrop
//
//  Created by Michael Espineli on 11/15/25.
//

import Foundation
import SwiftUI
import FirebaseFunctions
import CoreLocation
import Contacts

@MainActor
final class SimpleCompanyInfoViewModel:ObservableObject{
    private var dataService:any ProductionDataServiceProtocol
    init(dataService:any ProductionDataServiceProtocol){
        self.dataService = dataService
    }

    @Published private(set) var postedCompany : Company? = nil
    @Published private(set) var updatedCompany : Company? = nil
    @Published var companyName : String = ""
    @Published var companyEmail : String = ""
    @Published var companyPhoneNumber : String = ""
    @Published var yelpURL : String = ""
    @Published var webURL : String = ""
    @Published var services : [String] = []
    @Published var serviceZipCodes : [String] = []
    @Published var zipCode : String = ""
    @Published private(set) var placemark: CLPlacemark? = nil


    @Published private(set) var edit : Bool = false
    @Published private(set) var externalAccountLink: URL? = nil

    @Published private(set) var totalActiveCustomers: Float = 1
    @Published private(set) var currentActiveCustomers: Float = 0
    @Published var industryTypes:[String] = ["Pool Cleaning","Green To Blue","Filter Cleaning","Salt Cell Cleaning","Leak Detection","Pool Building","Commercial","Residential"]
    @Published var showAlert: Bool = false
    @Published var alertMessage: String = ""
    func onLoad(companyId:String) async throws {
        
        self.totalActiveCustomers = 50
        self.currentActiveCustomers = 25
    }
    func editCompany(_ company:Company){
        self.edit = true
        self.companyName = company.name
        self.companyEmail = company.email
        self.companyPhoneNumber = company.phoneNumber
        self.services = company.services
        self.serviceZipCodes = company.serviceZipCodes
        self.yelpURL = company.yelpURL
        self.webURL = company.websiteURL
        
    }
    func saveChanges(_ company: Company?){
        Task{
            do {
                //Verify Data
                guard let company = company else {
                    print("No Company Found")
                    return
                }
                if companyName == ""{
                    self.alertMessage = "No Company Name"
                    self.showAlert = true
                    print(alertMessage)
                    return
                }
                if companyEmail == ""{
                    self.alertMessage = "No Company Email"
                    self.showAlert = true
                    print(alertMessage)
                    return
                    
                }
                if companyPhoneNumber == ""{
                    if companyPhoneNumber != company.phoneNumber{
                        
                        self.alertMessage = "No Company Phone Number"
                        self.showAlert = true
                        print(alertMessage)
                        return
                    }
                }
                if services == []{
                    
                    self.alertMessage = "No Services Selected"
                    self.showAlert = true
                    print(alertMessage)
                    return
                    
                }
                if serviceZipCodes == []{
                    self.alertMessage = "No Zip Codes Selected"
                    self.showAlert = true
                    print(alertMessage)
                    return
                }
                if webURL == ""{
                    if webURL != company.websiteURL{
                        self.alertMessage = "Web URL Empty"
                        self.showAlert = true
                        print(alertMessage)
                        return
                    }
                }
                if yelpURL == ""{
                    if yelpURL != company.yelpURL{
                        self.alertMessage = "Yelp URL Empty"
                        self.showAlert = true
                        print(alertMessage)
                        return
                    }
                }
                if companyName != company.name{
                    try await dataService.updateCompanyName(companyId: company.id, name: companyName)
                }
                if companyEmail != company.email{
                    try await dataService.updateCompanyEmail(companyId: company.id, email: companyEmail)
                    
                }
                if companyPhoneNumber != company.phoneNumber{
                    try await dataService.updateCompanyPhoneNumber(companyId: company.id, phoneNumber: companyPhoneNumber)
                    
                }
                if services != company.services{
                    try await dataService.updateCompanyServicesOffered(companyId: company.id, servicesOffered: services)
                    
                }
                if serviceZipCodes != company.serviceZipCodes{
                    try await dataService.updateCompanyZipCodes(companyId: company.id, serviceZipCodes: serviceZipCodes)
                    
                }
                if webURL != company.websiteURL{
                    try await dataService.updateCompanyWebUrl(companyId: company.id, websiteUrl: webURL)
                    
                }
                if yelpURL != company.yelpURL{
                    try await dataService.updateCompanyYelpURl(companyId: company.id, yelpURL: yelpURL)
                    
                }
                self.updatedCompany = Company(
                    id: company.id,
                    ownerId: company.ownerId,
                    ownerName: company.ownerName,
                    name: companyName,
                    dateCreated: company.dateCreated,
                    email: companyEmail,
                    phoneNumber: companyPhoneNumber,
                    verified: company.verified,
                    serviceZipCodes: serviceZipCodes,
                    services: services,
                    accountType: company.accountType,
                    paidUntil: company.paidUntil,
                    status: company.status,
                    stripeConnectAccountId: company.stripeConnectAccountId,
                    stripeConnectAccountStatus: company.stripeConnectAccountStatus,
                    yelpURL: yelpURL,
                    websiteURL: webURL
                )
                self.edit = false
            } catch {
                print(error)
            }
        }
    }
    func cancelChanges(){
        self.edit = false
    }
    func setUpStripeAccount(company:Company,user:DBUser) {
        Task{
            do {
                guard let stripeConnectAccountId = company.stripeConnectAccountId, !stripeConnectAccountId.isEmpty else{
                    return
                }
                
                print("--createStripeAccountLink--")
                let data:[String:Any] = [
                    "companyId": company.id,
                    "accountId": stripeConnectAccountId,
                    "stripeVersion": "2023-10-16",
                ]
                let result = try await Functions.functions().httpsCallable("createStripeAccountLink").call(data)
                guard let json = result.data as? [String: Any] else {
                    
                      print("Failed to Parse JSON")
                  return
                }
                guard let accountLink = json["accountLink"] as? String else {
                  // Handle error
                    print("Failed to Get Account Link")
                  return
                }
                guard let url = URL(string: accountLink) else {
                    // Handle error
                      print("Failed to Make URL")
                    return
                  }
                    
                self.externalAccountLink = url
            } catch {
                print(error)
            }
        }
    }
    func getCityFromZip() async throws {
        let geoCoder = CLGeocoder()
        if zipCode != "" && zipCode.count == 5 {
            let placemarkList = try await geoCoder.geocodeAddressString(zipCode)
            if !placemarkList.isEmpty {
                self.placemark = placemarkList.first!
            }
        }
    }
    func addZipToList() async throws {
        //Validate
        if zipCode.count == 5 {
            serviceZipCodes.append(zipCode)
            self.zipCode = ""
            self.placemark = nil
        }
    }

}
struct SimpleCompanyInfoView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @EnvironmentObject private var dataService: ProductionDataService
    @StateObject private var VM: SimpleCompanyInfoViewModel
    @StateObject private var companyVM = CompanyViewModel()

    init(dataService: any ProductionDataServiceProtocol) {
        _VM = StateObject(wrappedValue: SimpleCompanyInfoViewModel(dataService: dataService))
    }

    private var displayedCompany: Company? {
        guard let current = masterDataManager.currentCompany else { return nil }
        return VM.updatedCompany?.id == current.id ? VM.updatedCompany : current
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let company = displayedCompany {
                    WorkspaceIdentityHeader(
                        title: company.name,
                        eyebrow: VM.edit ? "Edit Company Info" : "Company Info",
                        systemImage: "building.2"
                    )

                    if VM.edit {
                        editProfile(company)
                    } else {
                        profile(company)
                    }
                } else {
                    ContentUnavailableView("No Company Selected", systemImage: "building.2")
                }
            }
            .padding(14)
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .background(Color.listColor.ignoresSafeArea())
        .navigationTitle(VM.edit ? "Edit Company Info" : "Company Info")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: masterDataManager.currentCompany?.id) {
            guard let companyID = masterDataManager.currentCompany?.id else { return }

            do {
                try await companyVM.loadCurrentCompany(companyId: companyID)
                try await VM.onLoad(companyId: companyID)
            } catch {
                print(error)
            }
        }
        .task(id: VM.zipCode) {
            try? await VM.getCityFromZip()
        }
        .alert(VM.alertMessage, isPresented: $VM.showAlert) {
            Button("OK", role: .cancel) { }
        }
    }

    @ViewBuilder
    private func profile(_ company: Company) -> some View {
        HStack(spacing: 12) {
            if let urlString = companyVM.imageUrlString, let url = URL(string: urlString) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Image(systemName: "building.2")
                }
                .frame(width: 44, height: 44)
                .clipShape(Circle())
                .accessibilityHidden(true)
            }

            Spacer()

            Button { VM.editCompany(company) } label: {
                Label("Edit Company Info", systemImage: "pencil")
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle())
        }

        SimpleCompanySubView(company: company)

        WorkspacePanel(title: "Subscription", systemImage: "creditcard") {
            WorkspaceDetailField(title: "Account Type", value: company.accountType.rawValue)
            WorkspaceDetailField(title: "Paid Until", value: fullDate(date: company.paidUntil))
            WorkspaceDetailField(
                title: "Active Customers",
                value: "\(VM.currentActiveCustomers.formatted()) / \(VM.totalActiveCustomers.formatted())"
            )
            ProgressView(value: VM.currentActiveCustomers, total: VM.totalActiveCustomers)
                .accessibilityLabel("Active customer capacity")

            NavigationLink(value: Route.editCompanySubscription(dataService: dataService)) {
                Label("Manage Subscription", systemImage: "arrow.up.right")
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle())
        }

        WorkspacePanel(title: "Stripe Connected Account", systemImage: "link") {
            if let url = VM.externalAccountLink {
                Link(destination: url) {
                    Label("Continue Stripe Setup", systemImage: "arrow.up.right")
                }
                .buttonStyle(WorkspaceOutlinedButtonStyle())
            } else {
                switch company.stripeConnectAccountStatus {
                case .connected:
                    WorkspaceDetailField(title: "Account Status", value: "Connected")
                case .failed:
                    WorkspaceDetailField(title: "Account Status", value: "Failed")
                case .notStarted:
                    WorkspaceDetailField(title: "Account Status", value: "Not Started")
                    Button {
                        guard let user = masterDataManager.user else { return }
                        VM.setUpStripeAccount(company: company, user: user)
                    } label: {
                        Label("Set Up Stripe", systemImage: "arrow.up.right")
                    }
                    .buttonStyle(WorkspaceOutlinedButtonStyle())
                }
            }
        }
    }

    @ViewBuilder
    private func editProfile(_ company: Company) -> some View {
        HStack {
            Button("Cancel") { VM.cancelChanges() }
                .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .slate))
            Spacer()
            Button("Save") { VM.saveChanges(company) }
                .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .emerald))
        }

        WorkspacePanel(title: "Contact Details", systemImage: "person.crop.rectangle") {
            editField("Company Name") {
                TextField("Company Name", text: $VM.companyName)
                    .textContentType(.organizationName)
            }
            editField("Email") {
                TextField("Email", text: $VM.companyEmail)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
            }
            editField("Phone Number") {
                TextField("Phone Number", text: $VM.companyPhoneNumber)
                    .textContentType(.telephoneNumber)
                    .keyboardType(.phonePad)
            }
        }

        WorkspacePanel(title: "Services Offered", systemImage: "checklist") {
            ForEach(VM.industryTypes, id: \.self) { service in
                Toggle(service, isOn: Binding(
                    get: { VM.services.contains(service) },
                    set: { selected in
                        if selected {
                            if !VM.services.contains(service) { VM.services.append(service) }
                        } else {
                            VM.services.removeAll { $0 == service }
                        }
                    }
                ))
                .toggleStyle(.switch)
            }
        }

        WorkspacePanel(title: "Service Area", systemImage: "map") {
            HStack(spacing: 8) {
                TextField("ZIP Code", text: $VM.zipCode)
                    .textContentType(.postalCode)
                    .keyboardType(.numberPad)
                    .modifier(WorkspaceInputSurface())

                Button("Add") {
                    Task { try? await VM.addZipToList() }
                }
                .buttonStyle(WorkspaceOutlinedButtonStyle())
                .disabled(VM.zipCode.count != 5)
            }

            if let placemark = VM.placemark, let address = placemark.postalAddress {
                Text("\(address.city), \(address.state)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), alignment: .leading)], spacing: 8) {
                ForEach(VM.serviceZipCodes, id: \.self) { zip in
                    Button {
                        VM.serviceZipCodes.remove(zip)
                    } label: {
                        Label(zip, systemImage: "xmark")
                    }
                    .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .slate))
                    .accessibilityLabel("Remove ZIP code \(zip)")
                }
            }

            if let location = VM.placemark?.location {
                MiniMapView(coordinates: location.coordinate)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }

        WorkspacePanel(title: "Website & Yelp", systemImage: "link") {
            linkField("Website URL", text: $VM.webURL)
            linkField("Yelp URL", text: $VM.yelpURL)
        }
    }

    private func editField<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.medium))
            content()
                .modifier(WorkspaceInputSurface())
        }
    }

    private func linkField(_ title: String, text: Binding<String>) -> some View {
        editField(title) {
            HStack {
                TextField(title, text: text)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                PasteButton(payloadType: String.self) { values in
                    if let value = values.first { text.wrappedValue = value }
                }
            }
        }
    }
}
