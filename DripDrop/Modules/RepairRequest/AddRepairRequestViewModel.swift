//
//  AddRepairRequestViewModel.swift
//  DripDrop
//
//  Created by Michael Espineli on 6/2/25.
//

import Foundation
import SwiftUI

@MainActor
final class AddRepairRequestViewModel:ObservableObject{
    let dataService:any ProductionDataServiceProtocol
    init(dataService:any ProductionDataServiceProtocol){
        self.dataService = dataService
    }

    private static var emptyEquipment: Equipment {
        Equipment(
            id: "",
            name: "",
            type: .filter,
            typeId: "",
            make: "",
            makeId: "",
            model: "",
            modelId: "",
            dateInstalled: Date(),
            status: .operational,
            needsService: false,
            notes: "",
            customerName: "",
            customerId: "",
            serviceLocationId: "",
            bodyOfWaterId: "",
            isActive: true
        )
    }
    
    @Published var selectedCustomer: Customer = Customer(
        id: "",
        firstName: "",
        lastName: "",
        email: "",
        billingAddress: Address(
            streetAddress: "",
            city: "",
            state: "",
            zip: "",
            latitude: 0,
            longitude: 0
        ),
        active: true,
        displayAsCompany: true,
        hireDate: Date(),
        billingNotes: "",
        linkedInviteId: UUID().uuidString
    )
    @Published var selectedLocation: ServiceLocation = ServiceLocation(
        id: "",
        nickName: "",
        address: Address(streetAddress: "", city: "", state: "", zip: "", latitude: 0, longitude: 0),
        gateCode: "",
        mainContact: Contact(id: "", name: "", phoneNumber: "", email: ""),
        bodiesOfWaterId: [],
        rateType: "",
        laborType: "",
        chemicalCost: "",
        laborCost: "",
        rate: "",
        customerId: "",
        customerName: "",
        isActive: true
    )
    @Published var selectedBodyOfWater: BodyOfWater = BodyOfWater(
        id: "",
        name: "",
        gallons: "",
        material: "",
        customerId: "",
        serviceLocationId: "",
        lastFilled:Date(),
        isActive: true
    )

    @Published var customerList: [Customer] = []
    @Published var serviceLocationList: [ServiceLocation] = []
    @Published var bodyOfWaterList: [BodyOfWater] = []
    @Published var equipmentList: [Equipment] = []
    @Published var selectedEquipment: Equipment = AddRepairRequestViewModel.emptyEquipment {
        didSet {
            if selectedEquipment.id != "" {
                selectedEquipmentStatus = .needsRepair
            } else {
                selectedEquipmentStatus = nil
            }
        }
    }
    @Published var selectedEquipmentStatus: EquipmentStatus? = nil

    //Form
    @Published private(set) var submissionStatus = "Submitting…"
    @Published private(set) var isWaitingForConfirmation = false
    private var draftCompanyId: String?
    private var repairRequestId = "com_rr_" + UUID().uuidString
    private var uploadedPhotos: [UUID: DripDropStoredImage] = [:]
    private var pendingWrite: Task<String?, Error>?
    @Published var selectedPhotos:[PhotoAsset] = []
    @Published var loadImages:Bool = true
    @Published var screenLoading:Bool = false
    @Published var selectedDripDropPhotos:[DripDropImage] = []
    @Published var savedDripDropPhotos:[DripDropStoredImage] = []
    @Published var description:String = ""
    @Published var issuePriority: JobIssuePriorityLevel = .defaultLevel
    @Published var customerNoteText: String = ""
    @Published var customerNoteAudience: CustomerNoteAudience = .field
    @Published var showCustomerSelector:Bool = false
    @Published var showLocationSelector:Bool = false
    @Published var showBodyOfWaterSelector:Bool = false
    @Published var showEquipmentSelector: Bool = false
    @Published var showEquipmentStatusSelector: Bool = false

    @Published var showAddPhoto:Bool = false
//    @Published var pickerType:photoPickerType? = nil
//    @Published var selectedNewPicker:photoPickerType? = nil
    @Published var selectedImage:UIImage? = nil
    @Published var showAlert:Bool = false
    @Published var alertMessage:String = ""
    
