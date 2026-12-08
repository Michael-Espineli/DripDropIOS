//
//  CompanyPaySettingsView.swift
//  DripDrop
//
//  Created by Michael Espineli on 5/18/26.
//

import SwiftUI

@MainActor
final class CompanyPaySettingsViewModel: ObservableObject {

    @Published var settings: CompanyPaySettings
    @Published var isLoading: Bool = false
    @Published var isSaving: Bool = false
    @Published var showAlert: Bool = false
    @Published var alertMessage: String = ""

    private let dataService: any ProductionDataServiceProtocol
    private var hasLoaded = false

    init(
        dataService: any ProductionDataServiceProtocol
    ) {
        self.dataService = dataService
        self.settings = .defaultSettings()
    }

    func load(companyId:String) async {
        guard !hasLoaded else { return }

        isLoading = true
        defer {
            isLoading = false
            hasLoaded = true
        }

        do {
            if var existingSettings = try await dataService.fetchCompanyPaySettings(companyId: companyId) {
                if existingSettings.companyId.isBlank {
                    existingSettings.companyId = companyId
                }
                existingSettings.allowMultipleWorkTypesPerStop = false
                settings = existingSettings
            } else {
                settings = .defaultSettings(companyId: companyId)
            }
        } catch {
            alertMessage = "Could not load pay settings. \(error.userFacingMessage)"
            showAlert = true
        }
    }

    func save(companyId:String) async {
        isSaving = true
        defer { isSaving = false }

        do {
            var settingsToSave = settings
            settingsToSave.companyId = companyId
            settingsToSave.allowMultipleWorkTypesPerStop = false
            try await dataService.saveCompanyPaySettings(companyId: companyId, settingsToSave)
            settings = settingsToSave
            alertMessage = "Pay settings saved."
            showAlert = true
        } catch {
            alertMessage = "Could not save pay settings. \(error.userFacingMessage)"
            showAlert = true
        }
    }

    func applyProductionDefaults(companyId:String) {
        settings = .dripDropProductionDefault(companyId: companyId)
    }

    func applyHourlyDefaults(companyId:String) {
        settings = .hourlyDefault(companyId: companyId)
    }

    func applyHybridDefaults(companyId:String) {
        settings = .hybridDefault(companyId: companyId)
    }
}

struct CompanyPaySettingsView: View {

