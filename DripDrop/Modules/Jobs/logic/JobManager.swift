//
//  JobManager.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 12/8/23.
//


import Foundation
import Firebase
import FirebaseFirestore
import FirebaseFirestoreSwift

/*
 //JobComment Struct with these variables
- id: string
- userId: string
- userName: string
- date: Timestamp
- comment: string
- resolved: boolean
*/
struct JobComment: Identifiable, Codable, Hashable {
    var id: String
    var jobId: String?
    var companyId: String?
    var userId: String?
    var userName: String?
    var authorId: String?
    var authorName: String?
    var date: Date?
    var comment: String
    var resolved: Bool
}

enum JobEstimatePricingMode: String, Codable, CaseIterable {
    case fixed
    case updating

    var title: String {
        switch self {
        case .fixed: return "Fixed price"
        case .updating: return "Updating estimate"
        }
    }
}

struct JobEstimatePricing: Codable, Hashable {
    var mode: JobEstimatePricingMode
    var hourlyRateCents: Int?
    var capCents: Int?

    static func cents(from input: String) -> Int? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let scanner = Scanner(string: value)
        scanner.locale = Locale.current
        guard let dollars = scanner.scanDecimal(), scanner.isAtEnd,
              dollars > 0, dollars * 100 <= Decimal(999_999_999_999) else { return nil }
        let scaled = dollars * 100
        var cents = scaled
        var rounded = Decimal()
        NSDecimalRound(&rounded, &cents, 0, .plain)
        guard scaled == rounded else { return nil }
        return NSDecimalNumber(decimal: rounded).intValue
    }
}

struct Job: Identifiable, Codable, Hashable{
    //work Order info
    var id :String
    var internalId : String
    var type: String
    var dateCreated : Date
    var description: String
    
    //status
    var operationStatus : JobOperationStatus //Estimate Pending, Unscheduled, Scheduled, In Progress, Finished
    var billingStatus : JobBillingStatus // Draft, Estimate, Accepted, InProgress, Invoiced, Paid, Comped

    var issuePriorityLevel: Int? = nil
    var issuePriorityLabel: String? = nil
    var priorityLevel: Int? = nil
    var priorityLabel: String? = nil
    var solutionTier: Int? = nil
    var solutionTierLabel: String? = nil
    var sourceRepairRequestId: String? = nil
    var repairRequestSourcePath: String? = nil
    var repairRequestPhotos: [DripDropStoredImage]? = nil
    
    //refrences
    var customerId : String
    var customerName : String
    var serviceLocationId: String
    var serviceStopIds: [String]
    var laborContractIds: [String] //Labor Contract Sent out

    var adminId: String
    var adminName: String //Person In charge
    
    //Purchased Items
    var purchasedItemsIds:[String]?
    
    //Tasks
    var tasks:[ServiceStopTaskTemplate]? //MAYBE DEVELOPER MAKE REMOVE
    
    //calculations
    var rate : Int
    var laborCost : Int
    
    let otherCompany: Bool
    let receivedLaborContractId: String? //receivedLaborContractId from
    let receiverId: String? //Actually Optional
    var senderId : String?
    
    //Estiamte Info
    let dateEstimateAccepted: Date?
    let estimateAcceptedById: String?
    let estimateAcceptType: JobEstiamteAcceptanceType? //Client , Customer
    let estimateAcceptedNotes: String?
    
    //Invoice Info
    let invoiceDate:Date?
    let invoiceRef: String?
    let invoiceType: JobInvoiceType? //Manual , Auto
    let invoiceNotes: String?

    var laborLineItems: [JobLaborLineItem]? = nil
    var estimateLaborLineItems: [JobLaborLineItem]? = nil
    var activePlanId: String? = nil
    var activeSolutionId: String? = nil
    var sourceTemplateId: String? = nil
    var sourceTemplateName: String? = nil
    var referenceLabel: String? = nil
    var createdByUserId: String? = nil
    var createdByUserName: String? = nil
    var createdByCompanyUserId: String? = nil
    var createdAt: Date? = nil
    var createdAtMillis: Int? = nil
    var equipmentId: String? = nil
    var equipmentName: String? = nil
    var equipmentIds: [String]? = nil
    var companyEquipmentId: String? = nil
    var companyEquipmentIds: [String]? = nil
    var jobIntent: String? = nil
    var jobEstimatePricing: JobEstimatePricing? = nil
    var salesAgreementId: String? = nil
    var salesEstimateAgreementId: String? = nil
    var completedAt: Date? = nil

    var cost: Int {
        laborCost // + installationPartsCost + auxiliaryPartsCost
    }
    var profit: Int {
        rate - cost
    }
    static func == (lhs: Job, rhs: Job) -> Bool {
        return lhs.id == rhs.id &&
        lhs.type == rhs.type &&
        lhs.customerId == rhs.customerId &&
        lhs.serviceLocationId == rhs.serviceLocationId &&
        lhs.adminId == rhs.adminId
    }
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(type)
        hasher.combine(customerName)
        hasher.combine(customerId)
        hasher.combine(dateCreated)
        hasher.combine(adminName)
        
    }
}

extension Job {
    var isClosedForCustomerHistory: Bool {
        operationStatus == .finished && [.invoiced, .paid, .comped, .customerResolved].contains(billingStatus)
    }

    var activatesShoppingListMaterials: Bool {
        if dateEstimateAccepted != nil {
            return true
        }

        switch billingStatus {
        case .accepted, .inProgress, .invoiced, .paid, .comped:
            return true
        case .draft, .estimate, .expired, .rejected, .customerResolved, .canceled, .unspecified:
            break
        }

        switch operationStatus {
        case .scheduled, .inProgress, .finished, .waitingForParts:
            return true
        case .draft, .estimatePending, .unscheduled, .canceled, .unspecified:
            return false
        }
    }
}

