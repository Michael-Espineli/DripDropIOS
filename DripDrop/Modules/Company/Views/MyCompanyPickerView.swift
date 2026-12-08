//
//  MyCompanyPickerView.swift
//  DripDrop
//
//  Created by Michael Espineli on 11/30/24.
//

import SwiftUI
@MainActor
final class MyCompanyPickerViewModel:ObservableObject{
    let dataService:any ProductionDataServiceProtocol
    init(dataService:any ProductionDataServiceProtocol){
        self.dataService = dataService
    }
    @Published var search:String = ""
    @Published var companies:[Company] = []
    
    func onLoad(userId:String) async throws {
        let accessList = try await dataService.getAllUserAvailableCompanies(userId: userId)
        print("  [MyCompanyPickerViewModel][onLoad] Received List of \(accessList.count) Companies available to Access")
        var listOfCompanies:[Company] = []
        for access in accessList{
            let company = try await dataService.getCompany(companyId: access.id)// access id is company id
            listOfCompanies.append(company)
        }
        self.companies = listOfCompanies
    }
}
struct MyCompanyPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var VM: MyCompanyPickerViewModel
    @Binding var company: Company?
    @State private var isLoading = true
    @State private var loadError: String?

    init(dataService: any ProductionDataServiceProtocol, company: Binding<Company?>) {
        _VM = StateObject(wrappedValue: MyCompanyPickerViewModel(dataService: dataService))
        _company = company
    }

    private var filteredCompanies: [Company] {
        let query = VM.search.trimmingCharacters(in: .whitespacesAndNewlines)
        return VM.companies.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                WorkspaceCreateHeader(title: "Change Company", systemImage: "building.2")
                WorkspacePanel(title: "Companies", systemImage: "magnifyingglass") {
                    TextField("Search companies", text: $VM.search)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .modifier(WorkspaceInputSurface())
                }

                if isLoading {
                    ProgressView("Loading companies…").modifier(WorkspacePanelSurface())
                } else if let loadError {
                    ContentUnavailableView("Companies Unavailable", systemImage: "exclamationmark.circle", description: Text(loadError))
                        .modifier(WorkspacePanelSurface())
                } else if filteredCompanies.isEmpty {
                    ContentUnavailableView("No Companies Found", systemImage: "building.2")
                        .modifier(WorkspacePanelSurface())
                } else {
                    ForEach(filteredCompanies) { option in
                        Button {
                            company = option
                            dismiss()
                        } label: {
                            WorkspaceSettingsRow(title: option.name, systemImage: "building.2",
                                                 accessory: option.id == company?.id ? "Current" : "")
                        }
                        .buttonStyle(.plain)
                    }
                }

                if company != nil {
                    Button {
                        company = nil
                        dismiss()
                    } label: {
                        WorkspaceSettingsRow(title: "Continue Without a Company", systemImage: "person.crop.circle", tone: .slate)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: { dismiss() }) { EmptyView() }
        }
        .presentationDragIndicator(.visible)
        .task(id: masterDataManager.user?.id) {
            isLoading = true
            loadError = nil
            defer { isLoading = false }
            guard let userID = masterDataManager.user?.id else { return }
            do { try await VM.onLoad(userId: userID) }
            catch { if !Task.isCancelled { loadError = error.userFacingMessage } }
        }
    }
}
