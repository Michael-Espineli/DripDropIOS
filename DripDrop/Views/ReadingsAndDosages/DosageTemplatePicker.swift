import SwiftUI

struct DosageTemplatePicker: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @Binding var template: DosageTemplate
    @StateObject private var settings: SettingsViewModel
    @State private var loadError: String?
    @State private var isLoading = true

    init(template: Binding<DosageTemplate>, dataService: (any ProductionDataServiceProtocol)? = nil) {
        _template = template
        _settings = StateObject(wrappedValue: SettingsViewModel(dataService: dataService ?? ProductionDataService()))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                WorkspaceCreateHeader(title: "Select Dosage Template", systemImage: "drop.fill")
                if isLoading {
                    ProgressView("Loading dosage templates…")
                } else if let loadError {
                    ContentUnavailableView("Dosages Unavailable", systemImage: "exclamationmark.circle", description: Text(loadError))
                } else if settings.savedDosageTemplates.isEmpty {
                    ContentUnavailableView("No Dosage Templates", systemImage: "drop.fill")
                }
                ForEach(settings.savedDosageTemplates) { dosage in
                    Button {
                        template = dosage.trackingTemplate
                        dismiss()
                    } label: {
                        WorkspaceSettingsRow(title: dosage.name ?? "Dosage", systemImage: "drop", subtitle: dosage.UOM ?? "")
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: { dismiss() }) { EmptyView() }
        }
        .task(id: masterDataManager.currentCompany?.id) {
            guard let companyID = masterDataManager.currentCompany?.id else {
                loadError = "Select a company to view dosage templates."
                isLoading = false
                return
            }
            isLoading = true
            loadError = nil
            defer { isLoading = false }
            do { try await settings.getDosageTemplates(companyId: companyID) }
            catch { if !Task.isCancelled { loadError = error.userFacingMessage } }
        }
    }
}

extension SavedDosageTemplate {
    var trackingTemplate: DosageTemplate {
        DosageTemplate(id: id, name: name, amount: amount, UOM: UOM, rate: rate, linkedItemId: linkedItemId,
                       strength: strength, editable: editable, chemType: chemType, order: order)
    }
}