// Web-created jobs can omit legacy required fields or store money/priority as strings.
// Decode them with the same empty/zero defaults as the web Job model.
extension Job {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        internalId = try container.decodeIfPresent(String.self, forKey: .internalId) ?? ""
        type = try container.decodeIfPresent(String.self, forKey: .type) ?? ""
        dateCreated = container.jobDate(.dateCreated) ?? Date(timeIntervalSince1970: 0)
        description = try container.decodeIfPresent(String.self, forKey: .description) ?? ""
        operationStatus = try container.decodeIfPresent(JobOperationStatus.self, forKey: .operationStatus) ?? .unspecified
        billingStatus = try container.decodeIfPresent(JobBillingStatus.self, forKey: .billingStatus) ?? .unspecified
        issuePriorityLevel = container.jobInteger(.issuePriorityLevel)
        issuePriorityLabel = try? container.decodeIfPresent(String.self, forKey: .issuePriorityLabel)
        priorityLevel = container.jobInteger(.priorityLevel)
        priorityLabel = try? container.decodeIfPresent(String.self, forKey: .priorityLabel)
        solutionTier = container.jobInteger(.solutionTier)
        solutionTierLabel = try? container.decodeIfPresent(String.self, forKey: .solutionTierLabel)
        let storedRequestID = try? container.decodeIfPresent(String.self, forKey: .sourceRepairRequestId)
        let alternateKeys = try decoder.container(keyedBy: JobLegacyKeys.self)
        sourceRepairRequestId = storedRequestID ?? (try? alternateKeys.decodeIfPresent(String.self, forKey: .repairRequestId))
        if sourceRepairRequestId?.isEmpty == true { sourceRepairRequestId = nil }
        repairRequestSourcePath = try? container.decodeIfPresent(String.self, forKey: .repairRequestSourcePath)
        repairRequestPhotos = try? container.decodeIfPresent([DripDropStoredImage].self, forKey: .repairRequestPhotos)
        customerId = try container.decodeIfPresent(String.self, forKey: .customerId) ?? ""
        customerName = try container.decodeIfPresent(String.self, forKey: .customerName) ?? ""
        serviceLocationId = try container.decodeIfPresent(String.self, forKey: .serviceLocationId) ?? ""
        serviceStopIds = try container.decodeIfPresent([String].self, forKey: .serviceStopIds) ?? []
        laborContractIds = try container.decodeIfPresent([String].self, forKey: .laborContractIds) ?? []
        adminId = try container.decodeIfPresent(String.self, forKey: .adminId) ?? ""
        adminName = try container.decodeIfPresent(String.self, forKey: .adminName) ?? ""
        purchasedItemsIds = try? container.decodeIfPresent([String].self, forKey: .purchasedItemsIds)
        tasks = try? container.decodeIfPresent([ServiceStopTaskTemplate].self, forKey: .tasks)
        rate = container.jobInteger(.rate) ?? 0
        laborCost = container.jobInteger(.laborCost) ?? 0
        otherCompany = try container.decodeIfPresent(Bool.self, forKey: .otherCompany) ?? false
        receivedLaborContractId = try? container.decodeIfPresent(String.self, forKey: .receivedLaborContractId)
        receiverId = try? container.decodeIfPresent(String.self, forKey: .receiverId)
        senderId = try? container.decodeIfPresent(String.self, forKey: .senderId)
        dateEstimateAccepted = container.jobDate(.dateEstimateAccepted)
        estimateAcceptedById = try? container.decodeIfPresent(String.self, forKey: .estimateAcceptedById)
        estimateAcceptType = try? container.decodeIfPresent(JobEstiamteAcceptanceType.self, forKey: .estimateAcceptType)
        estimateAcceptedNotes = try? container.decodeIfPresent(String.self, forKey: .estimateAcceptedNotes)
        invoiceDate = container.jobDate(.invoiceDate)
        invoiceRef = (try? container.decode(String.self, forKey: .invoiceRef)) ?? (try? container.decode([String: String].self, forKey: .invoiceRef))?["internalId"]
        invoiceType = try? container.decodeIfPresent(JobInvoiceType.self, forKey: .invoiceType)
        invoiceNotes = try? container.decodeIfPresent(String.self, forKey: .invoiceNotes)
        laborLineItems = try? container.decodeIfPresent([JobLaborLineItem].self, forKey: .laborLineItems)
        estimateLaborLineItems = try? container.decodeIfPresent([JobLaborLineItem].self, forKey: .estimateLaborLineItems)
        activePlanId = try? container.decodeIfPresent(String.self, forKey: .activePlanId)
        activeSolutionId = try? container.decodeIfPresent(String.self, forKey: .activeSolutionId)
        sourceTemplateId = try? container.decodeIfPresent(String.self, forKey: .sourceTemplateId)
        sourceTemplateName = try? container.decodeIfPresent(String.self, forKey: .sourceTemplateName)
        referenceLabel = try? container.decodeIfPresent(String.self, forKey: .referenceLabel)
        createdByUserId = try? container.decodeIfPresent(String.self, forKey: .createdByUserId)
        createdByUserName = try? container.decodeIfPresent(String.self, forKey: .createdByUserName)
        createdByCompanyUserId = try? container.decodeIfPresent(String.self, forKey: .createdByCompanyUserId)
        createdAt = container.jobDate(.createdAt)
        createdAtMillis = container.jobInteger(.createdAtMillis)
        equipmentId = try? container.decodeIfPresent(String.self, forKey: .equipmentId)
        equipmentName = try? container.decodeIfPresent(String.self, forKey: .equipmentName)
        equipmentIds = try? container.decodeIfPresent([String].self, forKey: .equipmentIds)
        companyEquipmentId = try? container.decodeIfPresent(String.self, forKey: .companyEquipmentId)
        companyEquipmentIds = try? container.decodeIfPresent([String].self, forKey: .companyEquipmentIds)
        jobIntent = try? container.decodeIfPresent(String.self, forKey: .jobIntent)
        jobEstimatePricing = try? container.decodeIfPresent(JobEstimatePricing.self, forKey: .jobEstimatePricing)
        salesAgreementId = try? container.decodeIfPresent(String.self, forKey: .salesAgreementId)
        salesEstimateAgreementId = try? container.decodeIfPresent(String.self, forKey: .salesEstimateAgreementId)
        completedAt = container.jobDate(.completedAt)
    }
}

