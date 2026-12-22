//
//  Models.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 12/8/23.
//



import Foundation
import MapKit
import SwiftUI

//A

struct FeatureFlag: Identifiable, Codable, Hashable {
    var id: String
    var key: String
    var name: String
    var description: String?
    var enabled: Bool
    var index: Int
    var createdAt: Date?
    var updatedAt: Date?

    var displayName: String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? key : trimmedName
    }

    static func id(for index: Int) -> String {
        "feature_flag_\(String(format: "%03d", index))"
    }

    static func defaultFlags(count: Int = 100) -> [FeatureFlag] {
        (1...count).map { index in
            let flagId = FeatureFlag.id(for: index)

            return FeatureFlag(
                id: flagId,
                key: flagId,
                name: FeatureFlag.defaultName(for: index),
                description: FeatureFlag.defaultDescription(for: index),
                enabled: false,
                index: index,
                createdAt: nil,
                updatedAt: nil
            )
        }
    }

    static func defaultName(for index: Int) -> String {
        switch index {
        case 1:
            return "iOS Messages"
        case 2:
            return "Company User Profile History"
        case 3:
            return "Management Technician Performance History"
        case 4:
            return "Sales"
        case 5:
            return "Turn on real emails"
        case 6:
            return "Payroll"
        case 7:
            return "Marketing"
        case 8:
            return "Migration"
        case 9:
            return "Skimmer previous dosages upload"
        case 10:
            return "Todo List"
        case 11:
            return "Alerts and Notifications"
        case 14:
            return "iOS Reimagined Main"
        case 15:
            return "Pool Equipment Scanner"
        case 18:
            return "Tester Strips"
        case 22:
            return "Chemical Dispensers and Deliveries"
        case 23:
            return "Hourly Employee Payroll"
        case 24:
            return "Pool Volume Guide"
        default:
            return ""
        }
    }

    static func defaultDescription(for index: Int) -> String {
        switch index {
        case 1:
            return "Enables the iOS Messages experience."
        case 2:
            return "Enables company user profile history views."
        case 3:
            return "Enables management technician performance history."
        case 4:
            return "Enables the Sales slice: dashboard, catalog items, service agreements, and sales billing workflows."
        case 5:
            return "When off, service agreement and invoice emails are routed to the internal test inbox instead of homeowners."
        case 6:
            return "Enables Payroll and Payroll Setup under company Finance."
        case 7:
            return "Enables Marketing tools such as leads and the public company page."
        case 8:
            return "Enables migration tooling for moving company CRM data into Drip Drop."
        case 9:
            return "Enables the Skimmer previous dosages Excel upload inside migration tooling."
        case 10:
            return "Enables the web Todo List for team tasks, specific assignments, linked records, due dates, and reminders."
        case 11:
            return "Enables the shared alerts and notifications framework for dashboard alerts and future iOS notification delivery."
        case 14:
            return "Enables the reimagined iOS main dashboard with route calendar access, technician repair requests, and assigned admin jobs."
        case 15:
            return "Enables the iOS pool equipment scanner for identifying equipment, mapping above-ground pipe pathways, and collecting technician-confirmed learning feedback."
        case 18:
            return "Enables tester strip setup, service-stop photo scanning and reading autofill, and review of saved strip photos."
        case 22:
            return "Enables chemical dispenser tracking, site drum stock, and delivery requests."
        case 23:
            return "Enables employee payroll setup, hourly shift earnings, and payroll periods."
        case 24:
            return "Enables guided pool photos and volume estimates in the iOS survey and location setup."
        default:
            return ""
        }
    }
}

enum FeatureFlagKey: String, CaseIterable {
    case iosMessages = "feature_flag_001"
    case companyUserProfileHistory = "feature_flag_002"
    case managementTechnicianPerformanceHistory = "feature_flag_003"
    case sales = "feature_flag_004"
    case realEmails = "feature_flag_005"
    case payroll = "feature_flag_006"
    case marketing = "feature_flag_007"
    case migration = "feature_flag_008"
    case todoList = "feature_flag_010"
    case alertsAndNotifications = "feature_flag_011"
    case iosReimaginedMain = "feature_flag_014"
    case poolEquipmentScanner = "feature_flag_015"
    case employeePayroll = "feature_flag_023"
    case testerStrips = "feature_flag_018"
    case chemicalDispensers = "feature_flag_022"
    case poolVolumeGuide = "feature_flag_024"
}

struct AlertNotification: Identifiable, Codable, Hashable {
    var id: String
    var companyId: String?
    var title: String?
    var name: String?
    var message: String?
    var description: String?
    var status: String?
    var severity: String?
    var source: String?
    var sourceId: String?
    var assignedToUserId: String?
    var assignedToName: String?
    var scheduledFor: Date?
    var dueAt: Date?
    var createdAt: Date?
    var updatedAt: Date?
    var readAt: Date?

    var displayTitle: String {
        let preferredTitle = title ?? name ?? "Alert"
        return preferredTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Alert" : preferredTitle
    }

    var displayMessage: String {
        message ?? description ?? ""
    }

    var isUnread: Bool {
        let normalizedStatus = (status ?? "unread").lowercased()
        return normalizedStatus != "read" && normalizedStatus != "archived" && readAt == nil
    }
}

enum SalesAgreementStatus: String, Codable, CaseIterable, Identifiable {
    var id: String { rawValue }

    case draft = "draft"
    case sent = "sent"
    case revised = "revised"
    case accepted = "accepted"
    case rejected = "rejected"
    case expired = "expired"
    case canceled = "canceled"
    case active = "active"
    case superseded = "superseded"
    case unknown = "unknown"

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: value) ?? .unknown
    }
}

enum SalesAgreementSourceType: String, Codable, CaseIterable, Identifiable {
    var id: String { rawValue }

    case recurringService = "recurringService"
    case oneOffJob = "oneOffJob"
    case workOffer = "workOffer"
    case serviceAgreementSurvey = "serviceAgreementSurvey"
    case lead = "lead"
    case manual = "manual"
}

enum SalesBillingSubscriptionStatus: String, Codable, CaseIterable, Identifiable {
    var id: String { rawValue }

    case notStarted = "notStarted"
    case pendingPaymentMethod = "pendingPaymentMethod"
    case pendingStripe = "pendingStripe"
    case active = "active"
    case pastDue = "pastDue"
    case paused = "paused"
    case canceled = "canceled"
    case cancellationPending = "cancellationPending"
    case expired = "expired"
    case superseded = "superseded"
    case unknown = "unknown"

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: value) ?? .unknown
    }

}

enum SalesInvoiceStatus: String, Codable, CaseIterable, Identifiable {
    var id: String { rawValue }

