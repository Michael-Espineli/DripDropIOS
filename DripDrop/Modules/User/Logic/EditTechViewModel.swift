//
//  EditTechViewModel.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 5/19/24.
//

import Foundation
@MainActor
final class EditTechViewModel:ObservableObject{
    
    let dataService:any ProductionDataServiceProtocol
    
    init(dataService:any ProductionDataServiceProtocol){
        self.dataService = dataService
    }
    
    @Published private(set) var roleList: [Role] = []
    @Published private(set) var user: DBUser? = nil

    func onFirstLoad(companyId: String, userId: String) async throws {
        async let profile: Void = loadProfile(userId: userId)
        try await loadRoles(companyId: companyId)
        await profile
    }

    func loadRoles(companyId: String) async throws {
        roleList = []
        let roles = try await dataService.getAllCompanyRoles(companyId: companyId)
        try Task.checkCancellation()
        roleList = roles.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func loadProfile(userId: String) async {
        guard !userId.isEmpty else { return }
        let profile = try? await dataService.getOneUser(userId: userId)
        guard !Task.isCancelled else { return }
        user = profile
    }
    func updateTech(user: DBUser,tech:DBUser) async throws{
    }
    func updateCompanyUser(
        companyId: String,
        user: CompanyUser,
        role: Role?,
        status: CompanyUserStatus,
        workerType: WorkerTypeEnum
    ) async throws -> CompanyUser {
        var updates: [String: String] = [:]
        if let role, user.roleId != role.id {
            updates["roleId"] = role.id
            updates["roleName"] = role.name
        }
        if user.status != status {
            updates["status"] = status.rawValue
        }
        if user.workerType != workerType {
            updates["workerType"] = workerType.rawValue
        }
        guard !updates.isEmpty else { return user }

        let saved = try await dataService.updateCompanyUserAccess(
            companyId: companyId,
            companyUserId: user.id,
            updates: updates
        )
        var updatedUser = user
        updatedUser.roleId = saved["roleId"] ?? user.roleId
        updatedUser.roleName = saved["roleName"] ?? user.roleName
        updatedUser.status = saved["status"].flatMap { CompanyUserStatus(rawValue: $0) } ?? user.status
        updatedUser.workerType = saved["workerType"].flatMap { WorkerTypeEnum(rawValue: $0) } ?? user.workerType
        return updatedUser
    }
}