private enum JobLegacyKeys: String, CodingKey {
    case repairRequestId
}

private extension KeyedDecodingContainer {
    func jobInteger(_ key: Key) -> Int? {
        if let value = try? decode(Int.self, forKey: key) { return value }
        if let value = try? decode(String.self, forKey: key) { return Int(value) }
        return nil
    }

    func jobDate(_ key: Key) -> Date? {
        if let value = try? decode(Date.self, forKey: key) { return value }
        if let value = try? decode(String.self, forKey: key) { return ISO8601DateFormatter().date(from: value) }
        return nil
    }
}

protocol JobManagerProtocol {
    
    func uploadWorkOrder(companyId:String,workOrder : Job) async throws
    func getAllWorkOrders(companyId: String) async throws -> [Job]
    func getAllWorkOrdersSortedByPrice(companyId:String,descending: Bool) async throws -> [Job]
    func getAllWorkOrdersByDate(companyId:String,date: Date) async throws -> [Job]
    
    func getAllUnscheduledWorkOrders(companyId: String) async throws -> [Job]
    func getAllWorkOrdersSortedByTime(companyId:String,descending: Bool,count:Int) async throws -> [Job]
    func getAllWorkOrdersByDayAndTech(companyId:String,date: Date,techId:String) async throws -> [Job]
    func getWorkOrdersBySomething(companyId:String,count:Int,lastDocument:DocumentSnapshot?) async throws -> (serviceStops:[Job],lastDocument:DocumentSnapshot?)
    func getAllPastJobsBasedOnCustomer(companyId: String,customer: Customer)async throws -> [Job]
    
    
    func getAllFutureJobsBasedOnCustomer(companyId: String,customer: Customer)async throws -> [Job]
    
    
    func getWorkOrderById(companyId: String,workOrderId:String) async throws -> Job
    func addPurchaseItemsToInstallationWorkOrder(workOrder:Job,companyId: String,ids:[String])async throws
    func addPurchaseItemsToWorkOrder(workOrder:Job,companyId: String,ids:[String])async throws
    
    func updateInstallationPartsListOfWorkOrder(companyId: String,workOrder:Job,installationPart:WODBItem) throws
    
    func updatePVCPartsListOfWorkOrder(companyId: String,workOrderId:String,pvcPart:WODBItem) throws
    
    func updateElectricalPartsListOfWorkOrder(companyId: String,workOrderId:String,electricalPart:WODBItem) throws
    
    func updateChemicalListOfWorkOrder(companyId: String,workOrderId:String,chemical:WODBItem) throws
    
    func updateMiscPartsListOfWorkOrder(companyId: String,workOrderId:String,miscPart:WODBItem) throws
    
    func updateServiceStopListOfWorkOrder(companyId: String,workOrder:Job,serviceStopId:String) throws
    
    func updateBillingStatusOfworkOrder(companyId: String,workOrder:Job,billingStatus:Bool) throws
    
    // DEVELOPER Fix later when I have more time
    
    func updateWorkOrder(originalJob:Job,newJob:Job) async throws
    
    
    
    func getHistoryByWorkOrder(workOrder: Job) async throws -> [History]
    func getBillableWorkOrdersByDate(companyId:String,startDate: Date,endDate:Date) async throws -> [Job]
    func deleteJob(companyId:String,jobId:String) async throws
    
    func updateJobAdmin(companyId:String,jobId:String,adminName:String,adminId:String) async throws
    func updateJobTemplate(companyId:String,jobId:String,templateId:String,templateName:String) async throws
    func updateJobOperationStatus(companyId:String,jobId:String,operationStatus:String) async throws
    func updateJobBillingStatus(companyId:String,jobId:String,billingStatus:String) async throws
    func updateJobRate(companyId:String,jobId:String,rate:String) async throws
    func updateJobLaborCost(companyId:String,jobId:String,laborCost:String) async throws
    func updateJobDescription(companyId:String,jobId:String,description:String) async throws
    
    
}
final class MockJobManager:JobManagerProtocol {
    func getAllPastJobsBasedOnCustomer(companyId: String, customer: Customer) async throws -> [Job] {
        return []
    }
    
    func getAllFutureJobsBasedOnCustomer(companyId: String, customer: Customer) async throws -> [Job] {
        return []
        
    }
    
    
    static let shared = MockJobManager()
    init(){}
    private let db = Firestore.firestore()
    
    
    private func workOrderCollection(companyId:String) -> CollectionReference{
        Firestore.firestore().collection("companies/\(companyId)/workOrders")
    }
    private func workOrderInstallationPartsCollection(companyId:String,workOrderId:String) -> CollectionReference{
        Firestore.firestore().collection("companies/\(companyId)/workOrders/\(workOrderId)/installationParts")
    }
    private func workOrderDocument(workOrderId:String,companyId:String)-> DocumentReference{
        workOrderCollection(companyId: companyId).document(workOrderId)
        
    }
    func uploadWorkOrder(companyId:String,workOrder : Job) async throws {
        try workOrderDocument(workOrderId: workOrder.id, companyId: companyId).setData(from:workOrder, merge: false)
    }
    
    func getAllWorkOrders(companyId: String) async throws -> [Job] {
        
        let snapshot = try await workOrderCollection(companyId: companyId).getDocuments()
        
        var workOrders: [Job] = []
        
        for document in snapshot.documents{
            let workOrder = try document.data(as: Job.self)
            workOrders.append(workOrder)
        }
        return workOrders
    }
    func getAllWorkOrdersSortedByPrice(companyId:String,descending: Bool) async throws -> [Job]{
        
        return try await workOrderCollection(companyId: companyId)
            .order(by: "rate", descending: descending)
            .getDocuments(as:Job.self)
        
    }
    func getAllWorkOrdersByDate(companyId:String,date: Date) async throws -> [Job]{
        
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let start = calendar.date(from: components)!
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        
        return try await workOrderCollection(companyId: companyId)
            .whereField("serviceDate", isGreaterThan: start)
            .whereField("serviceDate", isLessThan: end)
            .getDocuments(as:Job.self)
    }
    