    case draft = "draft"
    case open = "open"
    case partiallyPaid = "partiallyPaid"
    case paid = "paid"
    case overdue = "overdue"
    case void = "void"
    case uncollectible = "uncollectible"
    case paymentReview = "paymentReview"
    case partiallyRefunded = "partiallyRefunded"
    case refunded = "refunded"
    case unknown = "unknown"

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: value) ?? .unknown
    }

}

enum SalesInvoiceType: String, Codable, CaseIterable, Identifiable {
    var id: String { rawValue }

    case subscription = "subscription"
    case oneTime = "oneTime"
    case manual = "manual"
    case adjustment = "adjustment"
}

enum SalesInvoiceDeliveryMethod: String, Codable, CaseIterable, Identifiable {
    var id: String { rawValue }

    case customerPortal = "customerPortal"
    case stripeHostedInvoice = "stripeHostedInvoice"
    case email = "email"
    case print = "print"
    case none = "none"
}

enum SalesPaymentStatus: String, Codable, CaseIterable, Identifiable {
    var id: String { rawValue }

    case pending = "pending"
    case posted = "posted"
    case failed = "failed"
    case refunded = "refunded"
    case void = "void"
    case processing = "processing"
    case partiallyRefunded = "partiallyRefunded"
    case disputed = "disputed"
    case reversed = "reversed"
    case unknown = "unknown"

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: value) ?? .unknown
    }

}

enum SalesPaymentMethod: String, Codable, CaseIterable, Identifiable {
    var id: String { rawValue }

    case stripeCard = "stripeCard"
    case stripeAch = "stripeAch"
    case cash = "cash"
    case check = "check"
    case externalCard = "externalCard"
    case bankTransfer = "bankTransfer"
    case other = "other"

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: value) ?? .other
    }
}

enum SalesBillingMode: String, Codable, CaseIterable, Identifiable {
    var id: String { rawValue }

    case connectedAccountDirectCharge = "connectedAccountDirectCharge"
    case connectedAccountDestinationCharge = "connectedAccountDestinationCharge"
}

enum SalesCatalogItemType: String, Codable, CaseIterable, Identifiable {
    var id: String { rawValue }

    case service = "service"
    case recurringService = "recurringService"
    case labor = "labor"
    case material = "material"
    case fee = "fee"
    case discount = "discount"
    case tax = "tax"
    case manual = "manual"
}

enum SalesCatalogBillingBehavior: String, Codable, CaseIterable, Identifiable {
    var id: String { rawValue }

    case oneTime = "oneTime"
    case recurring = "recurring"
    case manualOnly = "manualOnly"
}

enum SalesCatalogSourceType: String, Codable, CaseIterable, Identifiable {
    var id: String { rawValue }

    case manual = "manual"
    case serviceStopType = "serviceStopType"
    case workType = "workType"
    case task = "task"
    case databaseItem = "databaseItem"
    case shoppingListItem = "shoppingListItem"
    case stripeProductPrice = "stripeProductPrice"
}

struct SalesCatalogItem: Identifiable, Codable, Hashable {
    var id: String = "sci_" + UUID().uuidString
    var companyId: String
    var name: String
    var description: String
    var type: SalesCatalogItemType
    var billingBehavior: SalesCatalogBillingBehavior
    var sourceType: SalesCatalogSourceType
    var sourceId: String
    var unitAmountCents: Int
    var unitCostCents: Int
    var defaultQuantity: Int
    var taxable: Bool
    var active: Bool
    var currency: String
    var stripeConnectedAccountId: String
    var stripeProductId: String
    var stripePriceId: String
    var stripeRecurringInterval: String
    var stripeRecurringIntervalCount: Int
    var metadata: [String: String]?
    var createdAt: Date?
    var updatedAt: Date?
}

struct SalesBillingProfile: Identifiable, Codable, Hashable {
    var id: String = "sbp_" + UUID().uuidString
    var companyId: String
    var customerId: String
    var customerUserId: String?
    var relationshipId: String? = nil
    var customerCompanyRelationshipId: String? = nil
    var customerName: String
    var email: String
    var phoneNumber: String
    var serviceLocationIds: [String]
    var stripeConnectedAccountId: String
    var stripeCustomerId: String
    var defaultPaymentMethodId: String
    var invoiceDeliveryMethod: String
    var paymentTerms: String
    var currency: String
    var taxExempt: String
    var status: String
    var createdAt: Date?
    var updatedAt: Date?
}

struct SalesAgreementServiceLocationSnapshot: Identifiable, Codable, Hashable {
    var id: String
    var nickName: String?
    var streetAddress: String?
    var address02: String?
    var city: String?
    var state: String?
    var zip: String?
}

struct SalesAgreementEmailDelivery: Codable, Hashable {
    var provider: String?
    var templateId: String?
    var to: String?
    var intendedTo: String?
    var from: String?
    var replyTo: String?
    var messageId: String?
    var messageIds: [String]?
    var additionalEmails: [String]?
    var recipientEmails: [String]?
    var agreementUrl: String?
    var reviewAccessToken: String?
    var customerActionUrl: String?
    var customerPortalUrl: String?
    var claimAccountUrl: String?
    var homeownerSignInUrl: String?
    var homeownerSignUpUrl: String?
    var primaryCustomerUrl: String?
    var hasLinkedCustomerAccount: Bool?
    var shouldShowClaimAccountLink: Bool?
    var testMode: Bool?
    var realEmailsFeatureFlagId: String?
    var realEmailsEnabled: Bool?
    var includeInspectionReport: Bool?
    var hasInspectionReport: Bool?
    var inspectionReportUrl: String?
    var lastSentAt: Date?
}

struct SalesAgreement: Identifiable, Codable, Hashable {
    var id: String = "sa_" + UUID().uuidString
    var companyId: String
    var companyName: String
    var customerId: String
    var customerUserId: String?
    var relationshipId: String? = nil
    var customerCompanyRelationshipId: String? = nil
    var customerName: String
    var email: String
    var serviceLocationIds: [String]
    var sourceType: SalesAgreementSourceType
    var sourceId: String
    var leadId: String?
    var phoneNumber: String?
    var serviceAgreementEstimateServiceStopId: String?
    var inspectionServiceStopId: String?
    var inspectionReportUrl: String?
    var includeInspectionReport: Bool?
    var serviceStopIds: [String]?
    var recurringServiceStopId: String?
    var recurringRouteId: String?
    var jobId: String?
    var workOrderId: String?
    var title: String
    var description: String
    var terms: String
    var termsTemplateId: String?
    var termsTemplateName: String?
    var termsTemplateDescription: String?
    var termsList: [String]?
    var lineItems: [SalesInvoiceLineItem]?
    var serviceLocationSnapshots: [SalesAgreementServiceLocationSnapshot]?
    var status: SalesAgreementStatus
    var billingProfileId: String
    var billingSubscriptionId: String
    var rateAmountCents: Int
    var subtotalAmountCents: Int?
    var taxAmountCents: Int?
    var totalAmountCents: Int?
    var rateType: String
    var serviceCadence: String
    var serviceCadenceCount: Int
    var paymentTerms: String?
    var invoiceDeliveryMethod: SalesInvoiceDeliveryMethod?
    var includedServices: [String]
    var excludedServices: [String]
    var startDate: Date?
    var endDate: Date?
    var expiresAt: Date?
    var atWill: Bool
    var createdByUserId: String
    var createdAt: Date?
    var updatedAt: Date?
    var sentAt: Date?
    var sentByUserId: String?
    var emailDelivery: SalesAgreementEmailDelivery?
    var acceptedAt: Date?
    var acceptedByUserId: String?
    var acceptedByUserName: String?
    var acceptedByEmail: String?
    var acceptedSource: String?
    var acceptedNote: String?
    var acceptedSnapshot: [String: String]?
}

