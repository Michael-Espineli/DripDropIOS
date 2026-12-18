//
//  EquipmentViewModel.swift
//  BuisnessSide
//
//  Created by Michael Espineli on 12/1/23.
//

import Foundation
import SwiftUI
import MapKit

@MainActor
final class EquipmentViewModel:ObservableObject{
    private var dataService: any ProductionDataServiceProtocol
    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
    }
    //----------------------------------------------------
    //                    VARIABLES
    //----------------------------------------------------
    
    //SINGLES
    @Published var searchTerm:String = ""

    @Published private(set) var showSearch: Bool = false
    @Published private(set) var showAddNewEquipment: Bool = false

    @Published private(set) var equipment: Equipment? = nil
    @Published private(set) var part: EquipmentPart? = nil
    private var equipmentBoardRequestID = UUID()
    @Published private(set) var equipmentBoardCompanyID: String?
    @Published private(set) var isLoadingEquipmentBoard = false
    @Published private(set) var equipmentBoardError: String?
    @Published private var inactiveCustomerIDs: Set<String> = []

    //ARRAYS
    @Published private(set) var listOfEquipment:[Equipment] = []
    @Published private(set) var displayEquipment:[Equipment] = []
    @Published private(set) var partList:[EquipmentPart] = []
    @Published private(set) var equipmentCategories:[String] = ["Pump","Filter","Vacuum","Salt Cell","Heater","Light"]

    //----------------------------------------------------
    //------------------  CRUD  --------------------------
    //----------------------------------------------------
    
    //----------------------------------------------------
    //                    CREATE
    //----------------------------------------------------
    func fixEquipment(companyId:String) async throws {
        let equipmentList = try await EquipmentManager.shared.getAllEquipment(companyId: companyId)
        var count = 0
        for equipment in equipmentList {
            print("\(count) / \(equipmentList.count)")
            do {
                let customer = try await dataService.getCustomerById(companyId: companyId, customerId: equipment.customerId)
                let equipment = Equipment(
                    id: equipment.id,
                    name: equipment.name,
                    type: equipment.type,
                    typeId: "",
                    make: equipment.make,
                    makeId: "",
                    model: equipment.model,
                    modelId: "",
                    dateInstalled: equipment.dateInstalled,
                    status: equipment.status,
                    needsService: equipment.needsService,
                    lastServiceDate: equipment.lastServiceDate,
                    serviceFrequency: equipment.serviceFrequency,
                    serviceFrequencyEvery: equipment.serviceFrequencyEvery,
                    nextServiceDate: equipment.nextServiceDate,
                    notes: equipment.notes,
                    customerName: customer.firstName + " " + customer.lastName,
                    customerId: equipment.customerId,
                    serviceLocationId: equipment.serviceLocationId,
                    bodyOfWaterId: equipment.bodyOfWaterId, 
                    isActive: equipment.isActive
                )
                try await EquipmentManager.shared.updateEquipmentCustomer(companyId: companyId,equipment:equipment)
            } catch {
                try await EquipmentManager.shared.deleteEquipment(companyId: companyId, equipmentId: equipment.id)
                print("Failed to Upload \(equipment.customerId)")
                print(error)
            }
            count += 1

        }
    }
    func uploadEquipment(companyId: String,customer:Customer,serviceLocation:ServiceLocation,bodyOfWater:BodyOfWater,equipment:Equipment) async throws {
        try await EquipmentManager.shared.uploadEquipment(companyId: companyId, equipment: equipment)
    }
    func addPartsToAllEquipment(companyId:String) async throws {
        let list = try await EquipmentManager.shared.getAllEquipment(companyId: companyId)
        var count = 0
        for part in list {
            count = count + 1
            print("\(String(count)) / \(String(list.count))")
            try await EquipmentManager.shared.addPartsToEquipment(companyId: companyId, equipment: part)
        }
    }
    func addEquipmentAndPartsToAllBodiesOfWater(companyId:String) async throws {
        let list = try await BodyOfWaterManager.shared.getAllBodiesOfWater(companyId: companyId)
        var count = 0
        for part in list {
            let customer = try await dataService.getCustomerById(
                companyId: companyId,
                customerId: part.customerId
            )
            let fullName = customer.firstName + " " + customer.lastName
            count = count + 1
            print("\(String(count)) / \(String(list.count))")
            try await EquipmentManager.shared.addNewEquipmentWithParts(
                companyId: companyId,
                equipment: Equipment(
                    id: UUID().uuidString,
                    name: "Pump 1",
                    type: .pump,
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
                    customerName: fullName,
                    customerId: part.customerId,
                    serviceLocationId: part.serviceLocationId,
                    bodyOfWaterId: part.id,
                    isActive: true
                )
            )
            try await EquipmentManager.shared.addNewEquipmentWithParts(
                companyId: companyId,
                equipment: Equipment(
                    id: UUID().uuidString,
                    name: "Filter 1",
                    type: .filter,
                    typeId: "",
                    make: "",
                    makeId: "",
                    model: "",
                    modelId: "",
                    dateInstalled: nil,
                    createdAt: Date(),
                    status: .operational,
                    needsService: true,
                    lastServiceDate: Date(),
                    serviceFrequency: 6,
                    serviceFrequencyEvery: .monthly,
                    nextServiceDate: getNextServiceDate(
                        lastServiceDate: Date(),
                        frequency: 6,
                        every: .monthly
                    ),
                    notes: "",
                    customerName: fullName,
                    customerId: part.customerId,
                    serviceLocationId: part.serviceLocationId,
                    bodyOfWaterId: part.id, 
                    isActive: true
                )
            )
        }
    }
    func uploadEquipmentWithValidation(
        companyId: String,
        category: EquipmentCategory,
        make: String,
        model: String,
        dateInstalled: Date,
        status: EquipmentStatus,
        notes: String,
        customerName: String,
        customerId: String,
        serviceLocationId: String,
        bodyOfWaterId:String,
        name:String,
        needsService:Bool,
        lastServiceDate: Date?,
        serviceFrequency: Int?,
        serviceFrequencyEvery: EquipmentFrequency?
    ) async throws {
        let id = UUID().uuidString
        let equipment = Equipment(
            id: id,
            name: name,
            type: category,
            typeId: "",
            make: make,
            makeId: "",
            model: model,
            modelId: "",
            dateInstalled: dateInstalled,
            createdAt: Date(),
            status: status,
            needsService: needsService,
            lastServiceDate: lastServiceDate,
            serviceFrequency: serviceFrequency,
            serviceFrequencyEvery: serviceFrequencyEvery,
            nextServiceDate: getNextServiceDate(
                lastServiceDate: lastServiceDate,
                frequency: serviceFrequency,
                every: serviceFrequencyEvery
            ),
            notes: notes,
            customerName: customerName,
            customerId: customerId,
            serviceLocationId: serviceLocationId,
            bodyOfWaterId: bodyOfWaterId, 
            isActive: true
        )
        try await EquipmentManager.shared.addNewEquipmentWithParts(
            companyId: companyId,
            equipment: equipment
        )
    }
    func uploadPart(companyId:String,equipmentId:String,part:EquipmentPart) async throws{
        try await EquipmentManager.shared.uploadEquipmentPart(companyId: companyId, equipmentId: equipmentId, part: part)
    }
    //----------------------------------------------------
    //                    READ
    //----------------------------------------------------
    func loadEquipmentBoard(companyId: String?) async {
        let requestID = UUID()
        equipmentBoardRequestID = requestID
        if equipmentBoardCompanyID != companyId {
            equipmentBoardCompanyID = companyId
            listOfEquipment = []
            displayEquipment = []
            inactiveCustomerIDs = []
        }
        equipmentBoardError = nil
        isLoadingEquipmentBoard = companyId != nil
        guard let companyId else { return }
        defer {
            if equipmentBoardRequestID == requestID {
                isLoadingEquipmentBoard = false
            }
        }

        async let equipment = dataService.getAllEquipment(companyId: companyId)
        async let customers = try? dataService.getAllCustomers(companyId: companyId)

        do {
            let (records, customerRecords) = try await (equipment, customers)
            guard equipmentBoardRequestID == requestID, !Task.isCancelled else { return }
            listOfEquipment = records
            if let customerRecords {
                inactiveCustomerIDs = Set(customerRecords.lazy.filter { !$0.active && !$0.id.isEmpty }.map(\.id))
            } else {
                equipmentBoardError = "Couldn’t verify customer activity. Refresh to try again."
            }
            filterEquipmentList()
        } catch {
            guard equipmentBoardRequestID == requestID, !Task.isCancelled else { return }
            equipmentBoardError = "Couldn’t load equipment. Refresh to try again."
        }
    }

    func isActiveOnEquipmentBoard(_ equipment: Equipment) -> Bool {
        equipment.hasStoredActiveStatus && equipment.isActive && !inactiveCustomerIDs.contains(equipment.customerId)
    }

    func getAllEquipment(companyId: String) async throws {
        
        self.listOfEquipment = try await EquipmentManager.shared.getAllEquipment(companyId: companyId)
        filterEquipmentList()
    }
    func getEquipmentSnapShot(companyId: String) async throws {
        
        self.listOfEquipment = try await EquipmentManager.shared.getEquipmentSnapShot(companyId: companyId)
    }
    func getAllEquipmentFromBodyOfWater(companyId: String,bodyOfWater:BodyOfWater) async throws {
        
        self.listOfEquipment = try await EquipmentManager.shared.getEquipmentByBodyOfWater(companyId: companyId, bodyOfWater: bodyOfWater)
    }
    func getAllEquipmentFromServiceLocationId(companyId: String, serviceLocationId: String) async throws {
        
        self.listOfEquipment = try await dataService.getEquipmentByServiceLocationId(companyId: companyId, serviceLocationId: serviceLocationId)
    }
    func getSinglePieceOfEquipment(companyId: String,customer:Customer,serviceLocation:ServiceLocation,bodyOfWater:BodyOfWater,equipmentId:String) async throws {
        self.equipment = try await EquipmentManager.shared.getSinglePieceOfEquipment(companyId: companyId, equipmentId: equipmentId)
    }
    func getSinglePieceOfEquipmentWithId(companyId: String,equipmentId:String) async throws {
        self.equipment = try await EquipmentManager.shared.getSinglePieceOfEquipment(companyId: companyId, equipmentId: equipmentId)
    }
    func getAllPartsByEquipment(companyId:String,equipmentId:String) async throws {
        self.partList = try await EquipmentManager.shared.getPartsUnderEquipment(companyId: companyId, equipmentId: equipmentId)
    }
    //----------------------------------------------------
    //                    UPDATE
    //----------------------------------------------------
    func updateEquipmentWithValidation(
        companyId: String,
        category: EquipmentCategory,
        equipmentId:String,
        make: String,
        model: String,
        dateInstalled: Date,
        status: EquipmentStatus,
        notes: String,
        customerName: String,

        customerId: String,
        serviceLocationId: String,
        bodyOfWaterId:String,
        name:String,
        needsService:Bool,
        lastServiceDate: Date?,
        serviceFrequency: Int?,
        serviceFrequencyEvery: EquipmentFrequency?
    ) async throws {

        if needsService {
            guard let validatedLastServiceDate = lastServiceDate else {
                throw FireBasePublish.unableToPublish
            }
            guard let validatedServiceFrequency = serviceFrequency else {
                throw FireBasePublish.unableToPublish
            }
            guard let validatedServiceFrequencyEvery = serviceFrequencyEvery else {
                throw FireBasePublish.unableToPublish
            }
        }
        let equipment = Equipment(
            id: equipmentId,
            name: name,
            type: category,
            typeId: "",
            make: make,
            makeId: "",
            model: model,
            modelId: "",
            dateInstalled: dateInstalled,
            status: status,
            needsService: needsService,
            lastServiceDate: lastServiceDate,
            serviceFrequency: serviceFrequency,
            serviceFrequencyEvery: serviceFrequencyEvery,
            nextServiceDate: getNextServiceDate(
                lastServiceDate: lastServiceDate,
                frequency: serviceFrequency,
                every: serviceFrequencyEvery
            ),
            notes: notes,
            customerName: customerName,
            customerId: customerId,
            serviceLocationId: serviceLocationId,
            bodyOfWaterId: bodyOfWaterId, 
            isActive: true
        )
        try await EquipmentManager.shared.updateEquipment(
            companyId: companyId,
            equipmentId: equipmentId,
            equipment: equipment
        )
    }
    func updatePart(companyId:String,equipmentId:String,part:EquipmentPart) async throws {
        try await EquipmentManager.shared.updatePart(companyId: companyId, equipmentId: equipmentId, part: part)
    }
    
    //----------------------------------------------------
    //                    DELETE
    //----------------------------------------------------
    
    //----------------------------------------------------
    //                    FUNCTIONS
    //----------------------------------------------------
    func removeListenerForEquipment(){
        print("Removing Equipment Listener")

        dataService.removeEquipmentListener()
    }
    func addListenerForAllEquipment(companyId:String,amount:Int){
        print("Adding Equipment Listener")
         dataService.addListenerForAllEquipment(companyId: companyId, amount: amount) { [weak self] equipment in
             self?.listOfEquipment = equipment
        }
    }
    func changeSearch(){
        self.showSearch.toggle()
    }
    func filterEquipmentList() {
        //very facncy Search Bar
        print("Filtering Customers: \(searchTerm)")
        if searchTerm != "" {
            var filteredListOfEquipment:[Equipment] = []
            for customer in listOfEquipment {
                if customer.customerName.lowercased().contains(searchTerm.lowercased()) || customer.name.lowercased().contains(searchTerm.lowercased()) || customer.make.lowercased().contains(searchTerm.lowercased()) || customer.model.lowercased().contains(searchTerm.lowercased()) {
                    filteredListOfEquipment.append(customer)
                }
            }
            self.displayEquipment = filteredListOfEquipment
            
            print("Equipment Count: \(filteredListOfEquipment.count)")
        } else {
            
            self.displayEquipment = listOfEquipment
        }
    }
}