    func getAllUnscheduledWorkOrders(companyId: String) async throws -> [Job]{
        let workOrders = try await getAllWorkOrders(companyId: companyId)
        var workOrderList:[Job] = []
        for WO in workOrders {
            if WO.serviceStopIds.count == 0 {
                workOrderList.append(WO)
            }
        }
        return workOrderList
        
    }
    func getAllWorkOrdersSortedByTime(companyId:String,descending: Bool,count:Int) async throws -> [Job]{
        
        return try await workOrderCollection(companyId: companyId)
            .order(by: "serviceDate", descending: descending)
            .limit(to:count)
            .getDocuments(as:Job.self)
        
    }
    func getAllWorkOrdersByDayAndTech(companyId:String,date: Date,techId:String) async throws -> [Job]{
        
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let start = calendar.date(from: components)!
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        
        return try await workOrderCollection(companyId: companyId)
            .whereField("serviceDate", isGreaterThan: start)
            .whereField("serviceDate", isLessThan: end)
            .whereField("techId", isEqualTo: techId)
            .getDocuments(as:Job.self)
    }
    func getWorkOrdersBySomething(companyId:String,count:Int,lastDocument:DocumentSnapshot?) async throws -> (serviceStops:[Job],lastDocument:DocumentSnapshot?) {
        
        if let lastDocument {
            return try await workOrderCollection(companyId: companyId)
            //                .order(by: ServiceStop.CodingKeys.rate.rawValue, descending: true)
                .limit(to: count)
                .start(afterDocument: lastDocument)
                .getDocumentsWithSnapshot(as: Job.self)
        }else {
            return try await workOrderCollection(companyId: companyId)
            //                .order(by: ServiceStop.CodingKeys.rate.rawValue, descending: true)
                .limit(to: count)
                .getDocumentsWithSnapshot(as: Job.self)
        }
    }
    func getWorkOrderById(companyId: String,workOrderId:String) async throws -> Job {
        
        return try await workOrderDocument(workOrderId: workOrderId, companyId: companyId).getDocument(as: Job.self)
        
    }
    func addPurchaseItemsToInstallationWorkOrder(workOrder:Job,companyId: String,ids:[String])async throws {
        //DEVELOPER REMOVE THIS FUNCTION
    }
    func addPurchaseItemsToWorkOrder(workOrder:Job,companyId: String,ids:[String])async throws {
        
        let wo = try await workOrderDocument(workOrderId: workOrder.id, companyId: companyId).getDocument(as: Job.self)
        //
        //        let itemRef = workOrderDocument(workOrderId: workOrder.id, companyId: user.companyId)
        //
        //        var auxiliaryParts = wo.pvcParts
        //        print(auxiliaryParts)
        //        for id in ids {
        //            if wo.auxiliaryParts.contains(id) {
        //
        //            } else {
        //                auxiliaryParts.append(id)
        //            }
        //        }
        //        print(auxiliaryParts)
        //
        //        itemRef.updateData([
        //            "auxiliaryParts":auxiliaryParts
        //        ]) { err in
        //            if let err = err {
        //                print("Error updating document: \(err)")
        //            } else {
        //                print("Document successfully updated")
        //            }
        //        }
    }
    func updateInstallationPartsListOfWorkOrder(companyId: String,workOrder:Job,installationPart:WODBItem) throws{
        workOrderCollection(companyId: companyId).document(workOrder.id).updateData([
            "installationParts": FieldValue.arrayUnion([
                [
                    "id": installationPart.id,
                    "name": installationPart.name,
                    "quantity": installationPart.quantity,
                    "cost": installationPart.cost,
                    "genericItemId": installationPart.genericItemId,
                    
                ] as [String : Any]])
            
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Document successfully updated")
            }
        }
    }
    func updatePVCPartsListOfWorkOrder(companyId: String,workOrderId:String,pvcPart:WODBItem) throws{
        //        let workOrder =  try await workOrderDocument(workOrderId: workOrderId, companyId: user.companyId).getDocument(as: WorkOrder.self)
        workOrderCollection(companyId: companyId).document(workOrderId).updateData([
            "pvcParts": [
                [
                    "id": pvcPart.id,
                    "name": pvcPart.name,
                    "quantity": pvcPart.quantity,
                    "cost": pvcPart.cost,
                    "genericItemId": pvcPart.genericItemId,
                    
                ] as [String : Any]]
            
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Document successfully updated")
            }
        }
    }
    func updateElectricalPartsListOfWorkOrder(companyId: String,workOrderId:String,electricalPart:WODBItem) throws{
        //        let workOrder =  try await workOrderDocument(workOrderId: workOrderId, companyId: user.companyId).getDocument(as: WorkOrder.self)
        
        workOrderCollection(companyId: companyId).document(workOrderId).updateData([
            "electricalParts": [
                [
                    
                    "id": electricalPart.id,
                    "name": electricalPart.name,
                    "quantity": electricalPart.quantity,
                    "cost": electricalPart.cost,
                    "genericItemId": electricalPart.genericItemId,
                    
                ] as [String : Any]]
            
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Document successfully updated")
            }
        }
        
    }
    func updateChemicalListOfWorkOrder(companyId: String,workOrderId:String,chemical:WODBItem) throws{
        //        let workOrder =  try await workOrderDocument(workOrderId: workOrderId, companyId: user.companyId).getDocument(as: WorkOrder.self)
        
        workOrderCollection(companyId: companyId).document(workOrderId).updateData([
            "chemicals": [
                [
                    "id": chemical.id,
                    "name": chemical.name,
                    "quantity": chemical.quantity,
                    "cost": chemical.cost,
                    "genericItemId": chemical.genericItemId,
                    
                ] as [String : Any]]
            
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Document successfully updated")
            }
        }
    }
    func updateMiscPartsListOfWorkOrder(companyId: String,workOrderId:String,miscPart:WODBItem) throws{
        //        let workOrder =  try await workOrderDocument(workOrderId: workOrderId, companyId: user.companyId).getDocument(as: WorkOrder.self)
        workOrderCollection(companyId: companyId).document(workOrderId).updateData([
            "miscParts": [
                [
                    
                    "id": miscPart.id,
                    "name": miscPart.name,
                    "quantity": miscPart.quantity,
                    "cost": miscPart.cost,
                    "genericItemId": miscPart.genericItemId,
                    
                ] as [String : Any]]
            
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Document successfully updated")
            }
        }
    }
    func updateServiceStopListOfWorkOrder(companyId: String,workOrder:Job,serviceStopId:String) throws{
        var serviceStops = workOrder.serviceStopIds
        serviceStops.append(serviceStopId)
        let ref = db.collection("workOrders").document(workOrder.id)
        
        ref.updateData([
            "serviceStopIds": serviceStops
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Document successfully updated")
            }
        }
        
    }
    func updateBillingStatusOfworkOrder(companyId: String,workOrder:Job,billingStatus:Bool) throws{
        
        
        
        //        let history:History =  History(id: UUID().uuidString, date: Date(), tech: user.firstName ?? "UNKNOWN", changes: [])
        //        var historyArray:[String] = []
        //        let pushHistoryArray:[String] = []
        //
        //
        //        let historyText = ""
        //        var dateAndTech = ""
        //        var valueChange = ""
        //check if there was a chnage in tech
        
        let ref = db.collection("companies/\(companyId)/serviceStops").document(workOrder.id)
        ref.updateData([
            "invoiced": billingStatus
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Updated Billing Status Successfully")
            }
        }
        
    }
    
