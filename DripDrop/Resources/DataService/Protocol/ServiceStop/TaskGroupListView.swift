//
//  TaskGroupListView.swift
//  DripDrop
//
//  Created by Michael Espineli on 12/8/24.
//

import SwiftUI

struct TaskGroupListView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @State private var taskGroups: [JobTaskGroup] = []
    @State private var showNewTaskGroup = false
    @State private var isLoading = true
    @State private var loadError: String?

    let dataService: any ProductionDataServiceProtocol

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if isLoading {
                    ProgressView("Loading task groups…")
                } else if let loadError {
                    ContentUnavailableView("Task Groups Unavailable", systemImage: "exclamationmark.circle", description: Text(loadError))
                } else if taskGroups.isEmpty {
                    ContentUnavailableView("No Task Groups", systemImage: "checklist")
                } else {
                    ForEach(taskGroups) { group in
                        if UIDevice.isIPhone {
                            NavigationLink(value: Route.taskGroupDetail(dataService: dataService, taskGroup: group)) {
                                TaskGroupCardView(taskGroup: group)
                            }
                        } else {
                            Button { masterDataManager.selectedTaskGroup = group } label: {
                                TaskGroupCardView(taskGroup: group)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Task Groups")
        .navigationBarTitleDisplayMode(.inline)
        .listActionDock {
            Button { showNewTaskGroup = true } label: {
                ListActionIcon(.add, title: "New Task Group")
            }
            .disabled(masterDataManager.currentCompany == nil)
        }
        .sheet(isPresented: $showNewTaskGroup, onDismiss: {
            Task { await loadGroups() }
        }) {
            AddNewTaskGroup(dataService: dataService)
        }
        .onChange(of: masterDataManager.selectedTaskGroup?.id) { previous, selected in
            if previous != nil, selected == nil {
                Task { await loadGroups() }
            }
        }
        .task(id: masterDataManager.currentCompany?.id) { await loadGroups() }
        .refreshable { await loadGroups() }
    }

    private func loadGroups() async {
        guard let companyID = masterDataManager.currentCompany?.id else {
            taskGroups = []
            isLoading = false
            return
        }

        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            let groups = try await dataService.getAllTaskGroups(companyId: companyID)
            guard !Task.isCancelled, masterDataManager.currentCompany?.id == companyID else { return }
            taskGroups = groups
        } catch {
            if !Task.isCancelled { loadError = error.userFacingMessage }
        }
    }
}
