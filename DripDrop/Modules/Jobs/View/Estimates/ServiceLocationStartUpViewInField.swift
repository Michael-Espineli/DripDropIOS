//
//  ServiceLocationStartUpViewInField.swift
//  DripDrop
//
//  Created by Michael Espineli on 6/14/24.
//

import SwiftUI

struct ServiceLocationStartUpViewInField: View {
    
    @EnvironmentObject var masterDataManager : MasterDataManager
    
    @StateObject var vm : JobTemplateViewModel
    @StateObject var VM : ServiceLocationStartUpViewModel

    init(
        dataService: any ProductionDataServiceProtocol,
        customerId: String,
        serviceLocationId: String,
        serviceStop: ServiceStop,
        serviceLocation: ServiceLocation? = nil,
        profileAutosave: ServiceSurveyAutosave,
        estimateAutosave: ServiceSurveyAutosave,
        onOpenServiceAgreementWorkflow: (() -> Void)? = nil
    ) {
        _vm = StateObject(wrappedValue: JobTemplateViewModel(dataService: dataService))
        _VM = StateObject(wrappedValue: ServiceLocationStartUpViewModel(dataService: dataService))
        _customerId = State(wrappedValue: customerId)
        _serviceLocationId = State(wrappedValue: serviceLocationId)
        _serviceStop = State(wrappedValue: serviceStop)
        self.serviceLocation = serviceLocation
        self.profileAutosave = profileAutosave
        self.estimateAutosave = estimateAutosave
        self.onOpenServiceAgreementWorkflow = onOpenServiceAgreementWorkflow

    }
    @State var customerId: String
    @State var serviceLocationId: String
    @State var serviceStop: ServiceStop
    let serviceLocation: ServiceLocation?
    private unowned let profileAutosave: ServiceSurveyAutosave
    private unowned let estimateAutosave: ServiceSurveyAutosave
    let onOpenServiceAgreementWorkflow: (() -> Void)?
    
    @State var selectedBOW:BodyOfWater = BodyOfWater(
        id: UUID().uuidString,
        name: "Main Pool",
        gallons: "",
        material: "",
        customerId: "",
        serviceLocationId: "",
        notes: "",
        shape: "",
        length: [],
        depth: [],
        width: [],
        lastFilled: Date(),
        isActive: true
    )
    @State var bodyOfWaterList:[BodyOfWater] = []
    
    //Equipment
    @State var equipmentList:[Equipment] = []
    @State var selectedEquipmentId:String = ""
    @State var selectedEquipmentCategory:EquipmentCategory? = nil
    
    //Images
    @State var bodyOfWaterImages:[String:[DripDropImage]] = [:]
    @State var equipmentImages:[String:[DripDropImage]] = [:]
    @State private var serviceLocationPhotos: [DripDropImage] = []

    @State private var locationNickName: String = ""
    @State private var gateCode: String = ""
    @State private var locationNotes: String = ""
    @State private var fieldSurvey = FieldSurveyDetails()
    @State private var surveyAccess = FieldSurveyAccess()
    @State private var savedAccess = FieldSurveyAccess()
    @State private var siteContact = Contact(id: "", name: "", phoneNumber: "", email: "")
    @State private var savedSiteContact = Contact(id: "", name: "", phoneNumber: "", email: "")
    @State private var existingEquipmentIDs: Set<String> = []
    @State private var goToWaterProfile = false
    @State private var saveMessage: String? = nil
    @State private var savedServiceLocationPhotoUrls: [DripDropStoredImage] = []
    @State private var lastAutosavedSurveyFingerprint: String = ""
    @State private var lastSavedPropertyFingerprint = ""
    @State private var seededPropertyNeedsSave = false
    @State private var savedRecordIDs: [String: (waterIDs: [String: String], equipmentIDs: [String: String])] = [:]
    @State private var didSeedSurveyDraft: Bool = false
    @State private var didLoadExistingSurveyDraft: Bool = false
    @State private var isLoadingSurveyDraft: Bool = false
    @State private var surveyLoadFailed = false
    @State private var didHydrateLocationFields: Bool = false
    @State private var currentStep: SurveyGuideStep = .siteNotes
    @State private var isSurveyNavigationExpanded: Bool = false
    @State private var showEquipmentEditor: Bool = false
    @State private var recommendationTitle: String = ""
    @State private var recommendationDetails: String = ""
    @State private var recommendationArea: SurveyRecommendationArea = .equipment
    @State private var recommendationPriority: SurveyRecommendationPriority = .recommended
    @State private var recommendationAmount = ""
    @State private var serviceAgreementRecommendedPrice: String = ""
    @State private var serviceAgreementRateType: ServiceAgreementSurveyRateType = .perMonth
    @State private var serviceAgreementFieldNotes: String = ""
    @State private var lastAutosavedServiceAgreementFingerprint: String = ""
    @State private var didHydrateServiceAgreementRecommendation: Bool = false
    @State private var isSavingServiceAgreementRecommendation: Bool = false
    
    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()
            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        surveyToolbar
                            .padding(.horizontal, 10)
                            .padding(.top, 8)

                        if surveyLoadFailed {
                            Button("Retry Loading Survey") { loadSurveyDraftIfNeeded() }
                                .buttonStyle(.borderedProminent)
                                .padding(10)
                        }
                        guidedSurveyContent
                            .disabled(isLoadingSurveyDraft || surveyLoadFailed)
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: goToWaterProfile) { _ in
                    withAnimation { scrollProxy.scrollTo(SurveyGuideStep.waterProfile, anchor: .top) }
                }
                .overlay(alignment: .trailing) {
                    surveyJumpDock(proxy: scrollProxy)
                        .zIndex(1)
                }
            }
            if VM.isLoading {
                ProgressView()
                    .padding(8)
                    .background(Color.darkGray)
                    .cornerRadius(8)
            }

            if isLoadingSurveyDraft {
                ProgressView("Loading survey")
                    .padding(10)
                    .background(Color.darkGray)
                    .cornerRadius(8)
            }
            
        }
        .onAppear {
            hydrateLocationFieldsIfPossible()
            hydrateServiceAgreementRecommendationIfNeeded()
            loadSurveyDraftIfNeeded()
        }
        .onChange(of: serviceLocation) { _ in
            hydrateLocationFieldsIfPossible()
        }
        .onChange(of: masterDataManager.currentCompany?.id) { _ in
            loadSurveyDraftIfNeeded()
        }
        .onChange(of: surveyAutosaveFingerprint) { _ in
            scheduleSurveyAutosave()
        }
        .onChange(of: serviceAgreementRecommendationFingerprint) { _ in
            scheduleServiceAgreementRecommendationAutosave()
        }
        .onChange(of: selectedEquipmentId, perform: { id in
            if id.isEmpty {
                showEquipmentEditor = false
            }
        })
        .sheet(isPresented: $showEquipmentEditor) {
            equipmentEditorSheet
        }
        .onDisappear {
            scheduleSurveyAutosave()
            scheduleServiceAgreementRecommendationAutosave()
        }
    }
}

//#Preview {
//    ServiceLocationStartUpView(dataService: MockDataService(), serviceLocation: MockDataService.mockServiceLocation)
//}
extension ServiceLocationStartUpViewInField {
    private func loadSurveyDraftIfNeeded() {
        guard !didLoadExistingSurveyDraft else { return }

        let companyIds = surveyLoadCompanyIds
        guard !companyIds.isEmpty else {
            seedSurveyDraftIfNeeded()
            return
        }

        didLoadExistingSurveyDraft = true
        isLoadingSurveyDraft = true
        surveyLoadFailed = false

        Task {
            defer { isLoadingSurveyDraft = false }

            do {
                let existingSurvey = try await loadExistingSurveyDraft(companyIds: companyIds)
                fieldSurvey = try await loadFieldSurveyDetails(companyIds: companyIds) ?? FieldSurveyDetails()
                existingEquipmentIDs = Set(existingSurvey.equipmentList.map(\.id))

                if existingSurvey.bodyOfWaterList.isEmpty {
                    seedSurveyDraftIfNeeded()
                    return
                }

                bodyOfWaterList = existingSurvey.bodyOfWaterList
                equipmentList = existingSurvey.equipmentList
                seededPropertyNeedsSave = false
                selectedBOW = existingSurvey.bodyOfWaterList[0]
                selectedEquipmentId = ""
                selectedEquipmentCategory = nil
                didSeedSurveyDraft = true
                markSurveyAutosaveBaseline()
            } catch {
                print("Could not load existing survey draft")
                print(error)
                saveMessage = "Could not load existing survey"
                didLoadExistingSurveyDraft = false
                surveyLoadFailed = true
            }
        }
    }