    //Fix later when I have more time
    
    
    func updateWorkOrder(originalJob:Job,newJob:Job) async throws{
        /*
         let authDataResult = try AuthenticationManager.shared.getAuthenticatedUser()
         var user = try await UserManager.shared.getCurrentUser(userId: authDataResult.uid)
         
         var history:History =  History(id: UUID().uuidString, date: Date(), tech: user.firstName ?? "UNKNOWN", changes: [])
         var historyArray:[String] = []
         var pushHistoryArray:[String] = []
         
         
         var historyText = ""
         var dateAndTech = ""
         var valueChange = ""
         var counter = 0
         //check if there was a chnage in tech
         if originalServiceStop.tech != newServiceStop.tech {
         counter = counter + 1
         dateAndTech = " ** " + (originalWorkOrder.tech ?? "") + " on " + fullDate(date: Date()) + " changed ** "
         valueChange = " ** " + (originalWorkOrder.tech ?? "") + " --> " + (newServiceStop.tech ?? "") + " ** "
         historyArray.append(valueChange)
         
         let ref = db.collection("serviceStops").document(originalWorkOrder.id)
         ref.updateData([
         "tech": newServiceStop.tech
         ]) { err in
         if let err = err {
         print("Error updating document: \(err)")
         } else {
         print("Document successfully updated")
         }
         }
         }
         if originalWorkOrder.description != newServiceStop.description {
         
         counter = counter + 1
         print(counter)
         dateAndTech = " ** " + (originalServiceStop.tech ?? "") + " on " + fullDate(date: Date()) + " changed ** "
         valueChange = " ** " + (originalServiceStop.description ?? "") + " --> " + (newServiceStop.description ?? "") + " ** "
         print(valueChange)
         historyArray.append(valueChange)
         let ref = db.collection("serviceStops").document(originalServiceStop.id)
         ref.updateData([
         "description": newServiceStop.description
         ]) { err in
         if let err = err {
         print("Error updating document: \(err)")
         } else {
         print("Document successfully updated")
         }
         }
         }
         
         if originalServiceStop.title != newServiceStop.title {
         
         counter = counter + 1
         dateAndTech = " ** " + (originalServiceStop.tech ?? "") + " on " + fullDate(date: Date()) + " changed ** "
         valueChange = " ** " + (originalServiceStop.title ?? "") + " --> " + (newServiceStop.title ?? "") + " ** "
         print(valueChange)
         
         historyArray.append(valueChange)
         let ref = db.collection("serviceStops").document(originalServiceStop.id)
         ref.updateData([
         "title": newServiceStop.title
         ]) { err in
         if let err = err {
         print("Error updating document: \(err)")
         } else {
         print("Document successfully updated")
         }
         }
         }
         if originalServiceStop.finished != newServiceStop.finished {
         
         counter = counter + 1
         dateAndTech = " ** " + (originalServiceStop.tech ?? "") + " on " + fullDate(date: Date()) + " changed ** "
         valueChange = " ** " + (originalServiceStop.finished!.description.capitalized ) + " --> " + (newServiceStop.finished!.description.capitalized ) + " ** "
         print(valueChange)
         historyArray.append(valueChange)
         let ref = db.collection("serviceStops").document(originalServiceStop.id)
         ref.updateData([
         "finished": newServiceStop.finished
         ]) { err in
         if let err = err {
         print("Error updating document: \(err)")
         } else {
         print("Document successfully updated")
         }
         }
         }
         history.changes = historyArray
         if counter > 0 {
         pushHistoryArray.append(dateAndTech + historyText)
         if historyArray != pushHistoryArray{
         try db.collection("serviceStops/" + originalServiceStop.id + "/history").document(history.id).setData(from:history, merge: false)
         }
         } else {
         print("no change made")
         }
         */
    }
    
    
    func getHistoryByWorkOrder(workOrder: Job) async throws -> [History]{
        //        let user = try await UserManager.shared.loadCurrentUser()
        
        return try await db.collection("workOrders/" + workOrder.id + "/history")
            .getDocuments(as:History.self)
    }
    func getBillableWorkOrdersByDate(companyId:String,startDate: Date,endDate:Date) async throws -> [Job]{
        
        //        let calendar = Calendar.current
        //        let components = calendar.dateComponents([.year, .month, .day], from: startDate)
        //        let start = calendar.date(from: components)!
        //        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        
        return try await workOrderCollection(companyId: companyId)
            .whereField("finished", isEqualTo: true)
            .whereField("serviceDate", isGreaterThan: startDate)
            .whereField("serviceDate", isLessThan: endDate)
            .getDocuments(as:Job.self)
    }
    func deleteJob(companyId:String,jobId:String) async throws {
        
    }
    func updateJobAdmin(companyId:String,jobId:String,adminName:String,adminId:String) async throws{
        
    }
    func updateJobTemplate(companyId:String,jobId:String,templateId:String,templateName:String) async throws{
        
    }
    func updateJobOperationStatus(companyId:String,jobId:String,operationStatus:String) async throws{
        
    }
    func updateJobBillingStatus(companyId:String,jobId:String,billingStatus:String) async throws{
        
    }
    func updateJobRate(companyId:String,jobId:String,rate:String) async throws{
        
    }
    func updateJobLaborCost(companyId:String,jobId:String,laborCost:String) async throws{
        
    }
    func updateJobDescription(companyId:String,jobId:String,description:String) async throws{
        
    }
    
}
final class JobManager:JobManagerProtocol {
    
