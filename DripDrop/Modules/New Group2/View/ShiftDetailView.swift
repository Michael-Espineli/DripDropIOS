//
//  ShiftDetailView.swift
//  DripDrop
//
//  Created by Michael Espineli on 5/27/25.
//

//
//  ShiftCardView.swift
//  DripDrop
//
//  Created by Michael Espineli on 5/18/25.
//

import SwiftUI

@MainActor
final class ShiftDetailViewModel:ObservableObject{
    private var dataService:any ProductionDataServiceProtocol
    init(dataService:any ProductionDataServiceProtocol){
        self.dataService = dataService
    }
    @Published private(set) var workLogs:[WorkLog] = []
    @Published private(set) var activeRoute: ActiveRoute? = nil

    @Published private(set) var timeMin: Int? = nil
    @Published private(set) var milage: Int? = nil

    func onLoad(companyId:String, user:DBUser, workShift:WorkShift) async throws {
        self.timeMin = workShift.estimatedTime
        self.workLogs = try await dataService.getWorkLogByShift(companyId: companyId, shiftId: workShift.id, userId: user.id)
        var updatedMin = 0
        
        for log in workLogs {
            if log.type == .working {
                if let endTime = log.endTime {
                    let duration = minBetween(start: log.startTime, end: endTime)
                    print("Duration: \(duration) min")
                    updatedMin = updatedMin + duration
                }
            }
        }
        print("Duration: \(updatedMin/60) Hour")

        self.timeMin = updatedMin
        _ = weekDay(date: workShift.date)
        self.activeRoute = try? await dataService.getAllActiveRoutesBasedOnDate(companyId: companyId, date: workShift.date, tech: user).first
        if let activeRoute, let endMilage = activeRoute.endMilage, let startMilage = activeRoute.startMilage {
            let duration = endMilage - startMilage
            self.milage = Int(duration)
        }
    }
}
struct ShiftDetailView: View {
    @Environment(\.locale) private var locale
    @EnvironmentObject var masterDataManager : MasterDataManager
    @EnvironmentObject var dataService : ProductionDataService
    
    @StateObject var VM : ShiftCardViewModel

    init(dataService: any ProductionDataServiceProtocol,workShift: WorkShift){
        _VM = StateObject(wrappedValue: ShiftCardViewModel(dataService: dataService))
        _workShift = State(wrappedValue: workShift)
    }
    
    @State var workShift: WorkShift
    @State private var correctionLog: WorkLog?
    var body: some View {
        ZStack{
            VStack{
                VStack{
                    HStack{
                        Text(shortDate(date: workShift.date))
                        Spacer()
                    }
                    HStack{
                        if let timeMin = VM.timeMin {
                            Text(displayMinAsMinAndHour(min: timeMin))
                        }
                        Spacer()
                        if let milage = VM.milage {
                            Text(Measurement(value: Double(milage), unit: UnitLength.miles).formatted(.measurement(width: .abbreviated, usage: .road).locale(locale)))
                        }
                    }
                }
                .modifier(ListButtonModifier())
                .padding(8)
                ForEach(VM.workLogs){ log in
                    WorkLogCardView(workLog: log)
                    if masterDataManager.isFeatureEnabled(.employeePayroll), log.employeePayBasis == "hourly" {
                        Button("Time correction") { correctionLog = log }
                            .buttonStyle(WorkspaceOutlinedButtonStyle())
                    }
                }
            }
        }
        .sheet(item: $correctionLog, onDismiss: {
            Task {
                if let company = masterDataManager.currentCompany, let user = masterDataManager.user {
                    try? await VM.onLoad(companyId: company.id, user: user, workShift: workShift)
                }
            }
        }) { log in
            EmployeeTimeCorrectionView(log: log, canReview: masterDataManager.hasCompanyPermission("424"))
        }
        .task {
            if let currentCompany = masterDataManager.currentCompany, let user = masterDataManager.user{
                do {
                    try await VM.onLoad(companyId: currentCompany.id,user: user, workShift: workShift)
                } catch {
                    print(error)
                }
            }
        }
    }
}

