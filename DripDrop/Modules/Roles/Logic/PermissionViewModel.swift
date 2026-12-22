//
//  PermissionViewModel.swift
//  BuisnessSide
//
//  Created by Michael Espineli on 12/6/23.
//
//  This will be standard across all Companies and therefor no manager, because no one will be able to change permissions

import Foundation
struct PermissionModel:Identifiable,Codable,Equatable,Hashable,Sendable{
    var id : String
    var name : String
    var description : String
    var category : String

    init(
        id: String,
        name: String,
        description: String,
        category: String

    ){
        self.id = id
        self.name = name
        self.description = description
        self.category = category

    }
        enum CodingKeys:String, CodingKey {
            case id = "id"
            case name = "name"
            case description = "description"
            case category = "category"

        }
}

enum PermissionSelectionState {
    case empty
    case partial
    case selected
}

struct PermissionSelectionGroup: Identifiable, Sendable {
    let parent: PermissionModel
    let children: [PermissionModel]

    var id: String { parent.id }
    var permissions: [PermissionModel] { [parent] + children }
}

struct PermissionCategoryGroup: Identifiable, Sendable {
    let name: String
    let groups: [PermissionSelectionGroup]

    var id: String { name }
    var permissions: [PermissionModel] { groups.flatMap { $0.permissions } }
}

enum PermissionSelectionHelper {
    private static let childPrefixes = ["Create", "Update", "Delete", "Respond", "Send", "Recommend"]
    private static let explicitParentNamesById: [String: String] = [
        "102": "Purchases and Receipts",
        "104": "Purchases and Receipts",
        "106": "Purchases and Receipts",
        "628": "Service Agreements",
        "852": "Product Catalog and Vendor Items",
        "854": "Product Catalog and Vendor Items",
        "856": "Product Catalog and Vendor Items"
    ]

    struct Hierarchy: Sendable {
        let categoryGroups: [PermissionCategoryGroup]
        private let childrenByParentId: [String: [PermissionModel]]

        init(permissions: [PermissionModel]) {
            let permissionsByName = Dictionary(
                permissions.map { (normalizedName($0.name), $0) },
                uniquingKeysWith: { first, _ in first }
            )
            var parentsByChildId: [String: PermissionModel] = [:]
            var childrenByParentId: [String: [PermissionModel]] = [:]
            for permission in permissions {
                guard let name = parentName(for: permission),
                      let parent = permissionsByName[normalizedName(name)] else { continue }
                parentsByChildId[permission.id] = parent
                childrenByParentId[parent.id, default: []].append(permission)
            }

            let byCategory = Dictionary(grouping: permissions, by: \.category)
            var seenCategories: Set<String> = []
            let categoryNames = permissions.map(\.category).filter { seenCategories.insert($0).inserted }
            self.childrenByParentId = childrenByParentId
            categoryGroups = categoryNames.map { category in
                let sharedOperationsIds: Set<String> = ["100", "102", "104", "106", "240", "242", "244", "246"]
                var categoryPermissions = byCategory[category] ?? []
                if category == "Operations" {
                    categoryPermissions += permissions.filter { sharedOperationsIds.contains($0.id) }
                }
                let categoryIds = Set(categoryPermissions.map(\.id))
                let groups = categoryPermissions
                    .filter { permission in
                        guard let parent = parentsByChildId[permission.id] else { return true }
                        return !categoryIds.contains(parent.id)
                    }
                    .map { permission in
                        PermissionSelectionGroup(
                            parent: permission,
                            children: childrenByParentId[permission.id, default: []].filter { categoryIds.contains($0.id) }
                        )
                    }

                return PermissionCategoryGroup(name: category, groups: groups)
            }
        }

        func children(for permission: PermissionModel) -> [PermissionModel] {
            childrenByParentId[permission.id] ?? []
        }
    }

    static func categoryGroups(from permissions: [PermissionModel]) -> [PermissionCategoryGroup] {
        Hierarchy(permissions: permissions).categoryGroups
    }

    static func selectionState(
        for permission: PermissionModel,
        selectedIds: [String],
        children: [PermissionModel]
    ) -> PermissionSelectionState {
        let selected = Set(selectedIds)

        if selected.contains(permission.id) {
            return .selected
        }
        return children.contains { selected.contains($0.id) } ? .partial : .empty
    }

