import FirebaseFunctions
import SwiftUI

struct ChemicalDispenserStopView: View {
    let companyId: String
    let stopId: String
    let bodyOfWaterId: String

    @State private var dispensers: [Dispenser] = []
    @State private var editor: Editor?
    @State private var errorMessage: String?

    private var scope: [String: Any] {
        ["companyId": companyId, "stopId": stopId, "bodyOfWaterId": bodyOfWaterId]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
                Button("Retry loading dispensers") { Task { await load() } }
            }
            ForEach(dispensers) { dispenser in
                VStack(alignment: .leading, spacing: 8) {
                    Text(dispenser.equipmentName).font(.headline)
                    Text("\(dispenser.stock.productName) · \(dispenser.stock.capacity, format: .number) gal")
                    Text("Estimated level · \(dispenser.connection.level.label)")
                    if let time = dispenser.connection.levelAtMs {
                        Text("\(dateString(time)) · \(dispenser.connection.levelBy ?? "")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Setting · \(dispenser.setting?.label ?? "Unrecorded")")
                    if let setting = dispenser.setting {
                        Text("\(dateString(setting.atMs)) · \(setting.recordedBy)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text("\(dispenser.stock.full) full · \(dispenser.stock.connected) connected · \(dispenser.stock.empty) empty · \(dispenser.stock.partial) partial")
                    Text("\(dispenser.stock.total) drums on site").foregroundStyle(.secondary)
                    if let request = dispenser.openRequest {
                        Text("Delivery requested · \(request.quantity) drums").fontWeight(.semibold)
                    } else if dispenser.stock.full <= dispenser.stock.threshold {
                        Text(dispenser.stock.full == 0 ? "No full spares remain. Request a delivery." : "Low supply. Consider requesting a delivery.")
                            .fontWeight(.semibold)
                    }
                    Button("Record level or setting") { editor = Editor(action: .observe, dispenser: dispenser) }
                    if dispenser.stock.full > 0 {
                        Button("Swap drum") { editor = Editor(action: .swap, dispenser: dispenser) }
                    }
                    if dispenser.openRequest == nil {
                        Button("Request delivery") { editor = Editor(action: .request, dispenser: dispenser) }
                    }
                    if !dispenser.history.isEmpty {
                        DisclosureGroup("Recent dispenser history") {
                            ForEach(dispenser.history, id: \.displayId) { event in
                                Text(historyLabel(event)).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .task(id: bodyOfWaterId) { await load() }
        .sheet(item: $editor) { editor in
            ChemicalDispenserEntryView(editor: editor) { payload in
                do {
                    _ = try await call(payload)
                    self.editor = nil
                    await load()
                } catch {
                    if (error as NSError).code == FunctionsErrorCode.aborted.rawValue { await load() }
                    throw error
                }
            }
        }
    }

    @MainActor private func load() async {
        do {
            let data = try await call(["action": "get"])
            let json = try JSONSerialization.data(withJSONObject: data)
            let result = try JSONDecoder().decode(Response.self, from: json)
            guard !Task.isCancelled else { return }
            dispensers = result.dispensers
            errorMessage = nil
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }

    @MainActor private func call(_ payload: [String: Any]) async throws -> Any {
        let input = scope.merging(payload) { _, value in value }
        return try await Functions.functions().httpsCallable("manageChemicalDispensers").call(input).data
    }

    private func dateString(_ time: Double) -> String {
        Date(timeIntervalSince1970: time / 1000).formatted(date: .abbreviated, time: .shortened)
    }

    private func historyLabel(_ event: HistoryItem) -> String {
        let value: String
        switch event.action {
        case "setting": value = "Setting · \(event.setting?.label ?? "Unknown")"
        case "swap":
            if let duration = event.durationMs {
                let days = (duration / 86_400_000).formatted(.number.precision(.fractionLength(0...1)))
                value = "Drum swapped after \(days) days"
            } else {
                value = "Drum swapped"
            }
        default: value = "Level · \(event.level?.label ?? "Unknown")"
        }
        return "\(value) · \(dateString(event.atMs)) · \(event.recordedBy)"
    }

    private struct Response: Decodable {
        let dispensers: [Dispenser]
    }

    fileprivate struct Dispenser: Decodable, Identifiable {
        var id: String { equipmentId }
        let equipmentId: String
        let equipmentName: String
        let revision: Int
        let stock: Stock
        let connection: Connection
        let setting: Setting?
        let openRequest: DeliveryRequest?
        let history: [HistoryItem]
    }

    fileprivate struct Stock: Decodable {
        let productName: String
        let capacity: Double
        let full: Int
        let connected: Int
        let empty: Int
        let partial: Int
        let threshold: Int
        let revision: Int
        var total: Int { full + connected + empty + partial }
    }

    fileprivate struct Connection: Decodable {
        let level: Level
        let levelAtMs: Double?
        let levelBy: String?
        let revision: Int
    }

    fileprivate struct Setting: Decodable {
        let mode: Mode
        let timerValue: String
        let timerScale: String
        let atMs: Double
        let recordedBy: String
        var label: String { [mode.label, timerValue, timerScale].filter { !$0.isEmpty }.joined(separator: " · ") }
    }

    fileprivate struct DeliveryRequest: Decodable {
        let quantity: Int
    }

    fileprivate struct HistoryItem: Decodable {
        let id: String
        let action: String
        let atMs: Double
        let recordedBy: String
        let durationMs: Double?
        let level: Level?
        let setting: Setting?
        var displayId: String { "\(id)-\(action)" }
    }

    fileprivate enum Level: String, Codable, CaseIterable {
        case empty, quarter, half, threeQuarters, full, unknown

        var label: String {
            switch self {
            case .empty: "Empty"
            case .quarter: "¼"
            case .half: "½"
            case .threeQuarters: "¾"
            case .full: "Full"
            case .unknown: "Unknown"
            }
        }
    }

    fileprivate enum Mode: String, Codable, CaseIterable {
        case off, continuous, timer
        var label: String { rawValue.capitalized }
    }

    fileprivate enum Action: String {
        case observe, swap, request
        var title: String {
            switch self {
            case .observe: "Record Level or Setting"
            case .swap: "Swap Drum"
            case .request: "Request Delivery"
            }
        }
    }

    fileprivate struct Editor: Identifiable {
        let id = UUID()
        let action: Action
        let dispenser: Dispenser
    }
}

private struct ChemicalDispenserEntryView: View {
    let editor: ChemicalDispenserStopView.Editor
    let save: @MainActor ([String: Any]) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var level: ChemicalDispenserStopView.Level?
    @State private var mode: ChemicalDispenserStopView.Mode?
    @State private var timerValue = ""
    @State private var timerScale = ""
    @State private var disposition = "empty"
    @State private var quantity = "1"
    @State private var note = ""
    @State private var errorMessage: String?
    @State private var busy = false
    @State private var operationId = UUID().uuidString
    @State private var previousInput: Data?

    var body: some View {
        NavigationStack {
            Form {
                switch editor.action {
                case .observe:
                    levelPicker("Estimated level", placeholder: "Leave unchanged")
                    Picker("Setting", selection: $mode) {
                        Text("Leave unchanged").tag(ChemicalDispenserStopView.Mode?.none)
                        ForEach(ChemicalDispenserStopView.Mode.allCases, id: \.self) { value in
                            Text(value.label).tag(Optional(value))
                        }
                    }
                    if mode == .timer {
                        TextField("Timer value", text: $timerValue)
                        TextField("Unit or scale on device", text: $timerScale)
                    }
                case .swap:
                    Picker("Old drum", selection: $disposition) {
                        Text("Empty").tag("empty")
                        Text("Partial spare").tag("partial")
                    }
                    levelPicker("New drum level", placeholder: "Choose a level")
                case .request:
                    TextField("Drums requested", text: $quantity).keyboardType(.numberPad)
                    TextField("Note for office", text: $note)
                }
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .disabled(busy)
            .navigationTitle(editor.action.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(busy ? "Saving…" : "Save") { Task { await submit() } }.disabled(busy || !valid)
                }
            }
        }
        .interactiveDismissDisabled(busy)
    }

    private func levelPicker(_ title: String, placeholder: String) -> some View {
        Picker(title, selection: $level) {
            Text(placeholder).tag(ChemicalDispenserStopView.Level?.none)
            ForEach(ChemicalDispenserStopView.Level.allCases, id: \.self) { value in
                Text(value.label).tag(Optional(value))
            }
        }
    }

    private var valid: Bool {
        switch editor.action {
        case .observe: (level != nil || mode != nil) && (mode != .timer || !timerValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        case .swap: level != nil
        case .request: (1...10_000).contains(Int(quantity) ?? 0)
        }
    }

    @MainActor private func submit() async {
        guard !busy, valid else { return }
        busy = true
        defer { busy = false }
        errorMessage = nil
        let dispenser = editor.dispenser
        var payload: [String: Any] = [
            "action": editor.action.rawValue, "equipmentId": dispenser.equipmentId,
            "dispenserRevision": dispenser.revision, "connectionRevision": dispenser.connection.revision,
            "stockRevision": dispenser.stock.revision,
        ]
        if let level { payload["level"] = level.rawValue }
        if let mode {
            payload["mode"] = mode.rawValue
            payload["timerValue"] = timerValue
            payload["timerScale"] = timerScale
        }
        if editor.action == .swap { payload["disposition"] = disposition }
        if editor.action == .request {
            payload["quantity"] = Int(quantity)
            payload["note"] = note
        }
        do {
            let currentInput = try JSONSerialization.data(withJSONObject: payload, options: .sortedKeys)
            if previousInput != nil, previousInput != currentInput { operationId = UUID().uuidString }
            previousInput = currentInput
            payload["requestId"] = operationId
            try await save(payload)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ChemicalDeliveryReceivingView: View {
    let companyId: String
    var stopId: String?

    @State private var deliveries: [Delivery] = []
    @State private var selected: Delivery?
    @State private var error: String?

    private var scope: [String: Any] {
        var values: [String: Any] = ["companyId": companyId, "assignedOnly": true]
        if let stopId { values["stopId"] = stopId }
        return values
    }

    var body: some View {
        Group {
            if stopId == nil {
                List {
                    if deliveries.isEmpty && error == nil { Text("No assigned deliveries") }
                    deliveryRows
                }
                .refreshable { await load() }
                .navigationTitle("Chemical Deliveries")
            } else if !deliveries.isEmpty || error != nil {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Chemical deliveries").font(.headline)
                    deliveryRows
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .task(id: companyId + (stopId ?? "")) { await load() }
        .sheet(item: $selected) { delivery in
            ChemicalDeliveryDropForm(delivery: delivery) { fields in
                let payload = scope.merging(fields) { _, newValue in newValue }
                _ = try await Functions.functions().httpsCallable("manageChemicalDeliveries").call(payload)
                selected = nil
                await load()
            }
        }
    }

    private var deliveryRows: some View {
        Group {
            if let error {
                Text(error).foregroundStyle(.red)
                Button("Retry") { Task { await load() } }
            }
            ForEach(deliveries) { delivery in
                VStack(alignment: .leading, spacing: 6) {
                    Text(delivery.siteName).font(.headline)
                    Text("Expected \(delivery.expectedDate)")
                    ForEach(delivery.lines) { line in
                        Text("\(line.name) · \(line.capacity, format: .number) gal · \(line.received) of \(line.requested) received")
                    }
                    ForEach(delivery.drops) { drop in
                        Text("Drop \(drop.reference) · \(drop.deliveredDate)").foregroundStyle(.secondary)
                    }
                    if delivery.status != "received" {
                        Button("Confirm delivery") { selected = delivery }
                            .buttonStyle(.bordered)
                    }
                }
                .font(.subheadline)
            }
        }
    }

    @MainActor private func load() async {
        do {
            let payload = scope.merging(["action": "list"]) { _, newValue in newValue }
            let response = try await Functions.functions().httpsCallable("manageChemicalDeliveries").call(payload).data
            let data = try JSONSerialization.data(withJSONObject: response)
            let result = try JSONDecoder().decode(DeliveryList.self, from: data)
            guard !Task.isCancelled else { return }
            deliveries = result.deliveries
            error = nil
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }

    private struct DeliveryList: Decodable {
        let deliveries: [Delivery]
    }

    struct Delivery: Decodable, Identifiable {
        let id: String
        let siteName: String
        let method: String
        let expectedDate: String
        let status: String
        let revision: Int
        let lines: [DeliveryLine]
        let drops: [Drop]
    }

    struct DeliveryLine: Decodable, Identifiable {
        var id: String { stockId }
        let stockId: String
        let name: String
        let capacity: Double
        let received: Int
        let requested: Int
    }

    struct Drop: Decodable, Identifiable {
        let id: String
        let reference: String
        let deliveredDate: String
    }
}

private struct ChemicalDeliveryDropForm: View {
    let delivery: ChemicalDeliveryReceivingView.Delivery
    let save: @MainActor ([String: Any]) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var reference = ""
    @State private var quantities: [String: String] = [:]
    @State private var empties: [String: String] = [:]
    @State private var operationId = UUID().uuidString
    @State private var priorInput: Data?
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Actual delivery date", selection: $date, displayedComponents: .date)
                TextField(delivery.method == "vendor" ? "Vendor ticket or receipt number" : "Drop reference", text: $reference)
                ForEach(delivery.lines) { line in
                    Section("\(line.name) · \(line.capacity, format: .number) gal") {
                        TextField("Drums received", text: count(for: line.stockId, values: $quantities))
                            .keyboardType(.numberPad)
                        TextField("Empties collected", text: count(for: line.stockId, values: $empties))
                            .keyboardType(.numberPad)
                    }
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .disabled(busy)
            .navigationTitle("Confirm Delivery")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) { Button(busy ? "Saving…" : "Save") { Task { await submit() } }.disabled(busy) }
            }
        }
        .interactiveDismissDisabled(busy)
    }

    private func count(for id: String, values: Binding<[String: String]>) -> Binding<String> {
        Binding(get: { values.wrappedValue[id] ?? "" }, set: { values.wrappedValue[id] = $0 })
    }

    @MainActor private func submit() async {
        guard !busy else { return }
        let trimmedReference = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedReference.isEmpty else { error = "Enter the drop reference."; return }
        var lines: [[String: Any]] = []
        for line in delivery.lines {
            let received = quantities[line.stockId, default: ""]
            let empty = empties[line.stockId, default: ""]
            guard let quantity = Int(received.isEmpty ? "0" : received), quantity >= 0, quantity <= line.requested - line.received,
                  let pickup = Int(empty.isEmpty ? "0" : empty), (0...10_000).contains(pickup) else {
                error = "Check the received and empty drum counts."
                return
            }
            if quantity > 0 || pickup > 0 { lines.append(["stockId": line.stockId, "quantity": quantity, "empties": pickup]) }
        }
        guard !lines.isEmpty else { error = "Enter a received quantity or empty pickup."; return }
        busy = true
        error = nil
        defer { busy = false }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        var payload: [String: Any] = ["action": "receive", "orderId": delivery.id, "revision": delivery.revision,
             "deliveredDate": formatter.string(from: date), "dropReference": trimmedReference, "lines": lines]
        do {
            let signature = try JSONSerialization.data(withJSONObject: payload, options: .sortedKeys)
            if priorInput != nil, priorInput != signature { operationId = UUID().uuidString }
            priorInput = signature
            payload["requestId"] = operationId
            try await save(payload)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
