//
//  JobBillingView.swift
//  DripDrop
//
//  Created by Michael Espineli on 5/23/26.
//

import SwiftUI

struct JobBillingView: View {

    let job: Job
    let webBillingURL: URL?
    let plannedLaborCents: Int
    let actualPayrollCents: Int
    let plannedMaterialCostCents: Int
    let actualMaterialCostCents: Int
    let plannedMaterialPriceCents: Int
    let billablePurchasedMaterialPriceCents: Int

    let operationStatus: JobOperationStatus?
    let billingStatus: JobBillingStatus?

    let invoiceDate: Date?
    let invoiceRef: String
    let invoiceType: JobInvoiceType?
    let invoiceNotes: String

    let onSendEstimate: () -> Void
    let onMarkEstimateAccepted: () -> Void
    let onMarkInvoiced: () -> Void
    let onMarkNotInvoiced: () -> Void
    let onGoToMaterials: () -> Void
    let onGoToActual: () -> Void

    private var currentBillingStatus: JobBillingStatus {
        billingStatus ?? job.billingStatus
    }

    private var estimatedRevenueCents: Int {
        if job.rate > 0 {
            return job.rate
        }

        return plannedLaborCents + plannedMaterialPriceCents
    }

    private var plannedCostCents: Int {
        plannedLaborCents + plannedMaterialCostCents
    }

    private var actualCostCents: Int {
        actualPayrollCents + actualMaterialCostCents
    }

    private var projectedProfitCents: Int {
        estimatedRevenueCents - plannedCostCents
    }

