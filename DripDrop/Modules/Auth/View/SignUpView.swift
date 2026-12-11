//
//  SignUpView.swift
//  ClientSide
//
//  Created by Michael Espineli on 11/30/23.
//

import SwiftUI

struct SignUpPage<Content: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: title, systemImage: systemImage)
                content
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SignUpPasswordValidation {
    let password: String
    let confirmation: String

    var hasMinimumLength: Bool { password.count >= 8 }

    var hasSpecialCharacter: Bool {
        password.rangeOfCharacter(from: CharacterSet(charactersIn: "!#@$^*()+=")) != nil
    }

    var matchesConfirmation: Bool { !password.isEmpty && password == confirmation }

    var isValid: Bool { hasMinimumLength && hasSpecialCharacter && matchesConfirmation }
}

struct SignUpPasswordChecklist: View {
    let validation: SignUpPasswordValidation

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            requirementRow("At least 8 characters", isMet: validation.hasMinimumLength)
            requirementRow("Contains a special character", isMet: validation.hasSpecialCharacter)
            requirementRow("Passwords match", isMet: validation.matchesConfirmation)
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(WorkspaceInputSurface())
    }

    private func requirementRow(_ title: String, isMet: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isMet ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isMet ? Color.green : Color.secondary)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(isMet ? Color.primary : Color.secondary)
                .accessibilityValue(isMet ? "Met" : "Not met")
        }
    }
}

struct SignUpView: View {
    init(dataService:any ProductionDataServiceProtocol, services:[String], serviceZipCodes:[String]) {
        self.authDataService = dataService
        _VM = StateObject(wrappedValue: AuthenticationViewModel(dataService: dataService))
        _serviceZipCodes = State(wrappedValue: serviceZipCodes)
        _services = State(wrappedValue: services)
    }

    private let authDataService:any ProductionDataServiceProtocol

    @EnvironmentObject var masterDataManager : MasterDataManager
    @StateObject private var VM : AuthenticationViewModel

    @State private var services:[String] = []
    @State private var serviceZipCodes:[String] = []

    @State private var email:String = ""
    @State private var password:String = ""
    @State private var confirmPassword:String = ""

    @State private var firstName:String = ""
    @State private var lastName:String = ""
    @State private var company:String = ""
    @State private var addressQuery = ""
    @State private var companyAddress: Address?
    @State private var websiteURL = ""
    @State private var yelpURL = ""
    @State private var showingAlert:Bool = false
    @State private var alertMessage:String = ""

    @State private var isLoading:Bool = false

    @State private var agreeToTerms:Bool = false
    @State private var agreeToPrivacyPolicy:Bool = false

    @FocusState private var focusedField: SignUpFormLabels?