    static func selectionState(
        for categoryGroup: PermissionCategoryGroup,
        selectedIds: [String]
    ) -> PermissionSelectionState {
        let selected = Set(selectedIds)
        let categoryIds = categoryGroup.permissions.map(\.id)
        let selectedCount = categoryIds.filter { selected.contains($0) }.count

        if selectedCount == 0 {
            return .empty
        }

        if selectedCount == categoryIds.count {
            return .selected
        }

        return .partial
    }

    static func selectedCount(
        for categoryGroup: PermissionCategoryGroup,
        selectedIds: [String]
    ) -> Int {
        let selected = Set(selectedIds)
        return categoryGroup.permissions.filter { selected.contains($0.id) }.count
    }

    static func togglePermission(
        _ permission: PermissionModel,
        selectedIds: [String],
        permissions: [PermissionModel]
    ) -> [String] {
        var selected = Set(selectedIds)

        if selected.contains(permission.id) {
            selected.remove(permission.id)
        } else {
            selected.insert(permission.id)
        }

        return orderedIds(from: selected, permissions: permissions)
    }

    static func setCategory(
        _ categoryGroup: PermissionCategoryGroup,
        enabled: Bool,
        selectedIds: [String],
        permissions: [PermissionModel]
    ) -> [String] {
        var selected = Set(selectedIds)

        for permission in categoryGroup.permissions {
            if enabled {
                selected.insert(permission.id)
            } else {
                selected.remove(permission.id)
            }
        }

        return normalizeSelection(Array(selected), permissions: permissions)
    }

    static func normalizeSelection(_ ids: [String], permissions: [PermissionModel]) -> [String] {
        orderedIds(from: Set(ids), permissions: permissions)
    }

