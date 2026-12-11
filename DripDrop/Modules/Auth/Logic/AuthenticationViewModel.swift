//
//  AuthenticationViewModel.swift
//  Pool-Sec-Mac-V2
//
//  Created by Michael Espineli on 8/16/23.
//

import Foundation
import SwiftUI
import StripePaymentSheet
import FirebaseFunctions
import FirebaseFirestore

@MainActor
final class AuthenticationViewModel: ObservableObject{
    let dataService:any ProductionDataServiceProtocol
    init(dataService:any ProductionDataServiceProtocol){
        self.dataService = dataService
    }
    @Published private(set) var user: DBUser? = nil
    @Published private(set) var showSignIn: Bool = false
    @Published var isLoading: Bool = false
    @Published private(set) var companyUser: CompanyUser? = nil

    @Published private(set) var listOfCompanies: [Company] = []
    @Published private(set) var company: Company? = nil
    
    func onInitialLoad() async throws {
        self.isLoading = true
        self.showSignIn = true
        let authUser = try AuthenticationManager.shared.getAuthenticatedUser()
        print("  [AuthenticationViewModel][onInitialLoad] User Email >> \(String(describing: authUser.email))")
        print("  [AuthenticationViewModel][onInitialLoad] User Id >> \(String(describing: authUser.uid))")

        let user = try? await DBUserManager.shared.getOneUser(userId: authUser.uid)
        guard let user = user else {
            print("User is false")
            showSignIn = true
            self.isLoading = false
            throw FireBaseRead.unableToRead
        }
        self.user = user
        
        print("  [AuthenticationViewModel][onInitialLoad] User Name >> \(String(describing: user.firstName)) \(String(describing: user.lastName))")
        let accessList = try await UserAccessManager.shared.getAllUserAvailableCompanies(userId: user.id)
        print("  [AuthenticationViewModel][onInitialLoad] Received List of \(accessList.count) Companies available to Access")
        var listOfCompanies:[Company] = []
        for access in accessList{
            let company = try await CompanyManager.shared.getCompany(companyId: access.id)// access id is company id
            listOfCompanies.append(company)
        }
        print("  [AuthenticationViewModel][onInitialLoad] 1")
        self.listOfCompanies = listOfCompanies
        
        if listOfCompanies.count != 0 {
            if user.recentlySelectedCompany != "" {
                print("  [AuthenticationViewModel][onInitialLoad] User Recently Selected Company \(user.recentlySelectedCompany)")
                if let recentlySelectedCompany = listOfCompanies.first(where: {$0.id == user.recentlySelectedCompany}) {
                    print("  [AuthenticationViewModel][onInitialLoad] Using Recently Selected Company")
                        self.company = recentlySelectedCompany
                } else {
                    print("  [AuthenticationViewModel][onInitialLoad] Using First Company 1")
                    self.company = listOfCompanies.first
                }
            } else {
                print("  [AuthenticationViewModel][onInitialLoad] Do not automatically select company")
            }
        }
        
        print("  [AuthenticationViewModel][onInitialLoad] 2")
        if let company = self.company  {
            if user.id != "" || company.id != ""{
                let companyUser = try await CompanyUserManager.shared.getCompanyUserByDBUserId(companyId: company.id, userId: user.id)
                self.companyUser = companyUser
                self.showSignIn = false
                self.isLoading = false
            }
        } else {
            print("  [AuthenticationViewModel][onInitialLoad] Company is false")
            self.isLoading = false
        }
        
        print("  [AuthenticationViewModel][onInitialLoad] 3")
    }
    func signInWithEmail(email:String,password:String) async throws{
        _ = try await AuthenticationManager.shared.signInUser(email: email, password: password)
    }

    private var companySignupAccount: AuthDataResultModel?
    private let companySignupRequestId = UUID().uuidString

    func signUpWithEmailAndCreateCompany(
        email: String, password: String, firstName: String, lastName: String,
        company: String, address: Address, websiteURL: String, yelpURL: String,
        serviceZipCodes: [String], services: [String]
    ) async throws {
        let account: AuthDataResultModel
        if let pending = companySignupAccount, pending.email?.caseInsensitiveCompare(email) == .orderedSame,
           (try? AuthenticationManager.shared.getAuthenticatedUser().uid) == pending.uid {
            account = pending
        } else {
            account = try await AuthenticationManager.shared.createUser(email: email, password: password)
            companySignupAccount = account
        }

        let profile = DBUser(
            id: account.uid, email: account.email ?? email, photoUrl: nil, dateCreated: Date(),
            firstName: firstName, lastName: lastName, accountType: "Company", exp: 0,
            recentlySelectedCompany: ""
        )
        // Keep a successful prior provisioning attempt intact if its response was lost.
        let profileRef = Firestore.firestore().collection("users").document(account.uid)
        if !(try await profileRef.getDocument(source: .server)).exists {
            let fields = try Firestore.Encoder().encode(profile)
            try await profileRef.setData(fields)
        }

        let response = try await FunctionsManager.shared.technicianWorkflow("createCompanyAfterSignUp", payload: [
            "requestId": companySignupRequestId,
            "ownerId": account.uid,
            "ownerName": "\(firstName) \(lastName)",
            "companyName": company,
            "address": address.companyCreationFields,
            "websiteURL": websiteURL,
            "yelpURL": yelpURL,
            "email": account.email ?? email,
            "phoneNumber": "",
            "zipCodes": serviceZipCodes,
            "services": services,
            "selectCompany": true
        ])
        guard response["status"] as? String == "success",
              let companyId = response["companyId"] as? String, !companyId.isEmpty else {
            throw FireBaseRead.unableToRead
        }
    }