struct SalesBillingSubscription: Identifiable, Codable, Hashable {
    var id: String = "sbs_" + UUID().uuidString
    var companyId: String
    var customerId: String
    var customerUserId: String?
    var relationshipId: String? = nil
    var customerCompanyRelationshipId: String? = nil
    var customerName: String? = nil
    var email: String? = nil
    var serviceLocationIds: [String]? = nil
    var agreementId: String
    var billingProfileId: String
    var stripeConnectedAccountId: String
    var stripeCustomerId: String
    var stripeProductId: String
    var stripePriceId: String
    var stripeSubscriptionId: String
    var stripeSubscriptionItemId: String
    var stripeLatestInvoiceId: String
    var stripeDefaultPaymentMethodId: String
    var billingMode: SalesBillingMode
    var status: SalesBillingSubscriptionStatus
    var stripeStatus: String
    var amountCents: Int
    var currency: String
    var interval: String
    var intervalCount: Int
    var currentPeriodStart: Date?
    var currentPeriodEnd: Date?
    var cancelAtPeriodEnd: Bool
    var canceledAt: Date?
    var applicationFeePercent: Double?
    var createdAt: Date?
    var updatedAt: Date?
}

struct SalesInvoiceLineItem: Identifiable, Codable, Hashable {
    var id: String = "sili_" + UUID().uuidString
    var catalogItemId: String?
    var sourceType: String
    var sourceId: String
    var description: String
    var name: String?
    var quantity: Double
    var unitAmountCents: Int
    var totalAmountCents: Int
    var taxable: Bool
    var type: String?
    var stripeProductId: String?
    var stripePriceId: String?
    var metadata: [String: String]?
}

struct SalesInvoice: Identifiable, Codable, Hashable {
    var id: String = "si_" + UUID().uuidString
    var companyId: String
    var companyName: String? = nil
    var customerId: String
    var customerUserId: String?
    var relationshipId: String? = nil
    var customerCompanyRelationshipId: String? = nil
    var customerName: String? = nil
    var email: String? = nil
    var serviceLocationIds: [String]? = nil
    var serviceLocationSnapshots: [SalesAgreementServiceLocationSnapshot]? = nil
    var agreementId: String
    var jobId: String
    var billingSubscriptionId: String
    var stripeConnectedAccountId: String
    var stripeInvoiceId: String
    var stripePaymentIntentId: String
    var stripeHostedInvoiceUrl: String?
    var stripeInvoicePdfUrl: String?
    var invoiceNumber: String
    var type: SalesInvoiceType?
    var status: SalesInvoiceStatus
    var deliveryMethod: SalesInvoiceDeliveryMethod?
    var currency: String
    var billingPeriodStart: Date?
    var billingPeriodEnd: Date?
    var dueDate: Date?
    var subtotalAmountCents: Int
    var discountAmountCents: Int
    var taxAmountCents: Int
    var totalAmountCents: Int
    var amountPaidCents: Int?
    var amountDueCents: Int?
    var writeOffAmountCents: Int?
    var memo: String?
    var lineItems: [SalesInvoiceLineItem]
    var createdAt: Date?
    var updatedAt: Date?
    var sentAt: Date?
    var paidAt: Date?
    var lastPaymentAt: Date?
    var stripeCreditAmountCents: Int? = nil
    var creditAmountCents: Int? = nil
    var refundCreditCents: Int? = nil
    var disputeCreditCents: Int? = nil

    var balanceCents: Int {
        if [.void, .uncollectible].contains(status) { return 0 }
        return max(0, amountDueCents ?? (totalAmountCents - (amountPaidCents ?? 0) - (writeOffAmountCents ?? 0)
            - (creditAmountCents ?? 0) - (stripeCreditAmountCents ?? 0) - (refundCreditCents ?? 0) - (disputeCreditCents ?? 0)))
    }
}

struct SalesPayment: Identifiable, Codable, Hashable {
    var id: String = "sp_" + UUID().uuidString
    var companyId: String
    var customerId: String
    var customerUserId: String?
    var relationshipId: String? = nil
    var customerCompanyRelationshipId: String? = nil
    var customerName: String? = nil
    var email: String? = nil
    var invoiceId: String
    var billingProfileId: String
    var billingSubscriptionId: String
    var stripeConnectedAccountId: String
    var stripePaymentIntentId: String
    var stripeChargeId: String
    var stripeInvoiceId: String
    var method: SalesPaymentMethod
    var status: SalesPaymentStatus
    var amountCents: Int
    var currency: String
    var referenceNumber: String
    var memo: String
    var receiptUrl: String
    var recordedByUserId: String
    var receivedAt: Date?
    var createdAt: Date?
    var updatedAt: Date?
    var voidedAt: Date?
    var grossPosted: Bool? = nil
    var refundedAmountCents: Int? = nil
    var reversedAmountCents: Int? = nil
    var netAmountCents: Int? = nil

    var netCollectedCents: Int {
        guard ![.pending, .processing, .failed, .void, .unknown].contains(status) else { return 0 }
        if status == .refunded && refundedAmountCents == nil { return 0 }
        if [.disputed, .reversed].contains(status) && reversedAmountCents == nil { return 0 }
        return max(0, amountCents - (refundedAmountCents ?? 0) - (reversedAmountCents ?? 0))
    }

    var hasPostedMoney: Bool {
        grossPosted == true || [.posted, .partiallyRefunded, .refunded, .disputed, .reversed].contains(status)
    }

}