    @State var photoUrls:[String] = []
    
    func onLoad(companyId:String,customer: Customer?) async throws {
        let customerList = try await dataService.getCustomersActiveAndLastName(companyId: companyId, active: true, lastNameHigh: false)
        if let customer {
            if let firstCustomer = customerList.first(where: {$0.id == customer.id}) {
                self.selectedCustomer = firstCustomer
            }
        }
    }
    func onChangeCustomer(companyId:String,_ customer: Customer) async throws{
        if customer.id != "" {
            self.serviceLocationList = try await dataService.getAllCustomerServiceLocationsId(companyId: companyId,customerId: customer.id)
            if let firstLocation = self.serviceLocationList.first {
                self.selectedLocation = firstLocation
            }
        }
    }
    func onChangeLocation(companyId:String,_ location: ServiceLocation) async throws{
        if location.id != "" {
            self.bodyOfWaterList = try await dataService.getAllBodiesOfWaterByServiceLocation(companyId: companyId, serviceLocation: location)
            if let firstBodyOfWater = self.bodyOfWaterList.first {
                self.selectedBodyOfWater = firstBodyOfWater
            }
            self.equipmentList = try await dataService.getEquipmentByServiceLocationId(companyId: companyId, serviceLocationId: location.id)
            self.selectedEquipment = AddRepairRequestViewModel.emptyEquipment
            self.selectedEquipmentStatus = nil
        }
    }
    @discardableResult
    func uploadRepairRequestWithValidation(
        companyId: String,
        requesterId: String,
        requesterName: String
    ) async throws -> String? {
        guard !companyId.isEmpty, !requesterId.isEmpty else { throw RepairRequestError.invalidUser }
        if let pendingWrite {
            guard draftCompanyId == companyId else { throw RepairRequestError.invalidUser }
            return try await confirmSubmission(pendingWrite)
        }

        let customerId = selectedCustomer.id
        let requestDescription = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !customerId.isEmpty else { throw RepairRequestError.invalidCustomer }
        guard !requestDescription.isEmpty else { throw RepairRequestError.noDescription }

        if draftCompanyId != companyId {
            draftCompanyId = companyId
            repairRequestId = "com_rr_" + UUID().uuidString
            uploadedPhotos = [:]
        }

        let fullName = selectedCustomer.firstName + " " + selectedCustomer.lastName
        let equipmentId = selectedEquipment.id
        let equipmentStatus = selectedEquipmentStatus
        let note = customerNote(companyId: companyId, requesterId: requesterId, requesterName: requesterName, customerName: fullName)
        var request = RepairRequest(
            id: repairRequestId,
            customerId: customerId,
            customerName: fullName,
            requesterId: requesterId,
            requesterName: requesterName,
            date: Date(),
            status: .unresolved,
            description: requestDescription,
            jobIds: [],
            photoUrls: [],
            locationId: selectedLocation.id,
            bodyOfWaterId: selectedBodyOfWater.id,
            equipmentId: equipmentId
        )
        request.setIssuePriority(issuePriority)

        let photos = selectedDripDropPhotos
        let requestId = repairRequestId
        for (index, image) in photos.enumerated() {
            submissionStatus = "Uploading photo \(index + 1) of \(photos.count)…"
            var photo: DripDropStoredImage
            if let cached = uploadedPhotos[image.id] {
                photo = cached
            } else {
                do {
                    let uploaded = try await waitForRepairRequestStep(seconds: 45) { [dataService] in
                        try await dataService.uploadRepairRequestImage(companyId: companyId, requestId: requestId, image: image)
                    }
                    photo = DripDropStoredImage(id: image.id.uuidString, description: uploaded.name, imageURL: uploaded.path)
                    uploadedPhotos[image.id] = photo
                } catch is RepairRequestStepTimedOut {
                    throw RepairRequestSubmissionError.photo(index + 1, "The upload timed out. Check your connection and retry.")
                } catch is DripDropImageError {
                    throw RepairRequestSubmissionError.photo(index + 1, "Remove this photo and add it again.")
                } catch {
                    throw RepairRequestSubmissionError.photo(index + 1, error.userFacingMessage)
                }
            }
            if !image.name.isEmpty { photo.description = image.name }
            request.photoUrls.append(photo)
        }

        let requestToSave = request
        let write = Task { [dataService] () throws -> String? in
            try await dataService.uploadRepairRequest(companyId: companyId, repairRequest: requestToSave)
            var warnings: [String] = []
            if !equipmentId.isEmpty, let equipmentStatus {
                do {
                    try dataService.updateEquipmentStatus(companyId: companyId, equipmentId: equipmentId, status: equipmentStatus)
                } catch {
                    warnings.append("Equipment status: \(error.userFacingMessage)")
                }
            }
            if let note {
                do {
                    try await dataService.uploadCustomerNote(companyId: companyId, customerId: customerId, note: note)
                } catch {
                    warnings.append("Customer note: \(error.userFacingMessage)")
                }
            }
            return warnings.isEmpty ? nil : warnings.joined(separator: "\n")
        }
        pendingWrite = write
        return try await confirmSubmission(write)
    }

