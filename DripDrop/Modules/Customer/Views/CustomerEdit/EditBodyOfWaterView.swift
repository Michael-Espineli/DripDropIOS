import SwiftUI

struct EditBodyOfWaterView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager

    private let dataService: any ProductionDataServiceProtocol
    private let original: BodyOfWater
    @State private var water: BodyOfWater
    @State private var isSaving = false
    @State private var showDelete = false
    @State private var showError = false
    @State private var errorMessage = ""

    init(dataService: any ProductionDataServiceProtocol, bodyOfWater: BodyOfWater) {
        self.dataService = dataService
        original = bodyOfWater
        _water = State(initialValue: bodyOfWater)
    }

    private var shapes: [String] {
        let known = ["", "Square", "Rectangle", "Kidney", "Circular"]
        let current = water.shape ?? ""
        return known.contains(current) ? known : known + [current]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "Edit Body of Water", systemImage: "drop.fill", subtitle: original.name)
                WorkspacePanel(title: "Details", systemImage: "list.bullet.rectangle") {
                    WorkspaceEditField(title: "Name") { TextField("Name", text: $water.name) }
                    WorkspaceEditField(title: "Gallons") { TextField("Gallons", text: $water.gallons).keyboardType(.decimalPad) }
                    WorkspaceEditField(title: "Material") { TextField("Material", text: $water.material) }
                    Picker("Shape", selection: Binding(get: { water.shape ?? "" }, set: { water.shape = $0 })) {
                        ForEach(shapes, id: \.self) { shape in
                            Text(shape.isEmpty ? "Not specified" : shape).tag(shape)
                        }
                    }
                    .modifier(WorkspaceInputSurface())
                }
                WorkspacePanel(title: "Dimensions", systemImage: "ruler") {
                    dimensionRow("Length", values: $water.length)
                    dimensionRow("Depth", values: $water.depth)
                    dimensionRow("Width", values: $water.width)
                }
                WorkspacePanel(title: "Notes", systemImage: "note.text") {
                    TextField("Notes", text: Binding(get: { water.notes ?? "" }, set: { water.notes = $0 }), axis: .vertical)
                        .lineLimit(3...6)
                        .modifier(WorkspaceInputSurface())
                }
                if masterDataManager.hasCompanyPermission("56") {
                    Button("Delete Body of Water", systemImage: "trash", role: .destructive) { showDelete = true }
                        .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .rose))
                }
            }
            .padding(14)
            .disabled(isSaving)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceEditActions(isSaving: isSaving, canSave: masterDataManager.hasCompanyPermission("54"),
                                 cancel: { dismiss() }) { Task { await save() } }
        }
        .interactiveDismissDisabled(isSaving)
        .alert("Body of Water", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage) }
        .confirmationDialog("Delete this body of water?", isPresented: $showDelete, titleVisibility: .visible) {
            Button("Delete Body of Water", role: .destructive) { Task { await deleteWater() } }
        }
    }

    private func dimensionRow(_ title: String, values: Binding<[String]?>) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(0..<2, id: \.self) { index in
                WorkspaceEditField(title: "\(title) \(index + 1)") {
                    TextField("Feet", text: dimension(values, at: index)).keyboardType(.decimalPad)
                }
            }
        }
    }

    private func dimension(_ values: Binding<[String]?>, at index: Int) -> Binding<String> {
        Binding {
            let entries = values.wrappedValue ?? []
            return entries.indices.contains(index) ? entries[index] : ""
        } set: { value in
            var entries = values.wrappedValue ?? []
            while entries.count <= index { entries.append("") }
            entries[index] = value
            while entries.last == "" { entries.removeLast() }
            values.wrappedValue = entries.isEmpty ? nil : entries
        }
    }

    private func save() async {
        guard !isSaving, masterDataManager.hasCompanyPermission("54"), let companyID = masterDataManager.currentCompany?.id else { return }
        var updated = water
        updated.name = water.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !updated.name.isEmpty else {
            errorMessage = "Enter a name for this body of water."
            showError = true
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try await dataService.editBodyOfWater(companyId: companyID, bodyOfWater: original, updatedBodyOfWater: updated)
            if masterDataManager.selectedBodyOfWater?.id == updated.id { masterDataManager.selectedBodyOfWater = updated }
            dismiss()
        } catch {
            errorMessage = error.userFacingMessage
            showError = true
        }
    }

    private func deleteWater() async {
        guard !isSaving, masterDataManager.hasCompanyPermission("56"), let companyID = masterDataManager.currentCompany?.id else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await dataService.deleteBodyOfWater(companyId: companyID, bodyOfWaterId: original.id)
            if masterDataManager.selectedBodyOfWater?.id == original.id { masterDataManager.selectedBodyOfWater = nil }
            dismiss()
        } catch {
            errorMessage = error.userFacingMessage
            showError = true
        }
    }
}