struct SalesPaymentEvent: Identifiable, Codable, Hashable {
    var id: String = "spe_" + UUID().uuidString
    var companyId: String
    var customerId: String
    var customerUserId: String?
    var relationshipId: String? = nil
    var customerCompanyRelationshipId: String? = nil
    var customerName: String? = nil
    var email: String? = nil
    var invoiceId: String
    var billingSubscriptionId: String
    var stripeConnectedAccountId: String
    var stripeEventId: String
    var stripeObjectId: String
    var type: String
    var amountCents: Int
    var currency: String
    var status: String
    var receivedAt: Date?
    var processedAt: Date?
}


struct Address:Codable, Hashable{
    var streetAddress :String
    var city : String
    var state : String
    var zip : String
    var latitude : Double
    var longitude : Double
    var coordinates : CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    init(
        streetAddress: String,
        city: String,
        state: String,
        zip: String,
        latitude: Double,
        longitude: Double
    ){
        self.streetAddress = streetAddress
        self.city = city
        self.state = state
        self.zip = zip
        self.latitude = latitude
        self.longitude = longitude
    }
        enum CodingKeys:String, CodingKey {
            case streetAddress = "streetAddress"
            case city = "city"
            case state = "state"
            case zip = "zip"
            case latitude = "latitude"
            case longitude = "longitude"
        }
    private enum LegacyCodingKeys: String, CodingKey {
        case zipCode
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let legacyContainer = try decoder.container(keyedBy: LegacyCodingKeys.self)

        func decodeString(_ key: CodingKeys) -> String {
            if let value = try? container.decodeIfPresent(String.self, forKey: key) {
                return value
            }

            if let value = try? container.decodeIfPresent(Int.self, forKey: key) {
                return String(value)
            }

            if let value = try? container.decodeIfPresent(Double.self, forKey: key) {
                return String(value)
            }

            return ""
        }

        func decodeDouble(_ key: CodingKeys) -> Double {
            if let value = try? container.decodeIfPresent(Double.self, forKey: key) {
                return value
            }

            if let value = try? container.decodeIfPresent(Int.self, forKey: key) {
                return Double(value)
            }

            if let value = try? container.decodeIfPresent(String.self, forKey: key),
               let doubleValue = Double(value) {
                return doubleValue
            }

            return 0
        }

        self.streetAddress = decodeString(.streetAddress)
        self.city = decodeString(.city)
        self.state = decodeString(.state)
        self.zip = decodeString(.zip)
        if self.zip.isEmpty,
           let zipCode = try? legacyContainer.decodeIfPresent(String.self, forKey: .zipCode) {
            self.zip = zipCode
        }
        self.latitude = decodeDouble(.latitude)
        self.longitude = decodeDouble(.longitude)
    }
}
//B
struct BillingTemplate:Identifiable, Codable{
    var id:String
    var title:String
    var defaultSelected:Bool
    var laborType:String //per Stop, Weekly, Monthly
    var chemType:String //All inclusive, Without Chems, Includes specific Chems, Excludes Specific Chems
    var notes:String

}
struct CustomerArray: Codable{
    let serviceStops: [ServiceStop]
    let total, skip, limit : Int
}
struct Contact:Identifiable, Codable,Hashable{
    var id:String
    var name:String //DEVELOPER DEVENTUALLY LOWERCASE
    var phoneNumber:String
    var email:String
    var notes:String?
    init(
        id: String,
        name :String,
        phoneNumber :String,
        email :String,
        notes: String? = nil
    ){
        
        self.id = id
        self.name = name
        self.phoneNumber = phoneNumber
        self.email = email
        self.notes = notes
    }
        enum CodingKeys:String, CodingKey {
            case id = "id"
            case name = "name"
            case phoneNumber = "phoneNumber"
            case email = "email"
            case notes = "notes"
        }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        func decodeString(_ key: CodingKeys) -> String {
            if let value = try? container.decodeIfPresent(String.self, forKey: key) {
                return value
            }

            if let value = try? container.decodeIfPresent(Int.self, forKey: key) {
                return String(value)
            }

            if let value = try? container.decodeIfPresent(Double.self, forKey: key) {
                return String(value)
            }

            return ""
        }

        self.id = decodeString(.id)
        self.name = decodeString(.name)
        self.phoneNumber = decodeString(.phoneNumber)
        self.email = decodeString(.email)
        self.notes = try? container.decodeIfPresent(String.self, forKey: .notes)
    }

    static func == (lhs: Contact, rhs: Contact) -> Bool {
        return lhs.id == rhs.id &&
        lhs.name == rhs.name &&
        lhs.phoneNumber == rhs.phoneNumber &&
        lhs.email == rhs.email &&
        lhs.notes == rhs.notes
    }
}
struct CheckListItems:Identifiable, Codable{
    var id:String
    var Name:String
    var completed:Bool
    var description:String
    var season:String
    
}
struct CheckListTemplate:Identifiable, Codable{
    var id:String
    var Name:String
    var email:String
    var notes:String?
}


struct ChartData:Identifiable, Codable,Hashable{
    var id:String
    var date: Date
    var amount:Double
}
struct ChartDataArray: Codable,Hashable{
    let name :String
    let chartData: [ChartData]
    
}
struct CustomerMonthlySummary:Identifiable, Codable,Hashable{
    var id:String
    var date: Date
    var customerId:String
    var customerDisplayName:String

    var serviceLocationId:String

    var monthlyRate:Double

    var chemicalCost:Double
    var laborCost:Double
    
    var loss:Double {
        chemicalCost + laborCost
    }
    var profit:Double {
        monthlyRate - chemicalCost - laborCost
    }
    var serviceStops:Double
    var profitable:Bool {
        profit > loss
    }
    
}
//D
struct Dosage:Identifiable, Codable,Hashable{
    
    let id :String
    let templateId :String //Locaal Template Id
    let universalTemplateId: String
//    let itemId :String
    
    let name: String?
    let amount : String?
    let UOM : String?
    let rate : String?
    let linkedItem : String?//DB Item
    let bodyOfWaterId:String
    //add Chemical Type?
    
    // Chemical types
    //--Raising Ph --
    //  Soda Ash / Washing Soda
    //  Borax (20 Mule)
    
    //--Lowering Ph --
    //    15.7% - 10 Baume
    //    28.3% - 18 Baume
    //    31.45% - 20 Baume
    //    34.6% - 22 Baume
    //    14.5% Muriatic Acid
    //    29% Muriatic Acid
    //    29% Dry Acid
    
    //--Sanitier--
    //  Bleach + bleach chlorine %
    //Others I have to add
    
    //--Stabilizer--
    //  Dry Stabilizer
    //  Liquid Stabilizer
    
    //--Alkalinity--
    //  Baking Soda
}
struct DosageTemplate:Identifiable, Codable,Hashable{
    
