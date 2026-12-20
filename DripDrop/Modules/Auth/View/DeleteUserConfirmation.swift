import SwiftUI
import FirebaseFunctions

struct DeleteUserConfirmation: View {
    @Environment(\.dismiss) private var dismiss
    @State private var isSubmitting = false
    @State private var receipt: Receipt?
    @State private var errorMessage: String?

    private struct Receipt {
        let requestId: String
        let reviewDays: Int
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let receipt {
                        Label("Deletion requested", systemImage: "checkmark.circle")
                            .font(.headline)
                        Text("We’ll review your request within \(receipt.reviewDays) days and email you when deletion is complete.")
                        Text("Reference: \(receipt.requestId)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    } else {
                        Text("Request permanent deletion of your Drip Drop account and associated personal data. Records that must be retained, such as certain financial records, may be kept.")
                        if let errorMessage {
                            Text(errorMessage)
                                .foregroundStyle(.red)
                                .accessibilityAddTraits(.updatesFrequently)
                        }
                        Button(role: .destructive) {
                            Task { await submitRequest() }
                        } label: {
                            if isSubmitting {
                                ProgressView("Submitting request…")
                            } else {
                                Text("Request Account Deletion")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .disabled(isSubmitting)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Delete Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(receipt == nil ? "Cancel" : "Done") { dismiss() }
                        .disabled(isSubmitting)
                }
            }
        }
        .interactiveDismissDisabled(isSubmitting)
    }

    @MainActor
    private func submitRequest() async {
        guard !isSubmitting else { return }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            let response = try await FunctionsManager.shared.technicianWorkflow(
                "requestAccountDeletion", payload: ["confirm": true]
            )
            guard let requestId = response["requestId"] as? String, !requestId.isEmpty,
                  let reviewDays = response["reviewDays"] as? Int, reviewDays > 0 else {
                errorMessage = "We couldn’t confirm your request. Please try again."
                return
            }
            receipt = Receipt(requestId: requestId, reviewDays: reviewDays)
        } catch {
            let nsError = error as NSError
            if nsError.domain == FunctionsErrorDomain &&
                nsError.code == FunctionsErrorCode.unauthenticated.rawValue {
                errorMessage = "Sign in again, then request account deletion."
            } else {
                errorMessage = "We couldn’t confirm your request. Please try again."
            }
        }
    }
}

#Preview {
    DeleteUserConfirmation()
}
