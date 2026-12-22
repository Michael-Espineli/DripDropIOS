import Foundation
import SwiftUI

enum FieldSurveyAnswer: String, CaseIterable, Codable, Hashable {
    case unanswered = ""
    case yes = "Yes"
    case no = "No"
    case notApplicable = "N/A"
}

enum FieldSurveyCondition: String, CaseIterable, Codable, Hashable {
    case unrated = ""
    case veryPoor = "1 – Very poor"
    case poor = "2 – Poor"
    case fair = "3 – Fair"
    case good = "4 – Good"
    case excellent = "5 – Excellent"
    case notApplicable = "N/A"
}

enum FieldSurveyApplicability: String, CaseIterable, Codable, Hashable {
    case applicable = ""
    case notApplicable = "N/A"
}

struct FieldSurveyAccess: Codable, Hashable {
    var entry = ""
    var gate = FieldSurveyApplicability.applicable
    var lockboxLocation = ""
    var lockboxCode = ""
    var lockbox = FieldSurveyApplicability.applicable
    var keyReceived = FieldSurveyAnswer.unanswered
    var hoaInstructions = ""
    var hoa = FieldSurveyApplicability.applicable
    var parkingInstructions = ""
    var parking = FieldSurveyApplicability.applicable
    var petInstructions = ""
    var pets = FieldSurveyApplicability.applicable
}

enum FieldSurveyWaterKind: String, CaseIterable, Codable, Hashable {
    case unspecified = ""
    case pool = "Pool"
    case spa = "Spa"
    case other = "Other"
}

enum FieldSurveyFeatureKind: String, CaseIterable, Codable, Hashable {
    case skimmers = "Skimmers"
    case mainDrains = "Main Drains"
    case waterFeatures = "Water Features"
    case poolLights = "Pool Lights"
}

struct FieldSurveyFeature: Codable, Hashable {
    var count = ""
    var details = ""
    var condition = FieldSurveyCondition.unrated
    var recommendReplacement = FieldSurveyAnswer.unanswered
}

struct FieldSurveyWaterProfile: Codable, Hashable {
    var kind = FieldSurveyWaterKind.unspecified
    var features: [String: FieldSurveyFeature] = [:]
}

struct FieldSurveyEquipmentAudit: Codable, Hashable {
    var condition = FieldSurveyCondition.unrated
    var recommendReplacement = FieldSurveyAnswer.unanswered
}

enum FieldSurveyWaterTest: String, CaseIterable, Codable, Hashable {
    case freeChlorine
    case totalChlorine
    case pH
    case totalAlkalinity
    case calciumHardness
    case cyanuricAcid
    case salt
    case waterTemperature

    var label: String {
        switch self {
        case .freeChlorine: "Free Chlorine"
        case .totalChlorine: "Total Chlorine"
        case .pH: "pH"
        case .totalAlkalinity: "Total Alkalinity"
        case .calciumHardness: "Calcium Hardness"
        case .cyanuricAcid: "Cyanuric Acid"
        case .salt: "Salt"
        case .waterTemperature: "Water Temperature"
        }
    }

    var unit: String {
        switch self {
        case .pH: ""
        case .waterTemperature: "°F"
        default: "ppm"
        }
    }

    static func matching(_ template: SavedReadingsTemplate) -> Self? {
        let name = readingKey(template.name)
        let chemical = readingKey(template.chemType)
        let test = allCases.first { $0.templateNames.contains(name) }
            ?? allCases.first { $0.templateNames.contains(chemical) }
        guard let test, test.templateUnits.contains(readingKey(template.UOM)) else { return nil }
        return test
    }

