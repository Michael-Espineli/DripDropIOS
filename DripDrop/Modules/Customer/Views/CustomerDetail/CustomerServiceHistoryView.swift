//
//  CustomerServiceHistoryView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 12/10/23.
//
///There are a whole Bunch of duplicate functions in here if I call one it calls them all, so fix that
import SwiftUI
import FirebaseFirestore
import FirebaseFirestoreSwift

enum CustomerTimelineEventKind: String, CaseIterable {
    case serviceStop = "Service Stop"
    case chemistry = "Readings & Dosages"
    case equipmentMaintenance = "Maintenance"
    case equipmentRepair = "Repair"
    case equipmentReading = "Equipment Reading"
    case waterFill = "Water Fill"
    case waterEmpty = "Water Empty"
    case workOrder = "Work Order"
    case expiredJob = "Expired Job"
    case outstandingWork = "Outstanding Work"
    case suggestedWork = "Suggested Work"
    case repairRequest = "Repair Request"
    case purchase = "Purchase"
    case agreement = "Agreement"
    case subscription = "Subscription"
    case invoice = "Invoice"
    case payment = "Payment"
    case note = "Note"
    case toDo = "To-Do"

    var systemImage: String {
        switch self {
        case .serviceStop: return "checklist"
        case .chemistry: return "testtube.2"
        case .equipmentMaintenance: return "wrench.and.screwdriver"
        case .equipmentRepair: return "cross.case"
        case .equipmentReading: return "gauge.with.dots.needle.50percent"
        case .waterFill: return "drop.fill"
        case .waterEmpty: return "drop"
        case .workOrder: return "briefcase"
        case .expiredJob: return "calendar.badge.exclamationmark"
        case .outstandingWork: return "exclamationmark.circle"
        case .suggestedWork: return "lightbulb"
        case .repairRequest: return "wrench.adjustable"
        case .purchase: return "cart"
        case .agreement: return "doc.text"
        case .subscription: return "arrow.trianglehead.clockwise"
        case .invoice: return "doc.plaintext"
        case .payment: return "creditcard"
        case .note: return "text.bubble"
        case .toDo: return "checklist"
        }
    }

    var color: Color {
        switch self {
        case .serviceStop: return .blue
        case .chemistry: return .cyan
        case .equipmentMaintenance: return .orange
        case .equipmentRepair: return .red
        case .equipmentReading: return .cyan
        case .waterFill: return .indigo
        case .waterEmpty: return .orange
        case .workOrder: return .purple
        case .expiredJob: return .red
        case .outstandingWork: return .orange
        case .suggestedWork, .repairRequest: return .orange
        case .purchase, .agreement, .subscription, .invoice, .payment, .note: return .green
        case .toDo: return .indigo
        }
    }
}

enum CustomerTimelineFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case service = "Service"
    case jobs = "Jobs"
    case billing = "Billing"
    case notes = "Notes"
    case chemistry = "Chemistry"
    case equipment = "Equipment"
    case water = "Water"

    var id: String { rawValue }

    func contains(_ kind: CustomerTimelineEventKind) -> Bool {
        switch self {
        case .all:
            return true
        case .service:
            return kind == .serviceStop
        case .jobs:
            return [.workOrder, .expiredJob, .outstandingWork, .suggestedWork, .repairRequest].contains(kind)
        case .billing:
            return [.purchase, .agreement, .subscription, .invoice, .payment].contains(kind)
        case .notes:
            return kind == .note || kind == .toDo
        case .chemistry:
            return kind == .chemistry
        case .equipment:
            return [.equipmentMaintenance, .equipmentRepair, .equipmentReading].contains(kind)
        case .water:
            return kind == .waterFill || kind == .waterEmpty
        }
    }
}

struct CustomerTimelineEvent: Identifiable, Hashable {
    let id: String
    let kind: CustomerTimelineEventKind
    let title: String
    let subtitle: String
    let detail: String
    let date: Date
    var jobId: String? = nil
}

extension CustomerTimelineEvent {
    init(closedJob job: Job) {
        let closedAt = [job.invoiceDate, job.completedAt].compactMap { $0 }.max()
        self.init(
            id: "work-order-\(job.id)",
            kind: .workOrder,
            title: job.type.isEmpty ? "Work order" : job.type,
            subtitle: [job.internalId, job.operationStatus.rawValue, job.billingStatus.rawValue]
                .filter { !$0.isEmpty }.joined(separator: " • "),
            detail: job.description,
            date: closedAt ?? job.createdAt ?? job.dateCreated,
            jobId: job.id
        )
    }
}

@MainActor
final class CustomerTimelineViewModel: ObservableObject {
    @Published private(set) var events: [CustomerTimelineEvent] = []
    @Published private(set) var isLoading = true
    @Published private(set) var hasLoadErrors = false

