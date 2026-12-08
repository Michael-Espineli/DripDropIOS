import SwiftUI

struct RedeemInviteCode: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var VM = RedeemInviteCodeViewModel()
    @State private var alertMessage = ""
    @State private var showingAlert = false

    private let dataService: any ProductionDataServiceProtocol

    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
    }

    var body: some View {
        SignUpPage(title: "Redeem Invite Code", systemImage: "ticket") {
            if VM.awaitingVerification {
                verificationCard
            } else if VM.hasAuthenticatedInvite {
                WorkspacePanel(title: "Invitation", systemImage: "envelope.open") {
                    Text("Continue to join the invited company.")
                        .font(.subheadline)
                }
            } else {
                codeCard
                if masterDataManager.showSignInView {
                    accountCard
                }
            }
        }
        .disabled(VM.isLoading)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: VM.isLoading ? nil : { dismiss() }) {
                Button { Task { await redeemInvite() } } label: {
                    if VM.isLoading {
                        HStack {
                            ProgressView().tint(.white)
                            Text("Working…")
                        }
                    } else {
                        Label(actionTitle, systemImage: "checkmark")
                    }
                }
                .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                .disabled(!canContinue)
            }
        }
        .interactiveDismissDisabled(VM.isLoading)
        .navigationBarBackButtonHidden(VM.isLoading)
        .alert(alertMessage, isPresented: $showingAlert) { Button("OK", role: .cancel) {} }
    }

    private var actionTitle: String {
        if VM.awaitingVerification { return "Continue" }
        if !masterDataManager.showSignInView { return "Accept Invite" }
        return VM.usesExistingAccount ? "Sign In and Accept" : "Create Account"
    }

    private var canContinue: Bool {
        guard !VM.isLoading, !VM.code.isEmpty else { return false }
        if VM.hasAuthenticatedInvite || !masterDataManager.showSignInView { return true }
        return !VM.normalizedEmail.isEmpty && !VM.password.isEmpty &&
            (VM.usesExistingAccount || passwordValidation.isValid)
    }

    private var passwordValidation: SignUpPasswordValidation {
        SignUpPasswordValidation(password: VM.password, confirmation: VM.confirmPassword)
    }

    private var codeCard: some View {
        WorkspacePanel(title: "Invite Code", systemImage: "key") {
            HStack {
                TextField("Enter invite code", text: $VM.inviteCode)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .modifier(WorkspaceInputSurface())
                PasteButton(payloadType: String.self) { strings in
                    if let pasted = strings.first { VM.inviteCode = pasted }
                }
            }
        }
    }

    private var accountCard: some View {
        WorkspacePanel(title: "Account Details", systemImage: "person.crop.rectangle") {
            Picker("Account", selection: $VM.usesExistingAccount) {
                Text("New Account").tag(false)
                Text("Existing Account").tag(true)
            }
            .pickerStyle(.segmented)

            WorkspaceEditField(title: "Invited Email") {
                TextField("Email address", text: $VM.email)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            WorkspaceEditField(title: "Password") {
                SecureField("Password", text: $VM.password)
                    .textContentType(VM.usesExistingAccount ? .password : .newPassword)
            }
            if !VM.usesExistingAccount {
                WorkspaceEditField(title: "Confirm Password") {
                    SecureField("Confirm password", text: $VM.confirmPassword).textContentType(.newPassword)
                }
                SignUpPasswordChecklist(validation: passwordValidation)
            }
        }
    }

    private var verificationCard: some View {
        WorkspacePanel(title: "Verify Your Email", systemImage: "envelope") {
            Text("Open the verification link in your invited email, then return here and tap Continue.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button("Resend Verification Email") {
                Task {
                    guard !VM.isLoading else { return }
                    VM.isLoading = true
                    defer { VM.isLoading = false }
                    do {
                        try await VM.resendVerification()
                        showMessage("Verification email sent.")
                    } catch {
                        showMessage(error.userFacingMessage)
                    }
                }
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle())
        }
    }

    private func redeemInvite() async {
        guard canContinue else { return }
        VM.isLoading = true
        defer { VM.isLoading = false }
        do {
            let alreadySignedIn = !masterDataManager.showSignInView
            let wasAwaitingVerification = VM.awaitingVerification
            guard let companyId = try await VM.continueWithInvite(alreadySignedIn: alreadySignedIn) else {
                if wasAwaitingVerification { showMessage("Your email is still unverified.") }
                return
            }
            if alreadySignedIn, let user = masterDataManager.user {
                let company = try await dataService.getCompany(companyId: companyId)
                let membership = try await dataService.getCompanyUserByDBUserId(companyId: companyId, userId: user.id)
                masterDataManager.companyUser = membership
                masterDataManager.currentCompany = company
                dismiss()
            } else {
                masterDataManager.showSignInView = false
            }
        } catch {
            showMessage(error.userFacingMessage)
        }
    }

    private func showMessage(_ text: String) {
        alertMessage = text
        showingAlert = true
    }
}
