//
//  UniversalEquipment+ProductionDataService+Extension.swift
//  DripDrop
//
//  Created by Michael Espineli on 12/6/24.
//

import Foundation
import Firebase
import FirebaseFirestore
import FirebaseFirestoreSwift
import SwiftUI
import CoreLocation
import MapKit
struct UniversalEquipmentType:Identifiable, Codable,Hashable{
    var id :String
    let name: String
    let description : String
}
struct UniversalEquipmentMake:Identifiable, Codable,Hashable{
    var id :String
    let name: String
    let description : String
    let types : [String]
    
}
struct UniversalEquipment:Identifiable, Codable,Hashable{
    var id :String = "univ_equi_" + UUID().uuidString
    let name: String
    let typeId: String
    let type: String
    let makeId: String
    let make: String
    let model: String
    let manualPdfLink: String
}
struct UniversalPart:Identifiable, Codable,Hashable{
    let id :String
    let name: String
    let make: String
    let model: String
    let manualPdfLink: String
}

private func universalCatalogString(_ data: [String: Any], _ key: String) -> String {
    if let value = data[key] as? String {
        return value
    }

    if let value = data[key] {
        return String(describing: value)
    }

    return ""
}

private func universalCatalogStringArray(_ data: [String: Any], _ key: String) -> [String] {
    data[key] as? [String] ?? []
}

extension ProductionDataService {
    func UniversalEquipmentStatsDoc() -> DocumentReference{
        db.collection("universal").document("equipment")
    }
    
    func UniversalEquipmentTypesCollection() -> CollectionReference{
        db.collection("universal/equipment/equipmentTypes")
    }
    func UniversalEquipmentMakesCollection() -> CollectionReference{
        db.collection("universal/equipment/equipmentMakes")
    }
    func UniversalEquipmentCollection() -> CollectionReference{
        db.collection("universal/equipment/equipment")
    }
    func UniversalEquipmentPartsCollection(equipmentId:String) -> CollectionReference{
        db.collection("universal/equipment/equipment/\(equipmentId)/parts")
    }
    //CREATE
    //READ
    func getUniversalEquipmentTypes() async throws -> [UniversalEquipmentType] {
        print("getUniversalEquipmentTypes")

        let snapshot = try await UniversalEquipmentTypesCollection().getDocuments()
        return snapshot.documents.map { document in
            let data = document.data()
            return UniversalEquipmentType(
                id: universalCatalogString(data, "id").isEmpty ? document.documentID : universalCatalogString(data, "id"),
                name: universalCatalogString(data, "name"),
                description: universalCatalogString(data, "description")
            )
        }
    }
    func getUniversalEquipmentBrandsByType(type:UniversalEquipmentType) async throws -> [UniversalEquipmentMake] {
        print("getUniversalEquipmentBrandsByType")
        let snapshot = try await UniversalEquipmentMakesCollection()
            .whereField("types", arrayContains: type.id)
            .getDocuments()
        return snapshot.documents.map { document in
            let data = document.data()
            return UniversalEquipmentMake(
                id: universalCatalogString(data, "id").isEmpty ? document.documentID : universalCatalogString(data, "id"),
                name: universalCatalogString(data, "name"),
                description: universalCatalogString(data, "description"),
                types: universalCatalogStringArray(data, "types")
            )
        }
    }
    func getUniversalEquipmentByTypeAndBrand(type:UniversalEquipmentType,make:UniversalEquipmentMake) async throws -> [UniversalEquipment] {
        print("getUniversalEquipmentByTypeAndBrand")
        
        let snapshot = try await UniversalEquipmentCollection()
            .whereField("typeId", isEqualTo: type.id)
            .whereField("makeId", isEqualTo: make.id)
            .getDocuments()
        return snapshot.documents.map { document in
            let data = document.data()
            return UniversalEquipment(
                id: universalCatalogString(data, "id").isEmpty ? document.documentID : universalCatalogString(data, "id"),
                name: universalCatalogString(data, "name"),
                typeId: universalCatalogString(data, "typeId"),
                type: universalCatalogString(data, "type"),
                makeId: universalCatalogString(data, "makeId"),
                make: universalCatalogString(data, "make"),
                model: universalCatalogString(data, "model").isEmpty ? universalCatalogString(data, "name") : universalCatalogString(data, "model"),
                manualPdfLink: universalCatalogString(data, "manualPdfLink")
            )
        }
    }
    func getUniversalEquipmentPartsEquipment(equipmentId:String) async throws -> [UniversalPart] {
        print("getUniversalEquipmentPartsEquipment")

        let snapshot = try await UniversalEquipmentPartsCollection(equipmentId:equipmentId).getDocuments()
        return snapshot.documents.map { document in
            let data = document.data()
            return UniversalPart(
                id: universalCatalogString(data, "id").isEmpty ? document.documentID : universalCatalogString(data, "id"),
                name: universalCatalogString(data, "name"),
                make: universalCatalogString(data, "make"),
                model: universalCatalogString(data, "model"),
                manualPdfLink: universalCatalogString(data, "manualPdfLink")
            )
        }
    }
    //UPDATE
    //DELETE
}

