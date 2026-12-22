//
//  TechnicianPayrollInfoView.swift
//  DripDrop
//
//  Created by Michael Espineli on 5/22/26.
//

import SwiftUI
import UniformTypeIdentifiers
import FirebaseFirestore
import FirebaseFirestoreSwift

enum TechnicianPayrollInfoFilter: String, CaseIterable, Identifiable {
    case outstanding = "Outstanding"
    case approved = "Approved"
    case paid = "Paid"
    case all = "All"

    var id: String { rawValue }
}

@MainActor
final class TechnicianPayrollInfoViewModel: ObservableObject {

    @Published var lineItems: [TechnicianPayLineItem] = []
    @Published var yearPaidItems: [TechnicianPayLineItem] = []
    @Published var statements: [TechnicianPayStatement] = []
    @Published var rates: [TechnicianRate] = []
    @Published var workTypes: [CompanyWorkType] = []

    @Published var selectedFilter: TechnicianPayrollInfoFilter = .outstanding

    @Published var startDate: Date
    @Published var endDate: Date

    @Published var isLoading: Bool = false
    @Published var showAlert: Bool = false
    @Published var alertMessage: String = ""

    let companyId: String
    let companyUser: CompanyUser
    let dataService: any ProductionDataServiceProtocol

    private var hasLoaded = false

    init(
        companyId: String,
        companyUser: CompanyUser,
        dataService: any ProductionDataServiceProtocol
    ) {
        self.companyId = companyId
        self.companyUser = companyUser
        self.dataService = dataService

        let today = Date()
        self.startDate = Calendar.current.date(byAdding: .day, value: -30, to: today) ?? today
        self.endDate = today
    }

    var technicianId: String {
        companyUser.userId
    }

    var filteredLineItems: [TechnicianPayLineItem] {
        let userItems = lineItems.filter {
            $0.technicianId == technicianId && $0.completedDate >= startDate && $0.completedDate <= endDate
        }

        let filtered: [TechnicianPayLineItem]

        switch selectedFilter {
        case .outstanding:
            filtered = userItems.filter {
                $0.calculationStatus == .pending ||
                $0.calculationStatus == .calculated ||
                $0.calculationStatus == .needsReview ||
                $0.calculationStatus == .adjusted
            }

        case .approved:
            filtered = userItems.filter {
                $0.calculationStatus == .approved
            }

        case .paid:
            filtered = userItems.filter {
                $0.calculationStatus == .paid
            }

        case .all:
            filtered = userItems
        }

        return filtered.sorted {
            if $0.completedDate == $1.completedDate {
                return ($0.workTypeName ?? "") < ($1.workTypeName ?? "")
            }

            return $0.completedDate > $1.completedDate
        }
    }

    var userStatements: [TechnicianPayStatement] {
        statements
            .filter { $0.technicianId == technicianId }
            .sorted {
                if $0.startDate == $1.startDate {
                    return $0.createdAt > $1.createdAt
                }

                return $0.startDate > $1.startDate
            }
    }

    var currentRates: [TechnicianRate] {
        let now = Date()

        return rates
            .filter {
                $0.technicianId == technicianId &&
                [RateStatus.active, .scheduled, .expired].contains($0.status) &&
                $0.effectiveStartDate <= now &&
                ($0.effectiveEndDate == nil || $0.effectiveEndDate! >= now)
            }
            .sorted {
                workTypeName(for: $0) < workTypeName(for: $1)
            }
    }

    var recentRateHistory: [TechnicianRate] {
        rates
            .filter { $0.technicianId == technicianId }
            .sorted { $0.effectiveStartDate > $1.effectiveStartDate }
    }

    var outstandingTotalCents: Int {
        lineItems
            .filter {
                $0.technicianId == technicianId && $0.completedDate >= startDate && $0.completedDate <= endDate &&
                (
                    $0.calculationStatus == .pending ||
                    $0.calculationStatus == .calculated ||
                    $0.calculationStatus == .needsReview ||
                    $0.calculationStatus == .adjusted
                )
            }
            .reduce(0) { $0 + $1.totalAmountCents }
    }

    var approvedTotalCents: Int {
        lineItems
            .filter {
                $0.technicianId == technicianId && $0.completedDate >= startDate && $0.completedDate <= endDate &&
                $0.calculationStatus == .approved
            }
            .reduce(0) { $0 + $1.totalAmountCents }
    }

    var paidTotalCents: Int {
        lineItems
            .filter {
                $0.technicianId == technicianId && $0.completedDate >= startDate && $0.completedDate <= endDate &&
                $0.calculationStatus == .paid
            }
            .reduce(0) { $0 + $1.totalAmountCents }
    }

    var yearToDatePaidCents: Int {
        let yearStart = Calendar.current.date(
            from: Calendar.current.dateComponents([.year], from: Date())
        ) ?? Date()

        return yearPaidItems
            .filter {
                $0.technicianId == technicianId &&
                $0.calculationStatus == .paid &&
                ($0.paidAt ?? $0.completedDate) >= yearStart
            }
            .reduce(0) { $0 + $1.totalAmountCents }
    }

    func load(forceRefresh: Bool = false) async {
        guard forceRefresh || !hasLoaded else { return }

        isLoading = true
        defer {
            isLoading = false
            hasLoaded = true
        }

        do {
            let ytdStart = Calendar.current.date(
                from: Calendar.current.dateComponents([.year], from: Date())
            ) ?? startDate

            let lineItemStartDate = min(startDate, ytdStart)

            async let lineItemsTask = dataService.fetchTechnicianPayLineItems(
                companyId: companyId,
                startDate: lineItemStartDate,
                endDate: endDate
            )

            async let statementsTask = dataService.fetchTechnicianPayStatements(
                companyId: companyId,
                startDate: lineItemStartDate,
                endDate: endDate
            )

            async let ratesTask = dataService.fetchTechnicianRates(
                companyId: companyId,
                technicianId: technicianId
            )

            async let workTypesTask = dataService.fetchCompanyWorkTypes(
                companyId: companyId
            )

            async let yearPaidTask = dataService.fetchTechnicianPaidLineItems(companyId: companyId, technicianId: technicianId, startDate: ytdStart, endDate: Date())
            yearPaidItems = try await yearPaidTask
            lineItems = try await lineItemsTask
            statements = try await statementsTask
            rates = try await ratesTask
            workTypes = try await workTypesTask

        } catch {
            alertMessage = "Could not load technician payroll info. \(error.userFacingMessage)"
            showAlert = true
        }
    }

    func workTypeName(for rate: TechnicianRate) -> String {
        if rate.payBasis == .technicianHourly {
            return "Hourly Rate"
        }

        guard let workTypeId = rate.workTypeId else {
            return "No Pay Type"
        }

        return workTypes.first(where: { $0.id == workTypeId })?.name ?? "Missing Pay Type"
    }

    func workTypeIcon(for rate: TechnicianRate) -> String {
        if rate.payBasis == .technicianHourly {
            return "clock"
        }

        guard let workTypeId = rate.workTypeId,
              let workType = workTypes.first(where: { $0.id == workTypeId }) else {
            return "exclamationmark.triangle"
        }

        return workType.displayIconName
    }
}

struct TechnicianPayrollInfoView: View {

    @StateObject private var viewModel: TechnicianPayrollInfoViewModel

    init(
        companyId: String,
        companyUser: CompanyUser,
        dataService: any ProductionDataServiceProtocol
    ) {
        _viewModel = StateObject(
            wrappedValue: TechnicianPayrollInfoViewModel(
                companyId: companyId,
                companyUser: companyUser,
                dataService: dataService
            )
        )
    }