    let id :String
    let name: String?
    let amount : [String]?
    let UOM : String?
    let rate : String?
    let linkedItemId:String?
    let strength :Double
    let editable :Bool
    let chemType :String
    let order : Int

}
struct SavedDosageTemplate:Identifiable, Codable,Hashable{
    
    let id :String
    let dosageTemplateId: String //Universal Template Id
    let name: String?
    let amount : [String]?
    let UOM : String?
    let rate : String?
    let linkedItemId:String?
    let strength :Double
    let editable :Bool
    let chemType :String
    let order : Int

}
struct DataBaseItem:Identifiable,Codable,Hashable{
    var id : String
    var name: String
    var rate: Double
    var storeName : String
    var venderId : String
    var category : DataBaseItemCategory
    var subCategory: String?
    var description : String
    var dateUpdated : Date
    var sku : String
    var billable : Bool
    var color : String
    var size : String
    var UOM : UnitOfMeasurment
    var tracking : String?
    var billingRate: Double?
    var sellPrice:Double? //What to charge customer
    var timesPurchased:Int?
    var productId: String?
    var productName: String?
    var genericItemId: String?
    var genericItemName: String?
    var universalEquipmentId: String?
    var equipmentTypeId: String?
    var equipmentType: String?
    var equipmentMakeId: String?
    var equipmentMake: String?
    var equipmentModelId: String?
    var equipmentModel: String?
    var manualPdfLink: String?
    var active: Bool?
    var archived: Bool?
    var mergedIntoVendorItemId: String?

}

extension DataBaseItem {
    var linkedProductId: String {
        [
            productId,
            genericItemId,
            universalEquipmentId
        ]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
    }

    var linkedProductName: String {
        [
            productName,
            genericItemName
        ]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
    }
}
struct CSVDataBaseItem{
    var name:String = ""
    var rate:String = ""
    var storeName:String = ""
    var venderId:String = ""
    var category:String = ""
    var subCategory:String = ""

    var description:String = ""
    var sku:String = ""
    var billable:String = ""
    var color:String = ""
    var size:String = ""
    var UOM:String = ""
    var tracking:String = ""
    var sellPrice:String = ""
    var lastUpdated:String = ""

    init(raw:[String]){
        name = raw[0]
        rate = raw[1]
        category = raw[2]
        subCategory = raw[3]
        description = raw[4]
        sku = raw[5]
        billable = raw[6]
        sellPrice = raw[7]
        color = raw[8]
        size = raw [9]
        UOM = raw[10]
        lastUpdated = raw[11]

    }

}
//DEVELOPER MAYBE DELETE
struct DataBaseCategories:Identifiable,Codable{
    var id : String
    var name: String
    var store : String

}
struct DataBaseSubCategories:Identifiable,Codable,Hashable{
    var id : String
    var name: String
    var category : String
    static func == (lhs: DataBaseSubCategories, rhs: DataBaseSubCategories) -> Bool {
        return lhs.id == rhs.id &&
        lhs.name == rhs.name &&
        lhs.category == rhs.category


    }
}

//E

//F
//G

//H
struct History:Identifiable, Codable{
    var id:String
    var date:Date
    var tech:String
    var changes:[String]
    
}
//I
struct Increment:Codable{
    let category:String
    let increment:Int
}
struct Invoice:Identifiable, Codable{
    
    let id :String
    let storeId: String?
    let customerId : String?
    let purchasedItem: [PurchasedItem]?
    let datePurchased : Date?
    let total : Int?
    let tech: String?
}
struct InvoiceArray: Codable{
    let invoices: [Invoice]
    let total, skip, limit : Int
    
}
//J
struct JobChat:Identifiable, Codable{
    var id:String
    var participants:[String]
    var sameCompany:Bool
    var jobId:String

}
struct PublicJob:Identifiable, Codable{
    var id:String
    var title:String
    var tags:[String]
    var jobDescription:String
    var rate:String
    var serviceLocation:ServiceLocation
    var customer:Customer
    var status:String //open,pending,accepted,workFinished,closed
    var userPosted:String
    var userPostedId:String

    var datePosted:Date
    var doneBy:Date
    var chatIds:[String]
    var userAccepted:String
    var userAcceptedId:String

}
struct JSONWorkOrderTemplate:Identifiable, Codable{
    
    let id :String
    let type: String?
    let dateCreated : String
    let rate : String?
    let color: String?
}
//K
//L
//M


struct MapLocation:Identifiable, Codable,Equatable{
    static func == (lhs: MapLocation, rhs: MapLocation) -> Bool {
        return lhs.id == rhs.id &&
        lhs.customerId == rhs.customerId &&
        lhs.name == rhs.name &&
        lhs.latitude == rhs.latitude &&
        lhs.longitude == rhs.longitude
    }
    
    var id = UUID().uuidString
    let customerId: String
    let name: String
    let latitude: Double
    let longitude: Double
    let address: Address
    var color: String
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    
}

//Rename to Simple Map Location
struct MapLocation2:Identifiable{
    var id = UUID().uuidString
    let name: String
    var coordinate: CLLocationCoordinate2D
    
}
//N
//O
//P

struct PurchasedItem:Identifiable,Codable,Equatable,Hashable{
    var id : String
    var receiptId: String
    var invoiceNum: String
    var venderId: String
    var venderName: String
    var techId : String
    var techName : String
    var itemId: String
    var name : String
    var price : Double
    var quantityString : String
    var date : Date	
    var billable : Bool
    var invoiced : Bool
    var returned : Bool?
    var personalPurchase: Bool? = nil
    var receiptLineTotalCents: Int? = nil

    var customerId : String
    var customerName : String
    var sku : String
    var notes : String
    var jobId: String
    var shoppingListItemId: String? = nil
    var sourceShoppingListItemId: String? = nil
    var installedShoppingListItemId: String? = nil
    var partApprovalRequestId: String? = nil
    var approvalRequestId: String? = nil
    var customerApprovalRequestId: String? = nil
    var partApprovalId: String? = nil
    var invoiceId: String? = nil
    var invoiceRef: String? = nil
    var salesInvoiceId: String? = nil
    var status: String? = nil
    var workOrderId: String?
    var assignedJobId: String?
    var assignedToJob: Bool?
    var assignmentStatus: String?
    var billingOwner: String?
    var jobBillingStatus: String?
    var jobInternalId: String? = nil
    var jobName: String? = nil
    var jobBillable: Bool?
    var jobBillingRate: Double?
    var universalEquipmentId: String?
    var installedEquipmentId: String?
    var installationJobId: String?
    var installationTaskId: String?
    var installedAt: Date?
    
    var quantity : Double{
        Double(quantityString) ?? 0.00
    }
    
