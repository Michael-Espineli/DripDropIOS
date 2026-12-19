//
//  ShoppingListViewModel.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 1/18/24.
//

import Foundation
import SwiftUI
import FirebaseFirestore
import MapKit

@MainActor
final class ShoppingListViewModel:ObservableObject{
    
    //Variables
    let dataService:any ProductionDataServiceProtocol
    init(dataService:any ProductionDataServiceProtocol){
        self.dataService = dataService
    }
    @Published private(set) var isLoading = false
    @Published private(set) var loadFailed = false
    private var loadId: UUID?

    @Published private(set) var routePrepItems: [ShoppingListItem] = []
    @Published private(set) var myItems: [ShoppingListItem] = []
    @Published private(set) var jobItems: [ShoppingListItem] = []
    @Published private(set) var customerItems: [ShoppingListItem] = []
    
    //Singles
    @Published private(set) var shoppingListItem: ShoppingListItem? = nil
    @Published private(set) var shoppingListItemCount: Int? = nil

    //Arrays
    @Published private(set) var allShoppingItems:[ShoppingListItem] = []
    @Published private(set) var personalShoppingItems:[ShoppingListItem] = []
    @Published private(set) var customerShoppingItems:[ShoppingListItem] = []
    @Published private(set) var jobShoppingItems:[Job:[ShoppingListItem]] = [:]
    
    @Published private(set) var companyUsers:[CompanyUser] = []
    
    @Published private(set) var purchasedButNotInstalledItems: [ShoppingListItem] = []
    
    //Create
    func addNewShoppingListItemWithValidation(
    companyId: String,
    datePurchased: Date?,
    category: ShoppingListCategory,
    subCategory: ShoppingListSubCategory,
    purchaserId: String,
    itemId: String?,
    quantiy: String?,
    description: String,
    jobId: String?,
    customerId: String?,
    customerName: String?,
    userId: String?,
    userName: String?,
    serviceLocationId: String?,
    serviceLocationName: String?,
    purchaserName: String?,
    name: String,
    shoppingListActive: Bool = true
) async throws {

    let id = "comp_shop_" + UUID().uuidString
    let status: ShoppingListStatus = .needToPurchase
    let cleanItemId = itemId ?? ""
    let productId = subCategory == .product ? cleanItemId : ""
    let vendorItemId = subCategory == .dataBase ? cleanItemId : ""

    let prepKeys = buildPrepKeys(
        category: category,
        jobId: jobId,
        customerId: customerId,
        userId: userId,
        serviceLocationId: serviceLocationId
    )

    let shoppingListItem = ShoppingListItem(
        id: id,
        category: category,
        subCategory: subCategory,
        status: status,
        purchaserId: purchaserId,
        purchaserName: purchaserName ?? "",
        genericItemId: productId,
        productId: productId.isEmpty ? nil : productId,
        productName: productId.isEmpty ? nil : name,
        name: name,
        description: description,
        datePurchased: datePurchased,
        quantity: quantiy,

        jobId: jobId,

        customerId: customerId ?? "",
        customerName: customerName ?? "",

        userId: userId,
        userName: userName,

        serviceStopId: nil,
        serviceStopInternalId: nil,
        serviceLocationId: serviceLocationId,
        serviceLocationName: serviceLocationName,
        scheduledDate: nil,

        prepKeys: prepKeys,
        needsAction: shoppingListActive && status.needsShoppingAction,
        shoppingListActive: shoppingListActive,
        actionDate: shoppingListActive ? Date() : nil,
        assignedTechIds: userId == nil ? [] : [userId!],

        dbItemId: vendorItemId.isEmpty ? nil : vendorItemId,
        dbItemName: vendorItemId.isEmpty ? nil : name,
        itemId: cleanItemId.isEmpty ? nil : cleanItemId,
        itemType: subCategory.rawValue,
        purchasedItem: nil,
        invoiced: false,

        plannedUnitCostCents: nil,
        plannedUnitPriceCents: nil,
        plannedTotalCostCents: nil,
        plannedTotalPriceCents: nil
    )

    try await dataService.addNewShoppingListItem(
        companyId: companyId,
        shoppingListItem: shoppingListItem
    )
}
    //Read
    static func shoppingPrepSnapshot(
        dataService: any ProductionDataServiceProtocol,
        companyId: String,
        userId: String,
        timeScope: ShoppingCenterTimeScope,
        referenceDate: Date
    ) async throws -> ShoppingPrepSnapshot {
        let dates = timeScope.routeDates(referenceDate: referenceDate)
        async let scopedVisits = dataService.getShoppingPrepVisits(
            companyId: companyId, userId: userId, dates: dates
        )
        async let assignedJobs = dataService.getShoppingAssignedJobIds(companyId: companyId, userId: userId)
        async let userItems = dataService.getShoppingListItemsForUserScope(
            companyId: companyId, userId: userId, limit: 150
        )
        async let legacyUserItems = dataService.getAllShoppingListItemsByUser(companyId: companyId, userId: userId)

        let visits = try await scopedVisits
        let assignedJobIds = try await assignedJobs
        try Task.checkCancellation()
        let prepKeys = Set(ShoppingRoutePrepContext(visits: visits).prepKeys)
            .union(assignedJobIds.map(ShoppingPrepKeyBuilder.job))
            .union([ShoppingPrepKeyBuilder.user(userId)])
        let prepItems = try await dataService.getShoppingListItemsForRoutePrep(
            companyId: companyId, prepKeys: prepKeys.sorted()
        )
        let candidates = try await (prepItems + userItems + legacyUserItems).dedupedById()
        return ShoppingPrepSnapshot(
            visits: visits, candidates: candidates, userId: userId, assignedJobIds: assignedJobIds
        )
    }