    private func loadFieldSurveyDetails(companyIds: [String]) async throws -> FieldSurveyDetails? {
        var didRead = false
        var readError: Error?
        for companyId in companyIds {
            do {
                let details = try await VM.dataService.getFieldSurveyDetails(companyId: companyId, stopId: serviceStop.id)
                didRead = true
                if let details { return details }
            } catch {
                readError = error
            }
        }
        if !didRead, let readError { throw readError }
        return nil
    }

    private var surveyLoadCompanyIds: [String] {
        var ids: [String] = []

        if let companyId = masterDataManager.currentCompany?.id, !companyId.isEmpty {
            ids.append(companyId)
        }

        if serviceStop.otherCompany,
           !serviceStop.contractedCompanyId.isEmpty,
           !ids.contains(serviceStop.contractedCompanyId) {
            ids.append(serviceStop.contractedCompanyId)
        }

        return ids
    }

    private func loadExistingSurveyDraft(
        companyIds: [String]
    ) async throws -> (bodyOfWaterList: [BodyOfWater], equipmentList: [Equipment]) {
        for companyId in companyIds {
            let bodyOfWaterList = try await VM.dataService.getAllBodiesOfWaterByServiceLocationId(
                companyId: companyId,
                serviceLocationId: serviceLocationId
            )
            let equipmentList = try await VM.dataService.getEquipmentByServiceLocationId(
                companyId: companyId,
                serviceLocationId: serviceLocationId
            )

            if !bodyOfWaterList.isEmpty || !equipmentList.isEmpty {
                return (
                    bodyOfWaterList.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending },
                    equipmentList.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                )
            }
        }