    private static func readingKey(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private var templateNames: Set<String> {
        switch self {
        case .freeChlorine: ["freechlorine", "fc"]
        case .totalChlorine: ["totalchlorine", "tc"]
        case .pH: ["ph"]
        case .totalAlkalinity: ["totalalkalinity", "alkalinity", "ta"]
        case .calciumHardness: ["calciumhardness", "ch"]
        case .cyanuricAcid: ["cyanuricacid", "cya", "stabilizer"]
        case .salt: ["salt", "salinity"]
        case .waterTemperature: ["watertemperature", "temperature", "temp"]
        }
    }

    private var templateUnits: Set<String> {
        switch self {
        case .pH: ["", "ph"]
        case .waterTemperature: ["f", "degf", "fahrenheit", "degreesfahrenheit"]
        default: ["", "ppm"]
        }
    }
}

struct FieldSurveyReadingOption: Identifiable {
    let test: FieldSurveyWaterTest
    let amounts: [String]

    var id: FieldSurveyWaterTest { test }

    static func ordered(using templates: [SavedReadingsTemplate]) -> [Self] {
        var remaining = Set(FieldSurveyWaterTest.allCases)
        let configured: [Self] = templates.compactMap { template in
            guard let test = FieldSurveyWaterTest.matching(template), remaining.remove(test) != nil else { return nil }
            return Self(test: test, amounts: template.amount)
        }
        let manual = FieldSurveyWaterTest.allCases.filter(remaining.contains)
            .map { Self(test: $0, amounts: []) }
        return configured + manual
    }
}

struct FieldSurveyTestResult: Codable, Hashable {
    var reading = ""
    var applicability = FieldSurveyApplicability.applicable

