//
//  ToDoListView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 3/26/24.
//

import SwiftUI

private enum ToDoListFilter: String, CaseIterable, Identifiable {
    case open
    case team
    case attention
    case done
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .open:
            return "Open"
        case .team:
            return "Team"
        case .attention:
            return "Attention"
        case .done:
            return "Done"
        case .all:
            return "All"
        }
    }
}

private enum ToDoBoardSelection: Hashable {
    case mine
    case assignedBy
    case board(String)
    case all
}

struct ToDoListView: View {
    @EnvironmentObject var navigationManager : NavigationStateManager
    @EnvironmentObject var masterDataManager: MasterDataManager

    @EnvironmentObject var dataService : ProductionDataService

    @StateObject var toDoVM : ToDoViewModel
    
    init(dataService:any ProductionDataServiceProtocol){
        _toDoVM = StateObject(wrappedValue: ToDoViewModel(dataService: dataService))
    }

    @State private var showAddToDo: Bool = false
    @State private var selectedFilter: ToDoListFilter = .open
    @State private var selectedBoard: ToDoBoardSelection = .mine

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                summaryCard
                boardPicker
                filterPicker

                if toDoVM.isLoading && workspace.todos.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                } else if let errorMessage = toDoVM.errorMessage, workspaceIsCurrent {
                    emptyState(
                        title: "Todos unavailable",
                        message: errorMessage,
                        systemImage: "exclamationmark.triangle"
                    )
                } else if filteredTodos.isEmpty {
                    emptyState(
                        title: "No todos here",
                        message: selectedBoard == .mine ? "You have no assigned todos in this view." : "There are no todos in this view.",
                        systemImage: "checkmark.circle"
                    )
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredTodos) { toDo in
                            NavigationLink(value: Route.todoItemDetail(todoId: toDo.id, dataService: dataService)) {
                                ToDoCardView(toDo: toDo, userIds: workspace.userIds)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Color.listColor.ignoresSafeArea())
        .navigationTitle("Todos")
        .toolbar{
            Button(action: {
                showAddToDo.toggle()
            }, label: {
                Image(systemName: "plus.square.fill")
            })
            .sheet(isPresented: $showAddToDo, onDismiss: {
                Task {
                    await loadTodos()
                }
            }, content: {
                AddToDoItem(dataService: dataService, boards: workspace.boards, board: selectedSharedBoard)
            })
        }
        .refreshable {
            await loadTodos()
        }
        .onChange(of: workspaceIdentity) {
            selectedBoard = .mine
            selectedFilter = .open
        }
        .onChange(of: selectedBoard) {
            if selectedBoard != .all && selectedFilter == .team { selectedFilter = .open }
        }
        .onChange(of: workspace.boards.map(\.id)) {
            if case .board(let id) = selectedBoard, !workspace.boards.contains(where: { $0.id == id }) {
                selectedBoard = .mine
                selectedFilter = .open
            }
        }
        .task(id: workspaceAccessIdentity) {
            guard let company = masterDataManager.currentCompany, let user = masterDataManager.user else { return }
            await toDoVM.watchTodoWorkspace(companyId: company.id, userId: user.id)
        }
    }
}

private extension ToDoListView {
    var workspaceIdentity: [String?] {
        [masterDataManager.currentCompany?.id, masterDataManager.user?.id]
    }

    var workspaceAccessIdentity: [String?] {
        workspaceIdentity + [masterDataManager.hasCompanyPermission("312") ? "todos" : nil]
    }

    var workspace: ToDoWorkspace {
        workspaceIsCurrent ? toDoVM.workspace : .empty
    }

    var workspaceIsCurrent: Bool {
        toDoVM.workspaceCompanyId == masterDataManager.currentCompany?.id
            && toDoVM.workspaceUserId == masterDataManager.user?.id
    }

    var boardTodos: [ToDo] {
        switch selectedBoard {
        case .mine:
            return workspace.todos.filter { $0.isAssigned(to: workspace.userIds) }
        case .assignedBy:
            return workspace.todos.filter {
                !workspace.userId.isEmpty && $0.assignedByUserId == workspace.userId && !$0.isAssigned(to: workspace.userIds)
            }
        case .board(let id):
            return workspace.todos.filter { $0.boardShared && $0.boardId == id }
        case .all:
            return workspace.todos
        }
    }

    var selectedSharedBoard: ToDoBoard? {
        guard case .board(let id) = selectedBoard else { return nil }
        return workspace.boards.first { $0.id == id }
    }

    var openTodos: [ToDo] {
        boardTodos.filter { $0.isOpen }
    }

    var attentionTodos: [ToDo] {
        openTodos.filter { $0.needsAttention }
    }

    var doneTodos: [ToDo] {
        boardTodos.filter { !$0.isOpen }
    }

    var filteredTodos: [ToDo] {
        switch selectedFilter {
        case .open:
            return openTodos
        case .team:
            return openTodos.filter { $0.scope == "team" }
        case .attention:
            return attentionTodos
        case .done:
            return doneTodos
        case .all:
            return boardTodos
        }
    }

    var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Todo Snapshot")
                        .font(.headline)
                    Text("\(openTodos.count) open, \(attentionTodos.count) need attention")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Image(systemName: "checklist")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.poolBlue)
            }

            HStack(spacing: 8) {
                metric(title: "Open", value: "\(openTodos.count)", tint: .poolBlue)
                metric(title: "Attention", value: "\(attentionTodos.count)", tint: .poolGreen)
                metric(title: "Done", value: "\(doneTodos.count)", tint: .gray)
            }
        }
        .padding(16)
        .background(WorkspaceCardBackground(light: Color(.systemBackground)), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    var boardPicker: some View {
        Picker("Board", selection: $selectedBoard) {
            Text("My Todos").tag(ToDoBoardSelection.mine)
            Text("Assigned by Me").tag(ToDoBoardSelection.assignedBy)
            ForEach(workspace.boards) { board in
                Text(board.name).tag(ToDoBoardSelection.board(board.id))
            }
            Text("Accessible Todos").tag(ToDoBoardSelection.all)
        }
        .pickerStyle(.menu)
    }

    var filterPicker: some View {
        Picker("Todo Filter", selection: $selectedFilter) {
            ForEach(ToDoListFilter.allCases.filter { $0 != .team || selectedBoard == .all }) { filter in
                Text(filter.title).tag(filter)
            }
        }
        .pickerStyle(.segmented)
    }

    func metric(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.title3.weight(.bold))
                .foregroundStyle(tint)
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    func emptyState(title: String, message: String, systemImage: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.subheadline.weight(.semibold))
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(WorkspaceCardBackground(light: Color(.systemBackground)), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    func loadTodos() async {
        guard let company = masterDataManager.currentCompany, let user = masterDataManager.user else { return }

        await toDoVM.loadTodoWorkspace(companyId: company.id, userId: user.id)
    }
}

struct ToDoListView_Previews: PreviewProvider {
    static let dataService = ProductionDataService()
    static var previews: some View {
        ToDoListView(dataService: dataService)
    }
}
