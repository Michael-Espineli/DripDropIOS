//
//  TechSignUpView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 12/12/23.
//


import SwiftUI

struct TechSignUpView: View {
    private let dataService: any ProductionDataServiceProtocol
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var VM: AuthenticationViewModel

    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var errorMessage: String?
    @State private var isLoading = false

    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
        _VM = StateObject(wrappedValue: AuthenticationViewModel(dataService: dataService))
    }

    var body: some View {
        SignUpPage(title: "Create Individual Account", systemImage: "person.badge.plus") {
            WorkspacePanel(title: "Account Information", systemImage: "person.text.rectangle") {
                WorkspaceEditField(title: "First Name") {
                    TextField("First name", text: $firstName).textContentType(.givenName)
                }
                WorkspaceEditField(title: "Last Name") {
                    TextField("Last name", text: $lastName).textContentType(.familyName)
                }
                WorkspaceEditField(title: "Email") {
                    TextField("Email address", text: $email)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                WorkspaceEditField(title: "Password") {
                    SecureField("Password", text: $password).textContentType(.newPassword)
                }
                WorkspaceEditField(title: "Confirm Password") {
                    SecureField("Confirm password", text: $confirmPassword).textContentType(.newPassword)
                }
                if !confirmPassword.isEmpty, password != confirmPassword {
                    Text("Passwords must match.")
                        .font(.caption)
                        .foregroundStyle(Color.poolRed)
                }
            }

            NavigationLink {
                SignInView(dataService: dataService)
            } label: {
                WorkspaceSettingsRow(title: "Sign In", systemImage: "person.crop.circle",
                                     subtitle: "Use your existing Drip Drop account.")
            }
            .buttonStyle(.plain)

            NavigationLink {
                RedeemInviteCode(dataService: dataService)
            } label: {
                WorkspaceSettingsRow(title: "Redeem Invite Code", systemImage: "ticket")
            }
            .buttonStyle(.plain)
        }
        .disabled(isLoading)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar {
                Button {
                    Task { await createAccount() }
                } label: {
                    if isLoading {
                        HStack {
                            ProgressView().tint(.white)
                            Text("Creating Account…")
                        }
                    } else {
                        Label("Create Account", systemImage: "person.badge.plus")
                    }
                }
                .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                .disabled(!canSubmit)
            }
        }
        .navigationBarBackButtonHidden(isLoading)
        .alert("Unable to Create Account", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var canSubmit: Bool {
        !isLoading && !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !lastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !password.isEmpty && password == confirmPassword
    }

    @MainActor
    private func createAccount() async {
        guard canSubmit else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            try await VM.signUpWithEmailWithOutInviteCode(
                email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password,
                firstName: firstName.trimmingCharacters(in: .whitespacesAndNewlines),
                lastName: lastName.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            masterDataManager.showSignInView = false
        } catch {
            errorMessage = error.userFacingMessage
        }
    }
}