    var recordedReading: String {
        applicability == .notApplicable ? "" : reading.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum FieldSurveyPoolObservation: String, CaseIterable, Codable, Hashable {
    case staining = "Staining"
    case cracks = "Cracks"
    case damage = "Damage"
    case none = "None Observed"
    case notApplicable = "N/A"
}

struct FieldSurveyWaterAssessment: Codable, Hashable {
    var name = ""
    var profile = FieldSurveyWaterProfile()
    var tested = FieldSurveyAnswer.unanswered
    var sampleAt: Date?
    var readings: [String: FieldSurveyTestResult] = [:]
    var condition = FieldSurveyCondition.unrated
    var recommendDraining = FieldSurveyAnswer.unanswered
    var drainReason = ""
    var observations: [FieldSurveyPoolObservation] = []
    var notes = ""

    var hasReadings: Bool {
        readings.values.contains { !$0.recordedReading.isEmpty }
    }

    mutating func recordReading(_ reading: String, for test: FieldSurveyWaterTest, at date: Date) {
        let key = test.rawValue
        let result = FieldSurveyTestResult(reading: reading)
        guard result != readings[key] else { return }
        readings[key] = result.recordedReading.isEmpty ? nil : result
        if !result.recordedReading.isEmpty {
            sampleAt = date
        } else if !hasReadings {
            sampleAt = nil
        }
    }
}

struct FieldSurveyEquipmentEntry: Codable, Hashable {
    var name = ""
    var waterName = ""
    var make = ""
    var model = ""
    var alreadyRecorded = false
    var audit = FieldSurveyEquipmentAudit()
}

enum FieldSurveyPhotoStatus: String, CaseIterable, Codable, Hashable {
    case unanswered = ""
    case taken = "Taken"
    case notApplicable = "N/A"
}

enum FieldSurveyEstimateStatus: String, CaseIterable, Codable, Hashable {
    case unanswered = ""
    case toWriteUp = "To Write Up"
    case written = "Written"
    case sent = "Sent"
    case notApplicable = "N/A"
}

struct FieldSurveyEstimateFollowUp: Codable, Hashable {
    var status = FieldSurveyEstimateStatus.unanswered
    var owner = ""
    var sentAt: Date?
    var followUpAt: Date?
    var otherRecommendations = ""
    var customerConversation = ""
}

struct FieldSurveyFinding: Identifiable, Codable, Hashable {
    var id = UUID()
    var title = ""
    var details = ""
    var area = SurveyRecommendationArea.equipment
    var priority = SurveyRecommendationPriority.recommended
    var estimatedAmountCents: Int?
}

struct FieldSurveyDetails: Codable, Hashable {
    var routeStop = ""
    var photoChecklist: [String: FieldSurveyPhotoStatus] = [:]
    var photoNotes = ""
    var specialEquipmentNotes = ""
    var waters: [String: FieldSurveyWaterAssessment] = [:]
    var equipment: [String: FieldSurveyEquipmentEntry] = [:]
    var findings: [FieldSurveyFinding] = []
    var followUp = FieldSurveyEstimateFollowUp()
    var propertyDraftRevision: String?
}

struct FieldSurveyPropertyDraft: Codable, Hashable {
    let revision: String
    let baseRevision: String?
    let customerId: String
    let serviceLocationId: String
    let original: FieldSurveyPropertySnapshot
    let current: FieldSurveyPropertySnapshot
    var publishedRevision: String?
}

struct FieldSurveyPropertySnapshot: Codable, Hashable {
    var nickName: String
    var gateCode: String
    var notes: String
    var access: FieldSurveyAccess
    var contact: Contact
    var photoUrls: [DripDropStoredImage]
    var bodiesOfWater: [BodyOfWater]
    var equipment: [Equipment]
}

struct FieldSurveyChoice<Option: RawRepresentable & CaseIterable & Hashable>: View where Option.RawValue == String {
    let title: String
    @Binding var selection: Option
    var blankLabel = "Select"

    var body: some View {
        HStack {
            Text(title)
                .font(.subheadline)
            Spacer(minLength: 8)
            Picker(title, selection: $selection) {
                ForEach(Array(Option.allCases), id: \.self) { option in
                    Text(option.rawValue.isEmpty ? blankLabel : option.rawValue).tag(option)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .accessibilityLabel(title)
        }
    }
}

struct FieldSurveyDate: View {
    let title: String
    @Binding var date: Date?
    var includeTime = false

    var body: some View {
        if let dateValue = date {
            HStack {
                DatePicker(
                    title,
                    selection: Binding(get: { date ?? dateValue }, set: { date = $0 }),
                    displayedComponents: includeTime ? [.date, .hourAndMinute] : [.date]
                )
                Button("Clear", role: .destructive) { date = nil }
                    .font(.caption)
                    .accessibilityLabel("Clear \(title)")
            }
        } else {
            Button("Set \(title)") { date = Date() }
        }
    }
}

let fieldSurveyPhotoGroups: [(String, [String])] = [
    ("Front of Property", ["Street View", "House Number", "Front of House", "Path of Entry", "Gate"]),
    ("Backyard and Pool", ["Overall Pool", "Spa", "Deck Area", "Pool Condition"]),
    ("Equipment Pad", ["Complete Equipment Pad", "Pump", "Filter", "Heater", "Salt System",
                       "Automation Panel", "Booster Pump", "Pool Cleaner"])
]

struct FieldSurveyWaterFields: View {
    let name: String
    let readingTemplates: [SavedReadingsTemplate]
    @Binding var profile: FieldSurveyWaterProfile
    @Binding var assessment: FieldSurveyWaterAssessment

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Features & Condition", systemImage: "drop")
                .font(.headline)
            Text(name).font(.subheadline).foregroundStyle(.secondary)
            FieldSurveyChoice(title: "Body of Water Type", selection: $profile.kind)
            ForEach(FieldSurveyFeatureKind.allCases, id: \.self) { kind in
                DisclosureGroup(kind.rawValue) { featureFields(for: kind) }
            }
            FieldSurveyChoice(title: "Water Condition", selection: $assessment.condition, blankLabel: "Unrated")
            FieldSurveyChoice(title: "Recommend Draining", selection: $assessment.recommendDraining)
            TextField("Reason for Drain Recommendation", text: $assessment.drainReason, axis: .vertical)
                .textFieldStyle(.roundedBorder)
            Menu {
                ForEach(FieldSurveyPoolObservation.allCases, id: \.self) { observation in
                    Button {
                        toggleObservation(observation)
                    } label: {
                        if assessment.observations.contains(observation) {
                            Label(observation.rawValue, systemImage: "checkmark")
                        } else {
                            Text(observation.rawValue)
                        }
                    }
                }
            } label: {
                Label("Pool Condition Observations", systemImage: "checklist")
            }
            if !assessment.observations.isEmpty {
                Text(assessment.observations.map(\.rawValue).joined(separator: ", "))
                    .font(.caption)
            }
            TextField("Condition Notes", text: $assessment.notes, axis: .vertical)
                .textFieldStyle(.roundedBorder)

            Divider()
            FieldSurveyReadingInputs(templates: readingTemplates, assessment: $assessment)
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8))
    }

    private func featureFields(for kind: FieldSurveyFeatureKind) -> some View {
        let key = kind.rawValue
        let feature = Binding(
            get: { profile.features[key] ?? FieldSurveyFeature() },
            set: { profile.features[key] = $0 }
        )
        return VStack(alignment: .leading, spacing: 8) {
            TextField("Count", text: feature.count)
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
            TextField("Type / Location / Notes", text: feature.details, axis: .vertical)
                .textFieldStyle(.roundedBorder)
            FieldSurveyChoice(title: "Condition", selection: feature.condition, blankLabel: "Unrated")
            FieldSurveyChoice(title: "Recommend Replacement", selection: feature.recommendReplacement)
        }
        .padding(.vertical, 6)
    }

    private func toggleObservation(_ observation: FieldSurveyPoolObservation) {
        if assessment.observations.contains(observation) {
            assessment.observations.removeAll { $0 == observation }
        } else if observation == .none || observation == .notApplicable {
            assessment.observations = [observation]
        } else {
            assessment.observations.removeAll { $0 == .none || $0 == .notApplicable }
            assessment.observations.append(observation)
        }
    }
}

private struct FieldSurveyReadingInputs: View {
    let templates: [SavedReadingsTemplate]
    @Binding var assessment: FieldSurveyWaterAssessment
    @State private var selectedTest: FieldSurveyWaterTest?