    var total : Double{
        price * quantity
    }
    var totalAfterTax : Double{
        total * 1.085
    }
    var billingRate:Double? //What to charge customer
    var isAssignedToJob: Bool {
        assignedToJob ?? !jobId.isEmpty || !(workOrderId ?? "").isEmpty || assignmentStatus == "assignedToJob"
    }
    var isJobBillable: Bool {
        jobBillable ?? billable
    }
    var jobMaterialBillingRate: Double {
        jobBillingRate ?? billingRate ?? price
    }
    static func == (lhs: PurchasedItem, rhs: PurchasedItem) -> Bool {
        return lhs.id == rhs.id &&
        lhs.name == rhs.name &&
        lhs.invoiceNum == rhs.invoiceNum &&
        lhs.receiptId == rhs.receiptId &&
        lhs.itemId == rhs.itemId
    }
}
struct LineItem:Identifiable,Codable,Equatable{
    
    var id : String
    
    var receiptId: String
    var invoiceNum: String
    var storeId: String
    var storeName: String
    var techId : String
    var techName : String
    var itemId: String
    var name : String
    var price : Double
    var quantityString : String
    var date : Date
    var billable : Bool
    var invoiced : Bool
    var customerId : String
    var customerName : String
    var sku : String
    var notes : String
    var sellPrice: Double?
    var quantity : Double{
        Double(quantityString) ?? 0.00
    }
    
    var total : Double{
        price * quantity
    }
    var totalAfterTax : Double{
        total * 1.085
    }
    //    var soldPrice : Double
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(name)
        hasher.combine(invoiceNum)
        hasher.combine(receiptId)
        hasher.combine(itemId)
    }
    static func == (lhs: LineItem, rhs: LineItem) -> Bool {
        return lhs.id == rhs.id &&
        lhs.name == rhs.name &&
        lhs.invoiceNum == rhs.invoiceNum &&
        lhs.receiptId == rhs.receiptId &&
        lhs.itemId == rhs.itemId
    }
}
struct PurchasedItemSummary:Identifiable,Codable{
    var id : String
    var purchasedItemId: String
    var purchasedItemName: String
    var purchasedItemRate: Double
    var quantityPurchased: Double
    var totalCost: Double {
        purchasedItemRate * quantityPurchased
    }
    var totalCostAfterTax: Double {
        purchasedItemRate * quantityPurchased
    }
}

struct PNLChem:Identifiable, Codable,Hashable{
    var id:String
    var chemName:String
    var date: Date
    var amount:Double
    var rate:Double
    var serviceStopId:String
    var totalCost:Double {
        amount * rate
    }
}
struct PNLDataPointArray: Codable,Hashable{
    let id :String

    let date :Date
    let techId : String
    let tech : String
    let laborCost : Double
    let PNLDataPoint: [PNLChem]
    
}
//Q
//R
struct ReceiptItemArray: Codable{
    let purchasedItems: [PurchasedItem]
    let total, skip, limit : Int
    
}
struct Receipt:Identifiable,Codable,Equatable{
    var id :String
    var invoiceNum :String?
    var date : Date?
    var storeId : String?
    var storeName : String?
    var tech : String?
    var techId : String?
    var purchasedItemIds : [String]?
    var numberOfItems : Int
    var cost : Double
    var costAfterTax : Double
    var pdfUrlList : [String]?
    
    init(
        id: String,
        invoiceNum :String? = nil,
        date : Date? = nil,
        storeId : String? = nil,
        storeName: String? = nil,
        tech: String? = nil,
        techId: String? = nil,
        purchasedItemIds: [String]? = nil,
        numberOfItems: Int,
        cost: Double,
        costAfterTax: Double,
        pdfUrlList: [String]? = nil

    ){
        self.id = id
        self.invoiceNum = invoiceNum
        self.date = date
        self.storeId = storeId
        self.storeName = storeName
        self.tech = tech
        self.techId = techId
        self.purchasedItemIds = purchasedItemIds
        self.numberOfItems = numberOfItems
        self.cost = cost
        self.costAfterTax = costAfterTax
        self.pdfUrlList = pdfUrlList

        
    }
        enum CodingKeys:String, CodingKey {
            case id = "id"
            case invoiceNum = "invoiceNum"
            case date = "date"
            case storeId = "storeId"
            case storeName = "storeName"
            case tech = "tech"
            case techId = "techId"
            case purchasedItemIds = "purchasedItemIds"
            case numberOfItems = "numberOfItems"
            case cost = "cost"
            case costAfterTax = "costAfterTax"
            case pdfUrlList = "pdfUrlList"

        }
    static func == (lhs: Receipt, rhs: Receipt) -> Bool {
        return lhs.id == rhs.id &&
        lhs.invoiceNum == rhs.invoiceNum &&
        lhs.storeId == rhs.storeId &&
        lhs.techId == rhs.techId
    }
}
struct RecurringServiceStopArray: Codable{
    let recurringServiceStop: [RecurringServiceStop]
    let total, skip, limit : Int
    
}

struct Recording:Identifiable, Codable,Hashable{
    var id :String
    var techId: String
    var techName: String
    var itemId: String
    var itemName: String
    var date : Date
    var amount : Double
}

struct idealRoute:Identifiable, Codable,Hashable{
    
    let id :String
    let name: String?
    let day :String
    let standardFrequencyNumber : Int
    let customFrequencyType : String
    let customFrequency : String
    let daysOfWeek : [String]

    let startDate : Date
    let endDate : Date?
    let noEndDate : Bool
    let tech : String
    let techId : String
    let customerList : [String]
    let description : String
    let workOrderType : String
    let workOrderId : String
}
/*
struct RecurringRoute:Identifiable, Codable,Hashable{
    static func == (lhs: RecurringRoute, rhs: RecurringRoute) -> Bool {
        return lhs.id == rhs.id &&
        lhs.tech == rhs.tech &&
        lhs.techId == rhs.techId &&
        lhs.day == rhs.day &&
        lhs.description == rhs.description
    }
    
    var id :String // DEVELOPER CHANGE ID TO NOT BE DAY + TECHID THIS IS GOING TO CREATE ISSUES WHEN CREATED AND MODIFYING ROUTES
    var tech: String
    var techId: String
    var day:String
    var order:[recurringRouteOrder]
    var description: String
    //Start Date
    //DEVELOPER ADD END DATE ? if NEEDED
    // DEVELOPER ADD STATUS
    //R124-R126
}
 */
struct RateSheetItem:Identifiable, Codable,Hashable{
    var id :String
    var name: String
    var workOrderTemplateId: String
    var contractDate: Date
    var hourlyRate: Double
    var contractedRate : Double
    var description: String
}
//S
struct StopHistoryDisplay:Identifiable, Codable,Hashable{
    var id:String
    var serviceStopId:String
    var date: Date
    var readings:[Double]
    var dosages:[Double]

}