    func signUpWithEmailFromInviteCode(email:String,password:String,firstName:String,lastName:String,company:String,position:String,invite:Invite) async throws{
        let authDataResult = try await AuthenticationManager.shared.createUser(email: email, password: password)
        let userId = authDataResult.uid
        sleep(1)
        let user = DBUser(id: userId, email: authDataResult.email ?? "", photoUrl: "https://firebasestorage.googleapis.com/v0/b/the-pool-app-3e652.appspot.com/o/duck128.jpg?alt=media&token=549d29cd-0565-4fa4-a682-3e0816cd2fdb", dateCreated: Date(),firstName: firstName, lastName: lastName,accountType: "Technician", exp: 0,recentlySelectedCompany: "")
        
        try await DBUserManager.shared.createNewUser(user: user)

        print("User Created")
        let userAccess = UserAccess(id: invite.companyId, 
                                    companyId: invite.companyId,
                                    companyName: invite.companyName,
                                    roleId: invite.roleId,
                                    roleName: invite.roleName,
                                    dateCreated: Date())
        try await dataService.uploadUserAccess(userId: userId, companyId: invite.companyId, userAccess: userAccess)
        print("Created Company User Access")

        try await dataService.addCompanyUser(
            companyId: invite.companyId,
            companyUser: CompanyUser(
                id: UUID().uuidString,
                userId: userId,
                userName: firstName + " " + lastName,
                roleId: invite.roleId,
                roleName: invite.roleName,
                dateCreated: Date(),
                status: .active,
                workerType: .contractor
            )
        )
        print("User Access Created")
        try await dataService.markInviteAsAccepted(invite: invite)
        print("Invite Accepted")

        sleep(1)
    }
    func signUpWithEmailWithOutInviteCode(email:String,password:String,firstName:String,lastName:String) async throws{
        let authDataResult = try await AuthenticationManager.shared.createUser(email: email, password: password)
        print("[AuthenticationViewModel][signUpWithEmailWithOutInviteCode] 1")
        let userId = authDataResult.uid
        sleep(1)
        print("[AuthenticationViewModel][signUpWithEmailWithOutInviteCode] authDataResult.uid \(authDataResult.uid)")
        let dbUser = DBUser(
            id: userId,
            email: authDataResult.email ?? "",
            photoUrl: "https://firebasestorage.googleapis.com/v0/b/the-pool-app-3e652.appspot.com/o/duck128.jpg?alt=media&token=549d29cd-0565-4fa4-a682-3e0816cd2fdb",
            dateCreated: Date(),
            firstName: firstName,
            lastName: lastName,
            accountType: "Company",
            exp: 0,
            recentlySelectedCompany: ""
        )
        print("[AuthenticationViewModel][signUpWithEmailWithOutInviteCode] 2")
        
        try await dataService.createNewUser(user: dbUser)
        print("[AuthenticationViewModel][signUpWithEmailWithOutInviteCode] User Created")
        //There is no Invite
        //This Technician Has no access to any companies
    }
    func signOut() throws{
        try AuthenticationManager.shared.signOut()
    }
    
    func resetPassword() async throws {
        let user = try AuthenticationManager.shared.getAuthenticatedUser()
        guard let email = user.email else {
            print("Email is Optional")
            throw FireBasePublish.unableToPublish
        }
        if isValidEmail(email) {
            print("Is Valid Email")
            try await AuthenticationManager.shared.resetPassword(email: email)
        } else {
            print("Is Not Valid Email")
            throw FireBasePublish.unableToPublish
        }
    }

    func sendPasswordReset(email:String) async throws {
        if isValidEmail(email) {
            try await AuthenticationManager.shared.sendPasswordReset(email: email)
        } else {
            throw FireBasePublish.unableToPublish
        }
    }
    
    func updateEmail(email:String,confimationEmail:String) throws {
        if email != confimationEmail {
            throw FireBasePublish.unableToPublish
        }
        if isValidEmail(email) {
            try AuthenticationManager.shared.updateEmail(email: email)
        } else {
            print("Is Not Valid Email")
            throw FireBasePublish.unableToPublish
        }
    }
}