    var body: some View {
        let options = FieldSurveyReadingOption.ordered(using: templates)

        VStack(alignment: .leading, spacing: 8) {
            Label("Water Testing", systemImage: "testtube.2")
                .font(.headline)
            FieldSurveyChoice(title: "Water Tested and Recorded", selection: $assessment.tested)
            if assessment.hasReadings, let sampleAt = assessment.sampleAt {
                LabeledContent("Sample Date and Time") {
                    Text(sampleAt.formatted(date: .abbreviated, time: .shortened))
                }
                .font(.subheadline)
            }
            ForEach(options) { option in
                let test = option.test
                FieldSurveyReadingRow(
                    option: option,
                    reading: Binding(
                        get: { assessment.readings[test.rawValue]?.recordedReading ?? "" },
                        set: { assessment.recordReading($0, for: test, at: Date()) }
                    ),
                    isExpanded: selectedTest == test,
                    onOpen: { selectedTest = selectedTest == test ? nil : test },
                    onAdvance: {
                        guard let index = options.firstIndex(where: { $0.test == test }) else { return }
                        selectedTest = options.dropFirst(index + 1).first?.test
                    }
                )
            }
        }
    }
}

private struct FieldSurveyReadingRow: View {
    let option: FieldSurveyReadingOption
    @Binding var reading: String
    let isExpanded: Bool
    let onOpen: () -> Void
    let onAdvance: () -> Void
    @FocusState private var inputFocused: Bool

