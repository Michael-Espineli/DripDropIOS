//
//  SignInView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 12/8/23.
//

import SwiftUI

struct SignInView: View {
    init(dataService:any ProductionDataServiceProtocol) {
        self.dataService = dataService
        _VM = StateObject(wrappedValue: AuthenticationViewModel(dataService: dataService))
    }

    private let dataService:any ProductionDataServiceProtocol

    @EnvironmentObject var masterDataManager : MasterDataManager
    @StateObject private var VM : AuthenticationViewModel

    @FocusState private var focusedField: SignInFormLabels?
    @State private var email:String = ""
    @State private var password:String = ""
    @State private var isSigningIn:Bool = false
    @State private var isSendingPasswordReset:Bool = false
    @State private var showAlertMessage:String = ""
    @State private var showAlert:Bool = false

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 14) {
                    header
                    signInCard
                    footerLinks
                }
                .frame(maxWidth: 430)
                .padding(.horizontal, 20)
                .padding(.vertical, 28)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationBarTitleDisplayMode(.inline)
        .alert(showAlertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) { }
        }
        .onSubmit {
            switch focusedField {
            case .userName, .email:
                focusedField = .password
            case .password:
                Task { await signIn() }
            case .companyName, .none:
                focusedField = .password
            }
        }
    }
}

private extension SignInView {
    var header: some View {
        WorkspaceCreateHeader(title: "Drip Drop", systemImage: "drop.fill")
    }

    var signInCard: some View {
        VStack(spacing: 14) {
            WorkspacePanel(title: "Company Sign In", systemImage: "person.crop.circle") {
                WorkspaceEditField(title: "Email") {
                    TextField("Email address", text: $email)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($focusedField, equals: .userName)
                }
                WorkspaceEditField(title: "Password") {
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                        .submitLabel(.go)
                        .focused($focusedField, equals: .password)
                }

                Button {
                    Task { await sendPasswordReset() }
                } label: {
                    Text(isSendingPasswordReset ? "Sending reset email…" : "Forgot your password?")
                        .font(.subheadline.weight(.semibold))
                }
                .disabled(isSendingPasswordReset)

                Button { Task { await signIn() } } label: {
                    if isSigningIn {
                        HStack {
                            ProgressView().tint(.white)
                            Text("Signing In…")
                        }
                    } else {
                        Label("Sign In", systemImage: "arrow.right.circle")
                    }
                }
                .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                .disabled(isSigningIn)
            }

            NavigationLink {
                IndustryTypePicker(dataService: dataService)
            } label: {
                WorkspaceSettingsRow(title: "Sign Up", systemImage: "person.badge.plus")
            }
            .buttonStyle(.plain)

            NavigationLink {
                RedeemInviteCode(dataService: dataService)
            } label: {
                WorkspaceSettingsRow(title: "Redeem Invite Code", systemImage: "ticket")
            }
            .buttonStyle(.plain)
        }
    }

    var footerLinks: some View {
        Text("Espineli L.L.C.")
            .font(.footnote)
            .foregroundStyle(Color(.secondaryLabel))
    }

    func signIn() async {
        guard !isSigningIn else { return }
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedEmail.isEmpty, !password.isEmpty else {
            showAlertMessage = "Please fill out both email and password."
            showAlert = true
            return
        }

        isSigningIn = true
        defer { isSigningIn = false }

        do {
            print("Attempting Sign in")
            try await VM.signInWithEmail(email: trimmedEmail, password: password)
            print("Signed in Successfully")
            let authDataResult = try AuthenticationManager.shared.getAuthenticatedUser()
            let user = try await DBUserManager.shared.getCurrentUser(userId: authDataResult.uid)
            masterDataManager.user = user
            masterDataManager.showSignInView = false
        } catch {
            password = ""
            try? VM.signOut()
            showAlertMessage = "Invalid email or password."
            showAlert = true
            print("Error >> \(error)")
        }
    }

    func sendPasswordReset() async {
        guard !isSendingPasswordReset else { return }
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedEmail.isEmpty else {
            showAlertMessage = "Enter your email address first."
            showAlert = true
            return
        }

        isSendingPasswordReset = true
        defer { isSendingPasswordReset = false }

        do {
            try await VM.sendPasswordReset(email: trimmedEmail)
            showAlertMessage = "Password reset email sent."
            showAlert = true
        } catch {
            showAlertMessage = "Unable to send reset email. Please check the email address and try again."
            showAlert = true
            print("Password reset error >> \(error)")
        }
    }
}

struct SignInView_Previews: PreviewProvider {
    static let dataService = MockDataService()

    static var previews: some View {
        NavigationStack {
            SignInView(dataService:dataService)
        }
    }
}