    @StateObject private var viewModel: CompanyPaySettingsViewModel
    @EnvironmentObject var masterDataManager : MasterDataManager
    init(
        dataService: any ProductionDataServiceProtocol
    ) {
        _viewModel = StateObject(
            wrappedValue: CompanyPaySettingsViewModel(
                dataService: dataService
            )
        )
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                WorkspaceListHeader(
                    title: "Pay Settings",
                    subtitle: "Company pay rules and payroll approvals.",
                    systemImage: "gearshape"
                )

                if let company = masterDataManager.currentCompany {
                    if viewModel.isLoading {
                        ProgressView("Loading settings…")
                            .modifier(WorkspacePanelSurface())
                    } else {
                        presetSection(companyId: company.id)
                        payModeSection
                        stopPaySection
                        hourlyPaySection
                        poolIndustrySection
                        payrollControlSection
                    }
                } else {
                    ContentUnavailableView(
                        "Select a Company",
                        systemImage: "building.2",
                        description: Text("Select a company to view its pay settings.")
                    )
                    .modifier(WorkspacePanelSurface())
                }
            }
            .padding(14)
            .disabled(viewModel.isSaving)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Pay Settings")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let companyId = masterDataManager.currentCompany?.id {
                WorkspaceCreateActionBar {
                    Button {
                        Task { await viewModel.save(companyId: companyId) }
                    } label: {
                        if viewModel.isSaving {
                            HStack {
                                ProgressView().tint(.white)
                                Text("Saving…")
                            }
                        } else {
                            Label("Save Changes", systemImage: "checkmark")
                        }
                    }
                    .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                    .disabled(viewModel.isLoading || viewModel.isSaving)
                }
            }
        }
        .task {
            if let currentCompany = masterDataManager.currentCompany {
                await viewModel.load(companyId: currentCompany.id)
            }
        }
        .alert("Pay Settings", isPresented: $viewModel.showAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(viewModel.alertMessage)
        }
    }

    private func presetSection(companyId: String) -> some View {
        WorkspacePanel(title: "Quick Setup", systemImage: "wand.and.stars") {
            Text("Choose a preset, then customize the settings below before saving.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            presetButton("Use Production Pay Defaults", systemImage: "checklist") {
                viewModel.applyProductionDefaults(companyId: companyId)
            }
            presetButton("Use Hourly Pay Defaults", systemImage: "clock") {
                viewModel.applyHourlyDefaults(companyId: companyId)
            }
            presetButton("Use Hybrid Pay Defaults", systemImage: "slider.horizontal.3") {
                viewModel.applyHybridDefaults(companyId: companyId)
            }
        }
    }

    private var payModeSection: some View {
        WorkspacePanel(title: "Company Pay Mode", systemImage: "dollarsign.circle") {
            payPicker("Pay Mode", selection: $viewModel.settings.payMode) {
                ForEach(CompanyPayMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }

            Text(viewModel.settings.payMode.helpText)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var stopPaySection: some View {
        WorkspacePanel(title: "Service Stop Pay", systemImage: "mappin.and.ellipse") {
            payPicker("Stop Pay", selection: Binding(get: {
                switch viewModel.settings.routePaySource {
                case .completedTasks, .serviceStopAndCompletedTasks: return .serviceStop
                case .hourlyTaskActualTime: return .hourlyServiceStopDuration
                default: return viewModel.settings.routePaySource
                }
            }, set: { viewModel.settings.routePaySource = $0 })) {
                ForEach([RoutePaySource.serviceStop, .hourlyServiceStopDuration, .none], id: \.self) { source in
                    Text(source.title).tag(source)
                }
            }

            Text(viewModel.settings.routePaySource.helpText)
                .font(.footnote)
                .foregroundStyle(.secondary)

            Label("One pay type per stop", systemImage: "1.circle")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            payPicker("Default Stacking", selection: $viewModel.settings.defaultStackBehavior) {
                ForEach(RateStackBehavior.selectableCases, id: \.self) { behavior in
                    Text(behavior.title).tag(behavior)
                }
            }

            Text(viewModel.settings.defaultStackBehavior.helpText)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var hourlyPaySection: some View {
        WorkspacePanel(title: "Hourly Pay", systemImage: "clock") {
            payPicker("Hourly Source", selection: Binding(get: {
                viewModel.settings.hourlyPaySource == .taskActualTime ? .serviceStopDuration : viewModel.settings.hourlyPaySource
            }, set: { viewModel.settings.hourlyPaySource = $0 })) {
                ForEach(HourlyPaySource.allCases.filter { $0 != .taskActualTime }, id: \.self) { source in
                    Text(source.title).tag(source)
                }
            }

            Text(viewModel.settings.hourlyPaySource.helpText)
                .font(.footnote)
                .foregroundStyle(.secondary)

            Text("Hourly-only companies can use active route duration to avoid paying separately for each stop.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var poolIndustrySection: some View {
        WorkspacePanel(title: "Pool Industry Rules", systemImage: "drop") {
            Toggle("Pay commercial as separate work", isOn: $viewModel.settings.payCommercialAsSeparateWorkType)
            Toggle("Pay spa as separate work", isOn: $viewModel.settings.paySpaAsSeparateWorkType)
            Toggle("Support per-body-of-water pay", isOn: $viewModel.settings.payPerBodyOfWater)

            payPicker("Commercial Multi-Body Pay", selection: $viewModel.settings.commercialMultiBodyPayStyle) {
                ForEach(CommercialMultiBodyPayStyle.allCases, id: \.self) { style in
                    Text(style.title).tag(style)
                }
            }

            Text(viewModel.settings.commercialMultiBodyPayStyle.helpText)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var payrollControlSection: some View {
        WorkspacePanel(title: "Payroll Controls", systemImage: "checkmark.shield") {
            Toggle("Allow technician-specific rate overrides", isOn: $viewModel.settings.allowTechnicianRateOverrides)
            Toggle("Allow manual pay adjustments", isOn: $viewModel.settings.allowManualPayAdjustments)
            Toggle("Lock pay after approval", isOn: $viewModel.settings.lockPayAfterApproval)
            Toggle("Recalculate unapproved pay when rates change", isOn: $viewModel.settings.recalculateUnapprovedPayWhenRatesChange)

            Text("Locking approved pay keeps later rate changes from affecting approved payroll.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func presetButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(WorkspaceOutlinedButtonStyle())
    }

    private func payPicker<Value: Hashable, Options: View>(
        _ title: String,
        selection: Binding<Value>,
        @ViewBuilder options: () -> Options
    ) -> some View {
        WorkspaceEditField(title: title) {
            Picker(title, selection: selection, content: options)
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
