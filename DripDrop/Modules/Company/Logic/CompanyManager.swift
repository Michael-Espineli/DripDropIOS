//
//  CompanyManager.swift
//  Pool-Secretary-V2
//
//  Created by Michael Espineli on 6/3/23.
//


import Foundation
import Firebase
import FirebaseFirestore
import FirebaseFirestoreSwift

enum CompanyAccountType: String, CaseIterable, Identifiable, Codable {
    var id: String { rawValue }
    case free = "Free"
    case starter = "Starter"
    case commerical = "Commerical"
    case enterprise = "Enterprise"
}

enum CompanyAccountStatus: String, CaseIterable, Identifiable, Codable {
    var id: String { rawValue }
    case free = "Free"
    case paid = "Paid"
    case unpaid = "Unpaid"
}
enum StripeConnectedAccountStatus: String, CaseIterable, Identifiable, Codable {
    var id: String { rawValue }
    case connected = "Connected"
    case failed = "Failed"
    case notStarted = "Not Started"
    case ready = "Ready"
    case needsAttention = "Needs Attention"
}
struct Company:Identifiable, Codable,Equatable,Hashable{
    let id :String
    let ownerId : String
    let ownerName : String
    let name : String
    let photoUrl : String?
    let dateCreated : Date
    let email : String
    let phoneNumber : String
    let verified : Bool
    let hideFromBrowse: Bool?
    let serviceZipCodes:[String]
    let services:[String]
    let accountType : CompanyAccountType
    let paidUntil : Date
    let status : CompanyAccountStatus
    var stripeId: String?
    let stripeConnectAccountId : String?
    let stripeConnectAccountStatus : StripeConnectedAccountStatus
    let yelpURL : String
    let websiteURL : String
    let defaultAdminId: String?
    let defaultAdminName: String?

    var serviceLabels: [String] {
        var seen = Set<String>()
        return services.map(Self.serviceLabel).filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    static func serviceLabel(_ service: String) -> String {
        let text = service.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.contains("_") else { return text }

        switch text.lowercased() {
        case "de_filter_service": return "DE Filter Service"
        case "led_light_upgrade": return "LED Light Upgrade"
        case "gfci_troubleshooting": return "GFCI Troubleshooting"
        case "hoa_pool_maintenance": return "HOA Pool Maintenance"
        case "spa_drain_and_fill": return "Spa Drain and Fill"
        case "pool_drain_and_refill": return "Pool Drain and Refill"
        case "pre_purchase_pool_inspection": return "Pre-Purchase Pool Inspection"
        default:
            return text.split(whereSeparator: { $0 == "_" || $0.isWhitespace })
                .map { $0.prefix(1).uppercased() + $0.dropFirst() }
                .joined(separator: " ")
        }
    }

    init(
        id: String,
        ownerId : String,
        ownerName : String,
        name : String,
        photoUrl : String? = nil,
        dateCreated : Date,
        email : String,
        phoneNumber : String,
        verified : Bool,
        hideFromBrowse: Bool? = false,
        serviceZipCodes : [String],
        services : [String],
        accountType : CompanyAccountType,
        paidUntil : Date,
        status : CompanyAccountStatus,
        stripeId: String? = nil,
        stripeConnectAccountId : String? = nil,
        stripeConnectAccountStatus : StripeConnectedAccountStatus,
        yelpURL : String,
        websiteURL : String,
        defaultAdminId: String? = nil,
        defaultAdminName: String? = nil
    ){
        self.id = id
        self.ownerId = ownerId
        self.ownerName = ownerName
        self.name = name
        self.photoUrl = photoUrl
        self.dateCreated = dateCreated
        self.email = email
        self.phoneNumber = phoneNumber
        self.verified = verified
        self.hideFromBrowse = hideFromBrowse
        self.serviceZipCodes = serviceZipCodes
        self.services = services
        self.accountType = accountType
        self.paidUntil = paidUntil
        self.status = status
        self.stripeId = stripeId
        self.stripeConnectAccountId = stripeConnectAccountId
        self.stripeConnectAccountStatus = stripeConnectAccountStatus
        self.yelpURL = yelpURL
        self.websiteURL = websiteURL
        self.defaultAdminId = defaultAdminId
        self.defaultAdminName = defaultAdminName
    }
    enum CodingKeys:String, CodingKey {
        case id = "id"
        case ownerId = "ownerId"
        case name = "name"
        case ownerName = "ownerName"
        case photoUrl = "photoUrl"
        case dateCreated = "dateCreated"
        case email = "email"
        case phoneNumber = "phoneNumber"
        case verified = "verified"
        case hideFromBrowse = "hideFromBrowse"
        case serviceZipCodes = "serviceZipCodes"
        case services = "services"
        case accountType = "accountType"
        case paidUntil = "paidUntil"
        case status = "status"
        case stripeId = "stripeId"
        case stripeConnectAccountId = "stripeConnectedAccountId"
        case stripeConnectAccountStatus = "stripeConnectAccountStatus"
        case yelpURL = "yelpURL"
        case websiteURL = "websiteURL"
        case defaultAdminId = "defaultAdminId"
        case defaultAdminName = "defaultAdminName"
    }
    static func == (lhs: Company, rhs: Company) -> Bool {
        return lhs.id == rhs.id &&
        lhs.ownerId == rhs.ownerId &&
        lhs.name == rhs.name &&
        lhs.photoUrl == rhs.photoUrl &&
        lhs.dateCreated == rhs.dateCreated
    }
}

final class CompanyManager {
    
    static let shared = CompanyManager()
    private init(){}
    
    private let CompanyCollection = Firestore.firestore().collection("companies")
    
    private func CompanyDocument(companyId:String)-> DocumentReference{
        CompanyCollection.document(companyId)
        
    }
    // CREATE
    func uploadCompany(company : Company) async throws {
        try CompanyDocument(companyId: company.id).setData(from:company, merge: false)
    }
    //READ
    func getAllCompanies() async throws -> [Company]{
        try await CompanyCollection
            .getDocuments(as:Company.self)
    }

    func getCompany(companyId:String) async throws -> Company{
        try await CompanyDocument(companyId: companyId).getDocument(as: Company.self)
    }
    //UPDATE
    func updateCompanyImagePath(user:DBUser,companyId:String,path:String) throws {
        let ref = CompanyDocument(companyId: companyId)
        
         ref.updateData([
            Company.CodingKeys.photoUrl.rawValue: path,
        ]) { err in
            if let err = err {
                print("Error updating document: \(err)")
            } else {
                print("Updated Tech Image List Successfully")
            }
        }
    }

}
