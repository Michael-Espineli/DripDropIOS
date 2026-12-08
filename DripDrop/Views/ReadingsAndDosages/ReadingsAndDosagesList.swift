//
//  ReadingsAndDosagesList.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 1/23/24.
//

import SwiftUI

struct ReadingsAndDosagesList: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var settings: SettingsViewModel
    @State private var showingReadings = true
    @State private var showAddTemplate = false
    @State private var isLoading = true
    @State private var loadError: String?

    private let dataService: any ProductionDataServiceProtocol

    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
        _settings = StateObject(wrappedValue: SettingsViewModel(dataService: dataService))
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                Picker("Template Type", selection: $showingReadings) {
                    Text("Readings").tag(true)
                    Text("Dosages").tag(false)
                }
                .pickerStyle(.segmented)
                .padding(.bottom, 4)

                if isLoading {
                    ProgressView("Loading templates…")
                } else if let loadError {
                    ContentUnavailableView("Templates Unavailable", systemImage: "exclamationmark.circle", description: Text(loadError))
                } else if showingReadings {
                    readingRows
                } else {
                    dosageRows
                }
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Readings & Dosages")
        .navigationBarTitleDisplayMode(.inline)
        .listActionDock(isVisible: masterDataManager.hasCompanyPermission("842")) {
            Button { showAddTemplate = true } label: {
                ListActionIcon(.add, title: showingReadings ? "Add Reading Template" : "Add Dosage Template")
            }
            .disabled(isLoading || masterDataManager.currentCompany == nil)
        }
        .sheet(isPresented: $showAddTemplate) {
            if let companyID = masterDataManager.currentCompany?.id {
                AddMeasurementTemplateView(
                    dataService: dataService,
                    companyID: companyID,
                    isReading: showingReadings,
                    nextOrder: (showingReadings
                        ? settings.savedReadingTemplates.map(\.order).max()
                        : settings.savedDosageTemplates.map(\.order).max()) ?? 0,
                    onSaved: { Task { await loadTemplates() } }
                )
            }
        }
        .task(id: masterDataManager.currentCompany?.id) { await loadTemplates() }
        .refreshable { await loadTemplates() }
    }

    @ViewBuilder
    private var readingRows: some View {
        if settings.savedReadingTemplates.isEmpty {
            ContentUnavailableView("No Reading Templates", systemImage: "drop")
        }
        ForEach(settings.savedReadingTemplates) { template in
            if UIDevice.isIPhone {
                NavigationLink(value: Route.readingTemplate(tempalte: template, dataService: dataService)) {
                    ReadingTemplateCardView(template: template)
                }
            } else {
                Button {
                    masterDataManager.selectedDosageTemplate = nil
                    masterDataManager.selectedReadingsTemplate = template
                } label: {
                    ReadingTemplateCardView(template: template)
                }
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var dosageRows: some View {
        if settings.savedDosageTemplates.isEmpty {
            ContentUnavailableView("No Dosage Templates", systemImage: "drop.fill")
        }
        ForEach(settings.savedDosageTemplates) { template in
            if UIDevice.isIPhone {
                NavigationLink(value: Route.dosageTemplate(template: template, dataService: dataService)) {
                    DosageTemplateCardView(template: template)
                }
            } else {
                Button {
                    masterDataManager.selectedReadingsTemplate = nil
                    masterDataManager.selectedDosageTemplate = template
                } label: {
                    DosageTemplateCardView(template: template)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func loadTemplates() async {
        guard let companyID = masterDataManager.currentCompany?.id else {
            isLoading = false
            loadError = "Select a company to view templates."
            return
        }

        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            try await settings.getReadingTemplates(companyId: companyID)
            try await settings.getDosageTemplates(companyId: companyID)
        } catch {
            if !Task.isCancelled { loadError = error.userFacingMessage }
        }
    }
}

private struct AddMeasurementTemplateView: View {
    let dataService: any ProductionDataServiceProtocol
    let companyID: String
    let isReading: Bool
    let nextOrder: Int
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @State private var id = UUID().uuidString
    @State private var name = ""
    @State private var unit = ""
    @State private var amounts = ""
    @State private var chemical = ""
    @State private var lowWarning = ""
    @State private var highWarning = ""
    @State private var strength = ""
    @State private var rate = ""
    @State private var isSaving = false
    @State private var showError = false
    @State private var errorMessage = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: isReading ? "New Reading Template" : "New Dosage Template", systemImage: "drop")
                WorkspacePanel(title: "Template Details", systemImage: "list.bullet.rectangle") {
                    WorkspaceEditField(title: "Name") { TextField("Template name", text: $name) }
                    WorkspaceEditField(title: "Unit") { TextField("Unit of measurement", text: $unit) }
                    WorkspaceEditField(title: "Chemical Type") { TextField("Defaults to the template name", text: $chemical) }
                }
                WorkspacePanel(title: "Preset Amounts", systemImage: "number") {
                    TextField("Numbers separated by commas or new lines", text: $amounts, axis: .vertical)
                        .lineLimit(2...5)
                        .modifier(WorkspaceInputSurface())
                }
                if isReading {
                    WorkspacePanel(title: "Warning Thresholds", systemImage: "exclamationmark.triangle") {
                        WorkspaceEditField(title: "Low Warning") { TextField("Optional", text: $lowWarning).keyboardType(.numbersAndPunctuation) }
                        WorkspaceEditField(title: "High Warning") { TextField("Optional", text: $highWarning).keyboardType(.numbersAndPunctuation) }
                    }
                } else {
                    WorkspacePanel(title: "Dosage Details", systemImage: "slider.horizontal.3") {
                        WorkspaceEditField(title: "Strength") { TextField("Optional", text: $strength).keyboardType(.decimalPad) }
                        WorkspaceEditField(title: "Rate") { TextField("Optional", text: $rate).keyboardType(.decimalPad) }
                    }
                }
            }
            .padding(14)
            .disabled(isSaving)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: isSaving ? nil : { dismiss() }) {
                Button { Task { await save() } } label: {
                    Label(isSaving ? "Adding Template…" : "Add Template", systemImage: "checkmark")
                }
                .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                .disabled(isSaving || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .interactiveDismissDisabled(isSaving)
        .alert("Could Not Add Template", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage) }
    }

    private func save() async {
        guard !isSaving, masterDataManager.currentCompany?.id == companyID,
              masterDataManager.hasCompanyPermission("842") else { return }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let chemicalType = chemical.trimmingCharacters(in: .whitespacesAndNewlines)
        let values = amounts.components(separatedBy: CharacterSet(charactersIn: ",").union(.newlines))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard values.allSatisfy({ Double($0)?.isFinite == true }) else {
            errorMessage = "Enter numeric preset amounts separated by commas or new lines."
            showError = true
            return
        }
        let sorted = Array(Set(values)).sorted { (Double($0) ?? 0, $0) < (Double($1) ?? 0, $1) }
        let low = number(lowWarning)
        let high = number(highWarning)
        let dosageStrength = number(strength)
        let dosageRate = number(rate)
        if isReading {
            guard (lowWarning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || low != nil),
                  (highWarning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || high != nil),
                  low == nil || high == nil || (low ?? 0) <= (high ?? 0) else {
                errorMessage = "Enter valid warning thresholds with the low warning at or below the high warning."
                showError = true
                return
            }
        } else {
            guard strength.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (dosageStrength ?? -1) >= 0,
                  rate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (dosageRate ?? -1) >= 0 else {
                errorMessage = "Enter a valid nonnegative strength and rate."
                showError = true
                return
            }
        }
        let unitName = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        let order = nextOrder == Int.max ? nextOrder : nextOrder + 1
        isSaving = true
        defer { isSaving = false }
        do {
            if isReading {
                try await dataService.uploadReadingTemplate(
                    readingTemplate: SavedReadingsTemplate(id: id, readingsTemplateId: id, name: title, amount: sorted,
                        UOM: unitName, chemType: chemicalType.isEmpty ? title : chemicalType,
                        linkedDosage: "", editable: true, order: order, highWarning: high, lowWarning: low),
                    companyId: companyID
                )
            } else {
                try await dataService.uploadDosageTemplate(
                    dosageTemplate: SavedDosageTemplate(id: id, dosageTemplateId: id, name: title, amount: sorted,
                        UOM: unitName, rate: dosageRate.map { String($0) }, linkedItemId: "", strength: dosageStrength ?? 0, editable: true,
                        chemType: chemicalType.isEmpty ? title : chemicalType, order: order),
                    companyId: companyID
                )
            }
            onSaved()
            dismiss()
        } catch {
            errorMessage = error.userFacingMessage
            showError = true
        }
    }

    private func number(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let separator = Locale.current.decimalSeparator ?? "."
        guard let value = Double(trimmed.replacingOccurrences(of: separator, with: ".")), value.isFinite else { return nil }
        return value
    }
}
