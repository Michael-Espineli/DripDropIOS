import SwiftUI

struct MangeStripeSubscriptionsView: View {
    let dataService: any ProductionDataServiceProtocol

    @EnvironmentObject private var masterDataManager: MasterDataManager
    @State private var subscription: CompanySubscription?
    @State private var isLoading = false
    @State private var loadFailed = false

    var body: some View {
        ScrollView {
            WorkspacePanel(title: "Drip Drop Plan", systemImage: "creditcard") {
                if let company = masterDataManager.currentCompany {
                    WorkspaceDetailField(title: "Plan", value: subscription?.name.rawValue ?? company.accountType.rawValue)
                    if let subscription {
                        WorkspaceDetailField(
                            title: "Status",
                            value: subscription.status.replacingOccurrences(of: "_", with: " ").capitalized
                        )
                        if let end = subscription.currentPeriodEnd {
                            WorkspaceDetailField(title: "Current Period Ends", value: end.formatted(date: .abbreviated, time: .omitted))
                        }
                    }
                    if isLoading {
                        ProgressView("Loading plan details…")
                    } else if loadFailed {
                        Text("Additional plan details couldn’t be loaded.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Select a company to view its plan.")
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .background(Color.listColor.ignoresSafeArea())
        .navigationTitle("Subscription")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: masterDataManager.currentCompany?.id) {
            await loadPlan()
        }
    }

    @MainActor
    private func loadPlan() async {
        subscription = nil
        loadFailed = false
        guard let companyId = masterDataManager.currentCompany?.id else {
            isLoading = false
            return
        }
        isLoading = true

        do {
            let result = try await dataService.getCompanySubscription(companyId: companyId)
            guard !Task.isCancelled, masterDataManager.currentCompany?.id == companyId else { return }
            subscription = result
        } catch {
            guard !Task.isCancelled, masterDataManager.currentCompany?.id == companyId else { return }
            loadFailed = true
        }
        isLoading = false
    }
}

#Preview {
    MangeStripeSubscriptionsView(dataService: MockDataService())
        .environmentObject(MasterDataManager(dataService: MockDataService()))
}