    private let dataService: any ProductionDataServiceProtocol
    private var loadGeneration = UUID()

    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
    }

    func load(companyId: String, customerId: String, canReadBilling: Bool, canReadAgreements: Bool, canReadTodos: Bool) async {
        let generation = UUID()
        loadGeneration = generation
        isLoading = true
        hasLoadErrors = false
        events = []
        defer {
            if loadGeneration == generation { isLoading = false }
        }

        let db = Firestore.firestore()
        let company = db.collection("companies").document(companyId)
        let customer = company.collection("customers").document(customerId)
        let sources: [(String, @MainActor () async throws -> [CustomerTimelineEvent])] = [
            ("service stops", { try await self.loadServiceStopEvents(company: company, customerId: customerId) }),
            ("stop data", { try await self.loadStopDataEvents(company: company, customerId: customerId) }),
            ("equipment", { try await self.loadEquipmentEvents(company: company, customerId: customerId) }),
            ("water history", { try await self.loadWaterEvents(company: company, customerId: customerId) }),
            ("job comments", { try await self.loadJobComments(company: company, customerId: customerId) }),
            ("notes", { try await self.loadCustomerNoteEvents(customer: customer) }),
            ("profile note", { try await self.loadProfileNote(customer: customer) }),
            ("outstanding work", { try await self.loadOutstandingWorkEvents(customer: customer) }),
            ("expired jobs", { try await self.loadExpiredJobs(customer: customer) }),
            ("suggested work", { try await self.loadSuggestedWork(company: company, customerId: customerId) }),
            ("repair requests", {
                try await self.loadRepairRequests(company.collection("repairRequests"), customerId: customerId, source: "company")
            }),
            ("homeowner repair requests", {
                try await self.loadRepairRequests(
                    db.collection("homeownerRepairRequests").whereField("companyId", isEqualTo: companyId),
                    customerId: customerId,
                    source: "homeowner"
                )
            }),
            ("purchases", { try await self.loadPurchases(company: company, customerId: customerId) }),
            ("agreements", { canReadAgreements ? try await self.loadAgreements(companyId: companyId, customerId: customerId) : [] }),
            ("subscriptions", { canReadBilling ? try await self.loadSubscriptions(companyId: companyId, customerId: customerId) : [] }),
            ("invoices", { canReadBilling ? try await self.loadInvoices(companyId: companyId, customerId: customerId) : [] }),
            ("payments", { canReadBilling ? try await self.loadPayments(companyId: companyId, customerId: customerId) : [] }),
            ("to-dos", { canReadTodos ? try await self.loadTodos(companyId: companyId, customerId: customerId) : [] })
        ]

        await withTaskGroup(of: [CustomerTimelineEvent].self) { group in
            for (name, load) in sources {
                group.addTask { await self.readSource(name, load: load) }
            }
            for await loadedEvents in group {
                guard !Task.isCancelled, loadGeneration == generation else {
                    group.cancelAll()
                    return
                }
                events.append(contentsOf: loadedEvents)
            }
        }
    }

    private func readSource(_ name: String, load: @MainActor () async throws -> [CustomerTimelineEvent]) async -> [CustomerTimelineEvent] {
        do {
            try Task.checkCancellation()
            return try await load()
        } catch let error as NSError where error.domain == FirestoreErrorDomain &&
            error.code == FirestoreErrorCode.permissionDenied.rawValue {
            return []
        } catch {
            if !Task.isCancelled {
                print("[CustomerTimelineViewModel] Unable to load \(name): \(error)")
                hasLoadErrors = true
            }
            return []
        }
    }

    private func loadServiceStopEvents(company: DocumentReference, customerId: String) async throws -> [CustomerTimelineEvent] {
        try await company.collection("serviceStops").whereField("customerId", isEqualTo: customerId)
            .getDocuments().documents.map { document in
                let stop = document.data()
                return CustomerTimelineEvent(
                    id: "service-stop-\(document.documentID)",
                    kind: .serviceStop,
                    title: stop.timelineText("type", "jobName") ?? "Service stop",
                    subtitle: [stop.timelineText("tech"), stop.timelineText("operationStatus"), stop.timelineText("billingStatus")]
                        .compactMap { $0 }.joined(separator: " • "),
                    detail: stop.timelineText("description") ?? "",
                    date: stop.timelineDate("serviceDate"),
                    jobId: stop.timelineText("jobId")
                )
            }
    }

    private func loadStopDataEvents(company: DocumentReference, customerId: String) async throws -> [CustomerTimelineEvent] {
        let documents = try await company.collection("stopData")
            .whereField("customerId", isEqualTo: customerId).getDocuments().documents
        return documents.flatMap { document in
            let data = document.data()
            let date = data.timelineDate("date")
            let measurements = data["equipmentMeasurements"] as? [[String: Any]] ?? []
            let equipmentEvents = measurements.enumerated().map { index, measurement in
                let name = measurement.timelineText("equipmentName") ?? "Equipment"
                let pressure = measurement.timelineValue("poundForcePerSquareInch", "psi", "pressure", "currentPressure")
                let rpm = measurement.timelineValue("revolutionsPerMinute", "rpm")
                let measuredAt = measurement.timelineDate("date")
                return CustomerTimelineEvent(
                    id: "equipment-reading-\(document.documentID)-\(index)",
                    kind: .equipmentReading,
                    title: "\(name) reading",
                    subtitle: measurement.timelineText("status") ?? "",
                    detail: [pressure.map { "\($0) PSI" }, rpm.map { "\($0) RPM" }]
                        .compactMap { $0 }.joined(separator: " • "),
                    date: measuredAt == .distantPast ? date : measuredAt
                )
            }
            let bodyId = data.timelineText("bodyOfWaterId") ?? ""
            let readings = Dictionary(grouping: data["readings"] as? [[String: Any]] ?? []) {
                $0.timelineText("bodyOfWaterId") ?? bodyId
            }
            let dosages = Dictionary(grouping: data["dosages"] as? [[String: Any]] ?? []) {
                $0.timelineText("bodyOfWaterId") ?? bodyId
            }
            let observations = data["observation"] as? [String] ?? []
            var bodies = Set(readings.keys).union(dosages.keys)
            if !observations.isEmpty { bodies.insert(bodyId) }

            return equipmentEvents + bodies.map { id in
                let bodyReadings = readings[id] ?? []
                let bodyDosages = dosages[id] ?? []
                let observation = id == bodyId ? observations.prefix(2).joined(separator: ", ") : ""
                let detail = [chemistryPreview(bodyReadings), chemistryPreview(bodyDosages), observation]
                    .filter { !$0.isEmpty }.joined(separator: " • ")
                return CustomerTimelineEvent(
                    id: "stop-data-\(document.documentID)-\(id)",
                    kind: .chemistry,
                    title: "Water readings recorded",
                    subtitle: "\(bodyReadings.count) readings • \(bodyDosages.count) dosages",
                    detail: detail,
                    date: date
                )
            }
        }
    }

    private func chemistryPreview(_ items: [[String: Any]]) -> String {
        items.prefix(3).map { item in
            [item.timelineText("name"), item.timelineValue("amount"), item.timelineText("UOM")]
                .compactMap { $0 }.joined(separator: " ")
        }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private func loadEquipmentEvents(company: DocumentReference, customerId: String) async throws -> [CustomerTimelineEvent] {
        let equipment = try await company.collection("equipment")
            .whereField("customerId", isEqualTo: customerId).getDocuments().documents

        var events: [CustomerTimelineEvent] = []
        for item in equipment {
            let name = item.data().timelineText("name", "type") ?? "Equipment"
            let itemEvents = await readSource("equipment service history") {
                let history = try await self.dataService.getEquipmentServiceHistory(
                    companyId: company.documentID, equipmentId: item.documentID
                )
                return history.map { record in
                    CustomerTimelineEvent(
                        id: "equipment-\(item.documentID)-\(record.id)",
                        kind: record.type == .repair ? .equipmentRepair : .equipmentMaintenance,
                        title: record.name.isEmpty ? "\(name) \(record.type.rawValue)" : record.name,
                        subtitle: [name, record.techName, record.performedBy.rawValue]
                            .filter { !$0.isEmpty }.joined(separator: " • "),
                        detail: record.description,
                        date: record.date
                    )
                }
            }
            events.append(contentsOf: itemEvents)
        }

        return events
    }

    private func loadWaterEvents(company: DocumentReference, customerId: String) async throws -> [CustomerTimelineEvent] {
        let bodiesOfWater = try await company.collection("bodiesOfWater")
            .whereField("customerId", isEqualTo: customerId).getDocuments().documents

        var events: [CustomerTimelineEvent] = []
        for bodyOfWater in bodiesOfWater {
            let name = bodyOfWater.data().timelineText("name", "type") ?? "Body of water"
            let waterEvents = await readSource("water fill and drain history") {
                let history = try await self.dataService.getBodyOfWaterHistory(
                    companyId: company.documentID, bodyOfWaterId: bodyOfWater.documentID
                )
                return history.map { record in
                    CustomerTimelineEvent(
                        id: "water-\(bodyOfWater.documentID)-\(record.id)",
                        kind: record.type == .fill ? .waterFill : .waterEmpty,
                        title: "\(record.type.rawValue) - \(name)",
                        subtitle: [record.techName, record.gallons.map { "\($0) gal" } ?? ""]
                            .filter { !$0.isEmpty }.joined(separator: " • "),
                        detail: record.description,
                        date: record.date
                    )
                }
            }
            events.append(contentsOf: waterEvents)
        }

        return events
    }

    private func loadJobComments(company: DocumentReference, customerId: String) async throws -> [CustomerTimelineEvent] {
        let jobs = try await company.collection("workOrders")
            .whereField("customerId", isEqualTo: customerId).getDocuments().documents
        var events: [CustomerTimelineEvent] = []

        for job in jobs {
            let fields = job.data()
            let commentEvents = await readSource("work order comments") {
                try await self.dataService.getWorkOrderComments(companyId: company.documentID, workOrderId: job.documentID)
                    .map { comment in
                        CustomerTimelineEvent(
                            id: "work-order-comment-\(job.documentID)-\(comment.id)",
                            kind: .note,
                            title: comment.resolved ? "Work order comment resolved" : "Work order comment",
                            subtitle: [comment.userName ?? comment.authorName, fields.timelineText("type")]
                                .compactMap { $0 }.joined(separator: " • "),
                            detail: comment.comment,
                            date: comment.date ?? fields.timelineDate("dateCreated", "createdAt", "createdAtMillis"),
                            jobId: job.documentID
                        )
                    }
            }
            events.append(contentsOf: commentEvents)
        }

        return events
    }

    private func loadCustomerNoteEvents(customer: DocumentReference) async throws -> [CustomerTimelineEvent] {
        let snapshot = try await customer.collection("notes").getDocuments()

        return snapshot.documents.compactMap { document in
            do {
                var note = try document.data(as: CustomerNote.self)
                note.storedId = note.storedId ?? document.documentID
                return CustomerTimelineEvent(
                    id: "customer-note-\(note.id)",
                    kind: .note,
                    title: note.resolved == true ? "Customer note resolved" : "Customer note",
                    subtitle: [note.displayAuthor, note.bodyOfWaterName ?? ""]
                        .filter { !$0.isEmpty }
                        .joined(separator: " • "),
                    detail: note.displayText,
                    date: note.displayDate
                )
            } catch {
                print("[CustomerTimelineViewModel][loadCustomerNoteEvents] Decode Error: \(error)")
                return nil
            }
        }
    }

    private func loadOutstandingWorkEvents(customer: DocumentReference) async throws -> [CustomerTimelineEvent] {
        let snapshot = try await customer.collection("outstandingWork").getDocuments()

        return snapshot.documents.compactMap { document in
            do {
                let record = try document.data(as: CustomerOutstandingWork.self)
                guard record.billingStatus != JobBillingStatus.expired.rawValue else { return nil }
                let subtitle = [
                    record.displayStatus,
                    record.bodyOfWaterName ?? "",
                    record.serviceLocationName ?? ""
                ]
                    .filter { !$0.isEmpty }
                    .joined(separator: " • ")
                let detail = [record.displayDetail, record.reason ?? ""]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: "\n")

                return CustomerTimelineEvent(
                    id: "outstanding-work-\(document.documentID)",
                    kind: .outstandingWork,
                    title: record.displayTitle,
                    subtitle: subtitle,
                    detail: detail,
                    date: record.displayDate,
                    jobId: record.jobId
                )
            } catch {
                print("[CustomerTimelineViewModel][loadOutstandingWorkEvents] Decode Error: \(error)")
                return nil
            }
        }
    }

    private func loadProfileNote(customer: DocumentReference) async throws -> [CustomerTimelineEvent] {
        guard let fields = try await customer.getDocument().data(),
              let note = fields.timelineText("notes") else { return [] }
        return [CustomerTimelineEvent(
            id: "profile-note-\(customer.documentID)",
            kind: .note,
            title: "Customer profile note",
            subtitle: "",
            detail: note,
            date: fields.timelineDate("updatedAt", "updatedAtMillis", "createdAt", "createdAtMillis", "hireDate")
        )]
    }

    private func loadExpiredJobs(customer: DocumentReference) async throws -> [CustomerTimelineEvent] {
        try await customer.collection("expiredJobs").getDocuments().documents.map { document in
            let fields = document.data()
            return CustomerTimelineEvent(
                id: "expired-job-\(document.documentID)",
                kind: .expiredJob,
                title: fields.timelineText("title", "jobType") ?? "Expired job",
                subtitle: fields.timelineText("jobInternalId") ?? "",
                detail: fields.timelineText("note", "jobDescription") ?? "",
                date: fields.timelineDate("expiredAt", "updatedAt", "createdAt", "expiredAtMillis"),
                jobId: fields.timelineText("jobId") ?? document.documentID
            )
        }
    }

    private func loadSuggestedWork(company: DocumentReference, customerId: String) async throws -> [CustomerTimelineEvent] {
        try await company.collection("suggestedWork").whereField("customerId", isEqualTo: customerId)
            .getDocuments().documents.map { document in
                let fields = document.data()
                return CustomerTimelineEvent(
                    id: "suggested-work-\(document.documentID)",
                    kind: .suggestedWork,
                    title: fields.timelineText("title", "jobType", "jobInternalId") ?? "Suggested work",
                    subtitle: fields.timelineText("status", "suggestionStatus") ?? "Open",
                    detail: fields.timelineText("description", "note", "jobDescription") ?? "",
                    date: fields.timelineDate("statusChangedAt", "updatedAt", "createdAt", "statusChangedAtMillis", "updatedAtMillis"),
                    jobId: fields.timelineText("jobId")
                )
            }
    }

    private func loadRepairRequests(_ query: Query, customerId: String, source: String) async throws -> [CustomerTimelineEvent] {
        try await query.whereField("customerId", isEqualTo: customerId).getDocuments().documents.map { document in
            let fields = document.data()
            let request = RepairRequest.fromQueueFields(id: document.documentID, data: fields, sourcePath: document.reference.path)
            return CustomerTimelineEvent(
                id: "repair-request-\(source)-\(request.id)",
                kind: .repairRequest,
                title: fields.timelineText("title", "issue") ?? "Repair request",
                subtitle: [request.status.rawValue, fields.timelineText("requesterName", "createdByName", "userName"),
                           fields.timelineText("equipmentName")].compactMap { $0 }.joined(separator: " • "),
                detail: fields.timelineText("description", "notes") ?? "",
                date: fields.timelineDate("date", "dateCreated", "createdAt", "updatedAt")
            )
        }
    }

    private func loadPurchases(company: DocumentReference, customerId: String) async throws -> [CustomerTimelineEvent] {
        try await company.collection("purchasedItems").whereField("customerId", isEqualTo: customerId)
            .getDocuments().documents.map { document in
                let fields = document.data()
                let invoiceStatus = (fields["invoiced"] as? Bool == true) ? "Invoiced" : "Not invoiced"
                return CustomerTimelineEvent(
                    id: "purchase-\(document.documentID)",
                    kind: .purchase,
                    title: fields.timelineText("name") ?? "Purchased item",
                    subtitle: [fields.timelineText("venderName"), fields.timelineText("assignmentStatus"), invoiceStatus]
                        .compactMap { $0 }.joined(separator: " • "),
                    detail: fields.timelineText("notes") ?? "",
                    date: fields.timelineDate("date", "datePurchased", "createdAt"),
                    jobId: fields.timelineText("jobId", "workOrderId", "assignedJobId")
                )
            }
    }

    private func loadAgreements(companyId: String, customerId: String) async throws -> [CustomerTimelineEvent] {
        try await dataService.getSalesAgreements(companyId: companyId, customerId: customerId).map { agreement in
            CustomerTimelineEvent(
                id: "agreement-\(agreement.id)", kind: .agreement,
                title: agreement.title.isEmpty ? "Service agreement" : agreement.title,
                subtitle: agreement.status.rawValue, detail: agreement.description,
                date: agreement.acceptedAt ?? agreement.sentAt ?? agreement.updatedAt ?? agreement.createdAt ?? .distantPast,
                jobId: agreement.jobId ?? agreement.workOrderId
            )
        }
    }

    private func loadSubscriptions(companyId: String, customerId: String) async throws -> [CustomerTimelineEvent] {
        try await dataService.getSalesBillingSubscriptions(companyId: companyId, customerId: customerId).map { subscription in
            CustomerTimelineEvent(
                id: "subscription-\(subscription.id)", kind: .subscription, title: "Billing subscription",
                subtitle: subscription.status.rawValue,
                detail: timelineMoney(subscription.amountCents, currency: subscription.currency),
                date: subscription.currentPeriodStart ?? subscription.updatedAt ?? subscription.createdAt ?? .distantPast
            )
        }
    }

    private func loadInvoices(companyId: String, customerId: String) async throws -> [CustomerTimelineEvent] {
        try await dataService.getSalesInvoices(companyId: companyId, customerId: customerId).map { invoice in
            CustomerTimelineEvent(
                id: "invoice-\(invoice.id)", kind: .invoice,
                title: invoice.invoiceNumber.isEmpty ? "Sales invoice" : invoice.invoiceNumber,
                subtitle: [invoice.status.rawValue, timelineMoney(invoice.totalAmountCents, currency: invoice.currency)]
                    .joined(separator: " • "),
                detail: invoice.memo ?? "",
                date: invoice.sentAt ?? invoice.createdAt ?? invoice.updatedAt ?? invoice.dueDate ?? .distantPast,
                jobId: invoice.jobId
            )
        }
    }

    private func loadPayments(companyId: String, customerId: String) async throws -> [CustomerTimelineEvent] {
        try await dataService.getSalesPayments(companyId: companyId, customerId: customerId).map { payment in
            CustomerTimelineEvent(
                id: "payment-\(payment.id)", kind: .payment, title: "Payment",
                subtitle: [payment.status.rawValue, payment.method.rawValue,
                           timelineMoney(payment.amountCents, currency: payment.currency)].joined(separator: " • "),
                detail: payment.memo,
                date: payment.receivedAt ?? payment.createdAt ?? payment.updatedAt ?? .distantPast
            )
        }
    }

    private func loadTodos(companyId: String, customerId: String) async throws -> [CustomerTimelineEvent] {
        let workspace = try await dataService.getCompanyTodoWorkspace(companyId: companyId)
        return workspace.todos.filter { todo in
            let relatedCustomerId = todo.relatedEntity?.type == "customer" ? todo.relatedEntity?.id : nil
            return (relatedCustomerId ?? todo.linkedCustomerId) == customerId
        }.map { todo in
            CustomerTimelineEvent(
                id: "todo-\(todo.id)", kind: .toDo, title: todo.title, subtitle: todo.statusLabel,
                detail: todo.description, date: todo.completedAt ?? todo.updatedAt ?? todo.dateCreated,
                jobId: todo.linkedJobId
            )
        }
    }

    private func timelineMoney(_ cents: Int, currency: String) -> String {
        (Decimal(cents) / 100).formatted(.currency(code: currency.isEmpty ? "USD" : currency.uppercased()))
    }
}