    private var actualProfitCents: Int {
        estimatedRevenueCents - actualCostCents
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                headerCard
                estimateSnapshotCard
                invoiceSnapshotCard
                billingWorkflowCard
                billingReviewCard

                Color.clear.frame(height: 90)
            }
            .padding(.horizontal, 14)
        }
        .background(Color.listColor.ignoresSafeArea())
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Billing")
                        .font(.title3.weight(.semibold))

                    Text("\(job.internalId) • \(job.customerName)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(currentBillingStatus.rawValue)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.thinMaterial, in: Capsule())
            }

            if let webBillingURL {
                Link(destination: webBillingURL) {
                    Label("View Invoices & Payments on Web", systemImage: "arrow.up.right.square")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .blue))
            }
        }
        .jobBillingCard()
    }

    private var estimateSnapshotCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Estimate Snapshot")
                .font(.headline.weight(.semibold))

            HStack(spacing: 10) {
                JobBillingSummaryChip(
                    title: "Revenue",
                    value: JobBillingMoneyFormatter.money(estimatedRevenueCents),
                    systemImage: "dollarsign.circle"
                )

                JobBillingSummaryChip(
                    title: "Planned Cost",
                    value: JobBillingMoneyFormatter.money(plannedCostCents),
                    systemImage: "doc.text"
                )

                JobBillingSummaryChip(
                    title: "Profit",
                    value: JobBillingMoneyFormatter.money(projectedProfitCents),
                    systemImage: "chart.line.uptrend.xyaxis"
                )
            }

            Divider().opacity(0.2)

            JobBillingDetailRow(
                title: "Job Rate",
                value: JobBillingMoneyFormatter.money(job.rate)
            )

            JobBillingDetailRow(
                title: "Planned Labor",
                value: JobBillingMoneyFormatter.money(plannedLaborCents)
            )

            JobBillingDetailRow(
                title: "Planned Material Cost",
                value: JobBillingMoneyFormatter.money(plannedMaterialCostCents)
            )

            JobBillingDetailRow(
                title: "Planned Material Price",
                value: JobBillingMoneyFormatter.money(plannedMaterialPriceCents)
            )

            JobBillingDetailRow(
                title: "Projected Profit",
                value: JobBillingMoneyFormatter.money(projectedProfitCents),
                valueIsWarning: projectedProfitCents < 0
            )
        }
        .jobBillingCard()
    }

    private var invoiceSnapshotCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Invoice Snapshot")
                .font(.headline.weight(.semibold))

            HStack(spacing: 10) {
                JobBillingSummaryChip(
                    title: "Actual Cost",
                    value: JobBillingMoneyFormatter.money(actualCostCents),
                    systemImage: "chart.bar"
                )

                JobBillingSummaryChip(
                    title: "Actual Profit",
                    value: JobBillingMoneyFormatter.money(actualProfitCents),
                    systemImage: "chart.line.uptrend.xyaxis"
                )

                JobBillingSummaryChip(
                    title: "Materials",
                    value: JobBillingMoneyFormatter.money(billablePurchasedMaterialPriceCents),
                    systemImage: "cart"
                )
            }

            Divider().opacity(0.2)

            JobBillingDetailRow(
                title: "Actual Labor",
                value: JobBillingMoneyFormatter.money(actualPayrollCents)
            )

            JobBillingDetailRow(
                title: "Actual Material Cost",
                value: JobBillingMoneyFormatter.money(actualMaterialCostCents)
            )

            JobBillingDetailRow(
                title: "Billable Purchased Materials",
                value: JobBillingMoneyFormatter.money(billablePurchasedMaterialPriceCents)
            )

            JobBillingDetailRow(
                title: "Actual Profit",
                value: JobBillingMoneyFormatter.money(actualProfitCents),
                valueIsWarning: actualProfitCents < 0
            )

            if let invoiceDate {
                Divider().opacity(0.2)

                JobBillingDetailRow(
                    title: "Invoice Date",
                    value: JobBillingDateFormatter.shortDate(invoiceDate)
                )

                JobBillingDetailRow(
                    title: "Invoice Ref",
                    value: invoiceRef.isEmpty ? "-" : invoiceRef
                )

                JobBillingDetailRow(
                    title: "Invoice Type",
                    value: invoiceType?.rawValue ?? "-"
                )
            }

            if !invoiceNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(invoiceNotes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .jobBillingCard()
    }

    private var billingWorkflowCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Billing Workflow")
                .font(.headline.weight(.semibold))

            JobBillingWorkflowStepRow(
                title: "Draft",
                isActive: currentBillingStatus == .draft,
                isComplete: billingStepIndex(currentBillingStatus) >= billingStepIndex(.draft)
            )

            JobBillingWorkflowStepRow(
                title: "Estimate Sent",
                isActive: currentBillingStatus == .estimate,
                isComplete: billingStepIndex(currentBillingStatus) >= billingStepIndex(.estimate)
            )

            JobBillingWorkflowStepRow(
                title: "Accepted",
                isActive: currentBillingStatus == .accepted,
                isComplete: billingStepIndex(currentBillingStatus) >= billingStepIndex(.accepted)
            )

            JobBillingWorkflowStepRow(
                title: "In Progress",
                isActive: currentBillingStatus == .inProgress,
                isComplete: billingStepIndex(currentBillingStatus) >= billingStepIndex(.inProgress)
            )

            JobBillingWorkflowStepRow(
                title: "Invoiced",
                isActive: currentBillingStatus == .invoiced,
                isComplete: currentBillingStatus != .comped &&
                    billingStepIndex(currentBillingStatus) >= billingStepIndex(.invoiced)
            )

            JobBillingWorkflowStepRow(
                title: "Paid",
                isActive: currentBillingStatus == .paid,
                isComplete: currentBillingStatus == .paid
            )

            JobBillingWorkflowStepRow(
                title: "Comped",
                isActive: currentBillingStatus == .comped,
                isComplete: currentBillingStatus == .comped
            )

            Divider().opacity(0.2)

            Button {
                onSendEstimate()
            } label: {
                JobBillingActionRow(
                    title: "Send Estimate",
                    subtitle: "Mark this job as estimate sent.",
                    systemImage: "paperplane"
                )
            }
            .buttonStyle(.plain)

            Button {
                onMarkEstimateAccepted()
            } label: {
                JobBillingActionRow(
                    title: "Mark Estimate Accepted",
                    subtitle: "Record who accepted and when.",
                    systemImage: "checkmark.circle"
                )
            }
            .buttonStyle(.plain)

            if currentBillingStatus == .invoiced {
                Button {
                    onMarkNotInvoiced()
                } label: {
                    JobBillingActionRow(
                        title: "Mark Not Invoiced",
                        subtitle: "Move this job back to in progress.",
                        systemImage: "arrow.uturn.backward.circle"
                    )
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    onMarkInvoiced()
                } label: {
                    JobBillingActionRow(
                        title: "Mark As Invoiced",
                        subtitle: "Record invoice reference and notes.",
                        systemImage: "doc.badge.plus"
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .jobBillingCard()
    }

    private var billingReviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Review Before Billing")
                .font(.headline.weight(.semibold))

            Button {
                onGoToActual()
            } label: {
                JobBillingNavigationRow(
                    title: "Review Actual Work",
                    subtitle: "Check finished service stops and payroll before invoicing.",
                    systemImage: "checkmark.seal"
                )
            }
            .buttonStyle(.plain)

            Button {
                onGoToMaterials()
            } label: {
                JobBillingNavigationRow(
                    title: "Review Materials",
                    subtitle: "Check planned, purchased, billable, and uninvoiced materials.",
                    systemImage: "cart"
                )
            }
            .buttonStyle(.plain)

            if operationStatus != .finished {
                Label(
                    "This job is not marked finished yet.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)
            }
        }
        .jobBillingCard()
    }

    private func billingStepIndex(_ status: JobBillingStatus) -> Int {
        switch status {
        case .draft:
            return 0
        case .estimate:
            return 1
        case .accepted:
            return 2
        case .inProgress:
            return 3
        case .invoiced:
            return 4
        case .paid:
            return 5
        case .comped, .customerResolved:
            return 5
        case .expired:
            return 6
        case .rejected, .canceled, .unspecified:
            return 6
        }
    }
}