    static let shared = JobManager()
    init(){}
    private let db = Firestore.firestore()
    
    
    private func workOrderCollection(companyId:String) -> CollectionReference{
        Firestore.firestore().collection("companies/\(companyId)/workOrders")
    }
    private func workOrderInstallationPartsCollection(companyId:String,workOrderId:String) -> CollectionReference{
        Firestore.firestore().collection("companies/\(companyId)/workOrders/\(workOrderId)/installationParts")
    }
    private func workOrderDocument(workOrderId:String,companyId:String)-> DocumentReference{
        workOrderCollection(companyId: companyId).document(workOrderId)
        
    }
    func uploadWorkOrder(companyId:String,workOrder : Job) async throws {
        try workOrderDocument(workOrderId: workOrder.id, companyId: companyId).setData(from:workOrder, merge: false)
    }
    func addServiceIdToJob(companyId:String,jobId:String,serviceStopId:String) async throws{
        let ref = workOrderDocument(workOrderId: jobId, companyId: companyId)
        try await  ref.updateData(
            ["serviceStopIds":FieldValue.arrayUnion([serviceStopId])
            ])
    }
    
    func getAllWorkOrders(companyId: String) async throws -> [Job] {
        
        let snapshot = try await workOrderCollection(companyId: companyId).getDocuments()
        
        var workOrders: [Job] = []
        
        for document in snapshot.documents{
            let workOrder = try document.data(as: Job.self)
            workOrders.append(workOrder)
        }
        return workOrders
    }
    func getAllWorkOrdersSortedByPrice(companyId:String,descending: Bool) async throws -> [Job]{
        
        return try await workOrderCollection(companyId: companyId)
            .order(by: "rate", descending: descending)
            .getDocuments(as:Job.self)
        
    }
    func getAllWorkOrdersByDate(companyId:String,date: Date) async throws -> [Job]{
        
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let start = calendar.date(from: components)!
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        
        return try await workOrderCollection(companyId: companyId)
            .whereField("serviceDate", isGreaterThan: start)
            .whereField("serviceDate", isLessThan: end)
            .getDocuments(as:Job.self)
    }
    
    func getAllUnscheduledWorkOrders(companyId: String) async throws -> [Job]{
        let workOrders = try await getAllWorkOrders(companyId: companyId)
        var workOrderList:[Job] = []
        for WO in workOrders {
            if WO.serviceStopIds.count == 0 {
                workOrderList.append(WO)
            }
        }
        return workOrderList
        
    }
    func getAllWorkOrdersSortedByTime(companyId:String,descending: Bool,count:Int) async throws -> [Job]{
        
        return try await workOrderCollection(companyId: companyId)
            .order(by: "serviceDate", descending: descending)
            .limit(to:count)
            .getDocuments(as:Job.self)
        
    }
    func getAllWorkOrdersByDayAndTech(companyId:String,date: Date,techId:String) async throws -> [Job]{
        
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let start = calendar.date(from: components)!
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        
        return try await workOrderCollection(companyId: companyId)
            .whereField("serviceDate", isGreaterThan: start)
            .whereField("serviceDate", isLessThan: end)
            .whereField("techId", isEqualTo: techId)
            .getDocuments(as:Job.self)
    }
    func getWorkOrdersBySomething(companyId:String,count:Int,lastDocument:DocumentSnapshot?) async throws -> (serviceStops:[Job],lastDocument:DocumentSnapshot?) {
        
        if let lastDocument {
            return try await workOrderCollection(companyId: companyId)
            //                .order(by: ServiceStop.CodingKeys.rate.rawValue, descending: true)
                .limit(to: count)
                .start(afterDocument: lastDocument)
                .getDocumentsWithSnapshot(as: Job.self)
        }else {
            return try await workOrderCollection(companyId: companyId)
            //                .order(by: ServiceStop.CodingKeys.rate.rawValue, descending: true)
                .limit(to: count)
                .getDocumentsWithSnapshot(as: Job.self)
        }
    }
    func getWorkOrderById(companyId: String,workOrderId:String) async throws -> Job {
        
        return try await workOrderDocument(workOrderId: workOrderId, companyId: companyId).getDocument(as: Job.self)
        
    }
    func getAllPastJobsBasedOnCustomer(companyId: String, customer: Customer) async throws -> [Job] {
        return []
    }
    
