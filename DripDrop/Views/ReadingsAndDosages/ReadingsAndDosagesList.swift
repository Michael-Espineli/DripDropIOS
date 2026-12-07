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
        .navigationTitle("Readings & Dosages")
        .navigationBarTitleDisplayMode(.inline)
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
