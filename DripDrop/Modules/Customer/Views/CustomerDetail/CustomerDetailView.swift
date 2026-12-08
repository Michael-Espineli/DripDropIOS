//
//  CustomerDetailView.swift
//  BuisnessSide
//
//  Created by Michael Espineli on 12/1/23.
//

enum customerDetailViewEnum: Int, CaseIterable, Identifiable {
    var id: Int { rawValue }
    case profile
    case location
    case upcomingWork
    case notes
    case serviceHistory
}

extension customerDetailViewEnum {
    
    var title: String {
        switch self {
        case .profile:
            return "Profile"
        case .location:
            return "Location"
        case .upcomingWork:
            return "Operation"
        case .notes:
            return "Notes"
        case .serviceHistory:
            return "History"
        }
    }
    
    var systemImage: String {
        switch self {
        case .profile:
            return "person.circle.fill"
        case .location:
            return "house.fill"
        case .upcomingWork:
            return "wrench.adjustable.fill"
        case .notes:
            return "text.bubble.fill"
        case .serviceHistory:
            return "doc.text"
        }
    }
    var color: Color {
        switch self {
        case .profile:
            return Color.red
        case .location:
            return Color.blue
        case .upcomingWork:
            return Color.purple
        case .notes:
            return Color.orange
        case .serviceHistory:
            return Color.brown
        }
    }
}

import SwiftUI

struct CustomerDetailView: View {
    private enum ScrollAnchor: Hashable {
        case top
    }

    @EnvironmentObject var masterDataManager : MasterDataManager
    @EnvironmentObject var dataService : ProductionDataService
    @EnvironmentObject var VM : CustomerListViewModel
    @EnvironmentObject var customerProfileVM: CustomerProfileViewModel
    private var customer: Customer? {
        VM.customers.first { $0.id == customerId }
    }
    let customerId: String
    @State var selectedCustomer:Customer? = nil
    @State var isLoading:Bool = false
    @State var showEditView:Bool = false
    @State var viewType:customerDetailViewEnum = .location
    

    var body: some View {
        ZStack{
            Color.listColor.ignoresSafeArea()
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    if let customer {
                        VStack(spacing: 12) {
                            customerSummaryHeader(customer)
                                .padding(.top, 14)
                                .id(ScrollAnchor.top)

                            LazyVStack(alignment: .center, pinnedViews: [.sectionHeaders]) {
                                Section {
                                    VStack {
                                        selectedCustomerDetailContent(customer)
                                    }
                                    .padding(.horizontal, 14)
                                } header: {
                                    sectionTitles
                                }
                            }

                            Color.clear.frame(height: 90)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            Image(systemName: "person.crop.circle.badge.questionmark")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 48, height: 48)
                                .background(.thinMaterial, in: Circle())

                            Text("No Customer")
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(.primary)

                            Text("The selected customer could not be loaded.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .padding(14)
                    }
                }
                .clipped()
                .onChange(of: viewType) { _ in
                    proxy.scrollTo(ScrollAnchor.top, anchor: .top)
                }
            }

        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .font(.system(.body , design: .rounded))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: customerId) {
            if let company = masterDataManager.currentCompany {
                customerProfileVM.startUpcomingWorkListeners(
                    companyId: company.id,
                    customerId: customerId
                )
            }
        }
//        .navigationBarBackground()
//        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

extension CustomerDetailView {
    @ViewBuilder
    private func selectedCustomerDetailContent(_ customer: Customer) -> some View {
        switch viewType{
        case .profile:
            CustomerProfileView(
                customerId: customerId
            )
        case .location:
            CustomerLocationView(
                dataService: dataService,
                customerId: customerId
            )
        case .upcomingWork:
            CustomerUpcomingWork(
                dataService: dataService,
                customerId: customerId
            )
        case .notes:
            CustomerUpcomingWork(
                dataService: dataService,
                customerId: customerId,
                mode: .notes
            )
        case .serviceHistory:
            VStack(spacing: 12) {
                CustomerTimelineView(
                    dataService: dataService,
                    customer: customer
                )

                CustomerStopDataDetailView(
                    dataService: dataService,
                    customerId: customerId
                )
                            }
                //Developer Figure out whats better
                //                                CustomerServiceHistoryView(
                //                                    dataService: dataService,
                //                                    customer: customer
                //                                )
        }
    }