private extension Dictionary where Key == String, Value == Any {
    func timelineText(_ keys: String...) -> String? {
        keys.lazy.compactMap { self[$0] as? String }
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    func timelineValue(_ keys: String...) -> String? {
        for key in keys {
            if let text = timelineText(key) { return text }
            if let number = self[key] as? NSNumber { return number.stringValue }
        }
        return nil
    }

    func timelineDate(_ keys: String...) -> Date {
        for key in keys {
            if let timestamp = self[key] as? Timestamp { return timestamp.dateValue() }
            if let date = self[key] as? Date { return date }
            if let millis = self[key] as? NSNumber { return Date(timeIntervalSince1970: millis.doubleValue / 1000) }
            if let text = self[key] as? String {
                let formatter = ISO8601DateFormatter()
                if let date = formatter.date(from: text) { return date }
                formatter.formatOptions.insert(.withFractionalSeconds)
                if let date = formatter.date(from: text) { return date }
            }
        }
        return .distantPast
    }
}

struct CustomerTimelineView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @EnvironmentObject private var customerProfileVM: CustomerProfileViewModel
    @EnvironmentObject private var dataService: ProductionDataService
    @StateObject private var VM: CustomerTimelineViewModel
    @State private var selectedFilter: CustomerTimelineFilter = .all
    @State private var visibleLimit = 25
    let customer: Customer