struct StopHistoryDisplayArray: Codable,Hashable{
    let id : String
    let PNLDataPoint: [StopHistoryDisplay]
}




struct ServiceStopArray: Codable{
    let serviceStops: [ServiceStop]
    let total, skip, limit : Int
    
}
struct StopDataArray: Codable{

    
    let readings: [StopData]
    let total, skip, limit : Int
    
}

//T
//U
//V
//W
struct Warning:Identifiable,Codable{
    var id : String
    var category: String //parts equipment messages chems

    var userIDCreated : String
    var userNameCreated : String
    var details : String
    var dateCreated : Date
    var Status : String //Unresolved, In Progress, Resolved

}
struct WasteSummary:Identifiable, Codable,Hashable{
    
    
    var id:String
    var techId:String
    var techName:String
    var total:Double
    var used:Double
    var waste:Double {
        total - used
    }

}


struct WorkOrderArray: Codable{
    let serviceStops: [ServiceStop]
    let total, skip, limit : Int
    
}

struct WODBItem:Identifiable, Codable{ // work order data base item
    var id:String
    var name:String
    var quantity:Double
    var cost:Double
    var genericItemId:String
    var total: Double {
        quantity * cost
    }
}

//X
//Y
//Z

//Mac app Specific Models

struct CSVCustomer{
    
    var firstName:String = ""
    var lastName:String = ""
    var tech:String = ""
    var streetAddress:String = ""
    var city:String = ""
    var state:String = ""
    var zip:String = ""
    var phone:String = ""
    var rate:String = ""
    var email:String = ""
    var hireDate:String = ""
    var gateCode:String = ""
    var notes:String = ""

    init(raw:[String?]){
        firstName = raw[0] ?? ""
        lastName = raw[1] ?? ""
        tech = raw[2] ?? ""
        streetAddress = raw[3] ?? ""
        city = raw[4] ?? ""
        state = raw[5] ?? ""
        zip = raw[6] ?? ""
        phone = raw[7] ?? ""
        rate = raw[8] ?? ""
        email = raw[9] ?? ""
        hireDate = raw[10] ?? ""
    }
}

struct mapCoordinates{
    var lat:Double
    var long:Double
}
//??

// Sales documents also come from server commands that omit unused Stripe fields.
extension SalesInvoiceLineItem {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        catalogItemId = try c.decodeIfPresent(String.self, forKey: .catalogItemId)
        sourceType = try c.decodeIfPresent(String.self, forKey: .sourceType) ?? ""
        sourceId = try c.decodeIfPresent(String.self, forKey: .sourceId) ?? ""
        description = try c.decodeIfPresent(String.self, forKey: .description) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name)
        quantity = try c.decodeIfPresent(Double.self, forKey: .quantity) ?? 1
        unitAmountCents = try c.decodeIfPresent(Int.self, forKey: .unitAmountCents) ?? 0
        totalAmountCents = try c.decode(Int.self, forKey: .totalAmountCents)
        taxable = try c.decodeIfPresent(Bool.self, forKey: .taxable) ?? false
        type = try c.decodeIfPresent(String.self, forKey: .type)
        stripeProductId = try c.decodeIfPresent(String.self, forKey: .stripeProductId)
        stripePriceId = try c.decodeIfPresent(String.self, forKey: .stripePriceId)
        metadata = try c.decodeIfPresent([String: String].self, forKey: .metadata)
    }
}

extension SalesInvoice {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        companyId = try c.decode(String.self, forKey: .companyId)
        companyName = try c.decodeIfPresent(String.self, forKey: .companyName)
        customerId = try c.decode(String.self, forKey: .customerId)
        customerUserId = try c.decodeIfPresent(String.self, forKey: .customerUserId)
        relationshipId = try c.decodeIfPresent(String.self, forKey: .relationshipId)
        customerCompanyRelationshipId = try c.decodeIfPresent(String.self, forKey: .customerCompanyRelationshipId)
        customerName = try c.decodeIfPresent(String.self, forKey: .customerName)
        email = try c.decodeIfPresent(String.self, forKey: .email)
        serviceLocationIds = try c.decodeIfPresent([String].self, forKey: .serviceLocationIds)
        serviceLocationSnapshots = try c.decodeIfPresent([SalesAgreementServiceLocationSnapshot].self, forKey: .serviceLocationSnapshots)
        agreementId = try c.decodeIfPresent(String.self, forKey: .agreementId) ?? ""
        jobId = try c.decodeIfPresent(String.self, forKey: .jobId) ?? ""
        billingSubscriptionId = try c.decodeIfPresent(String.self, forKey: .billingSubscriptionId) ?? ""
        stripeConnectedAccountId = try c.decodeIfPresent(String.self, forKey: .stripeConnectedAccountId) ?? ""
        stripeInvoiceId = try c.decodeIfPresent(String.self, forKey: .stripeInvoiceId) ?? ""
        stripePaymentIntentId = try c.decodeIfPresent(String.self, forKey: .stripePaymentIntentId) ?? ""
        stripeHostedInvoiceUrl = try c.decodeIfPresent(String.self, forKey: .stripeHostedInvoiceUrl)
        stripeInvoicePdfUrl = try c.decodeIfPresent(String.self, forKey: .stripeInvoicePdfUrl)
        invoiceNumber = try c.decodeIfPresent(String.self, forKey: .invoiceNumber) ?? ""
        type = try c.decodeIfPresent(SalesInvoiceType.self, forKey: .type)
        status = try c.decodeIfPresent(SalesInvoiceStatus.self, forKey: .status) ?? .unknown
        deliveryMethod = try c.decodeIfPresent(SalesInvoiceDeliveryMethod.self, forKey: .deliveryMethod)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "usd"
        billingPeriodStart = try c.decodeIfPresent(Date.self, forKey: .billingPeriodStart)
        billingPeriodEnd = try c.decodeIfPresent(Date.self, forKey: .billingPeriodEnd)
        dueDate = try c.decodeIfPresent(Date.self, forKey: .dueDate)
        subtotalAmountCents = try c.decodeIfPresent(Int.self, forKey: .subtotalAmountCents) ?? 0
        discountAmountCents = try c.decodeIfPresent(Int.self, forKey: .discountAmountCents) ?? 0
        taxAmountCents = try c.decodeIfPresent(Int.self, forKey: .taxAmountCents) ?? 0
        totalAmountCents = try c.decode(Int.self, forKey: .totalAmountCents)
        amountPaidCents = try c.decodeIfPresent(Int.self, forKey: .amountPaidCents)
        amountDueCents = try c.decodeIfPresent(Int.self, forKey: .amountDueCents)
        writeOffAmountCents = try c.decodeIfPresent(Int.self, forKey: .writeOffAmountCents)
        memo = try c.decodeIfPresent(String.self, forKey: .memo)
        lineItems = try c.decodeIfPresent([SalesInvoiceLineItem].self, forKey: .lineItems) ?? []
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt)
        sentAt = try c.decodeIfPresent(Date.self, forKey: .sentAt)
        paidAt = try c.decodeIfPresent(Date.self, forKey: .paidAt)
        lastPaymentAt = try c.decodeIfPresent(Date.self, forKey: .lastPaymentAt)
        stripeCreditAmountCents = try c.decodeIfPresent(Int.self, forKey: .stripeCreditAmountCents)
        creditAmountCents = try c.decodeIfPresent(Int.self, forKey: .creditAmountCents)
        refundCreditCents = try c.decodeIfPresent(Int.self, forKey: .refundCreditCents)
        disputeCreditCents = try c.decodeIfPresent(Int.self, forKey: .disputeCreditCents)
    }
}