    private func customerSummaryHeader(_ customer: Customer) -> some View {
        WorkspaceIdentityHeader(
            title: customerDisplayName(customer),
            eyebrow: customer.active ? "Customer" : "Inactive Customer",
            subtitle: customerSubtitle(customer),
            systemImage: "person.crop.circle",
            compact: true
        )
        .padding(.horizontal, 14)
    }

    var sectionTitles: some View {
        WorkspaceDetailTabBar {
            ForEach(customerDetailViewEnum.allCases) { screen in
                customerDetailTabButton(screen)
            }
        }
    }

    private func customerDetailTabButton(_ screen: customerDetailViewEnum) -> some View {
        let isSelected = viewType == screen

        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                viewType = screen
            }
        } label: {
            HStack(spacing: 7) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: screen.systemImage)
                        .font(.caption.weight(.semibold))

                    if screen == .notes && unresolvedCustomerNotesCount > 0 {
                        Text(unresolvedCustomerNotesCount > 9 ? "9+" : "\(unresolvedCustomerNotesCount)")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.poolRed, in: Capsule())
                            .offset(x: 8, y: -8)
                    }
                }

                Text(screen.title)
            }
            .modifier(WorkspaceDetailTabStyle(isSelected: isSelected))
        }
        .buttonStyle(.plain)
    }

    private var unresolvedCustomerNotesCount: Int {
        customerProfileVM.customerNotes.filter { !($0.resolved ?? false) }.count
    }

    private func customerDisplayName(_ customer: Customer) -> String {
        if customer.displayAsCompany,
           let company = customer.company?.trimmingCharacters(in: .whitespacesAndNewlines),
           !company.isEmpty {
            return company
        }

        let name = [customer.firstName, customer.lastName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        if !name.isEmpty {
            return name
        }

        if hasEmail(customer) {
            return customer.email
        }

        return "Unnamed Customer"
    }

    private func customerSubtitle(_ customer: Customer) -> String {
        let address = customerAddressLine(customer)

        if !address.isEmpty {
            return address
        }

        if let phone = customer.phoneNumber?.trimmingCharacters(in: .whitespacesAndNewlines), !phone.isEmpty {
            return phone
        }

        if hasEmail(customer) {
            return customer.email
        }

        return "No contact details"
    }

    private func customerAddressLine(_ customer: Customer) -> String {
        let street = customer.billingAddress.streetAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let city = customer.billingAddress.city.trimmingCharacters(in: .whitespacesAndNewlines)
        let state = customer.billingAddress.state.trimmingCharacters(in: .whitespacesAndNewlines)
        let zip = customer.billingAddress.zip.trimmingCharacters(in: .whitespacesAndNewlines)
        let cityStateZip = [city, state, zip]
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        return [street, cityStateZip]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    private func hasEmail(_ customer: Customer) -> Bool {
        !customer.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var viewController: some View {
        Picker("", selection: $viewType) {
            ForEach(customerDetailViewEnum.allCases){
                Text($0.title).tag($0)
            }
        }
        .pickerStyle(.segmented)
        .padding(5)
        .background(Color.white)
        .cornerRadius(5)
        .shadow(color: Color.basicFontText, radius: 5)
    }
    var viewController2: some View {
        HStack{
            Spacer()
            ForEach(customerDetailViewEnum.allCases) { category in
                VStack{
                    Button(action: {
                        viewType = category
                    }, label: {
                        Image(systemName: category.systemImage)
                            .font(viewType == category ? .largeTitle : .title)
                            .foregroundColor(viewType == category ? Color.poolGreen : Color.basicFontText)
                            .padding(5)
                    })
                    Text(category.title)
                        .underline(viewType == category,color: Color.accentColor)
                }
                Spacer()
            }
        }
        .padding(5)
        .background(Color.poolBlue)
    }
}