    private func confirmSubmission(_ write: Task<String?, Error>) async throws -> String? {
        submissionStatus = "Saving request…"
        do {
            let warning = try await waitForRepairRequestStep(seconds: 20) { try await write.value }
            pendingWrite = nil
            isWaitingForConfirmation = false
            repairRequestId = "com_rr_" + UUID().uuidString
            uploadedPhotos = [:]
            return warning
        } catch is RepairRequestStepTimedOut {
            isWaitingForConfirmation = true
            throw RepairRequestSubmissionError.confirmationPending
        } catch {
            pendingWrite = nil
            isWaitingForConfirmation = false
            throw error
        }
    }

    private func customerNote(
        companyId: String,
        requesterId: String,
        requesterName: String,
        customerName: String
    ) -> CustomerNote? {
        let trimmedNote = customerNoteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedNote.isEmpty else { return nil }

        let noteId = "comp_cus_note_\(UUID().uuidString)"
        let now = Date()

        return CustomerNote(
            storedId: noteId,
            companyId: companyId,
            customerId: selectedCustomer.id,
            customerName: customerName,
            bodyOfWaterId: selectedBodyOfWater.id.isEmpty ? nil : selectedBodyOfWater.id,
            bodyOfWaterName: selectedBodyOfWater.name.isEmpty ? nil : selectedBodyOfWater.name,
            serviceLocationId: selectedLocation.id.isEmpty ? nil : selectedLocation.id,
            userId: requesterId,
            userName: requesterName,
            authorId: requesterId,
            authorName: requesterName,
            note: trimmedNote,
            comment: trimmedNote,
            audience: customerNoteAudience,
            visibility: customerNoteAudience.rawValue,
            resolved: false,
            date: now,
            createdAt: now,
            updatedAt: now
        )
    }
}

private struct RepairRequestStepTimedOut: Error {}

private enum RepairRequestSubmissionError: LocalizedError {
    case photo(Int, String)
    case confirmationPending

    var errorDescription: String? {
        switch self {
        case let .photo(number, message):
            return "Couldn’t upload photo \(number). \(message)"
        case .confirmationPending:
            return "The request is waiting to sync. Once you’re back online, tap Check Status to confirm it was saved."
        }
    }
}

@MainActor
private func waitForRepairRequestStep<Value: Sendable>(
    seconds: UInt64,
    operation: @escaping @MainActor () async throws -> Value
) async throws -> Value {
    let (stream, continuation) = AsyncThrowingStream<Value, Error>.makeStream()
    let worker = Task {
        do {
            continuation.yield(try await operation())
            continuation.finish()
        } catch {
            continuation.finish(throwing: error)
        }
    }
    let deadline = Task {
        try await Task.sleep(for: .seconds(seconds))
        continuation.finish(throwing: RepairRequestStepTimedOut())
    }
    defer {
        worker.cancel()
        deadline.cancel()
    }
    for try await value in stream { return value }
    throw CancellationError()
}
