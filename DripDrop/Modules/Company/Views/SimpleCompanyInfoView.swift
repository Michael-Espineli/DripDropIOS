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

struct CompanyServiceDraft {
    static let suggestions = [
        "Pool Cleaning", "Green To Blue", "Filter Cleaning", "Salt Cell Cleaning",
        "Leak Detection", "Pool Building", "Commercial", "Residential"
    ]

    private(set) var services: [String]
    var customService = ""

    init(services: [String] = []) {
        self.services = services
    }

    var labels: [String] {
        var seen = Set<String>()
        return services.map(Company.serviceLabel).filter { label in
            !label.isEmpty && seen.insert(Self.key(label)).inserted
        }
    }

    var canAddCustomService: Bool {
        !Self.key(customService).isEmpty && !contains(customService)
    }

    func contains(_ service: String) -> Bool {
        let key = Self.key(service)
        return services.contains { Self.key($0) == key }
    }

    mutating func add(_ service: String) {
        let text = service.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let label = Company.serviceLabel(text)
        guard !label.isEmpty, !contains(label) else { return }
        services.append(label)
    }

    mutating func addCustomService() {
        guard canAddCustomService else { return }
        add(customService)
        customService = ""
    }

    mutating func remove(_ service: String) {
        let key = Self.key(service)
        services.removeAll { Self.key($0) == key }
    }

    private static func key(_ service: String) -> String {
        Company.serviceLabel(service)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .lowercased()
    }
}

@MainActor
final class SimpleCompanyInfoViewModel:ObservableObject{
    private var dataService:any ProductionDataServiceProtocol
    init(dataService:any ProductionDataServiceProtocol){
        self.dataService = dataService
    }

    @Published private(set) var postedCompany : Company? = nil
    @Published var companyName : String = ""
    @Published var companyEmail : String = ""
    @Published var companyPhoneNumber : String = ""
    @Published var yelpURL : String = ""
    @Published var webURL : String = ""
    @Published var serviceDraft = CompanyServiceDraft()
    @Published var serviceZipCodes : [String] = []
    @Published var zipCode : String = ""
    @Published private(set) var placemark: CLPlacemark? = nil


    @Published private var editingCompany: Company?
    @Published private(set) var isSaving = false

    var edit: Bool { editingCompany != nil }
    @Published private(set) var externalAccountLink: URL? = nil

    @Published private(set) var totalActiveCustomers: Float = 1
    @Published private(set) var currentActiveCustomers: Float = 0
    @Published var showAlert: Bool = false
    @Published var alertMessage: String = ""
    func onLoad(companyId:String) async throws {
        
        self.totalActiveCustomers = 50
        self.currentActiveCustomers = 25
    }
    func editCompany(_ company: Company) {
        companyName = company.name
        companyEmail = company.email
        companyPhoneNumber = company.phoneNumber
        serviceDraft = CompanyServiceDraft(services: company.services)
        serviceZipCodes = company.serviceZipCodes
        zipCode = ""
        placemark = nil
        yelpURL = company.yelpURL
        webURL = company.websiteURL
        editingCompany = company
    }

    func saveChanges(companyID: String) async -> Company? {
        guard !isSaving, let company = editingCompany, company.id == companyID else { return nil }

        serviceDraft.addCustomService()
        let companyName = self.companyName
        let companyEmail = self.companyEmail
        let companyPhoneNumber = self.companyPhoneNumber
        let services = serviceDraft.services
        let serviceZipCodes = self.serviceZipCodes
        let webURL = self.webURL
        let yelpURL = self.yelpURL
        if companyName.isEmpty {
            showValidationError("Enter a company name.")
            return nil
        }
        if companyEmail.isEmpty {
            showValidationError("Enter a company email.")
            return nil
        }
        if companyPhoneNumber.isEmpty && companyPhoneNumber != company.phoneNumber {
            showValidationError("Enter a phone number.")
            return nil
        }
        if serviceDraft.labels.isEmpty && services != company.services {
            showValidationError("Add at least one service.")
            return nil
        }
        if serviceZipCodes.isEmpty && serviceZipCodes != company.serviceZipCodes {
            showValidationError("Add at least one ZIP code.")
            return nil
        }
        if webURL.isEmpty && webURL != company.websiteURL {
            showValidationError("Enter a website URL.")
            return nil
        }
        if yelpURL.isEmpty && yelpURL != company.yelpURL {
            showValidationError("Enter a Yelp URL.")
            return nil
        }

        isSaving = true
        defer { isSaving = false }
        do {
            if companyName != company.name {
                try await dataService.updateCompanyName(companyId: company.id, name: companyName)
            }
            if companyEmail != company.email {
                try await dataService.updateCompanyEmail(companyId: company.id, email: companyEmail)
            }
            if companyPhoneNumber != company.phoneNumber {
                try await dataService.updateCompanyPhoneNumber(companyId: company.id, phoneNumber: companyPhoneNumber)
            }
            if services != company.services {
                try await dataService.updateCompanyServicesOffered(companyId: company.id, servicesOffered: services)
            }
            if serviceZipCodes != company.serviceZipCodes {
                try await dataService.updateCompanyZipCodes(companyId: company.id, serviceZipCodes: serviceZipCodes)
            }
            if webURL != company.websiteURL {
                try await dataService.updateCompanyWebUrl(companyId: company.id, websiteUrl: webURL)
            }
            if yelpURL != company.yelpURL {
                try await dataService.updateCompanyYelpURl(companyId: company.id, yelpURL: yelpURL)
            }
            let updatedCompany = try await dataService.getCompany(companyId: company.id)
            if editingCompany?.id == company.id { cancelChanges() }
            return updatedCompany
        } catch {
            showValidationError(error.userFacingMessage)
            return nil
        }
    }

