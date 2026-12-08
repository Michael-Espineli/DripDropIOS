import FirebaseAuth
import Foundation
import SwiftUI

@MainActor
final class RedeemInviteCodeViewModel: ObservableObject {
    @Published var email = ""
    @Published var password = ""
    @Published var confirmPassword = ""
    @Published var inviteCode = ""
    @Published var usesExistingAccount = false
    @Published var isLoading = false
    @Published private(set) var awaitingVerification = false
    @Published private(set) var hasAuthenticatedInvite = false

    private var pendingInviteCode: String?
    private var pendingUserId: String?
    private var acceptedCompanyId: String?

    var normalizedEmail: String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    var code: String {
        inviteCode.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func continueWithInvite(alreadySignedIn: Bool) async throws -> String? {
        if let acceptedCompanyId { return acceptedCompanyId }
        if pendingInviteCode == nil {
            let invitedEmail = alreadySignedIn ? Auth.auth().currentUser?.email ?? "" : normalizedEmail
            let match = try await FunctionsManager.shared.technicianWorkflow("checkCompanyInviteCode", payload: [
                "inviteId": code, "email": invitedEmail
            ])
            guard match["matched"] as? Bool == true else { throw FireBaseRead.unableToRead }

            if !alreadySignedIn {
                if usesExistingAccount {
                    try await AuthenticationManager.shared.signInUser(email: invitedEmail, password: password)
                } else {
                    try await AuthenticationManager.shared.createUser(email: invitedEmail, password: password)
                }
            }
            pendingUserId = Auth.auth().currentUser?.uid
            pendingInviteCode = code
            hasAuthenticatedInvite = true
            password = ""
            confirmPassword = ""
        }

        guard let user = Auth.auth().currentUser, user.uid == pendingUserId, let pendingInviteCode else {
            throw URLError(.userAuthenticationRequired)
        }
        try await user.reload()
        if !user.isEmailVerified {
            if !awaitingVerification {
                awaitingVerification = true
                try await user.sendEmailVerification()
            }
            return nil
        }

        let companyId = try await FunctionsManager.shared.acceptTechInvite(
            inviteId: pendingInviteCode, userId: user.uid, selectCompany: true
        )
        acceptedCompanyId = companyId
        return companyId
    }

    func resendVerification() async throws {
        guard let user = Auth.auth().currentUser else { throw URLError(.userAuthenticationRequired) }
        try await user.sendEmailVerification()
    }
}
