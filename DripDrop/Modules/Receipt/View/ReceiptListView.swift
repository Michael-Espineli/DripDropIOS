//
//  ReceiptListView.swift
//  BuisnessSide
//
//  Created by Michael Espineli on 12/2/23.
//

import SwiftUI

struct ReceiptListView: View {
    @EnvironmentObject var masterDataManager: MasterDataManager
    @EnvironmentObject var dataService: ProductionDataService

    @State private var startViewingDate = ReceiptListView.defaultStartDate
    @State private var endViewingDate = Date()
    @State private var useDateFilter = false
    @State private var appliedDateRange: DateInterval?
    @State private var selectedVendor: String?
    @State private var showFilters = false
    @State private var showAddNew = false
    @State private var showSearch = false
    @State private var searchTerm = ""
    @State private var loadedReceipts: [Receipt] = []
    @State private var loadedScope: ReceiptScope?
    @State private var loadID = UUID()
    @State private var isLoading = false
    @State private var loadError: String?

    private struct ReceiptScope: Hashable {
        let companyID: String?
        let dateRange: DateInterval?
    }

    private var receiptScope: ReceiptScope {
        ReceiptScope(companyID: masterDataManager.currentCompany?.id, dateRange: appliedDateRange)
    }

    private static var defaultStartDate: Date {
        Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.listColor.ignoresSafeArea()

            VStack(spacing: 0) {
                receiptHeader

                if showSearch {
                    receiptSearchBar
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                }

                ScrollView(showsIndicators: false) {
                    let receipts = receiptList
                    LazyVStack(spacing: 10) {
                        if (isLoading || loadedScope != receiptScope) && receiptScope.companyID != nil {
                            ProgressView("Loading receipts…")
                                .padding(.top, 48)
                        } else if let loadError {
                            ContentUnavailableView {
                                Label("Receipts Unavailable", systemImage: "exclamationmark.circle")
                            } description: {
                                Text(loadError)
                            } actions: {
                                Button("Try Again") { Task { await reloadReceipts() } }
                            }
                            .padding(.top, 24)
                        } else if receipts.isEmpty {
                            receiptEmptyState
                                .padding(.top, 48)
                        } else {
                            ForEach(receipts) { receipt in
                                if UIDevice.isIPhone {
                                    NavigationLink(value: Route.receipt(receipt: receipt, dataService: dataService)) {
                                        ReceiptCardViewSmall(receipt: receipt)
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Button {
                                        masterDataManager.selectedReceipt = receipt
                                    } label: {
                                        ReceiptCardViewSmall(receipt: receipt)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
                }
                .refreshable {
                    await reloadReceipts()
                }
            }
        }
        .listActionDock { receiptActions }
        .navigationTitle("Receipts")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task(id: receiptScope) {
            await reloadReceipts()
        }
        .sheet(isPresented: $showFilters, onDismiss: applyDateFilter) {
            receiptFilterSheet
        }
        .sheet(isPresented: $showAddNew, onDismiss: {
            Task { await reloadReceipts() }
        }) {
            AddNewReceipt(dataService: dataService)
        }
    }
}

extension ReceiptListView {
    var receiptHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "doc.richtext.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.poolBlue)
                    .frame(width: 48, height: 48)
                    .background(Color.poolBlue.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text("Receipts")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text(receiptListSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()
            }

            HStack(spacing: 8) {
                receiptSummaryMetric(
                    title: "Showing",
                    value: "\(receiptList.count)",
                    tint: .poolBlue
                )

                receiptSummaryMetric(
                    title: "Total",
                    value: receiptTotalDisplay,
                    tint: .poolGreen
                )

                receiptSummaryMetric(
                    title: "Files",
                    value: "\(receiptFileCount)",
                    tint: .orange
                )
            }
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    var receiptSearchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            TextField("Search receipts", text: $searchTerm)
                .submitLabel(.search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            if !searchTerm.isEmpty {
                Button {
                    searchTerm = ""
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(.thinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .font(.subheadline)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    var receiptEmptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 11) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 38, height: 38)
                    .background(.thinMaterial, in: Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(searchTerm.isEmpty && !hasReceiptFilters ? "No receipts found." : "No matching receipts.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text(searchTerm.isEmpty && !hasReceiptFilters ? "Add a receipt to start tracking purchased items." : "Try a different search or change the filters.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()
            }

            if searchTerm.isEmpty && !hasReceiptFilters {
                Button {
                    showAddNew.toggle()
                } label: {
                    HStack {
                        Image(systemName: "plus")
                        Text("Add Receipt")
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(Color.poolGreen, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    @ViewBuilder
    private var receiptActions: some View {
        Button { showFilters = true } label: {
            ListActionIcon(.filter, isSelected: showFilters || hasReceiptFilters, title: "Filter Receipts")
        }

        Button {
            Task { await reloadReceipts() }
        } label: {
            ListActionIcon(.refresh)
        }

        Button {
            showAddNew.toggle()
        } label: {
            ListActionIcon(.add)
        }

        Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                showSearch.toggle()
            }
        } label: {
            ListActionIcon(.search, isSelected: showSearch)
        }
    }

    private var receiptFilterSheet: some View {
        DripDropFilterSheet(
            title: "Receipt Filters",
            isPresented: $showFilters,
            isResetDisabled: !hasReceiptFilters,
            onReset: resetReceiptFilters
        ) {
            DripDropFilterSummaryCard(
                title: selectedDateRange == appliedDateRange ? "\(receiptList.count) receipts showing" : "Receipts in Selected Range",
                subtitle: "\(selectedVendor ?? "All vendors") • \(dateFilterLabel)",
                systemImage: "doc.richtext.fill",
                tint: .orange
            )

            DripDropFilterDateRange(startDate: $startViewingDate, endDate: $endViewingDate, isEnabled: $useDateFilter)
                .onChange(of: startViewingDate) {
                    if Calendar.current.compare(startViewingDate, to: endViewingDate, toGranularity: .day) == .orderedDescending {
                        endViewingDate = startViewingDate
                    }
                }
                .onChange(of: endViewingDate) {
                    if Calendar.current.compare(endViewingDate, to: startViewingDate, toGranularity: .day) == .orderedAscending {
                        startViewingDate = endViewingDate
                    }
                }

            DripDropFilterSection(title: "Receipt", systemImage: "doc.text", tint: .orange) {
                DripDropFilterMenuRow(title: "Vendor", selectionTitle: selectedVendor ?? "All vendors", systemImage: "storefront", tint: .orange) {
                    Picker("Vendor", selection: $selectedVendor) {
                        Text("All vendors").tag(nil as String?)
                        ForEach(receiptVendorOptions, id: \.self) { vendor in
                            Text(vendor).tag(vendor as String?)
                        }
                    }
                    .pickerStyle(.inline)
                }
            }
        }
    }

    private var hasReceiptFilters: Bool { useDateFilter || selectedVendor != nil }

    private var selectedDateRange: DateInterval? {
        guard useDateFilter else { return nil }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: startViewingDate)
        let endDay = calendar.startOfDay(for: endViewingDate)
        guard start <= endDay, let end = calendar.date(byAdding: .day, value: 1, to: endDay) else { return nil }
        return DateInterval(start: start, end: end)
    }

    private var dateFilterLabel: String {
        useDateFilter ? "\(shortDate(date: startViewingDate)) – \(shortDate(date: endViewingDate))" : "Last 30 days"
    }

    private var availableReceipts: [Receipt] {
        loadedScope == receiptScope ? loadedReceipts : []
    }

    private var receiptVendorOptions: [String] {
        var names = Set(availableReceipts.compactMap(vendorName))
        if let selectedVendor { names.insert(selectedVendor) }
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private var receiptList: [Receipt] {
        let matches = ReceiptViewModel.filterReceipts(filter: searchTerm, receipts: availableReceipts)
        guard let selectedVendor else { return matches }
        return matches.filter { vendorName($0) == selectedVendor }
    }

    private func vendorName(_ receipt: Receipt) -> String? {
        guard let name = receipt.storeName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
        return name
    }

    private func applyDateFilter() {
        appliedDateRange = selectedDateRange
    }

    private func resetReceiptFilters() {
        useDateFilter = false
        selectedVendor = nil
        startViewingDate = Self.defaultStartDate
        endViewingDate = Date()
    }

    private func receiptSummaryMetric(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.headline.weight(.bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var receiptListSubtitle: String {
        if searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let dateRange = appliedDateRange {
                let lastDay = dateRange.end.addingTimeInterval(-1)
                return "\(receiptList.count) receipts • \(shortDate(date: dateRange.start)) – \(shortDate(date: lastDay))"
            }
            return "\(receiptList.count) receipts • Last 30 days"
        }

        return "Search results for \"\(searchTerm)\"."
    }

    private var receiptTotalDisplay: String {
        let total = receiptList.reduce(0) { $0 + $1.costAfterTax }
        return PurchaseMoneyFormatter.string(fromStoredDollars: total)
    }

    private var receiptFileCount: Int {
        receiptList.reduce(0) { $0 + ($1.pdfUrlList?.count ?? 0) }
    }

    @MainActor
    private func reloadReceipts() async {
        let scope = receiptScope
        guard let companyID = scope.companyID else { return }
        let requestID = UUID()
        loadID = requestID
        isLoading = true
        loadError = nil
        defer {
            if loadID == requestID { isLoading = false }
        }

        do {
            let receipts = try await ReceiptManager.shared.getAllReceipts(companyId: companyID, dateRange: scope.dateRange)
            guard !Task.isCancelled, loadID == requestID, receiptScope == scope else { return }
            loadedReceipts = receipts
            loadedScope = scope
        } catch {
            guard !Task.isCancelled, loadID == requestID, receiptScope == scope else { return }
            loadedScope = scope
            loadedReceipts = []
            loadError = error.userFacingMessage
        }
    }
}
