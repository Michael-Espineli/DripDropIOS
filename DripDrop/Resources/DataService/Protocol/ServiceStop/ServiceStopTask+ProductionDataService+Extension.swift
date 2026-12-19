//
//  ServiceStopTask+ProductionDataService+Extension.swift
//  DripDrop
//
//  Created by Michael Espineli on 12/4/24.
//

import Foundation
import Firebase
import FirebaseFirestore
import FirebaseFirestoreSwift
import SwiftUI
import CoreLocation
import MapKit



extension ProductionDataService {
    
    func serviceStopTaskCollection(companyId:String,serviceStopId:String) -> CollectionReference{
       db.collection("companies/\(companyId)/serviceStops/\(serviceStopId)/tasks")
   }
    func serviceStopTaskDocument(serviceStopId:String,companyId:String,taskId:String)-> DocumentReference{
        serviceStopTaskCollection(companyId: companyId, serviceStopId: serviceStopId).document(taskId)
   }
    //Create
    func uploadServiceStopTask(companyId:String,serviceStopId:String,task:ServiceStopTask) async throws {
        let data = try Firestore.Encoder().encode(task)
        try await serviceStopTaskDocument(serviceStopId: serviceStopId, companyId: companyId, taskId: task.id)
            .setData(data)
    }

    func createRouteStopTask(companyId: String, stop: ServiceStop, task: ServiceStopTask) async throws {
        let stopRef = serviceStopDocument(serviceStopId: stop.id, companyId: companyId)
        let taskRef = serviceStopTaskDocument(serviceStopId: stop.id, companyId: companyId, taskId: task.id)
        let data = try Firestore.Encoder().encode(task)

        _ = try await db.runTransaction { transaction, errorPointer -> Any? in
            do {
                let snapshot = try transaction.getDocument(stopRef)
                guard snapshot.exists else { throw RouteStopTaskError.stopUnavailable }

                let current = try snapshot.data(as: ServiceStop.self)
                guard current.techId == stop.techId,
                      current.customerId == stop.customerId,
                      current.serviceLocationId == stop.serviceLocationId,
                      current.jobId == stop.jobId,
                      current.recurringServiceStopId == stop.recurringServiceStopId,
                      Calendar.current.isDate(current.serviceDate, inSameDayAs: stop.serviceDate),
                      current.operationStatus == .notFinished else {
                    throw RouteStopTaskError.stopUnavailable
                }

                if try !transaction.getDocument(taskRef).exists {
                    transaction.setData(data, forDocument: taskRef)
                }
                return true
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }

    //Read
    func getServiceStopTasks(companyId:String,serviceStopId:String) async throws -> [ServiceStopTask] {
        try await serviceStopTaskCollection(companyId: companyId, serviceStopId: serviceStopId)
            .getDocuments(as:ServiceStopTask.self)
            .filter { $0.movedToServiceStopId == nil }
    }
    //Update
    func updateServiceStopTaskStatus(companyId:String,serviceStopId:String,taskId:String,status:JobTaskStatus) async throws {
        let ref = serviceStopTaskDocument(serviceStopId: serviceStopId, companyId: companyId, taskId: taskId)
        try await updateConfirmedTaskStatus(ref, status: status)
    }

    func updateConfirmedTaskStatus(_ ref: DocumentReference, status: JobTaskStatus) async throws {
        _ = try await db.runTransaction { transaction, errorPointer -> Any? in
            do {
                let current = try transaction.getDocument(ref).data() ?? [:]
                var update: [String: Any] = ["status": status.rawValue]
                if status == .finished {
                    if current["status"] as? String != status.rawValue || current["completedAt"] == nil || current["completedAt"] is NSNull {
                        update["completedAt"] = FieldValue.serverTimestamp()
                    }
                } else {
                    update["completedAt"] = FieldValue.delete()
                    update["finishedAt"] = FieldValue.delete()
                }
                transaction.updateData(update, forDocument: ref)
                return true
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }
    //Delete
    func deleteServiceStopTask(companyId:String,serviceStopId:String,taskId:String) async throws {
        try await serviceStopTaskDocument(
            serviceStopId: serviceStopId,
            companyId: companyId,
            taskId: taskId
        )
        .delete()
    }
}

private enum RouteStopTaskError: LocalizedError {
    case stopUnavailable

    var errorDescription: String? {
        "This stop is no longer available for new tasks. Choose another stop on your route."
    }
}