    func cancelChanges() {
        editingCompany = nil
    }

    private func showValidationError(_ message: String) {
        alertMessage = message
        showAlert = true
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
    @StateObject private var VM: SimpleCompanyInfoViewModel
    @StateObject private var companyVM = CompanyViewModel()
    @State private var startEditing: Bool
    private let dataService: any ProductionDataServiceProtocol

    init(dataService: any ProductionDataServiceProtocol, startEditing: Bool = false) {
        self.dataService = dataService
        _startEditing = State(initialValue: startEditing)
        _VM = StateObject(wrappedValue: SimpleCompanyInfoViewModel(dataService: dataService))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let company = masterDataManager.currentCompany {
                    WorkspaceIdentityHeader(
                        title: company.name,
                        eyebrow: VM.edit ? "Edit Company Info" : "Company Info",
                        systemImage: "building.2",
                        imageURL: (companyVM.imageUrlString ?? company.photoUrl).flatMap { URL(string: $0) }
                    )

                    if VM.edit {
                        editProfile(company)
                            .disabled(VM.isSaving)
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
        .toolbar {
            if let company = masterDataManager.currentCompany, masterDataManager.canEditCompanyInfo, !VM.edit {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { VM.editCompany(company) }
                        .accessibilityLabel("Edit Company Info")
                }
            }
        }
        .onChange(of: masterDataManager.currentCompany?.id) { _, _ in
            VM.cancelChanges()
        }
        .task(id: masterDataManager.currentCompany?.id) {
            guard let company = masterDataManager.currentCompany else { return }
            if startEditing {
                startEditing = false
                if masterDataManager.canEditCompanyInfo { VM.editCompany(company) }
            }

            do {
                try await companyVM.loadCurrentCompany(companyId: company.id)
                try await VM.onLoad(companyId: company.id)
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
            Button(VM.isSaving ? "Saving…" : "Save") {
                Task {
                    guard masterDataManager.canEditCompanyInfo,
                          let updated = await VM.saveChanges(companyID: company.id),
                          masterDataManager.currentCompany?.id == updated.id else { return }
                    masterDataManager.currentCompany = updated
                    if let index = masterDataManager.allCompanies.firstIndex(where: { $0.id == updated.id }) {
                        masterDataManager.allCompanies[index] = updated
                    }
                }
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .emerald))
            .disabled(!masterDataManager.canEditCompanyInfo)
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

        serviceOfferings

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

    private var serviceOfferings: some View {
        WorkspacePanel(title: "Services Offered", systemImage: "checklist") {
            ForEach(VM.serviceDraft.labels, id: \.self) { service in
                HStack {
                    Text(service)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button {
                        VM.serviceDraft.remove(service)
                    } label: {
                        Image(systemName: "xmark")
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(service)")
                }
                .padding(.leading, 12)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 8) {
                TextField("Custom service", text: $VM.serviceDraft.customService)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .onSubmit { VM.serviceDraft.addCustomService() }
                    .modifier(WorkspaceInputSurface())

                Button("Add") { VM.serviceDraft.addCustomService() }
                    .buttonStyle(WorkspaceOutlinedButtonStyle())
                    .disabled(!VM.serviceDraft.canAddCustomService)
            }

            Text("Suggested services")
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach(CompanyServiceDraft.suggestions, id: \.self) { service in
                    let selected = VM.serviceDraft.contains(service)
                    Button {
                        VM.serviceDraft.add(service)
                    } label: {
                        Label(service, systemImage: selected ? "checkmark" : "plus")
                    }
                    .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .slate))
                    .disabled(selected)
                    .accessibilityLabel(selected ? "\(service), added" : "Add \(service)")
                }
            }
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