    var body: some View {
        SignUpPage(title: "Create Company Account", systemImage: "building.2") {
            accountCard
            companyCard
            WorkspacePanel(title: "Terms & Privacy", systemImage: "doc.text") {
                agreements
            }
            accountLinks
        }
        .disabled(isLoading)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar {
                Button(action: submit) {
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
        .alert("Alert", isPresented:$showingAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(alertMessage)
        }
        .onSubmit {
            switch focusedField {
            case .firstName:
                focusedField = .lastName
            case .lastName:
                focusedField = .email
            case .companyName:
                focusedField = nil
            case .email:
                focusedField = .password
            case .password:
                focusedField = .confirmPassword
            case .confirmPassword:
                focusedField = .companyName
            case .none:
                focusedField = .firstName
            }
        }
    }
}

private extension SignUpView {
    var accountCard: some View {
        WorkspacePanel(title: "Account Information", systemImage: "person.text.rectangle") {
            nameFields

            signUpTextField(
                placeholder: "Email address",
                text: $email,
                focusedValue: .email,
                keyboardType: .emailAddress,
                textContentType: .emailAddress,
                submitLabel: .next
            )

            signUpSecureField(
                placeholder: "Password (8+ characters)",
                text: $password,
                focusedValue: .password,
                submitLabel: .next
            )

            signUpSecureField(
                placeholder: "Confirm Password",
                text: $confirmPassword,
                focusedValue: .confirmPassword,
                submitLabel: .next
            )
            SignUpPasswordChecklist(validation: passwordValidation)
        }
    }

    var companyCard: some View {
        WorkspacePanel(title: "Company Details", systemImage: "building.2") {
            WorkspaceEditField(title: "Company Name") {
                TextField("Company name", text: $company)
                    .textContentType(.organizationName)
                    .textInputAutocapitalization(.words)
                    .focused($focusedField, equals: .companyName)
            }
            AddressAutocompleteView(text: $addressQuery, selectedAddress: $companyAddress,
                                    placeholder: "Search company address", horizontalInset: 0, clearsSelectionOnEdit: true)
                .zIndex(1)
            companyURLField("Website URL (Optional)", text: $websiteURL)
            companyURLField("Yelp URL (Optional)", text: $yelpURL)
        }
    }

    func companyURLField(_ title: String, text: Binding<String>) -> some View {
        WorkspaceEditField(title: title) {
            TextField("https://", text: text)
                .accessibilityLabel(title)
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }

    var accountLinks: some View {
        VStack(spacing: 10) {
            NavigationLink {
                SignInView(dataService: authDataService)
            } label: {
                WorkspaceSettingsRow(title: "Sign In", systemImage: "person.crop.circle",
                                     subtitle: "Use your existing Drip Drop account.")
            }
            .buttonStyle(.plain)

            NavigationLink {
                RedeemInviteCode(dataService: authDataService)
            } label: {
                WorkspaceSettingsRow(title: "Redeem Invite Code", systemImage: "ticket")
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    var nameFields: some View {
        if UIDevice.isIPhone {
            VStack(spacing: 16) {
                signUpTextField(
                    placeholder: "First Name",
                    text: $firstName,
                    focusedValue: .firstName,
                    textContentType: .givenName,
                    submitLabel: .next
                )

                signUpTextField(
                    placeholder: "Last Name",
                    text: $lastName,
                    focusedValue: .lastName,
                    textContentType: .familyName,
                    submitLabel: .next
                )
            }
        } else {
            HStack(spacing: 14) {
                signUpTextField(
                    placeholder: "First Name",
                    text: $firstName,
                    focusedValue: .firstName,
                    textContentType: .givenName,
                    submitLabel: .next
                )

                signUpTextField(
                    placeholder: "Last Name",
                    text: $lastName,
                    focusedValue: .lastName,
                    textContentType: .familyName,
                    submitLabel: .next
                )
            }
        }
    }

    var agreements: some View {
        VStack(alignment: .leading, spacing: 12) {
            agreementRow(
                isSelected: $agreeToPrivacyPolicy,
                title: "Privacy Policy",
                url: "https://dripdrop-poolapp.com/PrivacyPolicy"
            )

            agreementRow(
                isSelected: $agreeToTerms,
                title: "Terms and Conditions",
                url: "https://dripdrop-poolapp.com/TermsAndConditions"
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    func signUpTextField(
        placeholder:String,
        text:Binding<String>,
        focusedValue:SignUpFormLabels,
        keyboardType:UIKeyboardType = .default,
        textContentType:UITextContentType? = nil,
        submitLabel:SubmitLabel
    ) -> some View {
        WorkspaceEditField(title: placeholder) {
            TextField(placeholder, text: text)
                .keyboardType(keyboardType)
                .textContentType(textContentType)
                .textInputAutocapitalization(keyboardType == .emailAddress ? .never : .words)
                .autocorrectionDisabled(keyboardType == .emailAddress)
                .submitLabel(submitLabel)
                .focused($focusedField, equals: focusedValue)
        }
    }

    func signUpSecureField(
        placeholder:String,
        text:Binding<String>,
        focusedValue:SignUpFormLabels,
        submitLabel:SubmitLabel
    ) -> some View {
        WorkspaceEditField(title: placeholder) {
            SecureField(placeholder, text: text)
                .textContentType(.newPassword)
                .submitLabel(submitLabel)
                .focused($focusedField, equals: focusedValue)
        }
    }

    func agreementRow(isSelected:Binding<Bool>, title:String, url:String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("I agree to the \(title)", isOn: isSelected)
                .font(.subheadline)
            if let url = URL(string: url) {
                Link("Read the \(title)", destination: url)
                    .font(.caption)
            }
        }
    }

    var passwordValidation: SignUpPasswordValidation {
        SignUpPasswordValidation(password: password, confirmation: confirmPassword)
    }

    var canSubmit: Bool {
        passwordValidation.isValid &&
        agreeToTerms &&
        agreeToPrivacyPolicy &&
        !isLoading
    }

    func submit() {
        guard !isLoading else { return }
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedFirstName = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLastName = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCompany = company.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedEmail.isEmpty {
            showAlert("Please enter your email address.")
            return
        }

        if password.isEmpty {
            showAlert("Please enter a password.")
            return
        }

        if !passwordValidation.hasMinimumLength {
            showAlert("Password must be at least 8 characters long.")
            return
        }

        if !passwordValidation.hasSpecialCharacter {
            showAlert("Password must contain a special character.")
            return
        }

        if !passwordValidation.matchesConfirmation {
            showAlert("Passwords do not match.")
            return
        }

        if trimmedFirstName.isEmpty {
            showAlert("Please enter your first name.")
            return
        }

        if trimmedLastName.isEmpty {
            showAlert("Please enter your last name.")
            return
        }

        if trimmedCompany.isEmpty {
            showAlert("Please enter your company name.")
            return
        }

        guard let companyAddress, companyAddress.isCompleteCompanyAddress else {
            showAlert("Select a complete company address from the search results.")
            return
        }

        if !agreeToTerms {
            showAlert("Please agree to the Terms and Conditions.")
            return
        }

        if !agreeToPrivacyPolicy {
            showAlert("Please agree to the Privacy Policy.")
            return
        }

        focusedField = nil
        isLoading = true
        Task {
            defer { isLoading = false }
            do {
                try await VM.signUpWithEmailAndCreateCompany(
                    email: trimmedEmail,
                    password: password,
                    firstName: trimmedFirstName,
                    lastName: trimmedLastName,
                    company: trimmedCompany,
                    address: companyAddress,
                    websiteURL: websiteURL.trimmingCharacters(in: .whitespacesAndNewlines),
                    yelpURL: yelpURL.trimmingCharacters(in: .whitespacesAndNewlines),
                    serviceZipCodes: serviceZipCodes,
                    services: services
                )

                masterDataManager.showSignInView = false
            } catch {
                print("Sign Up View Error")
                print(error)
                showAlert(error.userFacingMessage)
            }
        }
    }

    func showAlert(_ message:String) {
        alertMessage = message
        showingAlert = true
    }
}