extension SalesPayment {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        companyId = try c.decode(String.self, forKey: .companyId)
        customerId = try c.decode(String.self, forKey: .customerId)
        customerUserId = try c.decodeIfPresent(String.self, forKey: .customerUserId)
        relationshipId = try c.decodeIfPresent(String.self, forKey: .relationshipId)
        customerCompanyRelationshipId = try c.decodeIfPresent(String.self, forKey: .customerCompanyRelationshipId)
        customerName = try c.decodeIfPresent(String.self, forKey: .customerName)
        email = try c.decodeIfPresent(String.self, forKey: .email)
        invoiceId = try c.decodeIfPresent(String.self, forKey: .invoiceId) ?? ""
        billingProfileId = try c.decodeIfPresent(String.self, forKey: .billingProfileId) ?? ""
        billingSubscriptionId = try c.decodeIfPresent(String.self, forKey: .billingSubscriptionId) ?? ""
        stripeConnectedAccountId = try c.decodeIfPresent(String.self, forKey: .stripeConnectedAccountId) ?? ""
        stripePaymentIntentId = try c.decodeIfPresent(String.self, forKey: .stripePaymentIntentId) ?? ""
        stripeChargeId = try c.decodeIfPresent(String.self, forKey: .stripeChargeId) ?? ""
        stripeInvoiceId = try c.decodeIfPresent(String.self, forKey: .stripeInvoiceId) ?? ""
        method = try c.decodeIfPresent(SalesPaymentMethod.self, forKey: .method) ?? .other
        status = try c.decodeIfPresent(SalesPaymentStatus.self, forKey: .status) ?? .unknown
        amountCents = try c.decode(Int.self, forKey: .amountCents)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "usd"
        referenceNumber = try c.decodeIfPresent(String.self, forKey: .referenceNumber) ?? ""
        memo = try c.decodeIfPresent(String.self, forKey: .memo) ?? ""
        receiptUrl = try c.decodeIfPresent(String.self, forKey: .receiptUrl) ?? ""
        recordedByUserId = try c.decodeIfPresent(String.self, forKey: .recordedByUserId) ?? ""
        receivedAt = try c.decodeIfPresent(Date.self, forKey: .receivedAt)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt)
        voidedAt = try c.decodeIfPresent(Date.self, forKey: .voidedAt)
        grossPosted = try c.decodeIfPresent(Bool.self, forKey: .grossPosted)
        refundedAmountCents = try c.decodeIfPresent(Int.self, forKey: .refundedAmountCents)
        reversedAmountCents = try c.decodeIfPresent(Int.self, forKey: .reversedAmountCents)
        netAmountCents = try c.decodeIfPresent(Int.self, forKey: .netAmountCents)
    }
}

extension SalesBillingSubscription {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        companyId = try c.decode(String.self, forKey: .companyId)
        customerId = try c.decode(String.self, forKey: .customerId)
        customerUserId = try c.decodeIfPresent(String.self, forKey: .customerUserId)
        relationshipId = try c.decodeIfPresent(String.self, forKey: .relationshipId)
        customerCompanyRelationshipId = try c.decodeIfPresent(String.self, forKey: .customerCompanyRelationshipId)
        customerName = try c.decodeIfPresent(String.self, forKey: .customerName)
        email = try c.decodeIfPresent(String.self, forKey: .email)
        serviceLocationIds = try c.decodeIfPresent([String].self, forKey: .serviceLocationIds)
        agreementId = try c.decodeIfPresent(String.self, forKey: .agreementId) ?? ""
        billingProfileId = try c.decodeIfPresent(String.self, forKey: .billingProfileId) ?? ""
        stripeConnectedAccountId = try c.decodeIfPresent(String.self, forKey: .stripeConnectedAccountId) ?? ""
        stripeCustomerId = try c.decodeIfPresent(String.self, forKey: .stripeCustomerId) ?? ""
        stripeProductId = try c.decodeIfPresent(String.self, forKey: .stripeProductId) ?? ""
        stripePriceId = try c.decodeIfPresent(String.self, forKey: .stripePriceId) ?? ""
        stripeSubscriptionId = try c.decodeIfPresent(String.self, forKey: .stripeSubscriptionId) ?? ""
        stripeSubscriptionItemId = try c.decodeIfPresent(String.self, forKey: .stripeSubscriptionItemId) ?? ""
        stripeLatestInvoiceId = try c.decodeIfPresent(String.self, forKey: .stripeLatestInvoiceId) ?? ""
        stripeDefaultPaymentMethodId = try c.decodeIfPresent(String.self, forKey: .stripeDefaultPaymentMethodId) ?? ""
        billingMode = try c.decodeIfPresent(SalesBillingMode.self, forKey: .billingMode) ?? .connectedAccountDirectCharge
        status = try c.decodeIfPresent(SalesBillingSubscriptionStatus.self, forKey: .status) ?? .unknown
        stripeStatus = try c.decodeIfPresent(String.self, forKey: .stripeStatus) ?? ""
        amountCents = try c.decode(Int.self, forKey: .amountCents)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "usd"
        interval = try c.decodeIfPresent(String.self, forKey: .interval) ?? "month"
        intervalCount = try c.decodeIfPresent(Int.self, forKey: .intervalCount) ?? 1
        currentPeriodStart = try c.decodeIfPresent(Date.self, forKey: .currentPeriodStart)
        currentPeriodEnd = try c.decodeIfPresent(Date.self, forKey: .currentPeriodEnd)
        cancelAtPeriodEnd = try c.decodeIfPresent(Bool.self, forKey: .cancelAtPeriodEnd) ?? false
        canceledAt = try c.decodeIfPresent(Date.self, forKey: .canceledAt)
        applicationFeePercent = try c.decodeIfPresent(Double.self, forKey: .applicationFeePercent)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt)
    }
}
