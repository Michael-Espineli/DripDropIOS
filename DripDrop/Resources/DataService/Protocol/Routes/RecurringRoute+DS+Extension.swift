//
//  RecurringRoute+DS+Extension.swift
//  DripDrop
//
//  Created by Michael Espineli on 12/11/24.
//

import Foundation
import Firebase
import FirebaseFirestore
import FirebaseFirestoreSwift
import SwiftUI
import CoreLocation
import MapKit
import FirebaseStorage
struct RecurringRoute:Identifiable, Codable,Hashable{
    var id :String 
    var tech: String
    var techId: String
    var day:DaysOfWeek
    var order:[recurringRouteOrder]
    var description: String
    var rssIds: [String]? = nil
    private var legacyOrder: [recurringRouteOrder]? = nil

    private enum CodingKeys: String, CodingKey {
        case id, tech, techId, day, order, description, rssIds
        case legacyOrder = "recurringRouteOrder"
    }

    init(id: String, tech: String, techId: String, day: DaysOfWeek, order: [recurringRouteOrder], description: String,
         writeMembershipAliases: Bool = false) {
        self.id = id
        self.tech = tech
        self.techId = techId
        self.day = day
        self.order = order
        self.description = description
        if writeMembershipAliases {
            legacyOrder = order
            rssIds = order.map(\.recurringServiceStopId)
        }
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decodeIfPresent(String.self, forKey: .id) ?? ""
        tech = try fields.decodeIfPresent(String.self, forKey: .tech) ?? ""
        techId = try fields.decodeIfPresent(String.self, forKey: .techId) ?? ""
        day = try fields.decode(DaysOfWeek.self, forKey: .day)
        description = try fields.decodeIfPresent(String.self, forKey: .description) ?? ""
        let savedOrder = try fields.decodeIfPresent([recurringRouteOrder].self, forKey: .order) ?? []
        legacyOrder = try? fields.decode([recurringRouteOrder].self, forKey: .legacyOrder)
        order = savedOrder.isEmpty ? legacyOrder ?? [] : savedOrder
        rssIds = try fields.decodeIfPresent([String].self, forKey: .rssIds)
    }

    var membershipOrder: [recurringRouteOrder] {
        var seen = Set<String>()
        let ordered = order.sorted { $0.order < $1.order }.filter {
            !$0.recurringServiceStopId.isBlank && seen.insert($0.recurringServiceStopId).inserted
        }
        let extraIds = (rssIds ?? []).filter { !$0.isBlank && seen.insert($0).inserted }
        return ordered + extraIds.enumerated().map { offset, id in
            recurringRouteOrder(id: id, order: (ordered.last?.order ?? 0) + offset + 1,
                                recurringServiceStopId: id, customerId: "", customerName: "", locationId: "")
        }
    }
}
extension ProductionDataService {
    func recurringRouteCollection(companyId:String) -> CollectionReference{
        db.collection("companies/\(companyId)/recurringRoutes")
    }
    func reccuringRouteDoc(companyId:String,recurringRouteId:String)-> DocumentReference{
        recurringRouteCollection(companyId: companyId).document(recurringRouteId)
    }
        //CREATE
    //READ
    func getSingleRoute(companyId:String,recurringRouteId:String) async throws -> RecurringRoute {
        print("* getSingleRoute in ProductionDataService+GetExtension *")
        
        let document = try await reccuringRouteDoc(companyId: companyId, recurringRouteId: recurringRouteId).getDocument()
        var route = try document.data(as: RecurringRoute.self)
        route.id = document.documentID
        return route
    }

    func updatePlannedRouteDescription(companyId: String, routeId: String, description: String) async throws {
        try await reccuringRouteDoc(companyId: companyId, recurringRouteId: routeId).updateData([
            "description": description,
            "updatedAt": FieldValue.serverTimestamp(),
        ])
    }
    func getSingleRouteFromTechIdAndDay(companyId:String,techId:String,day:DaysOfWeek) async throws -> RecurringRoute?{
        let recurringRoutes = try await recurringRouteCollection(companyId: companyId)
            .whereField("techId", isEqualTo: techId)
            .whereField("day", isEqualTo: day.rawValue)
            .getDocuments(as: RecurringRoute.self)

        return recurringRoutes.first
    }
    func getRecurringRouteByDayCount(companyId: String, day: DaysOfWeek) async throws ->Int {
        return try await  recurringRouteCollection(companyId: companyId)
            .whereField("day", isEqualTo: day.rawValue)
            .count.getAggregation(source: .server).count as! Int
    }
    
    func getAllActiveRoutes(companyId:String,param:String) async throws -> [RecurringRoute] {
        return try await  recurringRouteCollection(companyId: companyId)
            .getDocuments(as: RecurringRoute.self)
    }
    
    func getAllActiveRoutesBasedOnDate(companyId:String,day:DaysOfWeek,techId:String) async throws -> [RecurringRoute] {
        //MEMORY LEAK
        return try await  recurringRouteCollection(companyId: companyId)
            .whereField("day", isEqualTo: day.rawValue)
            .whereField("techId", isEqualTo: techId)
            .getDocuments(as: RecurringRoute.self)
    }
    func getRecurringRouteByDayAndTech(companyId:String,day: DaysOfWeek,techId:String) async throws ->[RecurringRoute] {
        return try await  recurringRouteCollection(companyId: companyId)
            .whereField("techId", isEqualTo: techId)
            .whereField("day", isEqualTo: day.rawValue)
            .getDocuments(as: RecurringRoute.self)
    }
    func getRecurringRouteByDay(companyId: String, day: DaysOfWeek) async throws ->[RecurringRoute] {
        return try await  recurringRouteCollection(companyId: companyId)
            .whereField("day", isEqualTo: day.rawValue)
            .getDocuments(as: RecurringRoute.self)
    }
    //UPDATE
    func endRecurringRoute(companyId:String,recurringRouteId:String,endDate:Date) async throws {
        //DEVELOPER ADD LOGIC
        print("      [ProductionDataService][endRecurringRoute]End Recurring Route Logic")
        try await reccuringRouteDoc(companyId: companyId, recurringRouteId: recurringRouteId).delete()
        
        //Delete Recurring Route
    }
    //DELETE
    func deleteRecurringRoute(companyId:String,recurringRouteId : String) async throws{
        try await reccuringRouteDoc(companyId: companyId, recurringRouteId: recurringRouteId)
            .delete()
        
    }
}