    @EnvironmentObject private var masterDataManager: MasterDataManager
    var body: some View {
        Group {
            if viewModel.companyUser.userId == masterDataManager.user?.id {
                TechnicianPaysheetView(companyId: viewModel.companyId).id(viewModel.companyId + viewModel.companyUser.userId)
            } else { managementBody }
        }
    }
    private var managementBody: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    NavigationLink("Time Clock and Work Logs") { WorkLogIn(dataService: viewModel.dataService) }
                    TechnicianPayRequestSection(companyId: viewModel.companyId, workTypes: viewModel.workTypes)
                    payrollInfoHeaderCard
                    payrollDateRangeCard
                    payrollSummaryCard
                    payrollFilterCard
                    payrollLineItemsCard
                    payrollStatementsCard
                    payrollCurrentRatesCard
                    payrollHistoryCard
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle("Payroll Info")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.load()
        }
        .refreshable {
            await viewModel.load(forceRefresh: true)
        }
        .overlay {
            if viewModel.isLoading {
                ProgressView("Loading payroll...")
                    .padding()
                    .background(.thinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .alert("Payroll Info", isPresented: $viewModel.showAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(viewModel.alertMessage)
        }
    }

    private var payrollInfoHeaderCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "person.text.rectangle")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.poolBlue)
                    .frame(width: 44, height: 44)
                    .background(Color.poolBlue.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 5) {
                    Text(viewModel.companyUser.payrollDisplayName)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    Text("\(viewModel.companyUser.workerType.rawValue) • \(viewModel.companyUser.status.rawValue)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            Text("Review pay lines, statements, rates, and history for this team member.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var payrollDateRangeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            payrollSectionHeader("Pay Period", systemImage: "calendar")

            rowContainer {
                DatePicker(
                    "Start",
                    selection: $viewModel.startDate,
                    displayedComponents: .date
                )
                .font(.subheadline.weight(.semibold))
            }

            rowContainer {
                DatePicker(
                    "End",
                    selection: $viewModel.endDate,
                    displayedComponents: .date
                )
                .font(.subheadline.weight(.semibold))
            }

            Button {
                Task {
                    await viewModel.load(forceRefresh: true)
                }
            } label: {
                HStack {
                    Image(systemName: "arrow.clockwise")
                    Text("Load Date Range")
                    Spacer()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Color.poolBlue, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)

            Text("Line items and statements are shown for this date range. Year-to-date uses the current calendar year.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var payrollSummaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            payrollSectionHeader("Summary", systemImage: "chart.bar")

            LazyVGrid(columns: summaryColumns, spacing: 8) {
                payrollSummaryTile(
                    title: "Outstanding",
                    value: TechnicianPayrollMoneyFormatter.money(viewModel.outstandingTotalCents),
                    systemImage: "clock.badge.exclamationmark",
                    tint: .orange
                )
                payrollSummaryTile(
                    title: "Approved",
                    value: TechnicianPayrollMoneyFormatter.money(viewModel.approvedTotalCents),
                    systemImage: "checkmark.circle",
                    tint: .poolGreen
                )
                payrollSummaryTile(
                    title: "Paid",
                    value: TechnicianPayrollMoneyFormatter.money(viewModel.paidTotalCents),
                    systemImage: "dollarsign.circle",
                    tint: .poolBlue
                )
                payrollSummaryTile(
                    title: "YTD Paid",
                    value: TechnicianPayrollMoneyFormatter.money(viewModel.yearToDatePaidCents),
                    systemImage: "chart.line.uptrend.xyaxis",
                    tint: .primary
                )
            }
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var payrollFilterCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            payrollSectionHeader("Pay Lines", systemImage: "line.3.horizontal.decrease.circle")

            Picker("Pay Lines", selection: $viewModel.selectedFilter) {
                ForEach(TechnicianPayrollInfoFilter.allCases) { filter in
                    Text(filter.rawValue).tag(filter)
                }
            }
            .pickerStyle(.segmented)
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    @ViewBuilder
    private var payrollLineItemsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            payrollSectionHeader("Pay Line Items", systemImage: "list.bullet.rectangle")

            if viewModel.filteredLineItems.isEmpty {
                payrollEmptyState(
                    title: "No Pay Lines",
                    message: "No pay line items match this filter.",
                    systemImage: "list.bullet.rectangle"
                )
            } else {
                VStack(spacing: 8) {
                    ForEach(viewModel.filteredLineItems) { item in
                        rowContainer {
                            TechnicianPayrollLineItemRow(lineItem: item)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var payrollStatementsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            payrollSectionHeader("Pay Statements", systemImage: "doc.text")

            if viewModel.userStatements.isEmpty {
                payrollEmptyState(
                    title: "No Statements",
                    message: "No pay statements found for this technician.",
                    systemImage: "doc.text"
                )
            } else {
                VStack(spacing: 8) {
                    ForEach(viewModel.userStatements.prefix(5)) { statement in
                        NavigationLink {
                            TechnicianPayStatementDetailView(
                                statement: statement,
                                currentUserId: viewModel.companyUser.userId,
                                dataService: viewModel.dataService
                            )
                        } label: {
                            rowContainer {
                                TechnicianPayrollStatementRow(statement: statement)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Text("Shows recent statements for this technician.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var payrollCurrentRatesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            payrollSectionHeader("Current Rates", systemImage: "tablecells")

            if viewModel.currentRates.isEmpty {
                payrollEmptyState(
                    title: "No Current Rates",
                    message: "This technician does not have active rates.",
                    systemImage: "tablecells"
                )
            } else {
                VStack(spacing: 8) {
                    ForEach(viewModel.currentRates) { rate in
                        rowContainer {
                            TechnicianPayrollRateRow(
                                rate: rate,
                                workTypeName: viewModel.workTypeName(for: rate),
                                workTypeIcon: viewModel.workTypeIcon(for: rate)
                            )
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var payrollHistoryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            payrollSectionHeader("History", systemImage: "clock.arrow.circlepath")

            NavigationLink {
                TechnicianPayrollHistoryDetailView(
                    companyUser: viewModel.companyUser,
                    rates: viewModel.recentRateHistory,
                    workTypes: viewModel.workTypes
                )
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(.thinMaterial, in: Circle())

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Rate History")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)

                        Text("View previous rates, raises, scheduled rates, and notes.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

                    Spacer()

                    Text("\(viewModel.recentRateHistory.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(.thinMaterial, in: Capsule())

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(12)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var summaryColumns: [GridItem] {
        [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
        ]
    }

    private func payrollSectionHeader(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.headline.weight(.semibold))
            .foregroundStyle(.primary)
    }

    private func rowContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func payrollSummaryTile(title: String, value: String, systemImage: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(tint)

            Text(value)
                .font(.headline.weight(.bold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func payrollEmptyState(title: String, message: String, systemImage: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.secondary)

            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var technicianSection: some View {
        Section("Technician") {
            TechnicianPayrollDetailRow(
                title: "Name",
                value: viewModel.companyUser.payrollDisplayName
            )

            TechnicianPayrollDetailRow(
                title: "Worker Type",
                value: viewModel.companyUser.workerType.rawValue
            )

            TechnicianPayrollDetailRow(
                title: "Status",
                value: viewModel.companyUser.status.rawValue
            )

        }
    }

    private var dateRangeSection: some View {
        Section {
            DatePicker(
                "Start",
                selection: $viewModel.startDate,
                displayedComponents: .date
            )

            DatePicker(
                "End",
                selection: $viewModel.endDate,
                displayedComponents: .date
            )

            Button {
                Task {
                    await viewModel.load(forceRefresh: true)
                }
            } label: {
                Label("Load Date Range", systemImage: "arrow.clockwise")
            }
        } header: {
            Text("Date Range")
        } footer: {
            Text("Line items and statements are shown for this date range. Year-to-date uses the current calendar year.")
        }
    }

    private var summarySection: some View {
        Section("Summary") {
            TechnicianPayrollSummaryRow(
                title: "Outstanding",
                value: TechnicianPayrollMoneyFormatter.money(viewModel.outstandingTotalCents),
                systemImage: "clock.badge.exclamationmark"
            )

            TechnicianPayrollSummaryRow(
                title: "Approved",
                value: TechnicianPayrollMoneyFormatter.money(viewModel.approvedTotalCents),
                systemImage: "checkmark.circle"
            )

            TechnicianPayrollSummaryRow(
                title: "Paid",
                value: TechnicianPayrollMoneyFormatter.money(viewModel.paidTotalCents),
                systemImage: "dollarsign.circle"
            )

            TechnicianPayrollSummaryRow(
                title: "Year To Date Paid",
                value: TechnicianPayrollMoneyFormatter.money(viewModel.yearToDatePaidCents),
                systemImage: "chart.line.uptrend.xyaxis"
            )
        }
    }

    private var filterSection: some View {
        Section {
            Picker("Pay Lines", selection: $viewModel.selectedFilter) {
                ForEach(TechnicianPayrollInfoFilter.allCases) { filter in
                    Text(filter.rawValue).tag(filter)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var lineItemsSection: some View {
        Section {
            if viewModel.filteredLineItems.isEmpty {
                ContentUnavailableView(
                    "No Pay Lines",
                    systemImage: "list.bullet.rectangle",
                    description: Text("No pay line items match this filter.")
                )
            } else {
                ForEach(viewModel.filteredLineItems) { item in
                    TechnicianPayrollLineItemRow(lineItem: item)
                }
            }
        } header: {
            Text("Pay Line Items")
        }
    }

    private var statementsSection: some View {
        Section {
            if viewModel.userStatements.isEmpty {
                ContentUnavailableView(
                    "No Statements",
                    systemImage: "doc.text",
                    description: Text("No pay statements found for this technician.")
                )
            } else {
                ForEach(viewModel.userStatements.prefix(5)) { statement in
                    NavigationLink {
                        TechnicianPayStatementDetailView(
                            statement: statement,
                            currentUserId: viewModel.companyUser.userId,
                            dataService: viewModel.dataService
                        )
                    } label: {
                        TechnicianPayrollStatementRow(statement: statement)
                    }
                }
            }
        } header: {
            Text("Pay Statements")
        } footer: {
            Text("Shows recent statements for this technician.")
        }
    }

    private var currentRatesSection: some View {
        Section {
            if viewModel.currentRates.isEmpty {
                ContentUnavailableView(
                    "No Current Rates",
                    systemImage: "tablecells",
                    description: Text("This technician does not have active rates.")
                )
            } else {
                ForEach(viewModel.currentRates) { rate in
                    TechnicianPayrollRateRow(
                        rate: rate,
                        workTypeName: viewModel.workTypeName(for: rate),
                        workTypeIcon: viewModel.workTypeIcon(for: rate)
                    )
                }
            }
        } header: {
            Text("Current Rates")
        }
    }

    private var payrollHistoryNavigationSection: some View {
        Section {
            NavigationLink {
                TechnicianPayrollHistoryDetailView(
                    companyUser: viewModel.companyUser,
                    rates: viewModel.recentRateHistory,
                    workTypes: viewModel.workTypes
                )
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Rate History")
                            .font(.headline)

                        Text("View previous rates, raises, scheduled rates, and notes.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text("\(viewModel.recentRateHistory.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(.thinMaterial, in: Capsule())
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text("History")
        }
    }
}

// MARK: - Rows

struct TechnicianPayrollSummaryRow: View {
    var title: String
    var value: String
    var systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .frame(width: 28)

            Text(title)

            Spacer()

            Text(value)
                .fontWeight(.semibold)
        }
    }
}

struct TechnicianPayrollDetailRow: View {
    var title: String
    var value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .foregroundStyle(.secondary)

            Spacer()

            Text(value.isEmpty ? "-" : value)
                .fontWeight(.semibold)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct TechnicianPayrollLineItemRow: View {
    var lineItem: TechnicianPayLineItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(lineItem.workTypeName ?? "Missing Pay Type")
                        .font(.headline)

                    Text(sourceText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                Text(TechnicianPayrollMoneyFormatter.money(lineItem.totalAmountCents))
                    .font(.headline)
            }

            HStack {
                Text(lineItem.calculationStatus.title)
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.thinMaterial)
                    .clipShape(Capsule())

                Spacer()

                Text(TechnicianPayrollDateFormatter.shortDate(lineItem.completedDate))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Text("Rate: \(TechnicianPayrollMoneyFormatter.money(lineItem.rateAmountCents))")
                Spacer()
                Text("Qty: \(quantityText)")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            if let notes = lineItem.notes,
               !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(notes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }

    private var sourceText: String {
        var parts: [String] = []

        parts.append(lineItem.source.rawValue)

        if let serviceStopId = lineItem.serviceStopId {
            parts.append(serviceStopId)
        }

        if let taskId = lineItem.serviceStopTaskId {
            parts.append(taskId)
        }

        return parts.joined(separator: " • ")
    }

    private var quantityText: String {
        switch lineItem.quantityUnit {
        case .minutes:
            return "\(Int(lineItem.quantity)) min"
        case .hours:
            return "\(lineItem.quantity) hr"
        case .each:
            return "\(Int(lineItem.quantity))"
        case .bodyOfWater:
            return "\(Int(lineItem.quantity)) BOW"
        case .serviceLocation:
            return "\(Int(lineItem.quantity)) loc"
        case .percent:
            return "\(lineItem.quantity)%"
        }
    }
}

struct TechnicianPayrollStatementRow: View {
    var statement: TechnicianPayStatement

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(TechnicianPayrollDateFormatter.shortDate(statement.startDate)) - \(TechnicianPayrollDateFormatter.shortDate(statement.endDate))")
                    .font(.headline)

                Spacer()

                Text(TechnicianPayrollMoneyFormatter.money(statement.totalCents))
                    .font(.headline)
            }

            HStack {
                Text(statement.status.title)
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.thinMaterial)
                    .clipShape(Capsule())

                Spacer()

                Text("\(statement.lineItemIds.count) item(s)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }
}

struct TechnicianPayrollRateRow: View {
    var rate: TechnicianRate
    var workTypeName: String
    var workTypeIcon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: workTypeIcon)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 3) {
                    Text(workTypeName)
                        .font(.headline)

                    Text("\(rate.payBasis.title) • \(rate.rateType.title)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(TechnicianPayrollMoneyFormatter.money(rate.amountCents))
                    .font(.headline)
            }

            HStack {
                Text(rate.status.title)
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.thinMaterial)
                    .clipShape(Capsule())

                Spacer()

                Text(rateDateRangeText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let reason = rate.reason,
               !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }

    private var rateDateRangeText: String {
        let start = TechnicianPayrollDateFormatter.shortDate(rate.effectiveStartDate)

        if let end = rate.effectiveEndDate {
            return "\(start) - \(TechnicianPayrollDateFormatter.shortDate(end))"
        }

        return "\(start) - Present"
    }
}

// MARK: - Formatters

enum TechnicianPayrollMoneyFormatter {
    static func money(_ cents: Int) -> String {
        let dollars = Double(cents) / 100.0

        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 2

        return formatter.string(from: NSNumber(value: dollars)) ?? "$0.00"
    }
}

enum TechnicianPayrollDateFormatter {
    static func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        TechnicianPayrollInfoView(
            companyId: "com_mock_company",
            companyUser: CompanyUser(
                id: "comp_user_mock",
                userId: "usr_marco",
                userName: "Marco",
                roleId: "role_tech",
                roleName: "Technician",
                dateCreated: Date(),
                status: .active,
                workerType: .employee,
                linkedCompanyId: nil,
                linkedCompanyName: nil
            ),
            dataService: MockDataService()
        )
    }
}

private struct TechnicianPayRequest: Decodable, Identifiable {
    var id: String
    var type: String
    var status: String
    var amountCents: Int
    var counterAmountCents: Int?
    var payTypeName: String?
    var reason: String
    var decisionReason: String?
    var effectiveStartDate: Date?
    var createdAt: Date?
}
struct TechnicianPayRequestSection: View {
    let companyId: String
    let workTypes: [CompanyWorkType]
    var initialRequestType = "rateChange"
    var ownPayChoices: [OwnPaysheet.PayLine] = []
    var initialPayLineItemId = ""
    var initialReason = ""
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @State private var requests: [TechnicianPayRequest] = []
    @State private var type = "rateChange"
    @State private var payTypeId = ""
    @State private var basis = "serviceStop"
    @State private var amount = ""
    @State private var reason = ""
    @State private var payLineItemId = ""
    @State private var effectiveDate = Date()
    @State private var isSaving = false
    @State private var message = ""
    @State private var showForm = false
    private var personalPayTypes: [OwnPaysheet.PayLine] {
        var seen = Set(workTypes.map(\.id))
        return ownPayChoices.filter { !$0.payTypeId.isEmpty && seen.insert($0.payTypeId).inserted }
    }
    private var requestCents: Int? {
        guard let value = Double(amount), value.isFinite, value >= 0, value < Double(Int.max) / 100 else { return nil }
        return Int((value * 100).rounded())
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                WorkspaceSectionHeading(title: "Pay Requests", systemImage: "doc.badge.plus")
                Spacer(minLength: 8)
                Button("Refresh") { Task { await load() } }
                    .font(.caption)
                    .disabled(isSaving)
            }
            Button(showForm ? "Hide Request Form" : "Request a Pay Change, Correction, or Payout") { showForm.toggle() }
                .buttonStyle(WorkspaceOutlinedButtonStyle())
            if showForm {
                Picker("Request", selection: $type) { Text("Future Rate").tag("rateChange"); Text("Pay Correction").tag("payCorrection"); Text("Payout / missing pay").tag("payout") }.pickerStyle(.menu)
                if type == "rateChange" {
                    Picker("Pay Item", selection: $payTypeId) { Text("General Hourly").tag(""); ForEach(workTypes) { item in Text(item.name).tag(item.id) }; ForEach(personalPayTypes, id: \.payTypeId) { item in Text(item.payTypeName).tag(item.payTypeId) } }
                    Picker("Pay Basis", selection: $basis) { Text("Per Visit").tag("serviceStop"); Text("Hourly").tag("technicianHourly") }
                    DatePicker("Effective Date", selection: $effectiveDate, in: Date()..., displayedComponents: .date)
                }
                if type == "payCorrection" {
                    Picker("Completed work", selection: $payLineItemId) {
                        Text("Choose work to review").tag("")
                        ForEach(ownPayChoices) { item in Text(item.title + " · " + OwnPaysheet.date(item.completedDate)).tag(item.id) }
                    }
                }
                let amountTitle = type == "payCorrection" ? "Correct total amount" : "Requested amount"
                WorkspaceEditField(title: amountTitle) {
                    TextField(amountTitle, text: $amount).keyboardType(.decimalPad)
                }
                WorkspaceEditField(title: "Reason") {
                    TextField("Reason", text: $reason, axis: .vertical)
                }
                Button(isSaving ? "Submitting…" : "Submit Request") { Task { await submit() } }
                    .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                    .disabled(isSaving || reason.trimmingCharacters(in: .whitespaces).isEmpty || requestCents == nil || (type == "payCorrection" && payLineItemId.isEmpty))
            }
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary) }
            ForEach(requests) { request in
                VStack(alignment: .leading, spacing: 6) {
                    Text((request.payTypeName?.isEmpty == false ? request.payTypeName! : (request.type == "payout" ? "Payout / missing pay" : request.type == "payCorrection" ? "Pay correction" : "Future rate")) + " · " + request.status).font(.subheadline.bold())
                    Text(Double(request.status == "Counteroffered" ? request.counterAmountCents ?? request.amountCents : request.amountCents) / 100, format: .currency(code: "USD"))
                    Text(request.reason).font(.caption)
                    if let decision = request.decisionReason, !decision.isEmpty { Text(decision).font(.caption) }
                    if let date = request.effectiveStartDate { Text("Effective " + date.formatted(date: .abbreviated, time: .omitted)).font(.caption) }
                    if request.status == "Counteroffered" {
                        HStack { Button("Accept Proposal") { Task { await decide(request, action: "acceptCounter") } }; Button("Decline") { Task { await decide(request, action: "declineCounter") } } }.disabled(isSaving)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(WorkspaceInputSurface())
            }
        }
        .modifier(WorkspacePanelSurface())
        .task { type = initialRequestType; payLineItemId = initialPayLineItemId; reason = initialReason; if initialRequestType == "payout" || !initialPayLineItemId.isEmpty { showForm = true }; await load() }
        .onChange(of: payTypeId) { _, value in
            if value.isEmpty { basis = "technicianHourly" }
            else if let item = workTypes.first(where: { $0.id == value }) { basis = item.defaultRateType == .hourly ? "technicianHourly" : "serviceStop" }
            else if let item = personalPayTypes.first(where: { $0.payTypeId == value }) { basis = item.rateType == "hourly" ? "technicianHourly" : "serviceStop" }
        }
    }
    @MainActor private func load() async {
        guard let uid = masterDataManager.user?.id else { return }
        do {
            let snapshot = try await Firestore.firestore().collection("companies").document(companyId).collection("payChangeRequests").whereField("technicianId", isEqualTo: uid).getDocuments()
            requests = try snapshot.documents.map { try $0.data(as: TechnicianPayRequest.self) }.sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
        } catch { message = error.userFacingMessage }
    }
    @MainActor private func submit() async {
        guard let requestedCents = requestCents else { return }
        isSaving = true; defer { isSaving = false }
        do {
            let selectedBasis = payTypeId.isEmpty ? "technicianHourly" : basis
            let configuredType = workTypes.first(where: { $0.id == payTypeId })?.defaultRateType.rawValue
                ?? personalPayTypes.first(where: { $0.payTypeId == payTypeId && $0.rateType != "manual" })?.rateType
            let rateType = selectedBasis == "technicianHourly" ? "hourly"
                : configuredType == nil || ["flatPerTask", "hourly", "manual"].contains(configuredType ?? "") ? "flatPerStop" : configuredType!
            _ = try await FunctionsManager.shared.technicianWorkflow("manageTechnicianPayRequest", payload: ["companyId":companyId,"action":"create","clientRequestId":UUID().uuidString,"type":type,"payTypeId":payTypeId,"payBasis":selectedBasis,"rateType":rateType,"amountCents":requestedCents,"effectiveStartMillis":effectiveDate.timeIntervalSince1970 * 1000,"reason":reason,"payLineItemId":payLineItemId])
            message = "Request submitted."; reason = ""; amount = ""; showForm = false; await load()
        } catch { message = error.userFacingMessage }
    }
    @MainActor private func decide(_ request: TechnicianPayRequest, action: String) async {
        isSaving = true; defer { isSaving = false }
        do { _ = try await FunctionsManager.shared.technicianWorkflow("manageTechnicianPayRequest", payload: ["companyId":companyId,"requestId":request.id,"action":action]); await load() }
        catch { message = error.userFacingMessage }
    }
}

// Personal paysheet contract. Money and coverage are resolved once on the server
// for the auth UID; this screen never reads company-wide payroll or mutates pay.
struct OwnPaysheet: Decodable {
    struct Totals: Decodable {
        let earnedCents, recordedPaidCents, remainingCents, olderUnpaidCents: Int
        let olderReviewCount, reviewCount, completedStops, completedTasks: Int
    }
    struct Earning: Decodable, Identifiable { let id, label: String; let amountCents: Int }
    struct PayLine: Decodable, Identifiable {
        let id, technicianId, title, customerName, serviceLocationAddress: String
        let completedDate: Double?
        let statementLineDateKey, source, serviceStopTypeName: String?
        let totalAmountCents: Int
        let rateDescription, statusLabel: String
        let needsReview, isPaid: Bool
        let paidAt: Double?
        let paymentReference, payTypeId, payTypeName, rateType, payBasis: String
    }
    struct Task: Decodable, Identifiable { let id, title, coverageLabel: String; let lines: [PayLine] }
    struct Stop: Decodable, Identifiable {
        let id, title, subtitle, coverageLabel: String
        let amountCents: Int
        let lines: [PayLine]; let tasks: [Task]
    }
    struct Route: Decodable, Identifiable {
        let id, name: String; let totalCents: Int; let stops: [Stop]; let lines: [PayLine]
    }
    struct Day: Decodable, Identifiable { let id: String; let routes: [Route] }
    struct Statement: Decodable, Identifiable {
        let id, reference, status: String
        let startDate, endDate: Double?
        let subtotalCents, adjustmentCents, totalCents: Int
        let paidAt: Double?
        let paymentReference, notes, paidNotes: String

        func periodLabel(in timeZone: String) -> String {
            let zone = TimeZone(identifier: timeZone) ?? .current
            let start = startDate.map { OwnPaysheet.day(OwnPaysheet.key(Date(timeIntervalSince1970: $0 / 1000), in: zone)) } ?? "—"
            let end = endDate.map { OwnPaysheet.day(OwnPaysheet.key(Date(timeIntervalSince1970: $0 / 1000), in: zone)) } ?? "—"
            return "\(start) – \(end)"
        }
    }
    let version: Int
    let companyName, technicianName, timeZone, startDateKey, endDateKey: String
    let summary: Totals
    let earnings: [Earning]
    let lineItems, olderItems: [PayLine]
    let days: [Day]
    let statements: [Statement]
    let statement: Statement?
    let missingCount: Int
    let detailWarning: String?
    var periodLabel: String { "\(Self.day(startDateKey)) – \(Self.day(endDateKey))" }
    static func day(_ key: String) -> String {
        let parser = DateFormatter(); parser.locale = Locale(identifier: "en_US_POSIX"); parser.dateFormat = "yyyy-MM-dd"; parser.timeZone = TimeZone(secondsFromGMT: 0)
        guard let value = parser.date(from: key) else { return key }
        let output = DateFormatter(); output.dateStyle = .medium; output.timeZone = TimeZone(secondsFromGMT: 0)
        return output.string(from: value)
    }
    static func date(_ millis: Double?) -> String {
        guard let millis else { return "Date not recorded" }
        return Date(timeIntervalSince1970: millis / 1000).formatted(date: .abbreviated, time: .omitted)
    }
    static func key(_ date: Date, in timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = timeZone
        return formatter.string(from: date)
    }
}

@MainActor final class OwnPaysheetModel: ObservableObject {
    @Published var sheet: OwnPaysheet?
    @Published var loading = true
    @Published var error: String?
    private var generation = 0
    func load(companyId: String, summary: Bool = false, start: String? = nil, end: String? = nil, statementId: String? = nil) async {
        generation += 1; let request = generation
        loading = true; error = nil; sheet = nil
        do {
            var payload: [String: Any] = ["companyId": companyId, "timeZone": TimeZone.current.identifier]
            if summary { payload["mode"] = "summary" }
            if let start { payload["startDateKey"] = start }
            if let end { payload["endDateKey"] = end }
            if let statementId { payload["statementId"] = statementId }
            let result = try await FunctionsManager.shared.technicianWorkflow("getTechnicianPaysheet", payload: payload)
            let decoded = try JSONDecoder().decode(OwnPaysheet.self, from: JSONSerialization.data(withJSONObject: result))
            guard decoded.version == 1 else { throw FireBaseRead.unableToRead }
            guard generation == request, !Task.isCancelled else { return }
            sheet = decoded; loading = false
        } catch {
            guard generation == request, !Task.isCancelled else { return }
            self.error = error.userFacingMessage; loading = false
        }
    }
}

struct OwnPayPeriod: Hashable {
    let start, end: String
}

struct OwnPayPeriodPicker: View {
    let title: String
    @Binding var period: OwnPayPeriod?
    let loading: Bool
    @State private var start = Calendar.current.date(byAdding: .day, value: -29, to: Date()) ?? Date()
    @State private var end = Date()

    var body: some View {
        DisclosureGroup {
            DatePicker("From", selection: $start, in: ...Date(), displayedComponents: .date)
            DatePicker("Through", selection: $end, in: ...Date(), displayedComponents: .date)
            Text("Choose up to 93 days.").font(.caption).foregroundStyle(.secondary)
            Button("View period") {
                period = OwnPayPeriod(start: OwnPaysheet.key(start), end: OwnPaysheet.key(end))
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle())
            .disabled(loading)
            Button("Last 30 days") { period = nil }
                .buttonStyle(WorkspaceOutlinedButtonStyle())
                .disabled(loading)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                Text(period.map { "\(OwnPaysheet.day($0.start)) – \(OwnPaysheet.day($0.end))" } ?? "Last 30 days")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .modifier(WorkspacePanelSurface())
    }
}

struct OwnPayTotalsView: View {
    let summary: OwnPaysheet.Totals?
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 8) { metrics }
            VStack(alignment: .leading, spacing: 12) { metrics }
        }
    }
    @ViewBuilder private var metrics: some View {
        metric("Earned", value: summary?.earnedCents)
        metric("Recorded paid", value: summary?.recordedPaidCents)
        metric("Still owed", value: summary?.remainingCents)
    }
    private func metric(_ title: String, value: Int?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text(value.map { ownPayMoney($0) } ?? "—").font(.headline).fixedSize(horizontal: true, vertical: false)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct OwnPayLineView: View {
    let line: OwnPaysheet.PayLine
    var hideTitle = false
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top) {
                if hideTitle { Text(line.rateDescription).font(.caption).foregroundStyle(.secondary) }
                else { Text(line.title).font(.subheadline.weight(.semibold)) }
                Spacer(minLength: 8)
                Text(line.needsReview ? "Pending" : ownPayMoney(line.totalAmountCents)).font(.subheadline.bold()).fixedSize(horizontal: true, vertical: false)
            }
            if !hideTitle { Text(line.rateDescription).font(.caption).foregroundStyle(.secondary) }
            if !line.isPaid { Text(line.statusLabel).font(.caption).foregroundStyle(line.needsReview ? .orange : .secondary) }
            if line.isPaid {
                Text("Recorded paid \(OwnPaysheet.date(line.paidAt))\(line.paymentReference.isEmpty ? "" : " · " + line.paymentReference)").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 8)
    }
}
struct OwnPayIssue: Identifiable { let id = UUID(); let title: String; let lineId: String }

struct OwnPaysheetSummaryView: View {
    let sheet: OwnPaysheet
    var showsPayTotals = true
    var heading: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            WorkspaceSectionHeading(title: heading ?? sheet.statement?.reference ?? "Earnings summary", systemImage: "doc.text")
            VStack(alignment: .leading, spacing: 4) {
                Text(sheet.technicianName).font(.headline)
                Text(sheet.companyName).font(.subheadline).foregroundStyle(.secondary)
                if showsPayTotals || sheet.statement != nil {
                    Text(sheet.periodLabel).font(.subheadline.weight(.semibold))
                }
                Text(sheet.statement == nil ? "Live paysheet · work completed in this period" : "Saved statement").font(.caption).foregroundStyle(.secondary)
            }
            TechnicianExcelDownload(filename: sheet.exportFilename) { sheet.exportSheets }
            if let statement = sheet.statement {
                totalRow("Work earnings", statement.subtotalCents)
                totalRow("Statement adjustments", statement.adjustmentCents)
                Divider(); totalRow("Total pay", statement.totalCents)
                Text(statement.paidAt != nil || statement.status == "paid" ? "Recorded paid \(OwnPaysheet.date(statement.paidAt))" : "Approved · unpaid").font(.subheadline)
                if !statement.paymentReference.isEmpty { Text(statement.paymentReference).font(.caption) }
                if !statement.notes.isEmpty { Text(statement.notes).font(.caption) }
                if !statement.paidNotes.isEmpty { Text(statement.paidNotes).font(.caption) }
            } else {
                if showsPayTotals {
                    OwnPayTotalsView(summary: sheet.summary)
                }
                Text("Work uses completion dates; statement adjustments use the statement’s period-ending date. Amounts awaiting review are excluded.").font(.caption).foregroundStyle(.secondary)
                OwnOlderPayNotice(sheet: sheet)
            }
            if sheet.summary.reviewCount > 0 {
                Text("\(sheet.summary.reviewCount) \(sheet.summary.reviewCount == 1 ? "item needs" : "items need") pay review. The total may be incomplete.").font(.subheadline).foregroundStyle(.orange)
            }
            if let warning = sheet.detailWarning, !warning.isEmpty { Text(warning).font(.subheadline).foregroundStyle(.orange) }
            if sheet.missingCount > 0 {
                Text("\(sheet.missingCount) saved pay items could not be found. This work breakdown is incomplete; the saved statement total is shown above.").font(.subheadline).foregroundStyle(.orange)
            } else if let statement = sheet.statement, (sheet.detailWarning ?? "").isEmpty,
                      sheet.summary.earnedCents != statement.subtotalCents {
                Text("The loaded pay items do not match the saved subtotal.").font(.subheadline).foregroundStyle(.orange)
            }
        }
        .modifier(WorkspacePanelSurface())
    }
    private func totalRow(_ label: String, _ value: Int) -> some View {
        HStack(alignment: .firstTextBaseline) { Text(label); Spacer(minLength: 12); Text(ownPayMoney(value)).fontWeight(.semibold).fixedSize(horizontal: true, vertical: false) }.font(.subheadline)
    }
}
struct OwnOlderPayNotice: View {
    let sheet: OwnPaysheet
    var body: some View {
        if sheet.summary.olderUnpaidCents != 0 || sheet.summary.olderReviewCount > 0 {
            Text("Before \(OwnPaysheet.day(sheet.startDateKey)): \(ownPayMoney(sheet.summary.olderUnpaidCents)) still owed\(sheet.summary.olderReviewCount > 0 ? " · \(sheet.summary.olderReviewCount) pay items need review" : ""). View older unpaid work in History.")
                .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
        }
    }
}
struct OwnPaysheetWorkView: View {
    let sheet: OwnPaysheet
    var report: (OwnPayIssue) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            WorkspaceSectionHeading(title: sheet.statement == nil ? "Verify your work" : "Statement line items", systemImage: "checklist")
            if sheet.statement == nil {
                Text("Day → route → stop → tasks. Included work stays visible without a separate earnings line.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if sheet.days.isEmpty {
                Text(sheet.statement == nil ? "No completed work or earnings found for this period." : "No line items are available for this statement.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(sheet.days) { day in
                VStack(alignment: .leading, spacing: 12) {
                    Text(OwnPaysheet.day(day.id)).font(.headline)
                    ForEach(day.routes) { route in routeView(route, day: day.id) }
                }
            }
        }
        .modifier(WorkspacePanelSurface())
    }
    private func routeView(_ route: OwnPaysheet.Route, day: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) { Text(route.name).font(.subheadline.bold()); Spacer(); Text(ownPayMoney(route.totalCents)).font(.subheadline.bold()) }
            ForEach(route.stops) { stop in stopView(stop, day: day) }
            ForEach(route.lines) { line in
                DisclosureGroup {
                    OwnPayLineView(line: line)
                    issueButton(title: line.title + " · " + OwnPaysheet.day(day), lineId: line.id)
                } label: { HStack { Text(line.title); Spacer(); Text(line.needsReview ? "Pending" : ownPayMoney(line.totalAmountCents)) }.font(.subheadline) }.padding(.vertical, 8)
            }
        }.padding(12).background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
    }
    private func stopView(_ stop: OwnPaysheet.Stop, day: String) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(stop.lines) { OwnPayLineView(line: $0) }
                if !stop.tasks.isEmpty { Text("Completed tasks").font(.caption).foregroundStyle(.secondary) }
                ForEach(stop.tasks) { task in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(task.title).font(.subheadline.weight(.semibold))
                        if task.lines.isEmpty { coverage(task.coverageLabel) }
                        ForEach(task.lines) { OwnPayLineView(line: $0, hideTitle: $0.title == task.title) }
                        if task.coverageLabel == "Pay needs review" { issueButton(title: stop.title + " · " + task.title + " · " + OwnPaysheet.day(day), lineId: task.lines.first?.id ?? "") }
                    }.padding(.leading, 10).padding(.vertical, 4)
                }
                if !stop.tasks.contains(where: { $0.coverageLabel == "Pay needs review" }) { issueButton(title: stop.title + " · " + OwnPaysheet.day(day), lineId: stop.lines.first?.id ?? "") }
            }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text(stop.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                if !stop.subtitle.isEmpty { Text(stop.subtitle).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                HStack(alignment: .firstTextBaseline) { coverage(stop.coverageLabel); Spacer(); if stop.amountCents != 0 { Text(ownPayMoney(stop.amountCents)).font(.subheadline.bold()).foregroundStyle(.primary) } }
            }.padding(.vertical, 8)
        }
    }
    private func coverage(_ label: String) -> some View { Text(label).font(.caption.weight(.semibold)).foregroundStyle(label == "Pay needs review" ? .orange : .secondary) }
    private func issueButton(title: String, lineId: String) -> some View {
        Button("Report a pay issue") { report(OwnPayIssue(title: title, lineId: lineId)) }.buttonStyle(WorkspaceOutlinedButtonStyle()).padding(.top, 4)
    }
}

struct TechnicianPaysheetView: View {
    private enum Section: String, CaseIterable {
        case paysheet = "Paysheet"
        case history = "History"
        case requests = "Requests"

        var systemImage: String {
            switch self {
            case .paysheet: "doc.text"
            case .history: "clock.arrow.circlepath"
            case .requests: "tray"
            }
        }

        var tint: Color {
            switch self {
            case .paysheet: .poolBlue
            case .history: .poolGreen
            case .requests: .orange
            }
        }
    }

    let companyId: String
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var model = OwnPaysheetModel()
    @State private var section: Section = .paysheet
    @State private var period: OwnPayPeriod?
    @State private var issue: OwnPayIssue?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                listHeader
                sectionPicker
                if section != .requests { OwnPayPeriodPicker(title: "Pay period", period: $period, loading: model.loading) }
                if model.loading {
                    ProgressView("Loading your paysheet…")
                        .modifier(WorkspacePanelSurface())
                }
                if let error = model.error {
                    WorkspacePanel(title: "Paysheet Unavailable", systemImage: "exclamationmark.circle") {
                        Text(error).foregroundStyle(.secondary)
                        Button("Try Again") { Task { await load() } }
                            .buttonStyle(WorkspaceOutlinedButtonStyle())
                    }
                }
                switch section {
                case .paysheet:
                    if let sheet = model.sheet {
                        OwnPaysheetSummaryView(sheet: sheet, showsPayTotals: false)
                        OwnPayBreakdownView(sheet: sheet)
                        OwnPaysheetWorkView(sheet: sheet) { issue = $0 }
                    }
                case .history:
                    if let sheet = model.sheet { history(sheet) }
                    if masterDataManager.isFeatureEnabled(.employeePayroll) {
                        OwnConfirmedPayrollView(companyId: companyId)
                    }
                case .requests:
                    TechnicianPayRequestSection(companyId: companyId, workTypes: [], initialRequestType: "payout", ownPayChoices: payChoices)
                }
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Paysheet")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: period) { await load() }
        .onChange(of: period) { _, _ in section = .paysheet }
        .refreshable { await load() }
        .sheet(item: $issue) { value in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(value.title).font(.headline)
                        TechnicianPayRequestSection(companyId: companyId, workTypes: [], initialRequestType: value.lineId.isEmpty ? "payout" : "payCorrection", ownPayChoices: payChoices, initialPayLineItemId: value.lineId, initialReason: "Please review pay for " + value.title + ". ")
                    }.padding()
                }
                .background(Color.listColor.ignoresSafeArea())
                .navigationTitle("Pay issue")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { issue = nil } } }
            }
        }
    }

    private var listHeader: some View {
        let summary = model.sheet?.summary

        return WorkspaceListHeader(
            title: "Paysheet",
            subtitle: model.sheet?.periodLabel ?? (period == nil ? "Last 30 days" : "Selected pay period"),
            systemImage: "doc.text.magnifyingglass",
            metrics: [
                .init(title: "Earned", value: summary.map { ownPayMoney($0.earnedCents) } ?? "—", tint: .poolBlue),
                .init(title: "Recorded Paid", value: summary.map { ownPayMoney($0.recordedPaidCents) } ?? "—", tint: .poolGreen),
                .init(title: "Still Owed", value: summary.map { ownPayMoney($0.remainingCents) } ?? "—", tint: .orange)
            ]
        )
    }

    private var sectionPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Section.allCases, id: \.self) { option in
                    Button {
                        section = option
                    } label: {
                        WorkspaceFilterChip(
                            title: option.rawValue,
                            systemImage: option.systemImage,
                            tint: option.tint,
                            isSelected: section == option
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Paysheet sections")
    }

    private var payChoices: [OwnPaysheet.PayLine] {
        (model.sheet?.lineItems ?? []) + (model.sheet?.olderItems ?? [])
    }

    private func history(_ sheet: OwnPaysheet) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            WorkspaceSectionHeading(title: "Statements & history", systemImage: "clock.arrow.circlepath")
            if sheet.statements.isEmpty { Text("No finalized statements yet. Your current earnings are available on Paysheet.").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(sheet.statements) { statement in
                NavigationLink {
                    OwnPayStatementView(companyId: companyId, statement: statement, timeZone: sheet.timeZone)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack { Text(statement.reference).fontWeight(.semibold); Spacer(); Text(ownPayMoney(statement.totalCents)).fontWeight(.bold) }
                        Text(statement.periodLabel(in: sheet.timeZone)).font(.caption)
                        Text(statement.paidAt != nil || statement.status == "paid" ? "Recorded paid" : "Approved · unpaid").font(.caption)
                    }.padding(.vertical, 10)
                }.buttonStyle(.plain)
            }
            if !sheet.olderItems.isEmpty {
                Divider(); Text("Older unpaid work").font(.headline)
                Text("Completed before \(OwnPaysheet.day(sheet.startDateKey)) · separate from this period’s totals").font(.caption).foregroundStyle(.secondary)
                ForEach(sheet.olderItems) { line in
                    VStack(alignment: .leading) {
                        Text("\(OwnPaysheet.date(line.completedDate)) · \(line.customerName)").font(.caption).foregroundStyle(.secondary)
                        OwnPayLineView(line: line)
                        Button("Report a pay issue") { issue = OwnPayIssue(title: line.title, lineId: line.id) }.buttonStyle(WorkspaceOutlinedButtonStyle())
                    }
                }
            }
        }
        .modifier(WorkspacePanelSurface())
    }
    @MainActor private func load() async {
        await model.load(companyId: companyId, start: period?.start, end: period?.end)
    }
}

private struct OwnConfirmedPayrollView: View {
    struct Pay: Decodable, Identifiable {
        let id: String
        let paidDay: String
        let timeMs: Double
        let grossCents: Int
        let withholdingCents: Int
        let deductionsCents: Int
        let netCents: Int
    }
    struct Report: Decodable {
        let results: [Pay]
        let totals: ConfirmedPayrollAmounts
    }
    let companyId: String
    private let currentYear = Calendar.current.component(.year, from: Date())
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var report: Report?
    @State private var error = ""

    var body: some View {
        WorkspacePanel(title: "Confirmed employee payroll", systemImage: "checkmark.circle") {
            Picker("Pay year", selection: $year) {
                ForEach((0..<8), id: \.self) { offset in
                    Text(String(currentYear - offset)).tag(currentYear - offset)
                }
            }
            if !error.isEmpty {
                Text(error).foregroundStyle(.red)
            } else if let report {
                if report.results.isEmpty {
                    Text("No confirmed results for \(String(year)).").foregroundStyle(.secondary)
                } else {
                    DisclosureGroup("Year to date") {
                        ForEach(ConfirmedPayrollAmounts.fields.indices.dropLast(), id: \.self) { index in
                            let field = ConfirmedPayrollAmounts.fields[index]
                            LabeledContent(field.title, value: ownPayMoney(report.totals[keyPath: field.value]))
                        }
                    }
                    ForEach(report.results) { result in
                        DisclosureGroup(OwnPaysheet.day(result.paidDay)) {
                            LabeledContent("Hours", value: (result.timeMs / 3600000).formatted(.number.precision(.fractionLength(2))))
                            LabeledContent("Gross pay", value: ownPayMoney(result.grossCents))
                            LabeledContent("Tax withheld", value: ownPayMoney(result.withholdingCents))
                            LabeledContent("Other deductions", value: ownPayMoney(result.deductionsCents))
                            LabeledContent("Net pay", value: ownPayMoney(result.netCents))
                        }
                    }
                }
            } else {
                ProgressView("Loading payroll results")
            }
        }
        .task(id: year) {
            report = nil
            error = ""
            do {
                let response = try await FunctionsManager.shared.technicianWorkflow("manageCompanyPayroll", payload: [
                    "companyId": companyId, "action": "ownResults", "year": year
                ])
                let data = try JSONSerialization.data(withJSONObject: response)
                if !Task.isCancelled { report = try JSONDecoder().decode(Report.self, from: data) }
            } catch {
                if !Task.isCancelled { self.error = error.userFacingMessage }
            }
        }
    }
}
struct OwnPayStatementView: View {
    let companyId: String
    let statement: OwnPaysheet.Statement
    let timeZone: String
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var model = OwnPaysheetModel()
    @State private var history: TechnicianWorkHistory?
    @State private var historyLoading = true
    @State private var historyError: String?
    @State private var historyRequest = UUID()
    @State private var selectedIssue: OwnPayIssue?

    private var periodLabel: String { model.sheet?.periodLabel ?? statement.periodLabel(in: timeZone) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WorkspaceIdentityHeader(title: statement.reference, eyebrow: "Pay statement", subtitle: periodLabel, systemImage: "doc.text")
                comparison
                if let sheet = model.sheet {
                    OwnPayBreakdownView(sheet: sheet)
                    OwnPaysheetWorkView(sheet: sheet) { selectedIssue = $0 }
                }
            }
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Statement")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: companyId + ":" + statement.id) { await load() }
        .refreshable { await load() }
        .sheet(item: $selectedIssue) { issue in
            NavigationStack {
                ScrollView {
                    TechnicianPayRequestSection(companyId: companyId, workTypes: [], initialRequestType: issue.lineId.isEmpty ? "payout" : "payCorrection", ownPayChoices: (model.sheet?.lineItems ?? []) + (model.sheet?.olderItems ?? []), initialPayLineItemId: issue.lineId, initialReason: "Please review " + issue.title + ". ")
                        .padding(14)
                }
                .background(Color.listColor.ignoresSafeArea())
                .navigationTitle("Pay issue")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { selectedIssue = nil } } }
            }
        }
    }

    private var comparison: some View {
        let layout = horizontalSizeClass == .regular && !dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 14))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
        return layout {
            statementSummary.frame(maxWidth: .infinity, alignment: .leading)
            WorkspacePanel(title: "Work history", systemImage: "clock.arrow.circlepath") {
                Text(history?.periodLabel ?? periodLabel).font(.subheadline).foregroundStyle(.secondary)
                if historyLoading {
                    ProgressView("Loading work history…").tint(.poolBlue)
                } else if let historyError {
                    Text(historyError).foregroundStyle(.secondary)
                    Button("Retry work history") { Task { await loadHistory() } }.buttonStyle(WorkspaceOutlinedButtonStyle())
                } else if let history {
                    TechnicianWorkHistoryDays(history: history)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var statementSummary: some View {
        if model.loading {
            WorkspacePanel(title: "Earnings summary", systemImage: "doc.text") {
                ProgressView("Loading statement…").tint(.poolBlue)
            }
        } else if let error = model.error {
            WorkspacePanel(title: "Statement unavailable", systemImage: "exclamationmark.circle") {
                Text(error).foregroundStyle(.secondary)
                Button("Retry statement") { Task { await model.load(companyId: companyId, statementId: statement.id) } }
                    .buttonStyle(WorkspaceOutlinedButtonStyle())
            }
        } else if let sheet = model.sheet {
            OwnPaysheetSummaryView(sheet: sheet, heading: "Earnings summary")
        }
    }

    @MainActor private func load() async {
        async let summary: Void = model.load(companyId: companyId, statementId: statement.id)
        await loadHistory()
        await summary
    }

    @MainActor private func loadHistory() async {
        let request = UUID()
        historyRequest = request
        historyLoading = true
        historyError = nil
        do {
            let loaded = try await TechnicianWorkHistory.load(companyId: companyId, statementId: statement.id)
            guard request == historyRequest, !Task.isCancelled else { return }
            history = loaded
            historyLoading = false
        } catch {
            guard request == historyRequest, !Task.isCancelled else { return }
            history = nil
            historyError = error.userFacingMessage
            historyLoading = false
        }
    }
}

private func ownPayMoney(_ cents: Int) -> String { (Double(cents) / 100).formatted(.currency(code: "USD")) }

private struct OwnPayBreakdownRow: Identifiable {
    let label: String
    let itemCount: Int?
    let cents: Int
    var dateKey: String? = nil
    var id: String { label }
}

private extension OwnPaysheet {
    var confirmedLines: [PayLine] { lineItems.filter { !$0.needsReview } }

    func dateKey(for millis: Double?) -> String? {
        guard let millis else { return nil }
        let date = Date(timeIntervalSince1970: millis / 1000)
        return Self.key(date, in: TimeZone(identifier: timeZone) ?? .current)
    }

    func payDay(for line: PayLine) -> String {
        if statement != nil, let key = line.statementLineDateKey, !key.isEmpty { return key }
        return dateKey(for: line.completedDate) ?? "~"
    }

    func payType(for line: PayLine) -> String {
        if !line.payTypeName.isEmpty { return line.payTypeName }
        if let type = line.serviceStopTypeName, !type.isEmpty { return type }
        if line.rateType == "hourly" { return "Hourly pay" }
        if let source = line.source, !source.isEmpty {
            return source.replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression).capitalized
        }
        return "Other pay"
    }

    var payByType: [OwnPayBreakdownRow] {
        if statement == nil {
            return earnings.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
                .map { OwnPayBreakdownRow(label: $0.label, itemCount: nil, cents: $0.amountCents) }
        }
        let groups = Dictionary(grouping: confirmedLines, by: payType(for:))
        return groups.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map { key in
            let lines = groups[key, default: []]
            return OwnPayBreakdownRow(label: key, itemCount: lines.count, cents: lines.reduce(0) { $0 + $1.totalAmountCents })
        }
    }

    var payByDay: [OwnPayBreakdownRow] {
        let groups = Dictionary(grouping: confirmedLines, by: payDay(for:))
        var adjustments: [String: Int] = [:]
        if statement == nil {
            for saved in statements where saved.adjustmentCents != 0 && ["approved", "paid"].contains(saved.status) {
                if let key = dateKey(for: saved.endDate), (startDateKey...endDateKey).contains(key) {
                    adjustments[key, default: 0] += saved.adjustmentCents
                }
            }
        }
        return Set(groups.keys).union(adjustments.keys).sorted().map { key in
            let lines = groups[key, default: []]
            return OwnPayBreakdownRow(label: key == "~" ? "Date unavailable" : Self.day(key), itemCount: lines.count,
                                      cents: lines.reduce(adjustments[key, default: 0]) { $0 + $1.totalAmountCents },
                                      dateKey: key == "~" ? nil : key)
        }
    }

    var exportFilename: String {
        statement.map { "Pay Statement \($0.reference)" } ?? "Paysheet \(startDateKey) to \(endDateKey)"
    }

    var exportSheets: [TechnicianExcelSheet] {
        var summaryRows: [[Any]] = [[statement?.reference ?? "Paysheet"], ["Technician", technicianName],
                                    ["Company", companyName], ["From", startDateKey], ["Through", endDateKey], ["Currency", "USD"]]
        if let statement {
            summaryRows += [["Work earnings", Double(statement.subtotalCents) / 100],
                            ["Statement adjustments", Double(statement.adjustmentCents) / 100], ["Total pay", Double(statement.totalCents) / 100],
                            ["Status", statement.paidAt != nil || statement.status == "paid" ? "Recorded paid" : "Approved · unpaid"]]
            if let paidAt = statement.paidAt { summaryRows.append(["Recorded paid on", Self.date(paidAt)]) }
            if !statement.paymentReference.isEmpty { summaryRows.append(["Payment reference", statement.paymentReference]) }
            if !statement.notes.isEmpty { summaryRows.append(["Notes", statement.notes]) }
            if !statement.paidNotes.isEmpty { summaryRows.append(["Payment notes", statement.paidNotes]) }
            if missingCount > 0 { summaryRows.append(["Missing pay items", missingCount]) }
            if summary.earnedCents != statement.subtotalCents { summaryRows.append(["Breakdown", "Loaded items differ from the saved subtotal."]) }
        } else {
            summaryRows += [["Total earnings", Double(summary.earnedCents) / 100], ["Recorded paid", Double(summary.recordedPaidCents) / 100],
                            ["Still owed", Double(summary.remainingCents) / 100]]
        }
        if summary.reviewCount > 0 { summaryRows.append(["Items that need pay review", summary.reviewCount]) }
        if let warning = detailWarning, !warning.isEmpty { summaryRows.append(["Breakdown", warning]) }
        let lines: [[Any]] = lineItems.map { line in
            let key = payDay(for: line)
            let amount: Any = line.needsReview ? "Pending" : Double(line.totalAmountCents) / 100
            return [key == "~" ? "" : key, payType(for: line), line.title, line.customerName, line.rateDescription, amount,
                    line.statusLabel, dateKey(for: line.paidAt) ?? "", line.paymentReference]
        }
        func rows(_ title: String, _ values: [OwnPayBreakdownRow]) -> [[Any]] {
            [[title, "Pay items", "Total (USD)"]] + values.map { value in
                let count: Any = value.itemCount.map { $0 as Any } ?? ""
                return [value.dateKey ?? value.label, count, Double(value.cents) / 100]
            }
        }
        return [TechnicianExcelSheet(name: "Summary", rows: summaryRows),
                TechnicianExcelSheet(name: "Pay by type", rows: rows("Pay type", payByType)),
                TechnicianExcelSheet(name: "Pay by day", rows: rows("Pay day", payByDay)),
                TechnicianExcelSheet(name: "Pay items", rows: [["Pay day", "Pay type", "Description", "Customer", "Rate", "Amount (USD)",
                                                                  "Status", "Paid on", "Payment reference"]] + lines)]
    }
}

private struct OwnPayBreakdownView: View {
    let sheet: OwnPaysheet

    var body: some View {
        breakdown("Pay by type", icon: "list.bullet", rows: sheet.payByType)
        breakdown("Pay by day", icon: "calendar", rows: sheet.payByDay)
    }

    private func breakdown(_ title: String, icon: String, rows: [OwnPayBreakdownRow]) -> some View {
        WorkspacePanel(title: title, systemImage: icon) {
            if rows.isEmpty {
                Text("No confirmed pay items to summarize.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(rows) { row in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.label).font(.subheadline)
                        if let count = row.itemCount, count > 0 {
                            Text("\(count) \(count == 1 ? "pay item" : "pay items")").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                    Text(ownPayMoney(row.cents)).font(.subheadline.bold()).monospacedDigit().fixedSize()
                }
                Divider()
            }
            if sheet.statement == nil || !rows.isEmpty {
                HStack {
                    Text(sheet.statement == nil ? "Total earnings" : "Pay items subtotal")
                    Spacer(minLength: 12)
                    Text(ownPayMoney(rows.reduce(0) { $0 + $1.cents })).monospacedDigit().fixedSize()
                }
                .font(.subheadline.bold())
            }
        }
    }
}

struct TechnicianExcelSheet {
    let name: String
    let rows: [[Any]]
}

struct TechnicianExcelDownload: View {
    let filename: String
    let sheets: () -> [TechnicianExcelSheet]
    @State private var document: Workbook?
    @State private var exporting = false
    @State private var errorMessage: String?

    var body: some View {
        Button { prepare() } label: { Label("Download Excel", systemImage: "square.and.arrow.down") }
            .buttonStyle(WorkspaceOutlinedButtonStyle())
            .fileExporter(isPresented: $exporting, document: document, contentType: Workbook.type,
                          defaultFilename: filename.replacingOccurrences(of: "/", with: "-")) { result in
                document = nil
                if case .failure(let error) = result { errorMessage = error.userFacingMessage }
            }
        if let errorMessage {
            Text(errorMessage).font(.caption).foregroundStyle(.red)
        }
    }

    private func prepare() {
        errorMessage = nil
        do {
            let payload = sheets().map { ["name": $0.name, "rows": $0.rows] as [String: Any] }
            let base64 = try BooksEngine().call("workbookJSON", arguments: [BooksEngine.json(payload)])
            guard let data = Data(base64Encoded: base64) else { throw CocoaError(.fileWriteUnknown) }
            document = Workbook(data: data)
            exporting = true
        } catch {
            errorMessage = "Could not create the Excel file. " + error.userFacingMessage
        }
    }

    private struct Workbook: FileDocument {
        static let type = UTType(filenameExtension: "xlsx") ?? UTType(importedAs: "org.openxmlformats.spreadsheetml.sheet")
        static var readableContentTypes: [UTType] { [type] }
        let data: Data

        init(data: Data) { self.data = data }
        init(configuration: ReadConfiguration) throws {
            guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
            self.data = data
        }
        func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
    }
}