    var body: some View {
        WaterReadingEntryCard(
            name: option.test.label,
            unit: option.test.unit,
            amounts: option.amounts,
            input: $reading,
            selectedAmount: reading,
            isExpanded: isExpanded,
            inputFocus: $inputFocused,
            onOpen: onOpen,
            onSelectAmount: { amount in
                reading = amount
                onAdvance()
            }
        )
        .onChange(of: isExpanded) { _, expanded in
            if !expanded { inputFocused = false }
        }
    }
}

extension FieldSurveyAccess {
    var profileRows: [(String, String)] {
        [
            ("Point of Entry", entry),
            ("Gate Code", gate.rawValue),
            ("Lockbox Location", lockbox == .notApplicable ? "N/A" : lockboxLocation),
            ("Lockbox Code", lockbox == .notApplicable ? "" : lockboxCode),
            ("Key Received", keyReceived.rawValue),
            ("HOA Access", hoa == .notApplicable ? "N/A" : hoaInstructions),
            ("Parking", parking == .notApplicable ? "N/A" : parkingInstructions),
            ("Pets", pets == .notApplicable ? "N/A" : petInstructions)
        ].filter { !$0.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

struct FieldSurveyProfileRows: View {
    let title: String
    let rows: [(String, String)]

    var body: some View {
        let recordedRows = rows.filter { !$0.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if !recordedRows.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.subheadline.weight(.semibold))
                ForEach(Array(recordedRows.enumerated()), id: \.offset) { _, row in
                    LabeledContent(row.0, value: row.1)
                        .font(.subheadline)
                }
            }
        }
    }
}

extension FieldSurveyWaterProfile {
    var profileRows: [(String, String)] {
        var rows = kind == .unspecified ? [] : [("Type", kind.rawValue)]
        for feature in FieldSurveyFeatureKind.allCases {
            guard let entry = features[feature.rawValue] else { continue }
            let pieces = [
                entry.count.isEmpty ? "" : "Count \(entry.count)",
                entry.details,
                entry.condition.rawValue,
                entry.recommendReplacement == .unanswered ? "" : "Replacement: \(entry.recommendReplacement.rawValue)"
            ].filter { !$0.isEmpty }
            if !pieces.isEmpty { rows.append((feature.rawValue, pieces.joined(separator: " · "))) }
        }
        return rows
    }
}

extension FieldSurveyEquipmentAudit {
    var profileRows: [(String, String)] {
        [("Condition", condition.rawValue), ("Recommend Replacement", recommendReplacement.rawValue)]
            .filter { !$0.1.isEmpty }
    }
}

struct LocationInitialSurveys: View {
    let loadSurveys: @MainActor () async throws -> [ServiceStop]
    @State private var surveys: [ServiceStop] = []
    @State private var selectedSurveyId = ""
    @State private var expanded = false
    @State private var loading = false
    @State private var errorMessage: String?

    private var selectedSurvey: ServiceStop? {
        surveys.first { $0.id == selectedSurveyId }
    }

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 12) {
                if loading {
                    ProgressView("Loading surveys")
                } else if let errorMessage {
                    Text(errorMessage).foregroundStyle(.secondary)
                    Button("Retry") { Task { await refresh() } }
                } else if let stop = selectedSurvey {
                    if surveys.count > 1 {
                        Picker("Survey Visit", selection: $selectedSurveyId) {
                            ForEach(surveys) { survey in
                                Text(visitLabel(survey)).tag(survey.id)
                            }
                        }
                    }
                    InitialSurveyVisitDetails(stop: stop)
                } else {
                    Text("No initial survey for this location yet.")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label("Initial Survey", systemImage: "list.clipboard")
                .font(.headline)
        }
        .task(id: expanded) {
            if expanded { await refresh() }
        }
    }

    private func visitLabel(_ stop: ServiceStop) -> String {
        [stop.serviceDate.formatted(date: .abbreviated, time: .omitted), stop.internalId]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    @MainActor
    private func refresh() async {
        loading = true
        defer { loading = false }
        do {
            let records = try await loadSurveys()
            try Task.checkCancellation()
            surveys = records
            if !records.contains(where: { $0.id == selectedSurveyId }) {
                selectedSurveyId = records.first?.id ?? ""
            }
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.userFacingMessage
        }
    }
}

private struct InitialSurveyVisitDetails: View {
    let stop: ServiceStop

