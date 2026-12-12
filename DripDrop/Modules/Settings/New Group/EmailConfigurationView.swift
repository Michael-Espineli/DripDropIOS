//
//  EmailConfigurationView.swift
//  DripDrop
//
//  Created by Michael Espineli on 9/26/24.
//

import SwiftUI
struct EmailConfigurationView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var viewModel: EmailConfigurationViewModel
    @State private var errorMessage: String?

    init(dataService: any ProductionDataServiceProtocol) {
        _viewModel = StateObject(wrappedValue: EmailConfigurationViewModel(dataService: dataService))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                WorkspaceIdentityHeader(
                    title: "Service Completion Emails",
                    eyebrow: "Email Configuration",
                    subtitle: "Choose when to send a recap and what it includes for each service type.",
                    systemImage: "envelope"
                )

                if viewModel.isLoading {
                    ProgressView("Updating email settings…")
                }

                replyToSettings

                if viewModel.verifiedReplyToInbox != nil {
                    ForEach(ServiceStopCategory.allCases) { category in
                        categorySettingsRow(for: category)
                    }

                    if viewModel.hasAnyCategoryEmailOn {
                        customerList
                    }
                }
            }
            .disabled(viewModel.isLoading)
            .padding(14)
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .background(Color.listColor.ignoresSafeArea())
        .navigationTitle("Email Configuration")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if viewModel.hasChanges {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Undo") { viewModel.resetChanges() }
                        .disabled(viewModel.isLoading)

                    Button("Save") {
                        Task {
                            await updateSettings(error: "Could not save email settings.") { companyID in
                                try await viewModel.saveChanges(companyId: companyID)
                                viewModel.checkChanges()
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(viewModel.isLoading)
                }
            }
        }
        .task(id: masterDataManager.currentCompany?.id) {
            await updateSettings(error: "Could not load email settings.") { companyID in
                try await viewModel.onLoad(companyId: companyID)
            }
        }
        .alert("Email Configuration", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var replyToSettings: some View {
        WorkspacePanel(title: viewModel.verifiedReplyToInbox == nil ? "Verify your company email with SendGrid" : "Company sender", systemImage: "envelope.badge") {
            Text(viewModel.verifiedReplyToInbox == nil
                 ? "This address sends company emails and receives customer replies. Verify it to unlock email settings."
                 : "This address sends company emails and receives customer replies.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if viewModel.verifiedReplyToInbox != nil {
                Toggle("Send customer emails", isOn: $viewModel.emailIsOn)
                    .onChange(of: viewModel.emailIsOn) { _, _ in viewModel.checkChanges() }
            }

            if let inbox = viewModel.verifiedReplyToInbox {
                Text("Verified sender and reply-to: \(inbox)")
                    .font(.footnote)
                if viewModel.changingSender {
                    Text("Customer emails and replies keep using \(inbox) until you verify the new address.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else if inbox != viewModel.verificationTestInbox {
                    Button("Change company email") { viewModel.startSenderChange() }
                }
            }
            if !viewModel.verificationTestInbox.isEmpty {
                Text("Development uses \(viewModel.verificationTestInbox) for email verification and test delivery.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if viewModel.verifiedReplyToInbox == nil || viewModel.changingSender {
                senderVerificationFields
            }
        }
    }

    @ViewBuilder
    private var senderVerificationFields: some View {
        emailField(viewModel.changingSender ? "New company email address" : "Company email address") {
            TextField("office@example.com", text: $viewModel.replyToEmail)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(viewModel.verificationChallengeId != nil || viewModel.sendGridPending || !viewModel.verificationTestInbox.isEmpty)
        }
        let draft = viewModel.replyToEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        if !draft.isEmpty && draft != viewModel.verifiedReplyToInbox {
            let hasCode = viewModel.verificationChallengeId != nil
            Button(hasCode ? "Resend code" : viewModel.sendGridPending ? "Check SendGrid and send inbox code" : "Start SendGrid verification") {
                verifyReplyToInbox(confirm: false, register: !viewModel.sendGridPending && !hasCode)
            }
        }
        if viewModel.sendGridPending {
            Text("Open the verification link in SendGrid’s email, then return here to request your inbox code.")
                .font(.footnote)
            Button("Resend SendGrid email") { verifyReplyToInbox(confirm: false, register: true) }
        }
        if viewModel.verificationChallengeId != nil {
            emailField("Code sent to \(draft)") {
                TextField("Six-digit code", text: $viewModel.verificationCode)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
            }
            Button(viewModel.changingSender ? "Verify and switch sender" : "Verify inbox and unlock settings") { verifyReplyToInbox(confirm: true) }
                .disabled(viewModel.verificationCode.count != 6)
        }
        if viewModel.changingSender || viewModel.verificationChallengeId != nil || viewModel.sendGridPending {
            Button(viewModel.changingSender ? "Cancel address change" : "Use a different address") {
                Task {
                    await updateSettings(error: "Could not cancel sender verification.") { companyId in
                        try await viewModel.cancelSenderChange(companyId: companyId)
                    }
                }
            }
        }
    }

    private func verifyReplyToInbox(confirm: Bool, register: Bool = false) {
        guard let companyId = masterDataManager.currentCompany?.id else { return }
        Task {
            do {
                try await viewModel.verifyReplyToInbox(companyId: companyId, confirm: confirm, register: register)
            } catch {
                if !Task.isCancelled && masterDataManager.currentCompany?.id == companyId {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func categorySettingsRow(for category: ServiceStopCategory) -> some View {
        WorkspacePanel(title: category.title, systemImage: category.systemImage) {
            Toggle("Send Email When Finished", isOn: categoryBinding(for: category, keyPath: \.sendEmailOnFinish))
                .toggleStyle(.switch)

            Toggle("Require Photo to Finish", isOn: categoryBinding(for: category, keyPath: \.requirePhotoOnFinish))
                .toggleStyle(.switch)

            Divider()

            emailField("Subject") {
                TextField("Subject", text: categoryBinding(for: category, keyPath: \.emailSubject))
            }

            emailField("Body") {
                TextField("Body", text: categoryBinding(for: category, keyPath: \.emailBody), axis: .vertical)
                    .lineLimit(3...8)
            }

            emailField("Footer") {
                TextField("Footer", text: categoryBinding(for: category, keyPath: \.emailFooter), axis: .vertical)
                    .lineLimit(2...5)
            }
        }
    }

    private func emailField<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.medium))
            content()
                .modifier(WorkspaceInputSurface())
        }
    }

    private func categoryBinding<Value>(
        for category: ServiceStopCategory,
        keyPath: WritableKeyPath<ServiceStopCategoryCompletionSettings, Value>
    ) -> Binding<Value> {
        Binding(
            get: { categorySetting(for: category)[keyPath: keyPath] },
            set: { newValue in
                var setting = categorySetting(for: category)
                setting[keyPath: keyPath] = newValue
                viewModel.categorySettings[category.rawValue] = setting
                viewModel.checkChanges()
            }
        )
    }

    private func categorySetting(for category: ServiceStopCategory) -> ServiceStopCategoryCompletionSettings {
        viewModel.categorySettings[category.rawValue] ?? .defaultSettings(for: category)
    }

    private var customerList: some View {
        WorkspacePanel(title: "Customer Recipients", systemImage: "person.2") {
            if viewModel.customers.isEmpty {
                Text("No active customers.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Toggle("All Customers", isOn: Binding(
                    get: { viewModel.allCustomersSelected },
                    set: { selected in
                        guard selected != viewModel.allCustomersSelected else { return }
                        Task {
                            await updateSettings(error: "Could not update customer recipients.") { companyID in
                                try await viewModel.updateAllCustomerEmailConfig(
                                    companyId: companyID,
                                    emailIsOn: viewModel.allCustomersSelected
                                )
                            }
                        }
                    }
                ))
                .fontWeight(.semibold)
                .toggleStyle(.switch)

                Divider()

                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(viewModel.customers) { customer in
                        customerToggle(customer)
                    }
                }
            }
        }
    }

    private func customerToggle(_ customer: Customer) -> some View {
        let personalName = "\(customer.firstName) \(customer.lastName)"
        let name = customer.displayAsCompany ? (customer.company ?? personalName) : personalName

        return Toggle(name, isOn: Binding(
            get: { configuration(for: customer)?.emailIsOn ?? false },
            set: { enabled in
                Task {
                    await updateSettings(error: "Could not update the recipient.") { companyID in
                        try await viewModel.updateCustomerConfig(
                            companyId: companyID,
                            customerEmailConfig: configuration(for: customer),
                            customer: customer,
                            emailIsOn: enabled
                        )
                    }
                }
            }
        ))
        .toggleStyle(.switch)
    }

    private func configuration(for customer: Customer) -> CustomerEmailConfiguration? {
        viewModel.customerConfigList.first { $0.customerId == customer.id }
    }

    @MainActor
    private func updateSettings(error failureMessage: String, operation: (String) async throws -> Void) async {
        guard let companyID = masterDataManager.currentCompany?.id else { return }

        do {
            try await operation(companyID)
        } catch {
            viewModel.isLoading = false
            if !Task.isCancelled { errorMessage = failureMessage }
        }
    }
}

#Preview {
    EmailConfigurationView(dataService: MockDataService())
}