    func loadRoutePrepShoppingItems(
        companyId: String?,
        userId: String?,
        timeScope: ShoppingCenterTimeScope,
        referenceDate: Date
    ) async {
        let requestId = UUID()
        loadId = requestId
        loadFailed = false
        defer {
            if loadId == requestId { isLoading = false }
        }

        guard let companyId, let userId else {
            updatePrepItems([], userId: "")
            return
        }

        isLoading = true
        do {
            let snapshot = try await Self.shoppingPrepSnapshot(
                dataService: dataService,
                companyId: companyId,
                userId: userId,
                timeScope: timeScope,
                referenceDate: referenceDate
            )
            guard !Task.isCancelled, loadId == requestId else { return }
            updatePrepItems(snapshot.items(for: timeScope, referenceDate: referenceDate), userId: userId)
        } catch {
            guard !Task.isCancelled, loadId == requestId else { return }
            updatePrepItems([], userId: userId)
            loadFailed = true
            print("[ShoppingListViewModel] Failed to load shopping prep", error)
        }
    }

    private func updatePrepItems(_ items: [ShoppingListItem], userId: String) {
        routePrepItems = items
        myItems = items.filter { $0.isAssociatedWithShoppingUser(userId) }
        jobItems = items.filter { $0.category == .job }
        customerItems = items.filter { $0.category == .customer }
        purchasedButNotInstalledItems = purchasedItemsSortedByRecency(from: items)
    }