    private var jobs: [Job] {
        customerProfileVM.jobs(companyId: masterDataManager.currentCompany?.id, customerId: customer.id)
    }

    private var canReadBilling: Bool {
        masterDataManager.hasCompanyPermission("400") || masterDataManager.hasCompanyPermission("404")
    }

    private var canReadAgreements: Bool {
        canReadBilling || masterDataManager.hasCompanyPermission("430") || masterDataManager.hasCompanyPermission("628")
    }

    private var canReadTodos: Bool {
        masterDataManager.isFeatureEnabled(.todoList) && masterDataManager.hasCompanyPermission("312")
    }

    init(dataService: any ProductionDataServiceProtocol, customer: Customer) {
        _VM = StateObject(wrappedValue: CustomerTimelineViewModel(dataService: dataService))
        self.customer = customer
    }

    var body: some View {
        let customerJobs = jobs
        let events = VM.events + customerJobs.filter(\.isClosedForCustomerHistory).map(CustomerTimelineEvent.init(closedJob:))
        let filteredEvents = events.filter { selectedFilter.contains($0.kind) }.sorted { left, right in
            left.date == right.date ? left.id < right.id : left.date > right.date
        }
        let displayedEvents = filteredEvents.prefix(visibleLimit)
        let jobsById = Dictionary(customerJobs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.poolBlue)
                    .frame(width: 34, height: 34)
                    .background(Color.poolBlue.opacity(0.13), in: Circle())

                Text("Customer Timeline")
                    .font(.headline.weight(.semibold))

                Spacer()

                if VM.isLoading {
                    ProgressView()
                }
            }