    func getAllFutureJobsBasedOnCustomer(companyId: String, customer: Customer) async throws -> [Job] {
        return []
        
    }
    func addPurchaseItemsToInstallationWorkOrder(workOrder:Job,companyId: String,ids:[String])async throws {
        //Something To Delete
    }
    func addPurchaseItemsToWorkOrder(workOrder:Job,companyId: String,ids:[String])async throws {
        
        let wo = try await workOrderDocument(workOrderId: workOrder.id, companyId: companyId).getDocument(as: Job.self)
        //
        //        let itemRef = workOrderDocument(workOrderId: workOrder.id, companyId: user.companyId)
        //
        //        var auxiliaryParts = wo.pvcParts
        //        print(auxiliaryParts)
        //        for id in ids {
        //            if wo.auxiliaryParts.contains(id) {
        //
        //            } else {
        //                auxiliaryParts.append(id)
        //            }
        //        }
        //        print(auxiliaryParts)
        //
        //        itemRef.updateData([
        //            "auxiliaryParts":auxiliaryParts
        //        ]) { err in
        //            if let err = err {
        //                print("Error updating document: \(err)")
        //            } else {
        //                print("Document successfully updated")
        //            }
        //        }
    }
    func updateInstallationPartsListOfWorkOrder(companyId: String,workOrder:Job,installationPart:WODBItem) throws{
        workOrderCollection(companyId: companyId).document(workOrder.id).updateData([
            "installationParts": FieldValue.arrayUnion([[
                
                "id": installationPart.id,
                "name": installationPart.name,
                "quantity": installationPart.quantity,
                "cost": installationPart.cost,
                "genericItemId": installationPart.genericItemId,
                
            ] as [String : Any]])
            
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Document successfully updated")
            }
        }
    }
    func updatePVCPartsListOfWorkOrder(companyId: String,workOrderId:String,pvcPart:WODBItem) throws{
        //        let workOrder =  try await workOrderDocument(workOrderId: workOrderId, companyId: user.companyId).getDocument(as: WorkOrder.self)
        workOrderCollection(companyId: companyId).document(workOrderId).updateData([
            "pvcParts": [
                [
                    
                    "id": pvcPart.id,
                    "name": pvcPart.name,
                    "quantity": pvcPart.quantity,
                    "cost": pvcPart.cost,
                    "genericItemId": pvcPart.genericItemId,
                    
                ] as [String : Any]]
            
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Document successfully updated")
            }
        }
    }
    func updateElectricalPartsListOfWorkOrder(companyId: String,workOrderId:String,electricalPart:WODBItem) throws{
        //        let workOrder =  try await workOrderDocument(workOrderId: workOrderId, companyId: user.companyId).getDocument(as: WorkOrder.self)
        
        workOrderCollection(companyId: companyId).document(workOrderId).updateData([
            "electricalParts": [
                [
                    
                    "id": electricalPart.id,
                    "name": electricalPart.name,
                    "quantity": electricalPart.quantity,
                    "cost": electricalPart.cost,
                    "genericItemId": electricalPart.genericItemId,
                    
                ] as [String : Any]]
            
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Document successfully updated")
            }
        }
        
    }
    func updateChemicalListOfWorkOrder(companyId: String,workOrderId:String,chemical:WODBItem) throws{
        //        let workOrder =  try await workOrderDocument(workOrderId: workOrderId, companyId: user.companyId).getDocument(as: WorkOrder.self)
        
        workOrderCollection(companyId: companyId).document(workOrderId).updateData([
            "chemicals": [
                [
                    "id": chemical.id,
                    "name": chemical.name,
                    "quantity": chemical.quantity,
                    "cost": chemical.cost,
                    "genericItemId": chemical.genericItemId,
                    
                ] as [String : Any]]
            
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Document successfully updated")
            }
        }
    }
    func updateMiscPartsListOfWorkOrder(companyId: String,workOrderId:String,miscPart:WODBItem) throws{
        //        let workOrder =  try await workOrderDocument(workOrderId: workOrderId, companyId: user.companyId).getDocument(as: WorkOrder.self)
        workOrderCollection(companyId: companyId).document(workOrderId).updateData([
            "miscParts": [
                [
                    
                    "id": miscPart.id,
                    "name": miscPart.name,
                    "quantity": miscPart.quantity,
                    "cost": miscPart.cost,
                    "genericItemId": miscPart.genericItemId,
                    
                ] as [String : Any]]
            
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Document successfully updated")
            }
        }
    }
    func updateServiceStopListOfWorkOrder(companyId: String,workOrder:Job,serviceStopId:String) throws{
        var serviceStops = workOrder.serviceStopIds
        serviceStops.append(serviceStopId)
        let ref = db.collection("workOrders").document(workOrder.id)
        
        ref.updateData([
            "serviceStopIds": serviceStops
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Document successfully updated")
            }
        }
        
    }
    func updateBillingStatusOfworkOrder(companyId: String,workOrder:Job,billingStatus:Bool) throws{
        
        
        
        //        let history:History =  History(id: UUID().uuidString, date: Date(), tech: user.firstName ?? "UNKNOWN", changes: [])
        //        var historyArray:[String] = []
        //        let pushHistoryArray:[String] = []
        //
        //
        //        let historyText = ""
        //        var dateAndTech = ""
        //        var valueChange = ""
        //check if there was a chnage in tech
        
        let ref = db.collection("companies/\(companyId)/serviceStops").document(workOrder.id)
        ref.updateData([
            "invoiced": billingStatus
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Updated Billing Status Successfully")
            }
        }
        
    }
    //Fix later when I have more time
    
    
    func updateWorkOrder(originalJob:Job,newJob:Job) async throws{
        /*
         let authDataResult = try AuthenticationManager.shared.getAuthenticatedUser()
         var user = try await UserManager.shared.getCurrentUser(userId: authDataResult.uid)
         
         var history:History =  History(id: UUID().uuidString, date: Date(), tech: user.firstName ?? "UNKNOWN", changes: [])
         var historyArray:[String] = []
         var pushHistoryArray:[String] = []
         
         
         var historyText = ""
         var dateAndTech = ""
         var valueChange = ""
         var counter = 0
         //check if there was a chnage in tech
         if originalServiceStop.tech != newServiceStop.tech {
         counter = counter + 1
         dateAndTech = " ** " + (originalWorkOrder.tech ?? "") + " on " + fullDate(date: Date()) + " changed ** "
         valueChange = " ** " + (originalWorkOrder.tech ?? "") + " --> " + (newServiceStop.tech ?? "") + " ** "
         historyArray.append(valueChange)
         
         let ref = db.collection("serviceStops").document(originalWorkOrder.id)
         ref.updateData([
         "tech": newServiceStop.tech
         ]) { err in
         if let err = err {
         print("Error updating document: \(err)")
         } else {
         print("Document successfully updated")
         }
         }
         }
         if originalWorkOrder.description != newServiceStop.description {
         
         counter = counter + 1
         print(counter)
         dateAndTech = " ** " + (originalServiceStop.tech ?? "") + " on " + fullDate(date: Date()) + " changed ** "
         valueChange = " ** " + (originalServiceStop.description ?? "") + " --> " + (newServiceStop.description ?? "") + " ** "
         print(valueChange)
         historyArray.append(valueChange)
         let ref = db.collection("serviceStops").document(originalServiceStop.id)
         ref.updateData([
         "description": newServiceStop.description
         ]) { err in
         if let err = err {
         print("Error updating document: \(err)")
         } else {
         print("Document successfully updated")
         }
         }
         }
         
         if originalServiceStop.title != newServiceStop.title {
         
         counter = counter + 1
         dateAndTech = " ** " + (originalServiceStop.tech ?? "") + " on " + fullDate(date: Date()) + " changed ** "
         valueChange = " ** " + (originalServiceStop.title ?? "") + " --> " + (newServiceStop.title ?? "") + " ** "
         print(valueChange)
         
         historyArray.append(valueChange)
         let ref = db.collection("serviceStops").document(originalServiceStop.id)
         ref.updateData([
         "title": newServiceStop.title
         ]) { err in
         if let err = err {
         print("Error updating document: \(err)")
         } else {
         print("Document successfully updated")
         }
         }
         }
         if originalServiceStop.finished != newServiceStop.finished {
         
         counter = counter + 1
         dateAndTech = " ** " + (originalServiceStop.tech ?? "") + " on " + fullDate(date: Date()) + " changed ** "
         valueChange = " ** " + (originalServiceStop.finished!.description.capitalized ) + " --> " + (newServiceStop.finished!.description.capitalized ) + " ** "
         print(valueChange)
         historyArray.append(valueChange)
         let ref = db.collection("serviceStops").document(originalServiceStop.id)
         ref.updateData([
         "finished": newServiceStop.finished
         ]) { err in
         if let err = err {
         print("Error updating document: \(err)")
         } else {
         print("Document successfully updated")
         }
         }
         }
         history.changes = historyArray
         if counter > 0 {
         pushHistoryArray.append(dateAndTech + historyText)
         if historyArray != pushHistoryArray{
         try db.collection("serviceStops/" + originalServiceStop.id + "/history").document(history.id).setData(from:history, merge: false)
         }
         } else {
         print("no change made")
         }
         */
    }
    
    
    func getHistoryByWorkOrder(workOrder: Job) async throws -> [History]{
        //        let user = try await UserManager.shared.loadCurrentUser()
        
        return try await db.collection("workOrders/" + workOrder.id + "/history")
            .getDocuments(as:History.self)
    }
    func getBillableWorkOrdersByDate(companyId:String,startDate: Date,endDate:Date) async throws -> [Job]{
        
        //        let calendar = Calendar.current
        //        let components = calendar.dateComponents([.year, .month, .day], from: startDate)
        //        let start = calendar.date(from: components)!
        //        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        
        return try await workOrderCollection(companyId: companyId)
            .whereField("finished", isEqualTo: true)
            .whereField("serviceDate", isGreaterThan: startDate)
            .whereField("serviceDate", isLessThan: endDate)
            .getDocuments(as:Job.self)
    }
    //UPDATE
    func updateJobAdmin(companyId:String,jobId:String,adminName:String,adminId:String) async throws{
        let ref = workOrderDocument(workOrderId: jobId, companyId: companyId)
        ref.updateData([
            "adminId": adminId,
            "adminName": adminName,
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Updated Store Items")
            }
        }
    }
    func updateJobTemplate(companyId:String,jobId:String,templateId:String,templateName:String) async throws{
        let ref = workOrderDocument(workOrderId: jobId, companyId: companyId)
        ref.updateData([
            "jobTemplateId": templateId,
            "type": templateName,
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Updated Store Items")
            }
        }
    }
    func updateJobOperationStatus(companyId:String,jobId:String,operationStatus:String) async throws{
        let ref = workOrderDocument(workOrderId: jobId, companyId: companyId)
        ref.updateData([
            "operationStatus": operationStatus,
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Updated Store Items")
            }
        }
    }
    func updateJobBillingStatus(companyId:String,jobId:String,billingStatus:String) async throws{
        let ref = workOrderDocument(workOrderId: jobId, companyId: companyId)
        ref.updateData([
            "billingStatus": billingStatus,
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Updated Store Items")
            }
        }
    }
    func updateJobRate(companyId:String,jobId:String,rate:String) async throws{
        let ref = workOrderDocument(workOrderId: jobId, companyId: companyId)
        ref.updateData([
            "rate": Double(rate),//DEVELOPER MOVE THIS HIGHER UP THE CHAIN, SO WE CAN VALIDATE BETTER
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Updated Store Items")
            }
        }
    }
    func updateJobLaborCost(companyId:String,jobId:String,laborCost:String) async throws{
        let ref = workOrderDocument(workOrderId: jobId, companyId: companyId)
        ref.updateData([
            "laborCost": Double(laborCost),//DEVELOPER MOVE THIS HIGHER UP THE CHAIN, SO WE CAN VALIDATE BETTER
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Updated Store Items")
            }
        }
    }
    func updateJobDescription(companyId:String,jobId:String,description:String) async throws{
        let ref = workOrderDocument(workOrderId: jobId, companyId: companyId)
        ref.updateData([
            "description": description,//DEVELOPER MOVE THIS HIGHER UP THE CHAIN, SO WE CAN VALIDATE BETTER
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Updated Store Items")
            }
        }
    }
    //DELETE
    func deleteJob(companyId:String,jobId:String) async throws {
        try await workOrderDocument(workOrderId: jobId, companyId: companyId).delete()
    }
}