struct JobReplacementProduct: Identifiable {
    let id: String
    let name: String
    let sku: String
    let mergedIntoId: String
    let names: [String]

    init(id: String, data: [String: Any]) {
        self.id = id
        let productNames = ["name", "commonName", "specificName"].map { replacementText(data[$0]) }
        name = (productNames + [replacementText(data["description"])]).first { !$0.isEmpty } ?? "Product"
        sku = replacementText(data["sku"])
        names = [name] + productNames
        mergedIntoId = replacementText(data["mergedIntoProductId"])
    }
}

struct JobReplacementPart: Identifiable {
    let id: String
    let name: String
    let sku: String
    let linkedProduct: JobReplacementProduct?
    let matches: [JobReplacementProduct]
}

struct JobReplacementEquipment: Identifiable {
    let id: String
    let name: String
    let modelId: String
    let parts: [JobReplacementPart]
}

private func replacementText(_ value: Any?) -> String {
    (value as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
}

private func isReplacementDocumentId(_ value: String) -> Bool {
    !value.isEmpty && !value.contains("/") && value != "." && value != ".."
}

private func replacementModelId(_ equipment: [String: Any]) -> String {
    let universalId = replacementText(equipment["universalEquipmentId"])
    let id = universalId.isEmpty ? replacementText(equipment["modelId"]) : universalId
    return isReplacementDocumentId(id) && !["custom", "other"].contains(id.lowercased()) ? id : ""
}

private func replacementNameKey(_ value: String) -> String {
    value.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: " ", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

private func matchingReplacementProducts(name: String, sku: String, products: [JobReplacementProduct]) -> [JobReplacementProduct] {
    let available = products.filter { $0.mergedIntoId.isEmpty }
    let skuKey = sku.lowercased()
    let exact = skuKey.isEmpty ? [] : available.filter { $0.sku.lowercased() == skuKey }
    if !exact.isEmpty { return exact }
    let nameKey = replacementNameKey(name)
    guard !nameKey.isEmpty else { return [] }
    return available.filter { product in
        (skuKey.isEmpty || product.sku.isEmpty) && product.names.contains { replacementNameKey($0) == nameKey }
    }
}

private func linkedReplacementProduct(_ productId: String?, products: [String: JobReplacementProduct]) -> JobReplacementProduct? {
    var next = productId
    var visited = Set<String>()
    while let id = next, visited.insert(id).inserted, let product = products[id] {
        if product.mergedIntoId.isEmpty { return product }
        next = product.mergedIntoId
    }
    return nil
}

private enum JobReplacementLinkError: LocalizedError {
    case sourceChanged, alreadyLinked

    var errorDescription: String? {
        switch self {
        case .sourceChanged: "The equipment, part, or product changed. Refresh the parts and try again."
        case .alreadyLinked: "This part was already linked. Refresh the parts to see the link."
        }
    }
}

extension ProductionDataService {
    func getJobReplacementParts(companyId: String, equipmentIds: [String]) async throws -> [JobReplacementEquipment] {
        var linkedEquipment: [(id: String, modelId: String, data: [String: Any])] = []
        for id in equipmentIds where isReplacementDocumentId(id) {
            let snapshot = try await equipmentDoc(companyId: companyId, equipmentId: id).getDocument()
            guard let data = snapshot.data() else { continue }
            let modelId = replacementModelId(data)
            if !modelId.isEmpty { linkedEquipment.append((id, modelId, data)) }
        }
        guard !linkedEquipment.isEmpty else { return [] }

        async let productSnapshot = GenericItemCollection(companyId: companyId).getDocuments()
        var partsByModel: [String: [QueryDocumentSnapshot]] = [:]
        for equipment in linkedEquipment where partsByModel[equipment.modelId] == nil {
            partsByModel[equipment.modelId] = try await UniversalEquipmentPartsCollection(equipmentId: equipment.modelId)
                .getDocuments().documents
        }
        let products = try await productSnapshot.documents.map { JobReplacementProduct(id: $0.documentID, data: $0.data()) }
        let productsById = Dictionary(uniqueKeysWithValues: products.map { ($0.id, $0) })
        return linkedEquipment.map { equipment in
            let storedLinks = equipment.data["replacementPartProductIds"] as? [String: [String: String]]
            let parts = (partsByModel[equipment.modelId] ?? []).compactMap { row -> JobReplacementPart? in
                let data = row.data()
                let name = replacementText(data["name"])
                guard !name.isEmpty else { return nil }
                let sku = replacementText(data["sku"])
                let linkedProduct = linkedReplacementProduct(storedLinks?[equipment.modelId]?[row.documentID], products: productsById)
                return JobReplacementPart(
                    id: row.documentID, name: name, sku: sku, linkedProduct: linkedProduct,
                    matches: linkedProduct == nil ? matchingReplacementProducts(name: name, sku: sku, products: products) : []
                )
            }.sorted { $0.name == $1.name ? $0.id < $1.id : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            let name = replacementText(equipment.data["name"])
            let model = ["make", "model"].map { replacementText(equipment.data[$0]) }.filter { !$0.isEmpty }.joined(separator: " ")
            return JobReplacementEquipment(
                id: equipment.id, name: name.isEmpty ? (model.isEmpty ? "Equipment" : model) : name,
                modelId: equipment.modelId, parts: parts
            )
        }
    }

    func linkJobReplacementPart(
        companyId: String, equipment: JobReplacementEquipment, part: JobReplacementPart, product: JobReplacementProduct
    ) async throws {
        let equipmentRef = equipmentDoc(companyId: companyId, equipmentId: equipment.id)
        let partRef = UniversalEquipmentPartsCollection(equipmentId: equipment.modelId).document(part.id)
        let productsRef = GenericItemCollection(companyId: companyId)
        _ = try await db.runTransaction { transaction, errorPointer -> Any? in
            do {
                let savedEquipment = try transaction.getDocument(equipmentRef).data()
                let savedPart = try transaction.getDocument(partRef).data()
                let savedProduct = try transaction.getDocument(productsRef.document(product.id)).data()
                guard let savedEquipment, replacementModelId(savedEquipment) == equipment.modelId,
                      let savedPart, let savedProduct,
                      !matchingReplacementProducts(
                        name: replacementText(savedPart["name"]), sku: replacementText(savedPart["sku"]),
                        products: [JobReplacementProduct(id: product.id, data: savedProduct)]
                      ).isEmpty else { throw JobReplacementLinkError.sourceChanged }

                let links = savedEquipment["replacementPartProductIds"] as? [String: [String: String]]
                var next = links?[equipment.modelId]?[part.id]
                var visited = Set<String>()
                while let id = next, isReplacementDocumentId(id), visited.insert(id).inserted {
                    if id == product.id { return nil }
                    guard let current = try transaction.getDocument(productsRef.document(id)).data() else { break }
                    let mergedInto = replacementText(current["mergedIntoProductId"])
                    guard !mergedInto.isEmpty else { throw JobReplacementLinkError.alreadyLinked }
                    next = mergedInto
                }
                let field = FieldPath(["replacementPartProductIds", equipment.modelId, part.id])
                transaction.updateData([field: product.id], forDocument: equipmentRef)
            } catch {
                errorPointer?.pointee = error as NSError
            }
            return nil
        }
    }
}