// MARK: - Components

struct JobBillingSummaryChip: View {
    var title: String
    var value: String
    var systemImage: String

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.headline)
                .minimumScaleFactor(0.68)
                .lineLimit(1)

            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct JobBillingDetailRow: View {
    var title: String
    var value: String
    var valueIsWarning: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .foregroundStyle(.secondary)

            Spacer()

            Text(value)
                .fontWeight(.semibold)
                .foregroundStyle(valueIsWarning ? .orange : .primary)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct JobBillingWorkflowStepRow: View {
    var title: String
    var isActive: Bool
    var isComplete: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isComplete ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isActive ? .accent : .secondary)

            Text(title)
                .font(.subheadline.weight(isActive ? .semibold : .regular))

            Spacer()

            if isActive {
                Text("Current")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.thinMaterial, in: Capsule())
            }
        }
    }
}

struct JobBillingActionRow: View {
    var title: String
    var subtitle: String
    var systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .frame(width: 32, height: 32)
                .background(.thinMaterial, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()
        }
        .padding(12)
        .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct JobBillingNavigationRow: View {
    var title: String
    var subtitle: String
    var systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .frame(width: 32, height: 32)
                .background(.thinMaterial, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(12)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

enum JobBillingMoneyFormatter {
    static func money(_ cents: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 2

        return formatter.string(from: NSNumber(value: Double(cents) / 100.0)) ?? "$0.00"
    }
}

enum JobBillingDateFormatter {
    static func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}

private extension View {
    func jobBillingCard() -> some View {
        self
            .padding(16)
            .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct JobEstimatePricingSummary: Decodable {
    struct Line: Decodable, Identifiable {
        let id: String
        let name: String
        let description: String?
        let quantity: Double
        let totalAmountCents: Int
    }

    struct Totals: Decodable {
        let discountAmountCents: Int
        let taxAmountCents: Int
    }

    let mode: JobEstimatePricingMode
    let accepted: Bool
    let canManage: Bool
    let canConfigure: Bool
    let originalTotalCents: Int
    let totalCents: Int?
    let capCents: Int?
    let hourlyRateCents: Int?
    let pendingAgreementId: String
    let pendingStatus: String
    let pendingCapCents: Int?
    let invoiceId: String
    let overCap: Bool?
    let unconfirmed: Int?
    let unpricedParts: Int?
    let reviewHash: String?
    let lines: [Line]?
    let price: Totals?

    var canIssue: Bool { !(reviewHash ?? "").isEmpty && invoiceId.isEmpty }
    var waitingForCustomer: Bool { ["draft", "sent", "revised"].contains(pendingStatus) }
}

struct JobEstimatePricingView: View {
    let companyId: String
    let job: Job
    let webBillingURL: URL?
    let onBillingChanged: () async -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var summary: JobEstimatePricingSummary?
    @State private var statusMessage: String?
    @State private var errorMessage: String?
    @State private var isBusy = false
    @State private var showingReview = false
    @State private var showingCapRequest = false
    @State private var showingSendInvoice = false
    @State private var proposedCap = ""
    @State private var showingPricingSettings = false
    @State private var draftPricingMode: JobEstimatePricingMode = .fixed
    @State private var draftHourlyRate = ""
    @State private var draftCap = ""

    private var draftPricing: JobEstimatePricing? {
        guard draftPricingMode == .updating else { return JobEstimatePricing(mode: .fixed) }
        guard let rate = JobEstimatePricing.cents(from: draftHourlyRate) else { return nil }
        let cap = JobEstimatePricing.cents(from: draftCap)
        guard cap != nil || draftCap.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return JobEstimatePricing(mode: .updating, hourlyRateCents: rate, capCents: cap)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let summary {
                    pricingCard(summary)
                    billingActions(summary)
                } else if errorMessage == nil {
                    ProgressView("Loading job pricing")
                        .frame(maxWidth: .infinity)
                }
                if let statusMessage {
                    Label(statusMessage, systemImage: "info.circle")
                        .font(.footnote)
                }
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                    Button("Refresh pricing") { Task { await load() } }
                }
                if let webBillingURL {
                    Link("View Invoices & Payments on Web", destination: webBillingURL)
                }
            }
            .padding([.horizontal, .bottom], 14)
            .padding(.bottom, 90)
        }
        .background(Color.listColor.ignoresSafeArea())
        .refreshable { await load() }
        .task(id: "\(companyId)/\(job.id)") { await load() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { Task { await load() } }
        }
        .sheet(isPresented: $showingReview) {
            if let summary { invoiceReview(summary) }
        }
        .sheet(isPresented: $showingCapRequest) { capRequest }
        .sheet(isPresented: $showingPricingSettings) { pricingSettings }
        .confirmationDialog("Email this invoice to the customer?", isPresented: $showingSendInvoice) {
            Button("Email invoice") { Task { await sendInvoice() } }
        }
    }

    private func pricingCard(_ summary: JobEstimatePricingSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(summary.mode.title)
                .font(.title3.bold())
            JobBillingDetailRow(title: summary.mode == .fixed ? (summary.accepted ? "Accepted price" : "Quoted price") : "Original estimate",
                                value: JobBillingMoneyFormatter.money(summary.originalTotalCents))
            if let rate = summary.hourlyRateCents {
                JobBillingDetailRow(title: "Customer labor rate", value: "\(JobBillingMoneyFormatter.money(rate)) / hour")
            }
            if let cap = summary.capCents {
                JobBillingDetailRow(title: summary.accepted ? "Approved limit" : "Not-to-exceed amount",
                                    value: JobBillingMoneyFormatter.money(cap))
            }
            if let cap = summary.pendingCapCents, summary.accepted, summary.waitingForCustomer {
                JobBillingDetailRow(title: "Requested limit", value: JobBillingMoneyFormatter.money(cap))
            }
            if let total = summary.totalCents, summary.mode == .updating || !summary.invoiceId.isEmpty {
                let totalLabel = summary.overCap == true ? "Recorded charges" : "Billable to date"
                JobBillingDetailRow(title: summary.invoiceId.isEmpty ? totalLabel : "Invoice total",
                                    value: JobBillingMoneyFormatter.money(total))
            }

            if summary.overCap == true {
                Label("Customer approval required. Pause further billable work above the approved limit.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .font(.subheadline)
            }
            if let visits = summary.unconfirmed, visits > 0 {
                Text("Confirm billable minutes for \(visits) completed visit\(visits == 1 ? "" : "s").")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let parts = summary.unpricedParts, parts > 0 {
                Text("\(parts) recorded part line\(parts == 1 ? "" : "s") outside accepted pricing. Review the parts before billing.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .jobBillingCard()
    }

    private func billingActions(_ summary: JobEstimatePricingSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !summary.invoiceId.isEmpty {
                Label("Invoice issued", systemImage: "checkmark.circle")
                Button("View invoice") { showingReview = true }
                if summary.canManage {
                    Button("Email invoice") { showingSendInvoice = true }
                }
            } else {
                if summary.waitingForCustomer {
                    Label(summary.pendingStatus == "draft" ? "Approval email pending" : "Waiting for customer approval",
                          systemImage: "clock")
                } else if summary.pendingStatus == "rejected" {
                    Label("Customer declined the request", systemImage: "xmark.circle")
                }
                if summary.canManage {
                    if summary.canConfigure {
                        Button("Edit pricing") {
                            draftPricingMode = summary.mode
                            draftHourlyRate = draftAmount(summary.hourlyRateCents)
                            draftCap = draftAmount(summary.capCents)
                            showingPricingSettings = true
                        }
                        .buttonStyle(.bordered)
                    }
                    if !summary.accepted || summary.waitingForCustomer {
                        Button(summary.waitingForCustomer && summary.pendingStatus != "draft" ? "Resend approval email" : "Send estimate for approval") {
                            Task { await requestApproval() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    if summary.accepted && summary.mode == .updating && summary.capCents != nil {
                        Button("Request higher limit") {
                            proposedCap = ""
                            showingCapRequest = true
                        }
                        .buttonStyle(.bordered)
                    }
                    if summary.accepted {
                        Button("Review invoice") { showingReview = true }
                            .buttonStyle(.bordered)
                    }
                }
            }
            if isBusy { ProgressView() }
        }
        .disabled(isBusy)
        .frame(maxWidth: .infinity, alignment: .leading)
        .jobBillingCard()
    }

    private func invoiceReview(_ summary: JobEstimatePricingSummary) -> some View {
        NavigationStack {
            List {
                Section("Charges") {
                    ForEach(summary.lines ?? []) { line in
                        LabeledContent {
                            Text(JobBillingMoneyFormatter.money(line.totalAmountCents))
                                .monospacedDigit()
                        } label: {
                            VStack(alignment: .leading) {
                                Text(line.name)
                                if let description = line.description, !description.isEmpty {
                                    Text(description).font(.caption).foregroundStyle(.secondary)
                                } else {
                                    Text(line.quantity, format: .number).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    if let totals = summary.price, totals.discountAmountCents > 0 {
                        LabeledContent("Discount", value: JobBillingMoneyFormatter.money(-totals.discountAmountCents))
                    }
                    if let totals = summary.price, totals.taxAmountCents > 0 {
                        LabeledContent("Tax", value: JobBillingMoneyFormatter.money(totals.taxAmountCents))
                    }
                    LabeledContent("Total", value: JobBillingMoneyFormatter.money(summary.totalCents ?? 0))
                        .fontWeight(.semibold)
                }
                if summary.invoiceId.isEmpty {
                    Section {
                        if summary.overCap == true {
                            Text("Ask the customer to approve a higher limit before issuing.")
                        } else if let unconfirmed = summary.unconfirmed, unconfirmed > 0 {
                            Text("Confirm the billable time for completed visits before issuing.")
                        } else if summary.totalCents == 0 {
                            Text("There is no balance to invoice.")
                        }
                        Button("Issue invoice") { Task { await issueInvoice(summary) } }
                            .disabled(isBusy || !summary.canIssue)
                    }
                }
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .navigationTitle(summary.invoiceId.isEmpty ? "Review Invoice" : "Job Invoice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) {
                Button("Done") { showingReview = false }.disabled(isBusy)
            } }
        }
        .interactiveDismissDisabled(isBusy)
    }

    private var pricingSettings: some View {
        NavigationStack {
            Form {
                Picker("Pricing", selection: $draftPricingMode) {
                    ForEach(JobEstimatePricingMode.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                if draftPricingMode == .updating {
                    TextField("Hourly customer rate", text: $draftHourlyRate)
                        .keyboardType(.decimalPad)
                    TextField("Not-to-exceed amount (optional)", text: $draftCap)
                        .keyboardType(.decimalPad)
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle("Edit Pricing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingPricingSettings = false }.disabled(isBusy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let draftPricing { Task { await savePricing(draftPricing) } }
                    }
                    .disabled(isBusy || draftPricing == nil)
                }
            }
        }
        .interactiveDismissDisabled(isBusy)
    }

    private func draftAmount(_ cents: Int?) -> String {
        guard let cents else { return "" }
        return (Decimal(cents) / 100).formatted(.number.grouping(.never))
    }

    private func savePricing(_ pricing: JobEstimatePricing) async {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let data = try JSONEncoder().encode(pricing)
            let payload = try JSONSerialization.jsonObject(with: data)
            _ = try await pricingCommand("configure", extra: ["pricing": payload])
            showingPricingSettings = false
            await onBillingChanged()
            await load()
        } catch {
            errorMessage = error.userFacingMessage
        }
    }

    private var capRequest: some View {
        NavigationStack {
            Form {
                if let cap = summary?.capCents {
                    LabeledContent("Approved limit", value: JobBillingMoneyFormatter.money(cap))
                }
                TextField("New not-to-exceed amount", text: $proposedCap)
                    .keyboardType(.decimalPad)
                Text("The new limit takes effect when the customer approves it.")
                    .font(.footnote)
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle("Request Higher Limit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingCapRequest = false }.disabled(isBusy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") {
                        if let cents = JobEstimatePricing.cents(from: proposedCap) {
                            Task { await requestApproval(capCents: cents) }
                        }
                    }
                    .disabled(isBusy || (JobEstimatePricing.cents(from: proposedCap) ?? 0) <= (summary?.capCents ?? 0))
                }
            }
        }
        .interactiveDismissDisabled(isBusy)
    }

    private func pricingCommand(_ action: String, extra: [String: Any] = [:]) async throws -> [String: Any] {
        var payload = extra
        payload["companyId"] = companyId
        payload["jobId"] = job.id
        payload["action"] = action
        return try await FunctionsManager.shared.technicianWorkflow("manageJobEstimatePricing", payload: payload)
    }

    private func load(clearError: Bool = true) async {
        if clearError { errorMessage = nil }
        do {
            let response = try await pricingCommand("summary")
            let data = try JSONSerialization.data(withJSONObject: response)
            summary = try JSONDecoder().decode(JobEstimatePricingSummary.self, from: data)
        } catch {
            errorMessage = error.userFacingMessage
        }
    }

    private func requestApproval(capCents: Int? = nil) async {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = nil
        statusMessage = nil
        defer { isBusy = false }
        do {
            let agreementId: String
            if capCents == nil, let summary, !summary.pendingAgreementId.isEmpty, summary.waitingForCustomer {
                agreementId = summary.pendingAgreementId
            } else {
                let response = try await pricingCommand(capCents == nil ? "prepare" : "increaseCap",
                                                        extra: capCents.map { ["capCents": $0] } ?? [:])
                guard let id = response["agreementId"] as? String else { throw FireBaseRead.unableToRead }
                agreementId = id
            }
            let response = try await FunctionsManager.shared.technicianWorkflow("sendServiceAgreementEmail", payload: [
                "companyId": companyId,
                "agreementId": agreementId
            ])
            guard response["status"] as? Int == 200 else { throw FireBaseRead.unableToRead }
            statusMessage = response["testMode"] as? Bool == true ? "Approval email sent in test mode." : "Approval email sent."
            showingCapRequest = false
        } catch {
            errorMessage = error.userFacingMessage
        }
        await load(clearError: false)
    }

    private func issueInvoice(_ summary: JobEstimatePricingSummary) async {
        guard let reviewHash = summary.reviewHash, !reviewHash.isEmpty, !isBusy else { return }
        isBusy = true
        errorMessage = nil
        statusMessage = nil
        defer { isBusy = false }
        do {
            _ = try await FunctionsManager.shared.technicianWorkflow("createJobSalesInvoice", payload: [
                "companyId": companyId,
                "jobId": job.id,
                "pricingReviewHash": reviewHash
            ])
            showingReview = false
            statusMessage = "Invoice issued."
            await onBillingChanged()
        } catch {
            errorMessage = error.userFacingMessage
        }
        await load(clearError: false)
    }

    private func sendInvoice() async {
        guard let summary, !summary.invoiceId.isEmpty, !isBusy else { return }
        isBusy = true
        errorMessage = nil
        statusMessage = nil
        defer { isBusy = false }
        do {
            let response = try await FunctionsManager.shared.technicianWorkflow("sendSalesInvoiceEmail", payload: [
                "companyId": companyId,
                "invoiceId": summary.invoiceId
            ])
            statusMessage = response["testMode"] as? Bool == true ? "Invoice email sent in test mode." : "Invoice email sent."
        } catch {
            errorMessage = error.userFacingMessage
        }
    }
}