        return ([], [])
    }

    private func seedSurveyDraftIfNeeded() {
        guard !didSeedSurveyDraft else { return }

        didSeedSurveyDraft = true
        selectedBOW.customerId = customerId
        selectedBOW.serviceLocationId = serviceLocationId

        if bodyOfWaterList.isEmpty {
            bodyOfWaterList = [selectedBOW]
            seededPropertyNeedsSave = true
        }

        if equipmentList.isEmpty {
            equipmentList = [
                defaultEquipment(name: "Main Pump", type: .pump, bodyOfWaterId: selectedBOW.id),
                defaultEquipment(name: "Main Filter", type: .filter, bodyOfWaterId: selectedBOW.id)
            ]
        }

        markSurveyAutosaveBaseline()
    }

    private func hydrateLocationFieldsIfPossible() {
        if let serviceLocation, savedServiceLocationPhotoUrls.isEmpty {
            savedServiceLocationPhotoUrls = serviceLocation.photoUrls ?? []
        }

        guard !didHydrateLocationFields else { return }

        if let serviceLocation {
            locationNickName = serviceLocation.nickName
            gateCode = serviceLocation.gateCode
            locationNotes = serviceLocation.notes ?? ""
            let access = serviceLocation.fieldSurveyAccess ?? FieldSurveyAccess()
            surveyAccess = access
            savedAccess = access
            siteContact = serviceLocation.mainContact
            savedSiteContact = serviceLocation.mainContact
            didHydrateLocationFields = true
        } else if locationNickName.isEmpty {
            locationNickName = "\(serviceStop.customerName) Service Location"
        }
    }

    private func hydrateServiceAgreementRecommendationIfNeeded() {
        guard !didHydrateServiceAgreementRecommendation else { return }

        didHydrateServiceAgreementRecommendation = true

        let recommendedPriceCents =
            serviceStop.recommendedServiceAgreementPriceCents ??
            serviceStop.fieldRecommendedServiceAgreementPriceCents ??
            0

        serviceAgreementRecommendedPrice = recommendedPriceCents > 0
            ? dollarsString(fromCents: recommendedPriceCents)
            : ""
        serviceAgreementRateType = ServiceAgreementSurveyRateType(rawValue: serviceStop.recommendedServiceAgreementRateType ?? "") ?? .perMonth
        serviceAgreementFieldNotes = serviceStop.recommendedServiceAgreementNotes ?? ""
        lastAutosavedServiceAgreementFingerprint = serviceAgreementRecommendationFingerprint
    }

    private func defaultEquipment(
        name: String,
        type: EquipmentCategory,
        bodyOfWaterId: String
    ) -> Equipment {
        let createdAt = Date()
        let receivesRegularService = type == .filter || type == .saltCell
        let lastServiceDate = receivesRegularService ? createdAt : nil
        let serviceFrequency = receivesRegularService ? 6 : nil
        let serviceFrequencyEvery: EquipmentFrequency? = receivesRegularService ? .monthly : nil
        return Equipment(
            id: UUID().uuidString,
            name: name,
            type: type,
            typeId: "",
            make: "",
            makeId: "",
            model: "",
            modelId: "",
            dateInstalled: nil,
            createdAt: createdAt,
            status: .operational,
            needsService: receivesRegularService,
            cleanFilterPressure: type == .filter ? 15 : nil,
            currentPressure: type == .filter ? 20 : nil,
            lastServiceDate: lastServiceDate,
            serviceFrequency: serviceFrequency,
            serviceFrequencyEvery: serviceFrequencyEvery,
            nextServiceDate: getNextServiceDate(
                lastServiceDate: lastServiceDate,
                frequency: serviceFrequency,
                every: serviceFrequencyEvery
            ),
            notes: "",
            customerName: serviceStop.customerName,
            customerId: customerId,
            serviceLocationId: serviceLocationId,
            bodyOfWaterId: bodyOfWaterId,
            isActive: true
        )
    }

    private var locationSurveyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.headline)
                    .foregroundStyle(Color.poolBlue)
                    .frame(width: 26)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Location Survey")
                        .font(.headline.weight(.semibold))

                    Text(fullAddress)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()
            }

            VStack(spacing: 10) {
                surveyTextField(title: "Location Name", text: $locationNickName)
                if surveyAccess.gate != .notApplicable {
                    surveyTextField(title: "Gate Code", text: $gateCode)
                }
                surveyTextField(title: "Location Notes / Access Restrictions", text: $locationNotes, lineLimit: 3...6)
                surveyTextField(title: "Route Stop", text: $fieldSurvey.routeStop)
                Group {
                    surveyTextField(title: "Site Contact", text: $siteContact.name)
                    surveyTextField(title: "Phone", text: $siteContact.phoneNumber).keyboardType(.phonePad)
                    surveyTextField(title: "Email", text: $siteContact.email).keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                    propertyAccessFields
                }
                .disabled(!didHydrateLocationFields)
            }

            if !savedServiceLocationPhotoUrls.isEmpty {
                DripDropStoredImageRow(images: savedServiceLocationPhotoUrls)
            }

            PhotoContentView(selectedImages: $serviceLocationPhotos)
            propertyPhotoChecklist
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var fullAddress: String {
        [
            serviceStop.address.streetAddress,
            serviceStop.address.city,
            serviceStop.address.state,
            serviceStop.address.zip
        ]
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
        .joined(separator: ", ")
    }

    private var propertyAccessFields: some View {
        DisclosureGroup("Property Access") {
            VStack(alignment: .leading, spacing: 8) {
                surveyTextField(title: "Point of Entry and Access", text: $surveyAccess.entry)
                FieldSurveyChoice(title: "Gate Code Applies", selection: $surveyAccess.gate, blankLabel: "Applies")
                FieldSurveyChoice(title: "Lockbox", selection: $surveyAccess.lockbox, blankLabel: "Applies")
                if surveyAccess.lockbox != .notApplicable {
                    surveyTextField(title: "Lockbox Location", text: $surveyAccess.lockboxLocation)
                    surveyTextField(title: "Lockbox Code", text: $surveyAccess.lockboxCode)
                }
                FieldSurveyChoice(title: "Key Received", selection: $surveyAccess.keyReceived)
                accessInstructions("HOA Access", applicability: $surveyAccess.hoa, instructions: $surveyAccess.hoaInstructions)
                accessInstructions("Parking Instructions", applicability: $surveyAccess.parking, instructions: $surveyAccess.parkingInstructions)
                accessInstructions("Pet Information / Instructions", applicability: $surveyAccess.pets, instructions: $surveyAccess.petInstructions)
            }
            .padding(.vertical, 8)
        }
    }

    private func accessInstructions(
        _ title: String, applicability: Binding<FieldSurveyApplicability>, instructions: Binding<String>
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            FieldSurveyChoice(title: title, selection: applicability, blankLabel: "Applies")
            if applicability.wrappedValue != .notApplicable {
                surveyTextField(title: title, text: instructions, lineLimit: 2...5)
            }
        }
    }

    private var propertyPhotoChecklist: some View {
        DisclosureGroup("Photo Checklist") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(fieldSurveyPhotoGroups, id: \.0) { group, photos in
                    Text(group).font(.subheadline.weight(.semibold))
                    ForEach(photos, id: \.self) { photo in
                        FieldSurveyChoice(
                            title: photo,
                            selection: Binding(
                                get: { fieldSurvey.photoChecklist[photo] ?? .unanswered },
                                set: { fieldSurvey.photoChecklist[photo] = $0 }
                            ),
                            blankLabel: "Pending"
                        )
                    }
                }
                surveyTextField(title: "Photo Notes / Where Filed", text: $fieldSurvey.photoNotes, lineLimit: 2...5)
            }
            .padding(.vertical, 8)
        }
    }

    private func waterProfileBinding(for id: String) -> Binding<FieldSurveyWaterProfile> {
        Binding(
            get: { bodyOfWaterList.first { $0.id == id }?.fieldSurveyProfile ?? FieldSurveyWaterProfile() },
            set: { profile in
                if let index = bodyOfWaterList.firstIndex(where: { $0.id == id }) {
                    bodyOfWaterList[index].fieldSurveyProfile = profile
                }
            }
        )
    }

    private func waterAssessmentBinding(for id: String) -> Binding<FieldSurveyWaterAssessment> {
        Binding(
            get: { fieldSurvey.waters[id] ?? FieldSurveyWaterAssessment() },
            set: { fieldSurvey.waters[id] = $0 }
        )
    }

    private func equipmentAuditCard(for id: String) -> some View {
        let audit = Binding(
            get: { equipmentList.first { $0.id == id }?.fieldSurveyAudit ?? FieldSurveyEquipmentAudit() },
            set: { audit in
                if let index = equipmentList.firstIndex(where: { $0.id == id }) {
                    equipmentList[index].fieldSurveyAudit = audit
                }
            }
        )
        let recorded = Binding(
            get: { fieldSurvey.equipment[id]?.alreadyRecorded ?? existingEquipmentIDs.contains(id) },
            set: { recorded in
                var item = fieldSurvey.equipment[id] ?? FieldSurveyEquipmentEntry()
                item.alreadyRecorded = recorded
                fieldSurvey.equipment[id] = item
            }
        )
        return VStack(alignment: .leading, spacing: 10) {
            Text("Equipment Audit").font(.headline)
            Toggle("Already Recorded", isOn: recorded)
            FieldSurveyChoice(title: "Condition", selection: audit.condition, blankLabel: "Unrated")
            FieldSurveyChoice(title: "Recommend Replacement", selection: audit.recommendReplacement)
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8))
    }

    private var estimateFollowUpCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Estimate Follow-up", systemImage: "calendar.badge.clock").font(.headline)
            FieldSurveyChoice(title: "Estimate Status", selection: $fieldSurvey.followUp.status)
            surveyTextField(title: "Estimate Owner", text: $fieldSurvey.followUp.owner)
            FieldSurveyDate(title: "Date Sent", date: $fieldSurvey.followUp.sentAt)
            FieldSurveyDate(title: "Follow-up Date", date: $fieldSurvey.followUp.followUpAt)
            surveyTextField(title: "Other Recommendations", text: $fieldSurvey.followUp.otherRecommendations, lineLimit: 2...5)
            surveyTextField(title: "Customer Conversation Notes", text: $fieldSurvey.followUp.customerConversation, lineLimit: 2...5)
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8))
    }

    private func surveyDetailsSnapshot(bodies: [BodyOfWater], equipment: [Equipment]) -> FieldSurveyDetails {
        var details = fieldSurvey
        let bodyNames = Dictionary(bodies.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        details.waters = Dictionary(bodies.map { body in
            var assessment = fieldSurvey.waters[body.id] ?? FieldSurveyWaterAssessment()
            assessment.name = body.name
            assessment.profile = body.fieldSurveyProfile ?? FieldSurveyWaterProfile()
            return (body.id, assessment)
        }, uniquingKeysWith: { first, _ in first })
        details.equipment = Dictionary(equipment.map { item in
            let entry = FieldSurveyEquipmentEntry(
                name: item.name, waterName: bodyNames[item.bodyOfWaterId] ?? "",
                make: item.make, model: item.model,
                alreadyRecorded: fieldSurvey.equipment[item.id]?.alreadyRecorded ?? existingEquipmentIDs.contains(item.id),
                audit: item.fieldSurveyAudit ?? FieldSurveyEquipmentAudit()
            )
            return (item.id, entry)
        }, uniquingKeysWith: { first, _ in first })
        return details
    }

    private func surveyTextField(
        title: String,
        text: Binding<String>,
        lineLimit: ClosedRange<Int>? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.primary.opacity(0.72))

            if let lineLimit {
                TextField(title, text: text, axis: .vertical)
                    .lineLimit(lineLimit)
                    .padding(10)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.poolBlue.opacity(0.24), lineWidth: 1)
                    )
                    .foregroundColor(Color.basicFontText)
            } else {
                TextField(title, text: text)
                    .padding(10)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.poolBlue.opacity(0.24), lineWidth: 1)
                    )
                    .foregroundColor(Color.basicFontText)
            }
        }
    }

    var guidedSurveyContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            surveySection(.siteNotes) {
                locationSurveyCard
            }

            surveySection(.waterProfile) {
                bodyOfWaterStep
            }

            surveySection(.equipmentProfile) {
                equipmentStep
            }

            surveySection(.salesFindings) {
                salesFindingsStep
            }

            surveySection(.agreementEstimate) {
                serviceAgreementEstimateStep
            }

            surveySection(.review) {
                reviewStep
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 24)
    }

    private func surveySection<Content: View>(
        _ step: SurveyGuideStep,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            guideStepCard(step)
            content()
        }
        .id(step)
    }

    private func guideStepCard(_ step: SurveyGuideStep) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: step.systemImage)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(step.tint)
                    .frame(width: 34, height: 34)
                    .background(step.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(step.title)
                        .font(.headline.weight(.semibold))

                    Text(step.guidance)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)
            }

            HStack(spacing: 8) {
                ForEach(step.checkpoints, id: \.self) { checkpoint in
                    Label(checkpoint, systemImage: "checkmark.circle")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(.thinMaterial, in: Capsule())
                }
            }
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    var bodyOfWaterStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            bodyOfWaterPicker
            bodyOfWaterStartUp
            if let index = bodyOfWaterList.firstIndex(where: { $0.id == selectedBOW.id }) {
                let id = selectedBOW.id
                FieldSurveyWaterFields(
                    name: bodyOfWaterList[index].name,
                    profile: waterProfileBinding(for: id),
                    assessment: waterAssessmentBinding(for: id)
                )
            }
            addAdditionalBodyOfWaterButton
        }
    }

    private var addAdditionalBodyOfWaterButton: some View {
        Button {
            addBodyOfWater()
            currentStep = .waterProfile
            goToWaterProfile.toggle()
        } label: {
            Label("Add Additional Body Of Water", systemImage: "plus.circle")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(.poolBlue)
    }

    var equipmentStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            selectedBodyOfWaterContext
            equipmentStartUp
            addAdditionalBodyOfWaterButton
        }
    }

    var selectedBodyOfWaterContext: some View {
        HStack(spacing: 10) {
            Image(systemName: "drop.fill")
                .foregroundStyle(Color.poolBlue)

            VStack(alignment: .leading, spacing: 2) {
                Text("Equipment for \(selectedBOW.name)")
                    .font(.subheadline.weight(.semibold))

                Text("Add each system component, then mark status and service needs for the report.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    var salesFindingsStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            equipmentFindingsCard
            recommendationEntryCard
            recommendationListCard
        }
    }

    var equipmentFindingsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Equipment Flags", systemImage: "wrench.adjustable")
                .font(.headline.weight(.semibold))

            if equipmentSalesFindings.isEmpty {
                Text("No equipment has been marked for repair or maintenance yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(equipmentSalesFindings) { finding in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: finding.priority.systemImage)
                            .foregroundStyle(finding.priority.tint)
                            .frame(width: 22)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(finding.title)
                                .font(.subheadline.weight(.semibold))

                            Text(finding.details)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 8)
                    }
                    .padding(10)
                    .background(Color.listColor.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    var recommendationEntryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Add Sales Finding", systemImage: "plus.bubble")
                .font(.headline.weight(.semibold))

            LazyVGrid(columns: [GridItem(.flexible())], spacing: 10) {
                surveyTextField(title: "Recommendation", text: $recommendationTitle)
                surveyTextField(title: "Details for proposal/report", text: $recommendationDetails, lineLimit: 3...6)
                surveyCurrencyField(title: "Estimated Amount", text: $recommendationAmount)
            }

            HStack(spacing: 10) {
                recommendationMenu(
                    title: "Area",
                    value: recommendationArea.rawValue,
                    systemImage: recommendationArea.systemImage
                ) {
                    ForEach(SurveyRecommendationArea.allCases) { area in
                        Button {
                            recommendationArea = area
                        } label: {
                            Label(area.rawValue, systemImage: area.systemImage)
                        }
                    }
                }

                recommendationMenu(
                    title: "Priority",
                    value: recommendationPriority.rawValue,
                    systemImage: recommendationPriority.systemImage
                ) {
                    ForEach(SurveyRecommendationPriority.allCases) { priority in
                        Button {
                            recommendationPriority = priority
                        } label: {
                            Label(priority.rawValue, systemImage: priority.systemImage)
                        }
                    }
                }
            }

            Button {
                addRecommendation()
            } label: {
                Label("Add Finding", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Color.poolBlue, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .foregroundStyle(Color.white)
            }
            .buttonStyle(.plain)
            .disabled(recommendationTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(recommendationTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.55 : 1)
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    func recommendationMenu<Content: View>(
        title: String,
        value: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Menu {
            content()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Text(value)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.poolBlue.opacity(0.24), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    var recommendationListCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Manual Findings", systemImage: "doc.text.magnifyingglass")
                .font(.headline.weight(.semibold))

            if fieldSurvey.findings.isEmpty {
                Text("Add anything the office should quote, discuss, or include in the initial report.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(fieldSurvey.findings) { finding in
                    recommendationRow(finding)
                }
            }
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func recommendationRow(_ finding: FieldSurveyFinding) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: finding.priority.systemImage)
                .foregroundStyle(finding.priority.tint)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 3) {
                Text(finding.title)
                    .font(.subheadline.weight(.semibold))

                Text("\(finding.area.rawValue) - \(finding.priority.rawValue)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                if let amount = finding.estimatedAmountCents {
                    Text((Double(amount) / 100).formatted(.currency(code: "USD")))
                        .font(.caption.weight(.semibold))
                }
                if !finding.details.isEmpty {
                    Text(finding.details)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 8)

            Button(role: .destructive) {
                fieldSurvey.findings.removeAll { $0.id == finding.id }
            } label: {
                Image(systemName: "trash")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 30, height: 30)
                    .background(Color.red.opacity(0.10), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete finding")
        }
        .padding(10)
        .background(Color.listColor.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    var serviceAgreementEstimateStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            serviceAgreementPriceCard
            serviceAgreementWorkflowCard
            estimateFollowUpCard
        }
    }

    var serviceAgreementPriceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "signature")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(Color.poolBlue)
                    .frame(width: 34, height: 34)
                    .background(Color.poolBlue.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text("Service Agreement Price")
                        .font(.headline.weight(.semibold))

                    Text(serviceAgreementRecommendationStatusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                if isSavingServiceAgreementRecommendation {
                    ProgressView()
                        .frame(width: 22, height: 22)
                } else if serviceAgreementRecommendedPriceCents > 0 {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.poolGreen)
                        .font(.title3)
                }
            }

            HStack(alignment: .top, spacing: 10) {
                surveyCurrencyField(
                    title: "Recommended Price",
                    text: $serviceAgreementRecommendedPrice
                )

                serviceAgreementRateMenu
                    .frame(width: UIDevice.isIPhone ? 142 : 170)
            }

            surveyTextField(
                title: "Field Notes",
                text: $serviceAgreementFieldNotes,
                lineLimit: 3...6
            )
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    var serviceAgreementWorkflowCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: canOpenFieldServiceAgreementWorkflow ? "paperplane.fill" : "lock.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(canOpenFieldServiceAgreementWorkflow ? Color.poolGreen : Color.secondary)
                .frame(width: 30, height: 30)
                .background(
                    (canOpenFieldServiceAgreementWorkflow ? Color.poolGreen : Color.secondary).opacity(0.12),
                    in: Circle()
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(canOpenFieldServiceAgreementWorkflow ? "Service Agreement" : "Field Recommendation")
                    .font(.subheadline.weight(.semibold))

                Text(canOpenFieldServiceAgreementWorkflow ? "Open Agreement to create a draft, preview it, or send it to the customer." : "The office can use the recommended price to prepare the agreement.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            if canOpenFieldServiceAgreementWorkflow {
                Button {
                    openServiceAgreementDraft()
                } label: {
                    Image(systemName: "arrow.up.right")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 34, height: 34)
                        .background(Color.poolBlue, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open service agreement workflow")
            }
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    func surveyCurrencyField(
        title: String,
        text: Binding<String>
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.primary.opacity(0.72))

            HStack(spacing: 6) {
                Text("$")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.secondary)

                TextField("0.00", text: text)
                    .keyboardType(.decimalPad)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Color.basicFontText)
            }
            .padding(10)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.poolBlue.opacity(0.24), lineWidth: 1)
            )
        }
    }

    var serviceAgreementRateMenu: some View {
        Menu {
            ForEach(ServiceAgreementSurveyRateType.allCases) { rateType in
                Button {
                    serviceAgreementRateType = rateType
                } label: {
                    Label(rateType.label, systemImage: rateType.systemImage)
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: serviceAgreementRateType.systemImage)
                    .foregroundStyle(Color.poolBlue)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Rate")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Text(serviceAgreementRateType.shortLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)
            }
            .padding(10)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.poolBlue.opacity(0.24), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    var serviceAgreementRecapCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Agreement Recap", systemImage: "signature")
                .font(.headline.weight(.semibold))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                summaryTile(title: "Price", value: serviceAgreementPriceDisplay, systemImage: "dollarsign.circle")
                summaryTile(title: "Rate", value: serviceAgreementRateType.shortLabel, systemImage: serviceAgreementRateType.systemImage)
            }

            if !serviceAgreementFieldNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(serviceAgreementFieldNotes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.listColor.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    var reviewStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            surveySummaryCard
            serviceAgreementRecapCard
            reportPreviewCard
        }
    }

    var surveySummaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Survey Summary", systemImage: "checklist")
                .font(.headline.weight(.semibold))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                summaryTile(title: "Bodies", value: "\(bodyOfWaterList.count)", systemImage: "drop")
                summaryTile(title: "Equipment", value: "\(equipmentList.count)", systemImage: "wrench.and.screwdriver")
                summaryTile(title: "Photos", value: "\(surveyPhotoCount)", systemImage: "photo")
                summaryTile(title: "Findings", value: "\(equipmentSalesFindings.count + fieldSurvey.findings.count)", systemImage: "exclamationmark.bubble")
            }
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    func summaryTile(title: String, value: String, systemImage: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(Color.poolBlue)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text(value)
                    .font(.headline.weight(.semibold))
            }

            Spacer(minLength: 4)
        }
        .padding(10)
        .background(Color.listColor.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    var reportPreviewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Initial Report Notes", systemImage: "doc.plaintext")
                .font(.headline.weight(.semibold))

            Text(reportNotesForSave.isEmpty ? "No report notes added yet." : reportNotesForSave)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.listColor.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    var surveyToolbar: some View {
        HStack(spacing: 8) {
            autosaveStatusPill

            if let saveMessage {
                Text(saveMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(saveMessageColor)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
    }

    func surveyJumpDock(proxy: ScrollViewProxy) -> some View {
        ZStack(alignment: .trailing) {
            if isSurveyNavigationExpanded {
                VStack(spacing: 10) {
                    ForEach(SurveyGuideStep.allCases) { step in
                        Button {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                currentStep = step
                                proxy.scrollTo(step, anchor: .top)
                            }
                        } label: {
                            surveyDockIcon(
                                systemImage: step.systemImage,
                                tint: step.tint,
                                isSelected: currentStep == step
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(step.title)
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            isSurveyNavigationExpanded = false
                        }
                    } label: {
                        surveyDockIcon(
                            systemImage: "chevron.right",
                            tint: .secondary,
                            isSelected: false
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Collapse survey navigation")
                }
                .padding(7)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
            } else {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        isSurveyNavigationExpanded = true
                    }
                } label: {
                    surveyDockIcon(
                        systemImage: "chevron.left",
                        tint: .poolBlue,
                        isSelected: false
                    )
                }
                .buttonStyle(.plain)
                .padding(7)
                .background(.regularMaterial, in: Circle())
                .overlay(
                    Circle()
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .accessibilityLabel("Expand survey navigation")
            }
        }
        .padding(.trailing, 10)
        .padding(.bottom, UIDevice.isIPhone ? 18 : 14)
    }

    private func surveyDockIcon(
        systemImage: String,
        tint: Color,
        isSelected: Bool
    ) -> some View {
        Image(systemName: systemImage)
            .font(.body.weight(.semibold))
            .foregroundStyle(isSelected ? Color.white : tint)
            .frame(width: 40, height: 40)
            .background(
                isSelected ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.13)),
                in: Circle()
            )
    }

    var autosaveStatusPill: some View {
        HStack(spacing: 6) {
            if VM.isLoading {
                ProgressView()
                    .frame(width: 16, height: 16)
            } else {
                Image(systemName: "checkmark.circle.fill")
            }

            Text(VM.isLoading ? "Saving" : "Auto-save")
                .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.poolGreen.opacity(0.16), in: Capsule())
        .foregroundStyle(Color.poolGreen)
    }

    var bodyOfWaterPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    addBodyOfWater()
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(Color.poolBlue, in: Capsule())
                        .foregroundStyle(Color.white)
                }
                .buttonStyle(.plain)

                ForEach(bodyOfWaterList) { BOW in
                    Button {
                        selectBodyOfWater(BOW)
                    } label: {
                        Label(BOW.name, systemImage: selectedBOW.id == BOW.id ? "drop.fill" : "drop")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(
                                selectedBOW.id == BOW.id ? Color.poolBlue.opacity(0.14) : Color.listColor.opacity(0.75),
                                in: Capsule()
                            )
                            .foregroundStyle(selectedBOW.id == BOW.id ? Color.poolBlue : Color.primary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    var bodyOfWaterStartUp: some View {
        BodyOfWaterDetailStartUpView(
            bodiesOfWater: $bodyOfWaterList,
            selectedBodyOfWater: $selectedBOW,
            equipmentList: $equipmentList,
            photos: $bodyOfWaterImages
        )
    }

    var equipmentStartUp: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "wrench.and.screwdriver.fill")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(Color.poolBlue)
                    .frame(width: 36, height: 36)
                    .background(Color.poolBlue.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text("Equipment Setup")
                        .font(.headline.weight(.semibold))

                    Text("Build the equipment profile for \(selectedBOW.name).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()
            }

            ForEach(EquipmentCategory.selectable(includingChemicalDispenser: masterDataManager.isFeatureEnabled(.chemicalDispensers)), id: \.self) { category in
                equipmentCategorySection(category)
            }
            Button("Add Booster Pump", systemImage: "plus") {
                addEquipment(for: .pump, name: "Booster Pump")
            }
            .buttonStyle(.bordered)
            surveyTextField(title: "Special Equipment / Notes", text: $fieldSurvey.specialEquipmentNotes, lineLimit: 2...5)
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    func equipmentCategorySection(_ category: EquipmentCategory) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(category.rawValue)
                    .font(.subheadline.weight(.semibold))

                Spacer()

                Button {
                    addEquipment(for: category)
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .frame(width: 30, height: 30)
                        .background(Color.poolBlue, in: Circle())
                        .foregroundStyle(Color.white)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add \(category.rawValue)")
            }

            let equipmentForCategory = equipmentList
                .filter { $0.bodyOfWaterId == selectedBOW.id }
                .filter { $0.type == category }

            if equipmentForCategory.isEmpty {
                Text("No \(category.rawValue.lowercased()) equipment added.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(equipmentForCategory) { equipment in
                            equipmentChip(equipment, category: category)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(10)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    func equipmentChip(_ equipment: Equipment, category: EquipmentCategory) -> some View {
        Button {
            presentEquipmentEditor(equipment, category: category)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: selectedEquipmentId == equipment.id ? "square.and.pencil.circle.fill" : "square.and.pencil")
                Text(equipment.name)
                    .lineLimit(1)
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(
                selectedEquipmentId == equipment.id ? Color.poolBlue.opacity(0.14) : Color.listColor.opacity(0.75),
                in: Capsule()
            )
            .foregroundStyle(selectedEquipmentId == equipment.id ? Color.poolBlue : Color.primary)
        }
        .buttonStyle(.plain)
    }

    var equipmentEditorSheet: some View {
        NavigationStack {
            ScrollView {
                EquipmentDetailStartUpView(
                    dataService: VM.dataService,
                    equipmentList: $equipmentList,
                    selectedEquipmentId: $selectedEquipmentId,
                    photos: $equipmentImages
                )
                if !selectedEquipmentId.isEmpty {
                    equipmentAuditCard(for: selectedEquipmentId)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 12)
            .background(Color.listColor.ignoresSafeArea())
            .navigationTitle(selectedEquipmentSheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        showEquipmentEditor = false
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var selectedEquipmentSheetTitle: String {
        guard let equipment = equipmentList.first(where: { $0.id == selectedEquipmentId }) else {
            return "Equipment"
        }

        let trimmedName = equipment.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? equipment.typeDisplayName : trimmedName
    }

    func presentEquipmentEditor(_ equipment: Equipment, category: EquipmentCategory) {
        selectedEquipmentId = equipment.id
        selectedEquipmentCategory = category
        showEquipmentEditor = true
    }

    func addBodyOfWater() {
        var number = bodyOfWaterList.count + 1
        while bodyOfWaterList.contains(where: { $0.name.caseInsensitiveCompare("Pool \(number)") == .orderedSame }) {
            number += 1
        }
        let name = "Pool \(number)"
        let id = UUID().uuidString
        let bodyOfWater = BodyOfWater(
            id: id,
            name: name,
            gallons: "",
            material: "",
            customerId: customerId,
            serviceLocationId: serviceLocationId,
            notes: "",
            shape: "",
            length: [],
            depth: [],
            width: [],
            lastFilled: Date(),
            isActive: true
        )

        bodyOfWaterList.append(bodyOfWater)
        selectedBOW = bodyOfWater
        equipmentList.append(
            contentsOf: [
                defaultEquipment(name: "Main Pump", type: .pump, bodyOfWaterId: selectedBOW.id),
                defaultEquipment(name: "Main Filter", type: .filter, bodyOfWaterId: selectedBOW.id)
            ]
        )
    }

    func selectBodyOfWater(_ bodyOfWater: BodyOfWater) {
        selectedBOW = bodyOfWater
        selectedEquipmentId = ""
        selectedEquipmentCategory = nil
        showEquipmentEditor = false
    }

    func addEquipment(for category: EquipmentCategory, name: String? = nil) {
        selectedEquipmentId = ""
        let newId = UUID().uuidString
        let count = equipmentList
            .filter { $0.bodyOfWaterId == selectedBOW.id }
            .filter { $0.type == category }
            .count + 1
        let name = name ?? "\(category.rawValue) \(count)"

        equipmentList.append(
            Equipment(
                id: newId,
                name: name,
                type: category,
                typeId: "",
                make: "",
                makeId: "",
                model: "",
                modelId: "",
                dateInstalled: nil,
                createdAt: Date(),
                status: .operational,
                needsService: false,
                notes: "",
                customerName: serviceStop.customerName,
                customerId: customerId,
                serviceLocationId: serviceLocationId,
                bodyOfWaterId: selectedBOW.id,
                isActive: true
            )
        )
        selectedEquipmentId = newId
        selectedEquipmentCategory = category
        showEquipmentEditor = true
    }

    private func surveyAmountCents(_ amount: String) -> Int? {
        let cleaned = normalizedCurrencyInput(amount)
        guard let value = Decimal(string: cleaned), value >= 0, value <= 10_000_000 else { return nil }
        var cents = value * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &cents, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }

    private func saveSurveyIfNeeded() async throws {
        guard surveyProfileFingerprint != lastAutosavedSurveyFingerprint || hasPendingSurveyPhotos else { return }
        if siteContact != savedSiteContact, siteContact.id.isEmpty {
            siteContact.id = "com_cus_con_" + UUID().uuidString
        }
        let fingerprint = surveyProfileFingerprint
        let propertyFingerprint = surveyPropertyFingerprint

        let companyIds = surveySaveCompanyIds
        guard !companyIds.isEmpty else { throw ServiceSurveySaveError.missingCompany }

        let bodies = bodyOfWaterList
        let equipment = equipmentList
        let bodyPhotos = bodyOfWaterImages
        let equipmentPhotos = equipmentImages
        let locationPhotos = serviceLocationPhotos
        let includedPhotos = hasPendingSurveyPhotos
        let needsPropertySave = seededPropertyNeedsSave || propertyFingerprint != lastSavedPropertyFingerprint || includedPhotos
        let nickname = locationNickName
        let accessCode = gateCode
        let notes = reportNotesForSave
        let access = surveyAccess != savedAccess ? surveyAccess : nil
        let contact = siteContact != savedSiteContact ? siteContact : nil
        let details = surveyDetailsSnapshot(bodies: bodies, equipment: equipment)

        do {
            saveMessage = "Saving survey..."
            for companyId in companyIds {
                if needsPropertySave {
                    savedRecordIDs[companyId] = try await VM.createLocation(
                        companyId: companyId,
                        customerId: customerId,
                        serviceLocationId: serviceLocationId,
                        bodyOfWaterList: bodies,
                        equipmentList: equipment,
                        bodyOfWaterImages: bodyPhotos,
                        equipmentImages: equipmentPhotos,
                        locationNickName: nickname,
                        gateCode: accessCode,
                        locationNotes: notes,
                        serviceLocationPhotos: locationPhotos
                    )
                    if access != nil || contact != nil {
                        try await VM.dataService.updateFieldSurveyAccess(
                            companyId: companyId, locationId: serviceLocationId, access: access, contact: contact
                        )
                    }
                }

                let ids = savedRecordIDs[companyId]
                let snapshot = details.resolvingIDs(water: ids?.waterIDs ?? [:], equipment: ids?.equipmentIDs ?? [:])
                try await VM.dataService.saveFieldSurveyDetails(companyId: companyId, stopId: serviceStop.id, survey: snapshot)
            }

            if needsPropertySave {
                lastSavedPropertyFingerprint = propertyFingerprint
                seededPropertyNeedsSave = false
            }
            if let access { savedAccess = access }
            if let contact { savedSiteContact = contact }
            lastAutosavedSurveyFingerprint = fingerprint
            if includedPhotos {
                let uploadedLocationIDs = Set(locationPhotos.map(\.id))
                serviceLocationPhotos.removeAll { uploadedLocationIDs.contains($0.id) }
                bodyOfWaterImages = removingSavedPhotos(bodyPhotos, from: bodyOfWaterImages)
                equipmentImages = removingSavedPhotos(equipmentPhotos, from: equipmentImages)

                if let companyId = surveyPrimaryCompanyId, let primaryIDs = savedRecordIDs[companyId],
                   surveyProfileFingerprint == fingerprint,
                   !hasPendingSurveyPhotos {
                    try? await refreshSavedSurveyDraft(
                        companyId: companyId, savedFingerprint: fingerprint,
                        waterIDs: primaryIDs.waterIDs, equipmentIDs: primaryIDs.equipmentIDs
                    )
                }
            }

            saveMessage = "Survey saved"
        } catch {
            saveMessage = "Could not save survey"
            throw error
        }
    }

    private func removingSavedPhotos(
        _ savedPhotos: [String: [DripDropImage]],
        from pendingPhotos: [String: [DripDropImage]]
    ) -> [String: [DripDropImage]] {
        var remaining = pendingPhotos
        for (recordID, photos) in savedPhotos {
            let savedIDs = Set(photos.map(\.id))
            remaining[recordID]?.removeAll { savedIDs.contains($0.id) }
        }
        return remaining.filter { !$0.value.isEmpty }
    }

    func addRecommendation() {
        let title = recommendationTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }

        let details = recommendationDetails.trimmingCharacters(in: .whitespacesAndNewlines)
        fieldSurvey.findings.append(
            FieldSurveyFinding(
                title: title,
                details: details,
                area: recommendationArea,
                priority: recommendationPriority,
                estimatedAmountCents: surveyAmountCents(recommendationAmount)
            )
        )

        recommendationTitle = ""
        recommendationDetails = ""
        recommendationAmount = ""
        recommendationArea = .equipment
        recommendationPriority = .recommended
    }

    private var surveySaveCompanyIds: [String] {
        var ids: [String] = []

        if serviceStop.otherCompany,
           !serviceStop.contractedCompanyId.isEmpty {
            ids.append(serviceStop.contractedCompanyId)
        }

        if let companyId = masterDataManager.currentCompany?.id,
           !companyId.isEmpty,
           !ids.contains(companyId) {
            ids.append(companyId)
        }

        return ids
    }

    private var surveyPrimaryCompanyId: String? {
        if let companyId = masterDataManager.currentCompany?.id, !companyId.isEmpty {
            return companyId
        }

        if serviceStop.otherCompany, !serviceStop.contractedCompanyId.isEmpty {
            return serviceStop.contractedCompanyId
        }

        return nil
    }

    private func scheduleSurveyAutosave() {
        guard didSeedSurveyDraft, !isLoadingSurveyDraft, !surveyLoadFailed,
              surveyProfileFingerprint != lastAutosavedSurveyFingerprint || hasPendingSurveyPhotos
        else { return }

        saveMessage = "Autosave pending"
        profileAutosave.schedule(after: hasPendingSurveyPhotos ? 1_600_000_000 : 900_000_000) {
            try await self.saveSurveyIfNeeded()
        }
    }

    private func scheduleServiceAgreementRecommendationAutosave() {
        guard didHydrateServiceAgreementRecommendation,
              serviceAgreementRecommendationFingerprint != lastAutosavedServiceAgreementFingerprint
        else { return }

        saveMessage = "Agreement autosave pending"
        estimateAutosave.schedule(after: 900_000_000) {
            try await self.saveServiceAgreementRecommendationIfNeeded()
        }
    }

    private func saveServiceAgreementRecommendationIfNeeded() async throws {
        let fingerprint = serviceAgreementRecommendationFingerprint
        guard fingerprint != lastAutosavedServiceAgreementFingerprint else { return }
        let companyIds = surveySaveCompanyIds
        guard !companyIds.isEmpty else { throw ServiceSurveySaveError.missingCompany }

        isSavingServiceAgreementRecommendation = true
        defer { isSavingServiceAgreementRecommendation = false }

        let priceCents = serviceAgreementRecommendedPriceCents
        let rate = serviceAgreementRateType.rawValue
        let notes = serviceAgreementFieldNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        let userId = activeFieldUserId
        let userName = activeFieldUserName
        var didSave = false
        var saveError: Error?

        for companyId in companyIds {
            do {
                try await VM.dataService.updateInitialSurveyServiceAgreementRecommendation(
                    companyId: companyId,
                    serviceStopId: serviceStop.id,
                    recommendedPriceCents: priceCents,
                    rateType: rate,
                    notes: notes,
                    recommendedByUserId: userId,
                    recommendedByUserName: userName
                )
                didSave = true
            } catch {
                saveError = error
            }
        }

        guard didSave else {
            saveMessage = "Agreement estimate could not save"
            throw saveError ?? ServiceSurveySaveError.missingCompany
        }

        serviceStop.recommendedServiceAgreementPriceCents = priceCents
        serviceStop.fieldRecommendedServiceAgreementPriceCents = priceCents
        serviceStop.recommendedServiceAgreementRateType = rate
        serviceStop.recommendedServiceAgreementNotes = notes
        serviceStop.recommendedServiceAgreementByUserId = userId
        serviceStop.recommendedServiceAgreementByUserName = userName
        serviceStop.recommendedServiceAgreementAt = Date()
        lastAutosavedServiceAgreementFingerprint = fingerprint
        saveMessage = "Agreement estimate saved"
    }

    private func markSurveyAutosaveBaseline() {
        lastAutosavedSurveyFingerprint = surveyProfileFingerprint
        lastSavedPropertyFingerprint = surveyPropertyFingerprint
    }

    private func refreshSavedSurveyDraft(
        companyId: String, savedFingerprint: String,
        waterIDs: [String: String], equipmentIDs: [String: String]
    ) async throws {
        let existingSurvey = try await loadExistingSurveyDraft(companyIds: [companyId])
        let refreshedLocation = try? await VM.dataService.getServiceLocationById(
            companyId: companyId,
            locationId: serviceLocationId
        )

        guard surveyProfileFingerprint == savedFingerprint, !hasPendingSurveyPhotos else { return }

        if !existingSurvey.bodyOfWaterList.isEmpty {
            let previousSelectedBodyOfWater = selectedBOW
            fieldSurvey = fieldSurvey.resolvingIDs(water: waterIDs, equipment: equipmentIDs)
            existingEquipmentIDs = Set(existingEquipmentIDs.map { equipmentIDs[$0] ?? $0 })
            bodyOfWaterList = existingSurvey.bodyOfWaterList
            selectedBOW =
                bodyOfWaterList.first { $0.id == (waterIDs[previousSelectedBodyOfWater.id] ?? previousSelectedBodyOfWater.id) } ??
                bodyOfWaterList.first {
                    $0.name.localizedCaseInsensitiveCompare(previousSelectedBodyOfWater.name) == .orderedSame
                } ??
                bodyOfWaterList[0]
        }

        equipmentList = existingSurvey.equipmentList
        if let refreshedLocation {
            savedServiceLocationPhotoUrls = refreshedLocation.photoUrls ?? []
        }
        markSurveyAutosaveBaseline()
    }

    func moveToNextStep() {
        guard let next = currentStep.next else { return }

        withAnimation(.easeInOut(duration: 0.18)) {
            currentStep = next
        }
    }

    func moveToPreviousStep() {
        guard let previous = currentStep.previous else { return }

        withAnimation(.easeInOut(duration: 0.18)) {
            currentStep = previous
        }
    }

    private var equipmentSalesFindings: [FieldSurveyFinding] {
        equipmentList
            .filter { $0.status != .operational || $0.needsService }
            .map { equipment in
                let priority: SurveyRecommendationPriority

                switch equipment.status {
                case .nonoperational:
                    priority = .urgent
                case .needsRepair:
                    priority = .recommended
                case .needsMaintenance:
                    priority = .maintenance
                case .replaced:
                    priority = .optional
                case .operational:
                    priority = equipment.needsService ? .maintenance : .optional
                }

                let statusText = equipment.status.displayName
                let notes = equipment.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                let details = notes.isEmpty
                    ? "\(equipment.typeDisplayName) marked \(statusText.lowercased())."
                    : notes

                return FieldSurveyFinding(
                    title: "\(equipment.name): \(statusText)",
                    details: details,
                    area: .equipment,
                    priority: priority
                )
            }
    }

    var surveyPhotoCount: Int {
        savedServiceLocationPhotoUrls.count
        + serviceLocationPhotos.count
        + bodyOfWaterList.reduce(0) { $0 + ($1.photoUrls?.count ?? 0) }
        + equipmentList.reduce(0) { $0 + ($1.photoUrls?.count ?? 0) }
        + bodyOfWaterImages.values.reduce(0) { $0 + $1.count }
        + equipmentImages.values.reduce(0) { $0 + $1.count }
    }

    private var hasPendingSurveyPhotos: Bool {
        serviceLocationPhotos.isEmpty == false ||
        bodyOfWaterImages.values.contains(where: { !$0.isEmpty }) ||
        equipmentImages.values.contains(where: { !$0.isEmpty })
    }

    private var saveMessageColor: Color {
        switch saveMessage ?? "" {
        case "Survey saved", "Autosaved", "Agreement estimate saved":
            return Color.poolGreen
        case "Autosave pending", "Autosaving...", "Saving survey...", "Agreement autosave pending":
            return Color.secondary
        default:
            return Color.poolRed
        }
    }

    private var surveyAutosaveFingerprint: String {
        [surveyProfileFingerprint, pendingPhotoAutosaveFingerprint].joined(separator: "||")
    }

    private var surveyProfileFingerprint: String {
        [surveyPropertyFingerprint, jsonFingerprint(fieldSurvey)].joined(separator: "||")
    }

    private var surveyPropertyFingerprint: String {
        [
            locationNickName,
            gateCode,
            locationNotes,
            bodyOfWaterAutosaveFingerprint,
            equipmentAutosaveFingerprint,
            jsonFingerprint(fieldSurvey.findings),
            jsonFingerprint(surveyAccess),
            jsonFingerprint(siteContact)
        ]
            .joined(separator: "||")
    }

    private var bodyOfWaterAutosaveFingerprint: String {
        bodyOfWaterList
            .sorted { $0.id.localizedCaseInsensitiveCompare($1.id) == .orderedAscending }
            .map { bodyOfWater in
                [
                    bodyOfWater.id,
                    bodyOfWater.name,
                    bodyOfWater.gallons,
                    bodyOfWater.material,
                    bodyOfWater.customerId,
                    bodyOfWater.serviceLocationId,
                    bodyOfWater.notes ?? "",
                    bodyOfWater.shape ?? "",
                    (bodyOfWater.length ?? []).joined(separator: ","),
                    (bodyOfWater.depth ?? []).joined(separator: ","),
                    (bodyOfWater.width ?? []).joined(separator: ","),
                    timestampString(bodyOfWater.lastFilled),
                    bodyOfWater.isActive ? "active" : "inactive",
                    jsonFingerprint(bodyOfWater.fieldSurveyProfile)
                ]
                    .joined(separator: "~")
            }
            .joined(separator: "^")
    }

    private var equipmentAutosaveFingerprint: String {
        equipmentList
            .sorted { $0.id.localizedCaseInsensitiveCompare($1.id) == .orderedAscending }
            .map { equipment in
                let lastServiceDate = timestampString(equipment.lastServiceDate)
                let nextServiceDate = timestampString(equipment.nextServiceDate)
                let dateUninstalled = timestampString(equipment.dateUninstalled)

                return [
                    equipment.id,
                    equipment.name,
                    equipment.typeStorageValue,
                    equipment.customTypeName,
                    equipment.typeId,
                    equipment.make,
                    equipment.makeId,
                    equipment.model,
                    equipment.modelId,
                    equipment.universalEquipmentId,
                    equipment.manualPdfLink,
                    timestampString(equipment.dateInstalled),
                    equipment.status.rawValue,
                    equipment.needsService ? "needs-service" : "no-service",
                    equipment.cleanFilterPressure.map(String.init) ?? "",
                    equipment.currentPressure.map(String.init) ?? "",
                    lastServiceDate,
                    equipment.serviceFrequency.map(String.init) ?? "",
                    equipment.serviceFrequencyEvery?.rawValue ?? "",
                    nextServiceDate,
                    equipment.notes,
                    equipment.customerName,
                    equipment.customerId,
                    equipment.serviceLocationId,
                    equipment.bodyOfWaterId,
                    equipment.isActive ? "active" : "inactive",
                    dateUninstalled,
                    jsonFingerprint(equipment.fieldSurveyAudit)
                ]
                    .joined(separator: "~")
            }
            .joined(separator: "^")
    }

    private func timestampString(_ date: Date?) -> String {
        guard let date else {
            return ""
        }

        return String(date.timeIntervalSince1970)
    }

    private func jsonFingerprint<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    private var pendingPhotoAutosaveFingerprint: String {
        let serviceLocationFingerprint = dripDropImageFingerprint(serviceLocationPhotos)
        let bodyFingerprints = bodyOfWaterImages
            .sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }
            .map { "\($0.key):\(dripDropImageFingerprint($0.value))" }
            .joined(separator: "^")
        let equipmentFingerprints = equipmentImages
            .sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }
            .map { "\($0.key):\(dripDropImageFingerprint($0.value))" }
            .joined(separator: "^")

        return [
            serviceLocationFingerprint,
            bodyFingerprints,
            equipmentFingerprints
        ]
            .joined(separator: "||")
    }

    private var serviceAgreementRecommendationFingerprint: String {
        [
            normalizedCurrencyInput(serviceAgreementRecommendedPrice),
            serviceAgreementRateType.rawValue,
            serviceAgreementFieldNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        ]
            .joined(separator: "||")
    }

    private var serviceAgreementRecommendedPriceCents: Int {
        let normalized = normalizedCurrencyInput(serviceAgreementRecommendedPrice)
        return Int(((Double(normalized) ?? 0) * 100).rounded())
    }

    private var serviceAgreementRecommendationStatusText: String {
        if let recommendedByUserName = serviceStop.recommendedServiceAgreementByUserName,
           !recommendedByUserName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Recommended by \(recommendedByUserName)"
        }

        if serviceAgreementRecommendedPriceCents > 0 {
            return "Recommendation ready for the service agreement."
        }

        return "Add the field price recommendation for the office or agreement workflow."
    }

    private var serviceAgreementPriceDisplay: String {
        guard serviceAgreementRecommendedPriceCents > 0 else {
            return "$0"
        }

        return dollarsString(fromCents: serviceAgreementRecommendedPriceCents)
    }

    private var activeFieldUserId: String {
        masterDataManager.companyUser?.userId ?? masterDataManager.user?.id ?? ""
    }

    private var activeFieldUserName: String {
        let companyUserName = masterDataManager.companyUser?.userName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !companyUserName.isEmpty {
            return companyUserName
        }

        let userName = [
            masterDataManager.user?.firstName,
            masterDataManager.user?.lastName
        ]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        return userName.isEmpty ? "Field user" : userName
    }

    private var canOpenFieldServiceAgreementWorkflow: Bool {
        hasRolePermission("400") ||
        hasRolePermission("432") ||
        hasRolePermission("438") ||
        hasRolePermission("628")
    }

    private func hasRolePermission(_ permissionId: String) -> Bool {
        guard let role = masterDataManager.role else {
            return false
        }

        return role.permissionIdList.contains(permissionId)
    }

    private func normalizedCurrencyInput(_ value: String) -> String {
        let allowedCharacters = CharacterSet(charactersIn: "0123456789.")
        let filtered = value
            .unicodeScalars
            .filter { allowedCharacters.contains($0) }
        let components = String(String.UnicodeScalarView(filtered)).split(separator: ".", omittingEmptySubsequences: false)

        guard components.count > 1 else {
            return String(String.UnicodeScalarView(filtered))
        }

        return "\(components[0]).\(components.dropFirst().joined())"
    }

    private func dollarsString(fromCents cents: Int) -> String {
        let dollars = Double(cents) / 100
        return dollars.formatted(.number.precision(.fractionLength(2)))
    }

    private func openServiceAgreementDraft() {
        if let onOpenServiceAgreementWorkflow {
            onOpenServiceAgreementWorkflow()
            return
        }

        guard let url = serviceAgreementDraftURL else {
            saveMessage = "Could not open agreement workflow"
            return
        }

        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }

    private var serviceAgreementDraftURL: URL? {
        var components = URLComponents(string: "https://dripdrop-poolapp.com/company/sales/agreements/new")
        components?.queryItems = [
            URLQueryItem(name: "customerId", value: customerId),
            URLQueryItem(name: "serviceLocationId", value: serviceLocationId),
            URLQueryItem(name: "serviceStopId", value: serviceStop.id)
        ]
            .filter { !($0.value ?? "").isEmpty }

        return components?.url
    }

    private func dripDropImageFingerprint(_ images: [DripDropImage]) -> String {
        images
            .map { "\($0.id.uuidString):\($0.name)" }
            .joined(separator: ",")
    }

    var reportNotesForSave: String {
        let baseNotes = baseLocationNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        let findings = allReportFindings

        guard !findings.isEmpty else {
            return baseNotes
        }

        let findingsText = findings
            .enumerated()
            .map { index, finding in
                let detail = finding.details.isEmpty ? "" : " - \(finding.details)"
                return "\(index + 1). [\(finding.priority.rawValue)] \(finding.area.rawValue): \(finding.title)\(detail)"
            }
            .joined(separator: "\n")

        if baseNotes.isEmpty {
            return "Survey Findings\n\(findingsText)"
        }

        return "\(baseNotes)\n\nSurvey Findings\n\(findingsText)"
    }

    var baseLocationNotes: String {
        let marker = "\n\nSurvey Findings\n"

        if locationNotes.hasPrefix("Survey Findings\n") { return "" }
        if let markerRange = locationNotes.range(of: marker) {
            return String(locationNotes[..<markerRange.lowerBound])
        }

        return locationNotes
    }

    private var allReportFindings: [FieldSurveyFinding] {
        equipmentSalesFindings + fieldSurvey.findings
    }
}

@MainActor
final class ServiceSurveyAutosave: ObservableObject {
    private var pendingSave: (@MainActor () async throws -> Void)?
    private var debounceTask: Task<Void, Never>?
    private var activeSave: Task<Void, Error>?

    func schedule(after delay: UInt64, save: @escaping @MainActor () async throws -> Void) {
        pendingSave = save
        debounceTask?.cancel()
        debounceTask = Task {
            do {
                try await Task.sleep(nanoseconds: delay)
                try Task.checkCancellation()
                debounceTask = nil
                try await flush()
            } catch {
                // A failed save stays queued for the next edit or Finish retry.
            }
        }
    }

    func flush() async throws {
        debounceTask?.cancel()
        debounceTask = nil

        while let save = activeSave ?? startPendingSave() {
            try await save.value
        }
    }

    private func startPendingSave() -> Task<Void, Error>? {
        guard let save = pendingSave else { return nil }
        pendingSave = nil
        let task = Task {
            defer { activeSave = nil }
            do {
                try await save()
            } catch {
                if pendingSave == nil { pendingSave = save }
                throw error
            }
        }
        activeSave = task
        return task
    }
}

private enum ServiceSurveySaveError: LocalizedError {
    case missingCompany

    var errorDescription: String? {
        "The survey is missing a company to save to."
    }
}

private enum SurveyGuideStep: String, CaseIterable, Identifiable {
    case siteNotes
    case waterProfile
    case equipmentProfile
    case salesFindings
    case agreementEstimate
    case review

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .siteNotes:
            return "Site Notes"
        case .waterProfile:
            return "Water Profile"
        case .equipmentProfile:
            return "Equipment Profile"
        case .salesFindings:
            return "Sales Findings"
        case .agreementEstimate:
            return "Agreement Estimate"
        case .review:
            return "Finish & Recap"
        }
    }

    var shortTitle: String {
        switch self {
        case .siteNotes:
            return "Site"
        case .waterProfile:
            return "Water"
        case .equipmentProfile:
            return "Equipment"
        case .salesFindings:
            return "Findings"
        case .agreementEstimate:
            return "Agreement"
        case .review:
            return "Recap"
        }
    }

    var systemImage: String {
        switch self {
        case .siteNotes:
            return "mappin.and.ellipse"
        case .waterProfile:
            return "drop.fill"
        case .equipmentProfile:
            return "wrench.and.screwdriver.fill"
        case .salesFindings:
            return "exclamationmark.bubble.fill"
        case .agreementEstimate:
            return "signature"
        case .review:
            return "checklist.checked"
        }
    }

    var tint: Color {
        switch self {
        case .siteNotes:
            return .poolBlue
        case .waterProfile:
            return .teal
        case .equipmentProfile:
            return .orange
        case .salesFindings:
            return .poolRed
        case .agreementEstimate:
            return .poolBlue
        case .review:
            return .poolGreen
        }
    }

    var guidance: String {
        switch self {
        case .siteNotes:
            return "Capture access notes, gate code, location photos, and anything the office needs before creating the agreement."
        case .waterProfile:
            return "Document each pool, spa, or other body of water with structure, gallons, dimensions, notes, and photos."
        case .equipmentProfile:
            return "Build the equipment list for the selected body of water, including make, model, status, service needs, and photos."
        case .salesFindings:
            return "Flag repair needs, upgrades, safety concerns, or sales opportunities for the proposal and initial report."
        case .agreementEstimate:
            return "Capture the recurring service price recommendation before the agreement is drafted or sent."
        case .review:
            return "Review the survey, agreement estimate, photos, and report notes before finishing the visit."
        }
    }

    var checkpoints: [String] {
        switch self {
        case .siteNotes:
            return ["Access", "Notes", "Photos"]
        case .waterProfile:
            return ["Type", "Gallons", "Photos"]
        case .equipmentProfile:
            return ["Catalog", "Status", "Service"]
        case .salesFindings:
            return ["Repairs", "Upgrades", "Report"]
        case .agreementEstimate:
            return ["Price", "Rate", "Field"]
        case .review:
            return ["Summary", "Agreement", "Notes"]
        }
    }

    var position: Int {
        (Self.allCases.firstIndex(of: self) ?? 0) + 1
    }

    var stepLabel: String {
        "Step \(position)"
    }

    var next: SurveyGuideStep? {
        guard let index = Self.allCases.firstIndex(of: self) else { return nil }
        let nextIndex = index + 1
        guard Self.allCases.indices.contains(nextIndex) else { return nil }
        return Self.allCases[nextIndex]
    }

    var previous: SurveyGuideStep? {
        guard let index = Self.allCases.firstIndex(of: self) else { return nil }
        let previousIndex = index - 1
        guard Self.allCases.indices.contains(previousIndex) else { return nil }
        return Self.allCases[previousIndex]
    }
}

private enum ServiceAgreementSurveyRateType: String, CaseIterable, Identifiable {
    case perMonth
    case perVisit
    case oneTime

    var id: String {
        rawValue
    }

    var label: String {
        switch self {
        case .perMonth:
            return "Monthly Service"
        case .perVisit:
            return "Per Visit"
        case .oneTime:
            return "One-Time Startup"
        }
    }

    var shortLabel: String {
        switch self {
        case .perMonth:
            return "Monthly"
        case .perVisit:
            return "Per Visit"
        case .oneTime:
            return "One-Time"
        }
    }

    var systemImage: String {
        switch self {
        case .perMonth:
            return "calendar"
        case .perVisit:
            return "arrow.triangle.2.circlepath"
        case .oneTime:
            return "sparkles"
        }
    }
}

enum SurveyRecommendationArea: String, CaseIterable, Identifiable, Codable, Hashable {
    case equipment = "Equipment"
    case water = "Water"
    case safety = "Safety"
    case access = "Access"
    case servicePlan = "Service Plan"

    var id: String {
        rawValue
    }

    var systemImage: String {
        switch self {
        case .equipment:
            return "wrench.and.screwdriver"
        case .water:
            return "drop"
        case .safety:
            return "shield"
        case .access:
            return "key"
        case .servicePlan:
            return "doc.text"
        }
    }
}

enum SurveyRecommendationPriority: String, CaseIterable, Identifiable, Codable, Hashable {
    case urgent = "Urgent"
    case recommended = "Recommended"
    case maintenance = "Maintenance"
    case optional = "Optional"

    var id: String {
        rawValue
    }

    var systemImage: String {
        switch self {
        case .urgent:
            return "exclamationmark.triangle.fill"
        case .recommended:
            return "star.fill"
        case .maintenance:
            return "calendar.badge.clock"
        case .optional:
            return "lightbulb"
        }
    }

    var tint: Color {
        switch self {
        case .urgent:
            return Color.poolRed
        case .recommended:
            return Color.orange
        case .maintenance:
            return Color.poolBlue
        case .optional:
            return Color.secondary
        }
    }
}