    func getSpecificShoppingListItem(companyId: String, shoppingListItemId: String) async throws {
        self.shoppingListItem = try await dataService.getSpecificShoppingListItem(companyId: companyId, shoppingListItemId: shoppingListItemId)
    }
    func getAllShoppingListItemsByCompany(companyId:String) async throws {
        self.allShoppingItems = try await dataService.getAllShoppingListItemsByCompany(companyId: companyId)

    }
    func getAllShoppingListItemsByCompanyForJobs(companyId:String) async throws {
        print("")
        print("ShoppingListViewModel getAllShoppingListItemsByCompanyForJobs")
        let jobList = try await dataService.getAllWorkOrdersFinished(companyId: companyId, finished: false)
        print("Got \(jobList.count) Jobs")
        var jobShoppingListDict : [Job:[ShoppingListItem]] = [:]
        for job in jobList {
            let shoppingListItems = try await dataService.getAllShoppingListItemsByUserForJob(companyId: companyId, jobId: job.id, category: "Job")
            if !shoppingListItems.isEmpty {
                jobShoppingListDict[job] = shoppingListItems
            }
            print("For \(job.id) Got \(shoppingListItems.count) Items")
            self.jobShoppingItems = jobShoppingListDict
        }
        self.jobShoppingItems = jobShoppingListDict
    }
    func getAllShoppingListItemsByUser(companyId:String,userId:String) async throws {
        self.allShoppingItems = try await dataService.getAllShoppingListItemsByUser(companyId: companyId, userId: userId)

    }
    func getAllShoppingListItemsByUserCount(companyId:String,userId:String) async throws {
        self.shoppingListItemCount = try await dataService.getAllShoppingListItemsByUserCount(companyId: companyId, userId: userId)

    }
    func getAllShoppingListItemsByUserForPersonal(companyId:String,userId:String) async throws {
        self.personalShoppingItems = try await dataService.getAllShoppingListItemsByUserForCategory(companyId: companyId, userId: userId, category: "Personal")
    }
    func getAllShoppingListItemsByUserForCustomers(companyId:String,userId:String) async throws {
        self.customerShoppingItems = try await dataService.getAllShoppingListItemsByUserForCategory(companyId: companyId, userId: userId, category: "Customer")
    }
    func getAllShoppingListItemsByUserForJobs(companyId:String,userId:String) async throws {
        //Get All Jobs Under This Tech?
        let jobList = try await dataService.getAllJobsByUser(companyId: companyId, userId: userId)
        var jobShoppingListDict : [Job:[ShoppingListItem]] = [:]
        for job in jobList {
            let shoppingListItems = try await dataService.getAllShoppingListItemsByUserForJob(companyId: companyId, jobId: job.id, category: "Job")
            if !shoppingListItems.isEmpty {
                jobShoppingListDict[job] = shoppingListItems
            }
        }
        self.jobShoppingItems = jobShoppingListDict
    }
    func getCompanyUsers(companyId:String) async throws {
        self.companyUsers = try await dataService.getAllCompanyUsersByStatus(companyId: companyId, status: CompanyUserStatus.active.rawValue)
    }
    //Update
    func updateShoppingListItem(companyId:String) async throws {
        
    }
    func updateShoppingListDescription(companyId:String,shoppingListItemId:String,newDescription:String) async throws {
        try await dataService.updateShoppingListDescription(companyId: companyId, shoppingListItemId: shoppingListItemId, newDescription: newDescription)
    }
    //Delete
    func deleteShoppingListItem(companyId:String,shoppingListItemId:String) async throws {
        try await dataService.deleteShoppingListItem(companyId: companyId, shoppingListItemId: shoppingListItemId)
    }
    private func purchasedItemsSortedByRecency(from items: [ShoppingListItem]) -> [ShoppingListItem] {
        items
            .filter { item in
                item.status == .purchased
            }
            .sorted { lhs, rhs in
                purchaseRecencyDate(lhs) > purchaseRecencyDate(rhs)
            }
    }

    private func purchaseRecencyDate(_ item: ShoppingListItem) -> Date {
        item.datePurchased ?? item.actionDate ?? .distantPast
    }

    private func buildPrepKeys(
        category: ShoppingListCategory,
        jobId: String?,
        customerId: String?,
        userId: String?,
        serviceLocationId: String?
    ) -> [String] {
        var keys: [String] = []

        switch category {
        case .personal:
            if let userId, !userId.isEmpty {
                keys.append(ShoppingPrepKeyBuilder.user(userId))
            }

        case .customer:
            if let customerId, !customerId.isEmpty {
                keys.append(ShoppingPrepKeyBuilder.customer(customerId))
            }

            if let serviceLocationId, !serviceLocationId.isEmpty {
                keys.append(ShoppingPrepKeyBuilder.serviceLocation(serviceLocationId))
            }

        case .job:
            if let jobId, !jobId.isEmpty {
                keys.append(ShoppingPrepKeyBuilder.job(jobId))
            }

            if let customerId, !customerId.isEmpty {
                keys.append(ShoppingPrepKeyBuilder.customer(customerId))
            }

            if let serviceLocationId, !serviceLocationId.isEmpty {
                keys.append(ShoppingPrepKeyBuilder.serviceLocation(serviceLocationId))
            }
        }

        return Array(Set(keys))
    }
    func updateShoppingListStatus(
        companyId: String,
        shoppingListItemId: String,
        status: ShoppingListStatus
    ) async throws {
        try await dataService.updateShoppingListStatus(
            companyId: companyId,
            shoppingListItemId: shoppingListItemId,
            status: status,
            needsAction: status.needsShoppingAction
        )
    }
}