            filterPicker

            if VM.isLoading && displayedEvents.isEmpty {
                Text("Loading customer history…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            } else if displayedEvents.isEmpty {
                ContentUnavailableView(
                    selectedFilter == .all ? "No History" : "No \(selectedFilter.rawValue) Events",
                    systemImage: "clock.arrow.circlepath",
                    description: VM.hasLoadErrors ? Text("Some history could not be loaded.") : nil
                )
                .padding(.vertical, 8)
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(displayedEvents) { event in
                        let isLast = event.id == displayedEvents.last?.id
                        if let jobId = event.jobId, let job = jobsById[jobId] {
                            CustomerJobLink(job: job, dataService: dataService) {
                                timelineRow(event: event, isLast: isLast, linksToJob: true)
                            }
                        } else {
                            timelineRow(event: event, isLast: isLast)
                        }
                    }
                }

                if filteredEvents.count > visibleLimit {
                    Button("Show more") { visibleLimit += 25 }
                        .font(.subheadline.weight(.semibold))
                }

                if VM.hasLoadErrors && !VM.isLoading {
                    Text("Some history could not be loaded.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.07), lineWidth: 1)
        )
        .task(id: "\(customer.id)/\(canReadBilling)/\(canReadAgreements)/\(canReadTodos)") {
            if let company = masterDataManager.currentCompany {
                await VM.load(
                    companyId: company.id, customerId: customer.id,
                    canReadBilling: canReadBilling, canReadAgreements: canReadAgreements, canReadTodos: canReadTodos
                )
            }
        }
    }

    private func timelineRow(event: CustomerTimelineEvent, isLast: Bool, linksToJob: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(event.kind.color.opacity(0.12))
                        .frame(width: 34, height: 34)
                    Image(systemName: event.kind.systemImage)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(event.kind.color)
                }

                if !isLast {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.2))
                        .frame(width: 1)
                        .frame(minHeight: 42)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    Text(event.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer(minLength: 8)
                    Text(event.kind.rawValue)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .foregroundStyle(event.kind.color)
                        .background(Capsule().fill(event.kind.color.opacity(0.12)))

                    if linksToJob {
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }

                if event.date > Date(timeIntervalSince1970: 0) {
                    Text(event.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !event.subtitle.isEmpty {
                    Text(event.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !event.detail.isEmpty {
                    Text(event.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .padding(.bottom, isLast ? 0 : 14)
        }
        .contentShape(Rectangle())
    }

    private var filterPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CustomerTimelineFilter.allCases) { filter in
                    Button {
                        selectedFilter = filter
                        visibleLimit = 25
                    } label: {
                        Text(filter.rawValue)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(selectedFilter == filter ? Color.white : Color.secondary)
                            .background(
                                Capsule()
                                    .fill(selectedFilter == filter ? Color.accentColor : Color.primary.opacity(0.035))
                            )
                            .overlay(
                                Capsule()
                                    .stroke(selectedFilter == filter ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.07), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedFilter == filter ? .isSelected : [])
                }
            }
        }
    }
}

struct CustomerServiceHistoryView: View {
    @EnvironmentObject var masterDataManager : MasterDataManager


    @StateObject var customerVM : CustomerViewModel
    @StateObject var jobVM : JobViewModel
    @StateObject var serviceStopVM : ServiceStopsViewModel
    @StateObject var stopDataVM : StopDataViewModel
    @StateObject var serviceLocationVM : ServiceLocationViewModel
    @StateObject var bodyOfWaterVM : BodyOfWaterViewModel

    @State var customer:Customer
    
    init(dataService:any ProductionDataServiceProtocol,customer:Customer) {
        _customerVM = StateObject(wrappedValue: CustomerViewModel(dataService: dataService))
        _jobVM = StateObject(wrappedValue: JobViewModel(dataService: dataService))
        _serviceStopVM = StateObject(wrappedValue: ServiceStopsViewModel(dataService: dataService))
        _stopDataVM = StateObject(wrappedValue: StopDataViewModel(dataService: dataService))
        _serviceLocationVM = StateObject(wrappedValue: ServiceLocationViewModel(dataService: dataService))
        _bodyOfWaterVM = StateObject(wrappedValue: BodyOfWaterViewModel(dataService: dataService))
        _customer = State(wrappedValue: customer)
        
    }
    
    @StateObject var settingsVM = SettingsViewModel(dataService: ProductionDataService())
    
    @State var edit:Bool = false
    @State var bodyOfWaterId:String = "1"
    @State var startDate:Date = Date()
    @State var endDate:Date = Date()
    @State var serviceLocationList:[ServiceLocation] = []
    @State var serviceLocation:ServiceLocation = ServiceLocation(
        id: "",
        nickName: "",
        address: Address(
            streetAddress: "",
            city: "",
            state: "",
            zip: "",
            latitude: 0,
            longitude: 0
        ),
        gateCode: "",
        mainContact: Contact(
            id: "",
            name: "",
            phoneNumber: "",
            email: ""
        ),
        bodiesOfWaterId: [],
        rateType: "",
        laborType: "",
        chemicalCost: "",
        laborCost: "",
        rate: "",
        customerId: "",
        customerName: "",
        preText: false,
        isActive: true
    )
    
    @State var bodyOfWaterList:[BodyOfWater] = []
    @State var bodyOfWater = BodyOfWater(id: "", name: "", gallons: "", material: "", customerId: "", serviceLocationId: "", lastFilled: Date(),
                                         isActive: true)
    
    @State var viewList:[String] = ["Chem History","Service History","Equipment History"]
    @State var stringView:String = "Chem History"
    var body: some View {
        VStack{
            ScrollView(showsIndicators: false){
                HStack{
                    Button(action: {
                        edit.toggle()
                    }, label: {
                        Text("Edit")
                        
                    })
                    Spacer()
                }
                .padding()
                locationAndBodyOfWaterPicker
                switch stringView{
                case "Chem History":
                    chemHistory
                case "Service History":
                    serviceHistory
                case "Equipment History":
                    equipmentHistory
                default:
                    chemHistory
                }
            }
        }
        .task {
            do {
                if let company = masterDataManager.currentCompany{
                    if let cus = masterDataManager.selectedCustomer {
                        customer = cus
                    } else {
                        masterDataManager.selectedCustomer = customer
                    }
                 
                        try await serviceLocationVM.getAllCustomerServiceLocationsById(companyId: company.id, customerId: customer.id)
                        serviceLocationList = serviceLocationVM.serviceLocations
                        if serviceLocationList.count != 0{
                            serviceLocation = serviceLocationList.first!
                            masterDataManager.selectedServiceLocation = serviceLocationList.first
                        }
                    
          
//                        try await bodyOfWaterVM.getAllBodiesOfWaterByServiceLocation(companyId: company.id, serviceLocation: serviceLocation)
//                        bodyOfWaterList = bodyOfWaterVM.bodiesOfWater
//                        if bodyOfWaterList.count != 0{
//                            bodyOfWater = bodyOfWaterList.first!
//                            masterDataManager.selectedBodyOfWater = bodyOfWaterList.first
//
//                        }
//
//                    try await stopDataVM.getStopDataByBodyOfWater(companyId: company.id, bodyOfWaterId: bodyOfWater.id)
//                    try await serviceStopVM.getAllServiceStopsByCustomer(companyId: company.id, customerId: customer.id, startDate: startDate, endDate: endDate)

                    try await settingsVM.getDosageTemplates(companyId: company.id)
                    try await settingsVM.getReadingTemplates(companyId: company.id)
                    
                }
            } catch {
                print("Customer History Error On Appear")
            }
        }
        .onChange(of: masterDataManager.selectedCustomer, perform: { selectedCustomer in
            Task{
                do {
                    if let company = masterDataManager.currentCompany{
                        if let cus = masterDataManager.selectedCustomer {
                            customer = cus
                        } else {
                            masterDataManager.selectedCustomer = customer
                        }
           
                            try await serviceLocationVM.getAllCustomerServiceLocationsById(companyId: company.id, customerId: customer.id)
                            serviceLocationList = serviceLocationVM.serviceLocations
                            if serviceLocationList.count != 0{
                                serviceLocation = serviceLocationList.first!
                                masterDataManager.selectedServiceLocation = serviceLocationList.first

                            }
//
//
//                            try await bodyOfWaterVM.getAllBodiesOfWaterByServiceLocation(companyId: company.id, serviceLocation: serviceLocation)
//                            bodyOfWaterList = bodyOfWaterVM.bodiesOfWater
//                            if bodyOfWaterList.count != 0{
//                                bodyOfWater = bodyOfWaterList.first!
//                                masterDataManager.selectedBodyOfWater = bodyOfWaterList.first
//
//                            }
//
//                        try await stopDataVM.getStopDataByBodyOfWater(companyId: company.id, bodyOfWaterId: bodyOfWater.id)
//                        try await serviceStopVM.getAllServiceStopsByCustomer(companyId: company.id, customerId: customer.id, startDate: startDate, endDate: endDate)

                    }
                } catch {
                    print("Customer History Error on Change of Customer")
                }
            }
        })
        .onChange(of: serviceLocation, perform: { location in
            Task{
                do {
                    if let company = masterDataManager.currentCompany{
               
                            try await bodyOfWaterVM.getAllBodiesOfWaterByServiceLocation(companyId: company.id, serviceLocation: location)
                            bodyOfWaterList = bodyOfWaterVM.bodiesOfWater
                            if bodyOfWaterList.count != 0{
                                bodyOfWater = bodyOfWaterList.first!
                                masterDataManager.selectedBodyOfWater = bodyOfWaterList.first
                            }
//
//                        try await stopDataVM.getStopDataByBodyOfWater(companyId: company.id, bodyOfWaterId: bodyOfWater.id)
//                        try await serviceStopVM.getAllServiceStopsByCustomer(companyId: company.id, customerId: customer.id, startDate: startDate, endDate: endDate)

                    }
                } catch {
                    print("Change Of service Location Error")
                }
            }
        })
        .onChange(of: bodyOfWater, perform: { selectedBodyOfWater in
            Task{
                if let company = masterDataManager.currentCompany{

                do {
    
                                masterDataManager.selectedBodyOfWater = selectedBodyOfWater
                     
                        try await stopDataVM.getStopDataByBodyOfWater(companyId: company.id, bodyOfWaterId: selectedBodyOfWater.id)
                        

                } catch {
                    print("Change of body of water Error - Get Stop Data Error")
                }
                    do {
                        if let customer = masterDataManager.selectedCustomer {
                            //This should be by body of Water
                            try await serviceStopVM.getServiceStopsBetweenDatesAndByCustomer(companyId: company.id, startDate: startDate, endDate: endDate, customer: customer)
                            
                            //                        try await serviceStopVM.getServiceStopsBetweenDatesAndByType(companyId: company.id, startDate: startDate, endDate: endDate, workOrderType: "All")
                        }
                    } catch {
                        print("Change of body of water Error - Get Service Stop Error")
                    }
                }

            }
        })

    }
}


extension CustomerServiceHistoryView{
    var locationAndBodyOfWaterPicker: some View {
        HStack{
            Picker("Service Location", selection: $serviceLocation) {
                Text("Pick Location")
                ForEach(serviceLocationList) {
                    Text($0.address.streetAddress).tag($0)
                }
            }
            Picker("Body Of Water", selection: $bodyOfWater) {
                Text("Pick Body Of Water")
                ForEach(bodyOfWaterList) {
                    Text($0.name).tag($0)
                }
            }
            Picker("View", selection: $stringView) {
                ForEach(viewList,id:\.self){
                    Text($0).tag($0)
            }
        }
    }

}
    var serviceHistory: some View {
        VStack{
            
            Text("Service History")
            ScrollView(.horizontal){
                ForEach(serviceStopVM.serviceStops) { datum in
                    HStack{
                        Text("\(fullDate(date:datum.serviceDate))")
                        Text("\(datum.tech)")
                        Text("\(datum.type)")
                        switch datum.operationStatus {
                        case .finished:
                            Text("\(datum.operationStatus.rawValue)")
                                .foregroundColor(Color.green)
                        case .notFinished:
                            Text("\(datum.operationStatus.rawValue)")
                                .foregroundColor(Color.red)
                        case .skipped:
                            Text("Skipped)")
                                .foregroundColor(Color.realYellow)
                        }
                        Button(action: {
                            
                        }, label: {
                            Text("See Details")
                        })
                        .foregroundColor(Color.basicFontText)
                        .padding(5)
                        .background(Color.accentColor)
                        .cornerRadius(5)
                        .padding(5)
                        
                    }
                }
            }
        }
    }
    var equipmentHistory: some View {
        VStack{
            
            Text("Equipment History")

        }
    }
    var chemHistory: some View {
        VStack{
            
            Text("Chem History")
            ScrollView(.horizontal){
                titleRow
                ForEach(stopDataVM.readingHistory) { datum in
                    
//                        EditStopDataRowView(stopData: $datum, readingTemplates: settingsVM.readingTemplates, dosageTemplate: settingsVM.dosageTemplates,bodyOfWaterId: bodyOfWaterId)
                        
                        StopDataRowView(stopData: datum, readingTemplates: settingsVM.readingTemplates, dosageTemplate: settingsVM.dosageTemplates)
                    
                }
            }
        }
    }
    var titleRow: some View {
        HStack{
            Text("00-00-0000")
                .foregroundColor(Color.clear)
                .overlay(Text("Date"))
            HStack{
                ForEach(settingsVM.readingTemplates){ template in
                    Text("\(template.name)")
                        .frame(minWidth: 35)
                }
            }
            HStack{
                ForEach(settingsVM.dosageTemplates){ template in
                    Text("\(template.name ?? "")")
                        .frame(minWidth: 35)
                }
            }
            Spacer()
        }
    }
}
