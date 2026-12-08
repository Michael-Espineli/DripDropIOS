import SwiftUI

struct RedeemInviteCode: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager

    private let dataService: any ProductionDataServiceProtocol
    @StateObject private var VM: RedeemInviteCodeViewModel

    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
        _VM = StateObject(wrappedValue: RedeemInviteCodeViewModel(dataService: dataService))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "Redeem Invite Code", systemImage: "ticket")

                if let invite = VM.invite {
                    WorkspacePanel(title: "Invitation", systemImage: "envelope.open") {
                        WorkspaceDetailField(title: "Company", value: invite.companyName)
                        WorkspaceDetailField(title: "Role", value: invite.roleName)
                        WorkspaceDetailField(title: "Worker Type", value: invite.workerType.rawValue)
                    }
                    if !invite.currentUser { accountCard }
                    if masterDataManager.showSignInView {
                        NavigationLink {
                            SignInView(dataService: dataService)
                        } label: {
                            WorkspaceSettingsRow(title: "Sign In", systemImage: "person.crop.circle",
                                                 subtitle: "Use your existing Drip Drop account.")
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    codeCard
                }
            }
            .padding(14)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
            .disabled(VM.isLoading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: VM.isLoading ? nil : { dismiss() }) {
                Button { Task { await continueWithInvite() } } label: {
                    if VM.isLoading {
                        HStack {
                            ProgressView().tint(.white)
                            Text("Working…")
                        }
                    } else if let invite = VM.invite {
                        Label(invite.currentUser ? "Accept Invite" : "Create Account", systemImage: "checkmark")
                    } else {
                        Label("Find Invitation", systemImage: "magnifyingglass")
                    }
                }
                .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                .disabled(VM.isLoading || (VM.invite == nil && code.isEmpty))
            }
        }
        .interactiveDismissDisabled(VM.isLoading)
        .alert(VM.errorCode, isPresented: $VM.showAlert) {
            Button("OK", role: .cancel) {}
        }
        .onAppear { VM.loggedin = !masterDataManager.showSignInView }
    }

    private var code: String { VM.inviteCode.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var codeCard: some View {
        WorkspacePanel(title: "Invite Code", systemImage: "key") {
            HStack {
                TextField("Enter invite code", text: $VM.inviteCode)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { Task { await continueWithInvite() } }
                    .modifier(WorkspaceInputSurface())
                PasteButton(payloadType: String.self) { strings in
                    if let pasted = strings.first { VM.inviteCode = pasted }
                }
            }
        }
    }

    private var accountCard: some View {
        WorkspacePanel(title: "Account Details", systemImage: "person.crop.rectangle") {
            WorkspaceEditField(title: "First Name") { TextField("First name", text: $VM.firstName).textContentType(.givenName) }
            WorkspaceEditField(title: "Last Name") { TextField("Last name", text: $VM.lastName).textContentType(.familyName) }
            WorkspaceEditField(title: "Email") {
                TextField("Email address", text: $VM.email).keyboardType(.emailAddress)
                    .textContentType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
            }
            WorkspaceEditField(title: "Password") { SecureField("Password", text: $VM.password).textContentType(.newPassword) }
            WorkspaceEditField(title: "Confirm Password") { SecureField("Confirm password", text: $VM.confirmPassword).textContentType(.newPassword) }
            if !VM.confirmPassword.isEmpty, VM.password != VM.confirmPassword {
                Text("Passwords must match.").font(.caption).foregroundStyle(Color.poolRed)
            }
        }
    }

    private func continueWithInvite() async {
        guard !VM.isLoading else { return }
        VM.isLoading = true
        defer { VM.isLoading = false }
        do {
            if let invite = VM.invite {
                if invite.currentUser {
                    try await VM.joinCompanyWithInviteCode(invite: invite)
                } else {
                    guard !VM.password.isEmpty, VM.password == VM.confirmPassword else {
                        VM.errorCode = "Enter matching passwords."
                        VM.showAlert = true
                        return
                    }
                    try await VM.signUpWithEmailFromInviteCode(invite: invite)
                    VM.showAlert = false
                    masterDataManager.showSignInView = false
                }
            } else {
                guard !code.isEmpty else { return }
                try await VM.getSelectedInvite(inviteId: code)
                if let invite = VM.invite {
                    VM.firstName = invite.firstName
                    VM.lastName = invite.lastName
                    VM.company = invite.companyName
                    VM.companyId = invite.companyId
                    VM.email = invite.email
                } else if !VM.showAlert {
                    VM.errorCode = "Invalid Invite Code"
                    VM.showAlert = true
                }
            }
        } catch {
            VM.errorCode = error.userFacingMessage
            VM.showAlert = true
        }
    }
}
