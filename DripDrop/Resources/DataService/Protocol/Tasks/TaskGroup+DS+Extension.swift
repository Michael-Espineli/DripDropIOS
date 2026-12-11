//
//  TaskGroup+DS+Extension.swift
//  DripDrop
//
//  Created by Michael Espineli on 12/8/24.
//
import Foundation
import Firebase
import FirebaseFirestore
import FirebaseFirestoreSwift
import SwiftUI
import CoreLocation
import MapKit

struct JobTaskGroup: Identifiable, Codable, Equatable, Hashable {
    var id: String

    var name: String
    var description: String

    var defaultServiceStopTypeId: String?
    var defaultServiceStopTypeName: String?

    var numberOfTasks: Int
    var estimatedMinutes: Int
    var estimatedLaborCents: Int

    var isActive: Bool
    var createdAt: Date
    var createdByUserId: String

    static func == (lhs: JobTaskGroup, rhs: JobTaskGroup) -> Bool {
        lhs.id == rhs.id
    }
}
// Defaults preserve historical groupName-only and web-created records.
// Keep this initializer in an extension to retain the memberwise initializer used by forms.
extension JobTaskGroup {
    private enum StorageKeys: String, CodingKey {
        case id, name, groupName, description, defaultServiceStopTypeId, defaultServiceStopTypeName
        case numberOfTasks, estimatedMinutes, estimatedLaborCents, isActive, createdAt, createdByUserId
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: StorageKeys.self)
        id = try values.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try values.decodeIfPresent(String.self, forKey: .name)
            ?? values.decodeIfPresent(String.self, forKey: .groupName) ?? "Task Group"
        description = try values.decodeIfPresent(String.self, forKey: .description) ?? ""
        defaultServiceStopTypeId = try values.decodeIfPresent(String.self, forKey: .defaultServiceStopTypeId)
        defaultServiceStopTypeName = try values.decodeIfPresent(String.self, forKey: .defaultServiceStopTypeName)
        numberOfTasks = try values.decodeIfPresent(Int.self, forKey: .numberOfTasks) ?? 0
        estimatedMinutes = try values.decodeIfPresent(Int.self, forKey: .estimatedMinutes) ?? 0
        estimatedLaborCents = try values.decodeIfPresent(Int.self, forKey: .estimatedLaborCents) ?? 0
        isActive = try values.decodeIfPresent(Bool.self, forKey: .isActive) ?? true
        createdAt = try values.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date(timeIntervalSince1970: 0)
        createdByUserId = try values.decodeIfPresent(String.self, forKey: .createdByUserId) ?? ""
    }
}
extension ProductionDataService {
    func TaskGroupSettingsDocument(companyId:String) -> DocumentReference{
        db.collection("companies/\(companyId)/settings").document("taskGroup")
   }
     func TaskGroupCollection(companyId:String) -> CollectionReference{
         db.collection("companies/\(companyId)/settings/taskGroup/taskGroup")
    }
      func TaskGroupDocument(companyId:String,taskGroupId:String)-> DocumentReference{
          TaskGroupCollection(companyId: companyId).document(taskGroupId)
     }
    //CREATE
    func uploadNewTaskGroup(companyId: String, taskGroup: JobTaskGroup, tasks: [JobTaskGroupItem]) async throws {
        guard tasks.count < 500 else {
            throw NSError(domain: "TaskGroup", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "A task group can have up to 499 tasks."
            ])
        }
        let group = TaskGroupDocument(companyId: companyId, taskGroupId: taskGroup.id)
        let batch = db.batch()
        let encoder = Firestore.Encoder()
        batch.setData(try encoder.encode(taskGroup), forDocument: group)
        for task in tasks {
            batch.setData(try encoder.encode(task), forDocument: group.collection("taskItems").document(task.id))
        }
        try await batch.commit()
    }
    //READ
    func getAllTaskGroupById(companyId:String,taskGroupId:String) async throws -> JobTaskGroup {
        let document = try await TaskGroupDocument(companyId: companyId, taskGroupId: taskGroupId).getDocument()
        var group = try document.data(as: JobTaskGroup.self)
        group.id = document.documentID
        return group
    }
    func getAllTaskGroups(companyId:String) async throws ->[JobTaskGroup] {
        print("trying to getAllTaskGroups")
        let snapshot = try await TaskGroupCollection(companyId: companyId).getDocuments()
        return try snapshot.documents.map { document in
            var group = try document.data(as: JobTaskGroup.self)
            group.id = document.documentID
            return group
        }
    }
    func saveTaskGroupEdits(companyId: String, group: JobTaskGroup, name: String, description: String,
                            originalTasks: [JobTaskGroupItem], tasks: [JobTaskGroupItem]) async throws -> JobTaskGroup {
        let document = TaskGroupDocument(companyId: companyId, taskGroupId: group.id)
        let collection = document.collection("taskItems")
        let originalIDs = Set(originalTasks.map(\.id))
        let finalIDs = Set(tasks.map(\.id))
        let removed = originalIDs.subtracting(finalIDs)
        let added = tasks.filter { !originalIDs.contains($0.id) }
        guard removed.count + added.count < 500 else {
            throw NSError(domain: "TaskGroup", code: 1, userInfo: [NSLocalizedDescriptionKey: "Save fewer than 500 task changes at a time."])
        }

        var changes: [String: Any] = [:]
        if name != group.name { changes["name"] = name }
        if description != group.description { changes["description"] = description }
        if originalIDs != finalIDs { changes["numberOfTasks"] = tasks.count }
        let addedPayloads = try added.map { ($0.id, try Firestore.Encoder().encode($0)) }
        if !changes.isEmpty {
            let payload = changes
            _ = try await db.runTransaction { transaction, errorPointer -> Any? in
                do {
                    let current = try transaction.getDocument(document).data(as: JobTaskGroup.self)
                    let conflict = NSError(domain: "TaskGroup", code: 2, userInfo: [
                        NSLocalizedDescriptionKey: "This task group changed while you were editing. Reopen it and try again."
                    ])
                    guard current.name == group.name, current.description == group.description,
                          current.numberOfTasks == group.numberOfTasks else { throw conflict }
                    for id in removed {
                        guard try transaction.getDocument(collection.document(id)).exists else { throw conflict }
                    }
                    transaction.updateData(payload, forDocument: document)
                    for id in removed { transaction.deleteDocument(collection.document(id)) }
                    for (id, item) in addedPayloads { transaction.setData(item, forDocument: collection.document(id)) }
                    return true
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
            }
        }

        var updated = group
        updated.name = name
        updated.description = description
        if originalIDs != finalIDs { updated.numberOfTasks = tasks.count }
        return updated
    }

    //UPDATE
    func updateTaskGroupName(companyId: String, taskGroupId: String, name: String) async throws {
        try await  TaskGroupDocument(companyId: companyId, taskGroupId: taskGroupId)
            .updateData([
                "name":name
            ])
    }
    func updateTaskGroupDescription(companyId: String, taskGroupId: String, description: String) async throws {
        try await  TaskGroupDocument(companyId: companyId, taskGroupId: taskGroupId)
            .updateData([
                "description":description
            ])
    }
    func updateTaskGroupNumberOfTasks(companyId: String, taskGroupId: String, numberOfTasks: Int) async throws {
        try await  TaskGroupDocument(companyId: companyId, taskGroupId: taskGroupId)
            .updateData([
                "numberOfTasks":numberOfTasks
            ])
    }
    //DELETE
    func deleteTaskGroup(companyId:String,taskGroupId:String) async throws {
        try await TaskGroupDocument(companyId: companyId, taskGroupId: taskGroupId)
            .delete()
    }
    
}