    var body: some View {
        let survey = stop.fieldSurvey ?? FieldSurveyDetails()
        VStack(alignment: .leading, spacing: 12) {
            summaryRows(survey)
            if let photos = stop.photoUrls, !photos.isEmpty {
                Text("Visit Photos").font(.subheadline.weight(.semibold))
                DripDropStoredImageRow(images: photos)
            }
            ForEach(survey.waters.keys.sorted(), id: \.self) { id in
                if let water = survey.waters[id] {
                    Divider()
                    FieldSurveyProfileRows(title: water.name.isEmpty ? "Body of Water" : water.name, rows: waterRows(water))
                }
            }
            ForEach(survey.equipment.keys.sorted(), id: \.self) { id in
                if let equipment = survey.equipment[id] {
                    Divider()
                    FieldSurveyProfileRows(title: equipment.name.isEmpty ? "Equipment" : equipment.name, rows: [
                        ("Body of Water", equipment.waterName), ("Make", equipment.make), ("Model", equipment.model),
                        ("Already Recorded", equipment.alreadyRecorded ? "Yes" : "No")
                    ] + equipment.audit.profileRows)
                }
            }
            ForEach(survey.findings) { finding in
                Divider()
                FieldSurveyProfileRows(title: finding.title, rows: [
                    ("Area", finding.area.rawValue), ("Priority", finding.priority.rawValue),
                    ("Estimated Amount", currency(finding.estimatedAmountCents)), ("Scope", finding.details)
                ])
            }
            estimateRows(survey.followUp)
        }
    }

    private func summaryRows(_ survey: FieldSurveyDetails) -> some View {
        FieldSurveyProfileRows(title: "Visit", rows: [
            ("Date", stop.serviceDate.formatted(date: .abbreviated, time: .omitted)),
            ("Technician", stop.tech), ("Status", stop.operationStatus.rawValue),
            ("Route Stop", survey.routeStop), ("Service Notes", stop.serviceNotes ?? ""),
            ("Photo Notes", survey.photoNotes), ("Special Equipment Notes", survey.specialEquipmentNotes)
        ] + survey.photoChecklist.keys.sorted().map { ($0, survey.photoChecklist[$0]?.rawValue ?? "") })
    }

    private func waterRows(_ water: FieldSurveyWaterAssessment) -> [(String, String)] {
        water.profile.profileRows + [
            ("Water Tested and Recorded", water.tested.rawValue),
            ("Sample Date and Time", water.hasReadings ? formattedDate(water.sampleAt) : ""),
            ("Water Condition", water.condition.rawValue),
            ("Recommend Draining", water.recommendDraining.rawValue),
            ("Reason for Draining", water.drainReason),
            ("Observations", water.observations.map(\.rawValue).joined(separator: ", ")),
            ("Condition Notes", water.notes)
        ] + FieldSurveyWaterTest.allCases.map { test in
            let label = test.unit.isEmpty ? test.label : "\(test.label) (\(test.unit))"
            return (label, water.readings[test.rawValue]?.recordedReading ?? "")
        }
    }

    private func estimateRows(_ followUp: FieldSurveyEstimateFollowUp) -> some View {
        let rate = stop.recommendedServiceAgreementRateType ?? ""
        return FieldSurveyProfileRows(title: "Estimate Follow-up", rows: [
            ("Recommended Service Price", currency(stop.recommendedServiceAgreementPriceCents ?? stop.fieldRecommendedServiceAgreementPriceCents)),
            ("Rate", ["perMonth": "Monthly", "perVisit": "Per Visit", "oneTime": "One Time"][rate] ?? rate),
            ("Field Notes", stop.recommendedServiceAgreementNotes ?? ""),
            ("Recommended By", stop.recommendedServiceAgreementByUserName ?? ""),
            ("Recommendation Date", formattedDate(stop.recommendedServiceAgreementAt)),
            ("Estimate Status", followUp.status.rawValue), ("Estimate Owner", followUp.owner),
            ("Date Sent", followUp.sentAt?.formatted(date: .abbreviated, time: .omitted) ?? ""),
            ("Follow-up Date", followUp.followUpAt?.formatted(date: .abbreviated, time: .omitted) ?? ""),
            ("Other Recommendations", followUp.otherRecommendations),
            ("Customer Conversation Notes", followUp.customerConversation)
        ])
    }

    private func formattedDate(_ date: Date?) -> String {
        date?.formatted(date: .abbreviated, time: .shortened) ?? ""
    }

    private func currency(_ cents: Int?) -> String {
        cents.map { (Double($0) / 100).formatted(.currency(code: "USD")) } ?? ""
    }
}