    private static func parentName(for permission: PermissionModel) -> String? {
        if let explicitParentName = explicitParentNamesById[permission.id] {
            return explicitParentName
        }

        let lowercaseName = permission.name.lowercased()

        for prefix in childPrefixes {
            let lowercasePrefix = "\(prefix) ".lowercased()

            if lowercaseName.hasPrefix(lowercasePrefix) {
                return String(permission.name.dropFirst(prefix.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        return nil
    }

    private static func normalizedName(_ value: String) -> String {
        value.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private static func orderedIds(from selected: Set<String>, permissions: [PermissionModel]) -> [String] {
        let knownIds = Set(permissions.map(\.id))
        let orderedKnownIds = permissions
            .filter { selected.contains($0.id) }
            .map(\.id)
        let unknownIds = selected
            .filter { !knownIds.contains($0) }
            .sorted()

        return orderedKnownIds + unknownIds
    }
}

// Generated alongside the web/backend responsibility lists; parity is tested.
enum DefaultCompanyRolePermissions {
    static func ids(for name: String) -> [String] {
        switch name {
        case "Owner": return ["100","102","104","106","268","274","408","920","0","10","12","14","16","20","22","23","24","26","27","28","29","30","31","32","34","36","40","42","44","46","50","52","54","56","60","62","64","66","72","74","200","210","220","230","232","234","236","240","242","244","246","250","252","254","256","260","262","264","266","280","282","284","286","290","292","294","296","310","320","322","324","326","328","330","332","334","400","404","410","412","414","416","420","424","430","432","434","436","438","600","610","612","614","616","620","622","624","626","627","628","630","632","634","800","810","812","814","816","820","822","824","826","830","832","834","836","840","842","844","846","850","852","854","856","860","862","864","866","870","872","874","876","880","882","884","886","890","892","894","896","900","910"]
        case "Tech": return ["0","10","20","23","27","30","32","40","50","60","62","64","72","74","200","240","280","320","322","334"]
        case "Manager": return ["100","102","104","106","268","274","408","920","0","10","12","14","16","20","22","23","24","26","27","28","29","30","31","32","34","36","40","42","44","46","50","52","54","56","60","62","64","66","72","74","200","210","220","230","232","234","236","240","242","244","246","250","252","254","256","260","262","264","266","280","282","284","286","290","292","294","296","310","320","322","324","326","328","330","332","334","400","404","410","412","414","416","420","424","430","432","434","436","438","600","610","612","614","616","620","622","624","626","627","628","630","632","634","800","810","812","814","816","820","822","824","826","830","832","834","836","840","842","844","846","850","852","854","856","860","862","864","866","870","872","874","876","880","882","884","886","890","892","894","896","900","910"]
        case "Admin": return ["100","102","104","106","268","274","408","920","0","10","12","14","16","20","22","23","24","26","27","28","29","30","31","32","34","36","40","42","44","46","50","52","54","56","60","62","64","66","72","74","200","210","220","230","232","234","236","240","242","244","246","250","252","254","256","260","262","264","266","280","282","284","286","290","292","294","296","310","320","322","324","326","328","330","332","334","400","404","410","412","414","416","420","424","430","432","434","436","438","600","610","612","614","616","620","622","624","626","627","628","630","632","634","800","810","812","814","816","820","822","824","826","830","832","834","836","840","842","844","846","850","852","854","856","860","862","864","866","870","872","874","876","880","882","884","886","890","892","894","896","900","910"]
        case "Office": return ["100","102","104","0","10","12","14","20","22","24","28","29","30","31","32","34","40","42","44","50","52","54","60","62","64","72","74","200","210","230","232","234","240","242","244","260","290","310","320","322","324","326","330","332","400","410","430","432","434","438","600","610","612","614","620","622","627","628","630","632","634","800","810","820","822","824","830","840","850","852","854","860","870","880","882","884"]
        default: return []
        }
    }
}

@MainActor
final class PermissionViewModel:ObservableObject{
    @Published private(set) var permission: PermissionModel? = nil

    @Published private(set) var permissionList: [PermissionModel] = []
    @Published private(set) var standrdPermissions: [PermissionModel] = [
        PermissionModel(id: "100", name: "Purchases and Receipts", description: "View purchasing requests, purchases, and receipts.", category: "Finance"),
        PermissionModel(id: "102", name: "Create Purchases", description: "Create shopping requests, purchases, and receipts.", category: "Finance"),
        PermissionModel(id: "104", name: "Update Purchases", description: "Update purchase records and reconcile receipts.", category: "Finance"),
        PermissionModel(id: "106", name: "Delete Purchases", description: "Remove editable purchase records.", category: "Finance"),
        PermissionModel(id: "268", name: "Private Personnel Files", description: "View private personnel documents.", category: "Management"),
        PermissionModel(id: "274", name: "Manage Performance Reviews", description: "Create and update performance reviews and personnel attachments.", category: "Management"),
        PermissionModel(id: "408", name: "Manage Connected Account", description: "Manage company Stripe connection and payout configuration.", category: "Finance"),
        PermissionModel(id: "920", name: "Manage Job Templates", description: "Manage job templates, availability, and template pay setup.", category: "Settings"),
        PermissionModel(id: "0", name: "Operations Dashboard", description: "Open the Operations Dashboard.", category: "Operations"),
        PermissionModel(id: "2", name: "View Dashboard", description: "Open the selected company dashboard.", category: "Operations"),
        PermissionModel(id: "108", name: "View Part Approvals", description: "Open the company Part Approvals workspace on web.", category: "Operations"),
        PermissionModel(id: "10", name: "Customer", description: "", category: "Operations"),
        PermissionModel(id: "12", name: "Create Customer", description: "", category: "Operations"),
        PermissionModel(id: "14", name: "Update Customer", description: "", category: "Operations"),
        PermissionModel(id: "16", name: "Delete Customer", description: "", category: "Operations"),
        PermissionModel(id: "20", name: "Jobs", description: "", category: "Operations"),
        PermissionModel(id: "22", name: "Create Jobs", description: "Can use the full job creation workflow, including billing, labor, materials, and admin assignment fields.", category: "Operations"),
        PermissionModel(id: "23", name: "Schedule Template Jobs For Self", description: "Can create and schedule available job templates for themselves from Create and Schedule Job.", category: "Operations"),
        PermissionModel(id: "24", name: "Update Jobs", description: "", category: "Operations"),
        PermissionModel(id: "26", name: "Delete Jobs", description: "", category: "Operations"),
        PermissionModel(id: "27", name: "Create Custom Jobs For Self", description: "Can create and schedule a custom job assigned to themselves.", category: "Operations"),
        PermissionModel(id: "28", name: "Edit Template Jobs", description: "Can make basic scope and schedule edits to jobs that were created from templates.", category: "Operations"),
        PermissionModel(id: "29", name: "Create Template Jobs For Others", description: "Can create and schedule available template jobs for another company user.", category: "Operations"),
        PermissionModel(id: "30", name: "Repair Requests", description: "", category: "Operations"),
        PermissionModel(id: "31", name: "Create Custom Jobs For Others", description: "Can create and schedule a custom job assigned to another company user.", category: "Operations"),
        PermissionModel(id: "32", name: "Create Repair Requests", description: "", category: "Operations"),
        PermissionModel(id: "34", name: "Update Repair Requests", description: "", category: "Operations"),
        PermissionModel(id: "36", name: "Delete Repair Requests", description: "", category: "Operations"),
        PermissionModel(id: "40", name: "Service Location", description: "", category: "Operations"),
        PermissionModel(id: "42", name: "Create Service Location", description: "", category: "Operations"),
        PermissionModel(id: "44", name: "Update Service Location", description: "", category: "Operations"),
        PermissionModel(id: "46", name: "Delete Service Location", description: "", category: "Operations"),
        PermissionModel(id: "50", name: "Bodies of Water", description: "", category: "Operations"),
        PermissionModel(id: "52", name: "Create Bodies of Water", description: "", category: "Operations"),
        PermissionModel(id: "54", name: "Update Bodies of Water", description: "", category: "Operations"),
        PermissionModel(id: "56", name: "Delete Bodies of Water", description: "", category: "Operations"),
        PermissionModel(id: "60", name: "Equipment", description: "", category: "Operations"),
        PermissionModel(id: "62", name: "Create Equipment", description: "", category: "Operations"),
        PermissionModel(id: "64", name: "Update Equipment", description: "", category: "Operations"),
        PermissionModel(id: "66", name: "Delete Equipment", description: "", category: "Operations"),
        PermissionModel(id: "72", name: "Build Field Job Estimate Plans", description: "Can save technician-built job estimate plans from a job estimate service stop without full job update access.", category: "Operations"),
        PermissionModel(id: "74", name: "Send Field Job Estimates", description: "Can send a job estimate from field workflows after the plan is ready.", category: "Operations"),
        PermissionModel(id: "200", name: "Management", description: "", category: "Operations"),
        PermissionModel(id: "210", name: "Route Over View", description: "", category: "Management"),
        PermissionModel(id: "220", name: "Live Route Access", description: "", category: "Management"),
        PermissionModel(id: "230", name: "Routes", description: "", category: "Management"),
        PermissionModel(id: "232", name: "Create Routes", description: "", category: "Management"),
        PermissionModel(id: "234", name: "Update Routes", description: "", category: "Management"),
        PermissionModel(id: "236", name: "Delete Routes", description: "", category: "Management"),
        PermissionModel(id: "240", name: "ServiceStops", description: "", category: "Management"),
        PermissionModel(id: "242", name: "Create ServiceStops", description: "", category: "Management"),
        PermissionModel(id: "244", name: "Update ServiceStops", description: "", category: "Management"),
        PermissionModel(id: "246", name: "Delete ServiceStops", description: "", category: "Management"),
        PermissionModel(id: "250", name: "ServiceStops For Others", description: "", category: "Management"),
        PermissionModel(id: "252", name: "Create ServiceStops For Others", description: "", category: "Management"),
        PermissionModel(id: "254", name: "Update ServiceStops For Others", description: "", category: "Management"),
        PermissionModel(id: "256", name: "Delete ServiceStops For Others", description: "", category: "Management"),
        PermissionModel(id: "260", name: "CompanyUsers", description: "", category: "Management"),
        PermissionModel(id: "262", name: "Create CompanyUsers", description: "", category: "Management"),
        PermissionModel(id: "264", name: "Update CompanyUsers", description: "", category: "Management"),
        PermissionModel(id: "266", name: "Delete CompanyUsers", description: "", category: "Management"),
        PermissionModel(id: "280", name: "WorkLogs", description: "", category: "Management"),
        PermissionModel(id: "282", name: "Create WorkLogs", description: "", category: "Management"),
        PermissionModel(id: "284", name: "Update WorkLogs", description: "", category: "Management"),
        PermissionModel(id: "286", name: "Delete WorkLogs", description: "", category: "Management"),
        PermissionModel(id: "290", name: "Fleet", description: "", category: "Management"),
        PermissionModel(id: "292", name: "Create Fleet", description: "", category: "Management"),
        PermissionModel(id: "294", name: "Update Fleet", description: "", category: "Management"),
        PermissionModel(id: "296", name: "Delete Fleet", description: "", category: "Management"),
        PermissionModel(id: "300", name: "Company Inbox", description: "Read and reply as the company in company-visible conversations, including threads you did not join.", category: "Management"),
        PermissionModel(id: "302", name: "View Messages", description: "Open company conversations you participate in.", category: "Management"),
        PermissionModel(id: "312", name: "View Todo List", description: "Open your assigned tasks and shared todo boards.", category: "Management"),
        PermissionModel(id: "310", name: "Manage Todo Boards", description: "Can manage membership and settings for todo boards they belong to.", category: "Management"),
        PermissionModel(id: "320", name: "Offered Work", description: "Can open the offered work board.", category: "Management"),
        PermissionModel(id: "322", name: "Create Offered Work", description: "Can offer their own routes, route stops, or one-off work to a board or direct technician.", category: "Management"),
        PermissionModel(id: "324", name: "Update Offered Work", description: "Can post work on behalf of another technician and manage work offer details.", category: "Management"),
        PermissionModel(id: "326", name: "Split Offered Work", description: "Can break route coverage into partial route or individual-stop offers.", category: "Management"),
        PermissionModel(id: "328", name: "Incentivize Offered Work", description: "Can add flat-rate or percentage incentives to work offers.", category: "Management"),
        PermissionModel(id: "330", name: "Approve Offered Work", description: "Can approve work offers or accepted coverage when company settings require approval.", category: "Management"),
        PermissionModel(id: "332", name: "View All Offered Work", description: "Can view every direct offer, board post, route coverage offer, and incentive.", category: "Management"),
        PermissionModel(id: "334", name: "Accept Offered Work", description: "Can claim eligible board posts and direct work offers.", category: "Management"),
        PermissionModel(id: "400", name: "View Sales and Billing", description: "View the Sales Dashboard, invoices, payment history, billing subscriptions, service catalog, and accounting.", category: "Finance"),
        PermissionModel(id: "404", name: "Manage Customer Billing", description: "Includes Sales and Billing visibility. Manage customer invoices, payments, subscriptions, service agreements, and the service catalog.", category: "Finance"),
        PermissionModel(id: "410", name: "Finished Jobs", description: "View the finished jobs billing queue. Jobs access opens full job details.", category: "Finance"),
        PermissionModel(id: "412", name: "Create Finished Jobs", description: "", category: "Finance"),
        PermissionModel(id: "414", name: "Update Finished Jobs", description: "", category: "Finance"),
        PermissionModel(id: "416", name: "Delete Finished Jobs", description: "", category: "Finance"),
        PermissionModel(id: "420", name: "Payroll Information", description: "View Payroll, Payroll Setup, pay statements, technician pay line items, and PNL Viewer.", category: "Finance"),
        PermissionModel(id: "424", name: "Manage Payroll", description: "Includes Payroll and PNL Viewer access. Approve payroll, manage rates, and decide technician pay requests.", category: "Finance"),
        PermissionModel(id: "430", name: "Service Agreements", description: "Can view service agreements.", category: "Finance"),
        PermissionModel(id: "432", name: "Create Service Agreements", description: "Can create service agreements.", category: "Finance"),
        PermissionModel(id: "434", name: "Update Service Agreements", description: "Can edit service agreements.", category: "Finance"),
        PermissionModel(id: "436", name: "Delete Service Agreements", description: "Can delete service agreements.", category: "Finance"),
        PermissionModel(id: "438", name: "Send Service Agreements", description: "Can send service agreements to customers.", category: "Finance"),
        PermissionModel(id: "600", name: "Vendors and Contracts", description: "Open vendor and legacy contract pages.", category: "Finance"),
        PermissionModel(id: "610", name: "Leads", description: "", category: "Marketing"),
        PermissionModel(id: "612", name: "Respond Leads", description: "", category: "Marketing"),
        PermissionModel(id: "614", name: "Update Leads", description: "", category: "Marketing"),
        PermissionModel(id: "616", name: "Delete Leads", description: "", category: "Marketing"),
        PermissionModel(id: "620", name: "Estimates", description: "Open Estimates and Initial Estimates.", category: "Finance"),
        PermissionModel(id: "622", name: "Respond Estimates", description: "", category: "Finance"),
        PermissionModel(id: "624", name: "Update Estimates", description: "", category: "Finance"),
        PermissionModel(id: "626", name: "Delete Estimates", description: "", category: "Finance"),
        PermissionModel(id: "627", name: "Recommend Initial Survey Price", description: "Can save a technician's recommended service agreement price from an initial survey service stop.", category: "Marketing"),
        PermissionModel(id: "628", name: "Send Service Agreements From Field", description: "Can create and send a service agreement from an initial survey in the field.", category: "Finance"),
        PermissionModel(id: "640", name: "View Public Page Settings", description: "Open the company public-page workspace.", category: "Marketing"),
        PermissionModel(id: "630", name: "Pipeline", description: "Can view the customer onboarding pipeline.", category: "Marketing"),
        PermissionModel(id: "632", name: "Create Pipeline", description: "Can sync leads and customers into the pipeline and add manual pipeline rows.", category: "Marketing"),
        PermissionModel(id: "634", name: "Update Pipeline", description: "Can update pipeline notes, manual signoffs, statuses, lead sources, and pipeline settings.", category: "Marketing"),
        PermissionModel(id: "800", name: "Settings", description: "", category: "Settings"),
        PermissionModel(id: "810", name: "Company Information", description: "", category: "Settings"),
        PermissionModel(id: "812", name: "Create Company Information", description: "", category: "Settings"),
        PermissionModel(id: "814", name: "Update Company Information", description: "", category: "Settings"),
        PermissionModel(id: "816", name: "Delete Company Information", description: "", category: "Settings"),
        PermissionModel(id: "820", name: "Task Groups", description: "", category: "Settings"),
        PermissionModel(id: "822", name: "Create Task Groups", description: "", category: "Settings"),
        PermissionModel(id: "824", name: "Update Task Groups", description: "", category: "Settings"),
        PermissionModel(id: "826", name: "Delete Task Groups", description: "", category: "Settings"),
        PermissionModel(id: "830", name: "Email Configuration", description: "", category: "Settings"),
        PermissionModel(id: "832", name: "Create Email Configuration", description: "", category: "Settings"),
        PermissionModel(id: "834", name: "Update Email Configuration", description: "", category: "Settings"),
        PermissionModel(id: "836", name: "Delete Email Configuration", description: "", category: "Settings"),
        PermissionModel(id: "840", name: "Readings and Dosages", description: "", category: "Settings"),
        PermissionModel(id: "842", name: "Create Readings and Dosages", description: "", category: "Settings"),
        PermissionModel(id: "844", name: "Update Readings and Dosages", description: "", category: "Settings"),
        PermissionModel(id: "846", name: "Delete Readings and Dosages", description: "", category: "Settings"),
        PermissionModel(id: "850", name: "Product Catalog and Vendor Items", description: "Open the Product Catalog and Vendor Items.", category: "Finance"),
        PermissionModel(id: "852", name: "Create Vendor Items", description: "", category: "Finance"),
        PermissionModel(id: "854", name: "Update Vendor Items", description: "", category: "Finance"),
        PermissionModel(id: "856", name: "Delete Vendor Items", description: "", category: "Finance"),
        PermissionModel(id: "860", name: "User Roles", description: "", category: "Settings"),
        PermissionModel(id: "862", name: "Create User Roles", description: "", category: "Settings"),
        PermissionModel(id: "864", name: "Update User Roles", description: "", category: "Settings"),
        PermissionModel(id: "866", name: "Delete User Roles", description: "", category: "Settings"),
        PermissionModel(id: "870", name: "Reports", description: "", category: "Management"),
        PermissionModel(id: "872", name: "Create Reports", description: "", category: "Management"),
        PermissionModel(id: "874", name: "Update Reports", description: "", category: "Management"),
        PermissionModel(id: "876", name: "Delete Reports", description: "", category: "Management"),
        PermissionModel(id: "880", name: "Terms Templates", description: "", category: "Settings"),
        PermissionModel(id: "882", name: "Create Terms Templates", description: "", category: "Settings"),
        PermissionModel(id: "884", name: "Update Terms Templates", description: "", category: "Settings"),
        PermissionModel(id: "886", name: "Delete Terms Templates", description: "", category: "Settings"),
        PermissionModel(id: "890", name: "Manage Subscriptions", description: "", category: "Settings"),
        PermissionModel(id: "892", name: "Create Manage Subscriptions", description: "", category: "Settings"),
        PermissionModel(id: "894", name: "Update Manage Subscriptions", description: "", category: "Settings"),
        PermissionModel(id: "896", name: "Delete Manage Subscriptions", description: "", category: "Settings"),
        PermissionModel(id: "900", name: "General Company Configuration", description: "Can manage general company setup and configuration tools.", category: "Settings"),
        PermissionModel(id: "910", name: "Data Uploads", description: "Can access company data import and upload tools.", category: "Settings"),
    ]
    var permissionIds: [String] { standrdPermissions.map(\.id) }
    func getPermissionsByIdList(ids:[String]){
        var list:[PermissionModel] = []
        for permission in standrdPermissions {
            let permissionId = permission.id
            if ids.contains(permissionId){
                list.append(permission)
            }
        }
        
        self.permissionList = list
    }
    let oldPermission: [PermissionModel] = [
        PermissionModel(
            id: "1",
            name: "add user roles",
            description: "",
            category: "User"
        ),
        PermissionModel(
            id: "2",
            name: "manage user permissions",
            description: "",
            category: "User"
        ),
        PermissionModel(
            id: "3",
            name: "add customers",
            description: "",
            category: "Operations"
        ),
        PermissionModel(
            id: "16",
            name: "EDIT CUSTOMERS",
            description: "",
            category: "Operations"
        ),
        
        PermissionModel(
            id: "4",
            name: "ADD SERVICE STOPS FOR SELF",
            description: "",
            category: "Operations"
        ),
        PermissionModel(
            id: "5",
            name: "ADD SERVICE STOPS FOR OTHERS",
            description: "",
            category: "Operations"
        ),
        PermissionModel(
            id: "8",
            name: "FIRE USERS",
            description: "",
            category: "User"
        ),
        PermissionModel(
            id: "9",
            name: "INVITE USERS",
            description: "",
            category: "User"
        ),
        PermissionModel(
            id: "10",
            name: "MOVE SERVICE STOPS",
            description: "",
            category: "Operations"
        ),
        PermissionModel(
            id: "11",
            name: "VIEW OPERATIONS",
            description: "",
            category: "Operations"
        ),
        PermissionModel(
            id: "12",
            name: "VIEW ROUTE",
            description: "",
            category: "Operations"
        ),
        PermissionModel(
            id: "13",
            name: "VIEW FINANCE",
            description: "",
            category: "Finance"
        ),
        PermissionModel(
            id: "6",
            name: "VIEW SETTINGS",
            description: "",
            category: "Inventory"
        ),
        PermissionModel(
            id: "7",
            name: "VIEW MANAGEMENT",
            description: "",
            category: "Administration"
        ),
        PermissionModel(
            id: "14",
            name: "VIEW",
            description: "",
            category: "Administration"
        ),
        PermissionModel(
            id: "15",
            name: "MANAGE USER ROLES",
            description: "",
            category: "Administration"
        ),
        PermissionModel(
            id: "17",
            name: "MANAGE COMPANY SUBSCRIPTIONS",
            description: "",
            category: "Administration"
        ),
        PermissionModel(
            id: "18",
            name: "View Customers",
            description: "",
            category: "Operations"
        ),

    ]

}