private struct EmployeeTimeCorrectionView: View {
    struct Punches: Decodable {
        let startMillis: Double?
        let endMillis: Double?
        let type: String
    }
    struct Correction: Decodable {
        let id: String
        let status: String
        let original: Punches
        let proposed: Punches
        let reason: String
        let decisionReason: String?
    }
    struct Response: Decodable { let correction: Correction? }

    let log: WorkLog
    let canReview: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var correction: Correction?
    @State private var ready = false
    @State private var busy = false
    @State private var start: Date
    @State private var end: Date
    @State private var type: WorkLogType
    @State private var reason = ""
    @State private var reviewReason = ""
    @State private var error = ""
    @State private var notice = ""
    @State private var requestId = UUID().uuidString

    init(log: WorkLog, canReview: Bool) {
        self.log = log
        self.canReview = canReview
        _start = State(initialValue: log.startTime)
        _end = State(initialValue: log.endTime ?? Date())
        _type = State(initialValue: log.type)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let correction {
                    Section("Correction") {
                        Text(correction.status == "pending" ? "Awaiting payroll review" : correction.status.capitalized)
                        Text("Original · \(punches(correction.original))")
                        Text("Requested · \(punches(correction.proposed))")
                        Text(correction.reason)
                        if let decisionReason = correction.decisionReason { Text("Review reason · \(decisionReason)") }
                    }
                    if correction.status == "pending" && canReview {
                        Section("Review") {
                            TextField("Review reason", text: $reviewReason)
                            Button("Approve correction") { decide(correction.id, status: "approved") }
                                .disabled(reviewReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            Button("Reject correction", role: .destructive) { decide(correction.id, status: "rejected") }
                                .disabled(reviewReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
                if ready && correction?.status != "pending" {
                    Section("Proposed punches") {
                        DatePicker("Start", selection: $start)
                        DatePicker("End", selection: $end)
                        Picker("Entry type", selection: $type) {
                            ForEach(WorkLogType.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.disabled(log.current)
                        TextField("Reason", text: $reason)
                        Button("Submit time correction") {
                            Task {
                                await command("requestTimeCorrection", [
                                    "requestId": requestId, "startMillis": Int((start.timeIntervalSince1970 * 1000).rounded()),
                                    "endMillis": Int((end.timeIntervalSince1970 * 1000).rounded()), "type": type.rawValue, "reason": reason
                                ])
                            }
                        }.disabled(end <= start || reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                if !notice.isEmpty { Text(notice).foregroundStyle(.secondary) }
                if canReview && !log.current && correction?.status != "pending" {
                    Button("Recheck shift earnings") { Task { await command("recheckShiftEarnings") } }
                }
            }
            .disabled(busy)
            .navigationTitle("Time correction")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .task { await command("getTimeCorrection") }
        }
    }

    private func punches(_ punches: Punches) -> String {
        func display(_ millis: Double?) -> String {
            guard let millis else { return "Open" }
            return Date(timeIntervalSince1970: millis / 1000).formatted(date: .abbreviated, time: .shortened)
        }
        return "\(display(punches.startMillis)) to \(display(punches.endMillis)) · \(punches.type)"
    }

    private func decide(_ id: String, status: String) {
        Task { await command("reviewTimeCorrection", ["requestId": id, "decision": status, "reason": reviewReason]) }
    }

    private func command(_ action: String, _ data: [String: Any] = [:]) async {
        busy = true
        error = ""
        notice = ""
        defer { busy = false }
        do {
            let payload = data.merging(["companyId": log.companyId, "logId": log.id, "action": action]) { _, required in required }
            let result = try await FunctionsManager.shared.technicianWorkflow("manageCompanyPayroll", payload: payload)
            if action == "recheckShiftEarnings" {
                notice = "Shift earnings rechecked. Refresh the payroll period to see the result."
                return
            }
            correction = try JSONDecoder().decode(Response.self, from: JSONSerialization.data(withJSONObject: result)).correction
            if action == "requestTimeCorrection" { requestId = UUID().uuidString }
            ready = true
        } catch {
            self.error = error.userFacingMessage
        }
    }
}

//#Preview {
//    ShiftCardView()
//}

