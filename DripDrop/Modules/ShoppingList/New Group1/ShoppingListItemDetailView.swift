//
//  ShoppingListItemDetailView.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 1/8/24.
//

import SwiftUI
import FirebaseFunctions
import FirebaseFirestore

struct ShoppingListItemDetailView: View {
    private struct EditSelection: Identifiable {
        let item: ShoppingListItem
        let companyId: String

        var id: String { item.id }
    }

    @EnvironmentObject var masterDataManager: MasterDataManager
    @Environment(\.dismiss) private var dismiss

    @StateObject var shoppingVM: ShoppingListViewModel

    init(
        item: ShoppingListItem,
        dataService: any ProductionDataServiceProtocol
    ) {
        _shoppingVM = StateObject(wrappedValue: ShoppingListViewModel(dataService: dataService))
        _receivedItem = State(wrappedValue: item)
    }

    @State private var receivedItem: ShoppingListItem? = nil
    @State private var shoppingListItem: ShoppingListItem? = nil
    @State private var dataBaseItem: DataBaseItem? = nil
    @State private var productItem: GenericItem? = nil

    @State private var showStatusSheet: Bool = false
    @State private var editingItem: EditSelection?
    @State private var deletedItem: EditSelection?

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    if let item = shoppingListItem {
                        headerCard(item)
                        statusCard(item)
                        detailCard(item)
                        moneyCard(item)
                        if let companyId = masterDataManager.currentCompany?.id {
                            PartInvoiceStatusCard(companyId: companyId, collection: "shoppingList", recordId: item.id)
                        }
                        descriptionCard(item)
                    } else {
                        emptyState
                    }

                    Color.clear.frame(height: 24)
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let item = shoppingListItem, let companyId = masterDataManager.currentCompany?.id {
                    WorkspaceEditButton {
                        editingItem = EditSelection(item: item, companyId: companyId)
                    }
                }
            }
        }
        .sheet(isPresented: $showStatusSheet) {
            if let item = shoppingListItem {
                ShoppingListItemStatusSheet(item: item, shoppingVM: shoppingVM)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(item: $editingItem, onDismiss: finishEditing) { selection in
            ShoppingListItemEditSheet(
                item: selection.item,
                itemName: displayName(selection.item),
                companyId: selection.companyId,
                shoppingVM: shoppingVM,
                onSave: { description in
                    applyDescription(description, to: selection)
                },
                onDelete: {
                    deletedItem = selection
                }
            )
            .presentationDragIndicator(.visible)
        }
        .task {
            shoppingListItem = receivedItem

            if let shoppingListItem {
                masterDataManager.selectedShoppingListItem = shoppingListItem
                await loadDataBaseItem(for: shoppingListItem)
            }
        }
        .onChange(of: masterDataManager.selectedShoppingListItem) { item in
            shoppingListItem = item

            if let editingItem, item?.id != editingItem.id {
                self.editingItem = nil
            }

            if let item {
                Task {
                    await loadDataBaseItem(for: item)
                }
            }
        }
        .onChange(of: masterDataManager.currentCompany?.id) { companyId in
            if editingItem?.companyId != companyId {
                editingItem = nil
            }
        }
    }
}
extension ShoppingListItemDetailView {

    private func headerCard(_ item: ShoppingListItem) -> some View {
        WorkspaceIdentityHeader(
            title: displayName(item),
            eyebrow: "Shopping Item",
            subtitle: "\(item.category.rawValue) · \(item.subCategory.rawValue) · Qty: \(item.quantity ?? "—")",
            systemImage: itemIcon(item),
            compact: true
        )
    }

    private func statusCard(_ item: ShoppingListItem) -> some View {
        Button {
            showStatusSheet = true
        } label: {
            HStack(spacing: 10) {
                Label(item.status.rawValue, systemImage: item.status.shoppingSystemImage)
                    .foregroundStyle(statusTint(item))
                    .font(.subheadline.weight(.semibold))

                Spacer(minLength: 8)

                Text("Change")
                    .font(.caption.weight(.semibold))
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(WorkspacePanelSurface())
    }

    @ViewBuilder
    private func detailCard(_ item: ShoppingListItem) -> some View {
        let rows = detailRows(item)
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                WorkspaceSectionHeading(title: "Details", systemImage: "info.circle")

                ForEach(rows.indices, id: \.self) { index in
                    let row = rows[index]
                    detailRow(title: row.title, value: row.value, systemImage: row.systemImage)
                }
            }
            .modifier(WorkspacePanelSurface())
        }
    }

    private func detailRows(_ item: ShoppingListItem) -> [(title: String, value: String, systemImage: String)] {
        var rows: [(title: String, value: String, systemImage: String)] = []
        let context: [(String, String?, String)] = [
            ("Customer", item.customerName, "person.text.rectangle"),
            ("Job", item.jobId, "briefcase"),
            ("Assigned to", item.userName, "person.crop.circle"),
            ("Purchaser", item.purchaserName == item.userName ? nil : item.purchaserName, "person"),
            ("Location", item.serviceLocationName, "mappin.and.ellipse"),
            ("Stop", item.serviceStopInternalId, "calendar.badge.clock")
        ]
        for (title, value, systemImage) in context {
            if let value, !value.isEmpty {
                rows.append((title, value, systemImage))
            }
        }
        if let datePurchased = item.datePurchased {
            rows.append(("Purchased", fullDate(date: datePurchased), "calendar"))
        }
        return rows
    }

    @ViewBuilder
    private func moneyCard(_ item: ShoppingListItem) -> some View {
        if hasPlannedMoney(item) || hasCustomerPrice(item) || productItemId(for: item) != nil || databaseItemId(for: item) != nil {
            VStack(alignment: .leading, spacing: 10) {
                WorkspaceSectionHeading(title: "Customer Price", systemImage: "dollarsign.circle")

                if hasCustomerPrice(item) {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible()),
                            GridItem(.flexible())
                        ],
                        spacing: 10
                    ) {
                        if let customerUnitPriceCents = customerUnitPriceCents(item) {
                            moneyTile(
                                title: "Price",
                                value: JobMaterialsMoneyFormatter.money(customerUnitPriceCents)
                            )
                        }

                        if let customerTotalPriceCents = customerTotalPriceCents(item) {
                            moneyTile(
                                title: "Total Price",
                                value: JobMaterialsMoneyFormatter.money(customerTotalPriceCents)
                            )
                        }
                    }
                } else {
                    Label("No customer price set", systemImage: "exclamationmark.triangle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .modifier(WorkspacePanelSurface())
        }
    }

    private func descriptionCard(_ item: ShoppingListItem) -> some View {
        WorkspacePanel(title: "Description", systemImage: "note.text") {
            Text(item.description.isEmpty ? "No description." : item.description)
                .font(.subheadline)
                .foregroundStyle(item.description.isEmpty ? .secondary : .primary)
                .textSelection(.enabled)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "cart")
                .font(.title2)
                .foregroundStyle(.secondary)

            Text("No item selected.")
                .font(.subheadline.weight(.semibold))

            Text("Go back and select a shopping list item.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .modifier(WorkspacePanelSurface())
    }
}
extension ShoppingListItemDetailView {
    private func applyDescription(_ description: String, to selection: EditSelection) {
        guard masterDataManager.currentCompany?.id == selection.companyId,
              var item = shoppingListItem, item.id == selection.id else { return }

        item.description = description
        shoppingListItem = item
        if masterDataManager.selectedShoppingListItem?.id == item.id {
            masterDataManager.selectedShoppingListItem = item
        }
    }

    private func finishEditing() {
        guard let deletedItem else { return }
        self.deletedItem = nil
        guard masterDataManager.currentCompany?.id == deletedItem.companyId,
              shoppingListItem?.id == deletedItem.id else { return }

        shoppingListItem = nil
        if masterDataManager.selectedShoppingListItem?.id == deletedItem.id {
            masterDataManager.selectedShoppingListItem = nil
        }
        if UIDevice.isIPhone {
            dismiss()
        }
    }

    private func loadDataBaseItem(for item: ShoppingListItem) async {
        dataBaseItem = nil
        productItem = nil

        guard let company = masterDataManager.currentCompany else {
            return
        }

        if let productItemId = productItemId(for: item) {
            productItem = try? await shoppingVM.dataService.getDataBaseItem(
                companyId: company.id,
                genericItemId: productItemId
            )
            return
        }

        guard let databaseItemId = databaseItemId(for: item) else {
            return
        }

        dataBaseItem = try? await shoppingVM.dataService.getDataBaseItem(
            companyId: company.id,
            dataBaseItemId: databaseItemId
        )
    }

    private func databaseItemId(for item: ShoppingListItem) -> String? {
        if let dbItemId = item.dbItemId,
           !dbItemId.isEmpty {
            return dbItemId
        }

        if item.subCategory == .dataBase,
           !item.genericItemId.isEmpty {
            return item.genericItemId
        }

        return nil
    }

    private func productItemId(for item: ShoppingListItem) -> String? {
        if let productId = item.productId,
           !productId.isEmpty {
            return productId
        }

        if item.subCategory == .product,
           !item.genericItemId.isEmpty {
            return item.genericItemId
        }

        if item.itemType == ShoppingListSubCategory.product.rawValue,
           let itemId = item.itemId,
           !itemId.isEmpty {
            return itemId
        }

        return nil
    }
}

extension ShoppingListItemDetailView {

    private func detailRow(
        title: String,
        value: String,
        systemImage: String
    ) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 8) {
                Label(title, systemImage: systemImage)
                    .foregroundStyle(.secondary)
                    .fixedSize()
                Spacer(minLength: 12)
                Text(value)
                    .multilineTextAlignment(.trailing)
            }

            VStack(alignment: .leading, spacing: 3) {
                Label(title, systemImage: systemImage)
                    .foregroundStyle(.secondary)
                Text(value)
            }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    private func moneyTile(
        title: String,
        value: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(WorkspaceInputSurface())
    }

    private func displayName(_ item: ShoppingListItem) -> String {
        if !item.name.isEmpty {
            return item.name
        }

        if let productName = item.productName,
           !productName.isEmpty {
            return productName
        }

        if let dbItemName = item.dbItemName,
           !dbItemName.isEmpty {
            return dbItemName
        }

        if let purchasedItem = item.purchasedItem,
           !purchasedItem.isEmpty {
            return purchasedItem
        }

        return "Shopping Item"
    }

    private func hasPlannedMoney(_ item: ShoppingListItem) -> Bool {
        item.plannedUnitCostCents != nil ||
        item.plannedUnitPriceCents != nil ||
        item.plannedTotalCostCents != nil ||
        item.plannedTotalPriceCents != nil
    }

    private func hasCustomerPrice(_ item: ShoppingListItem) -> Bool {
        customerUnitPriceCents(item) != nil || customerTotalPriceCents(item) != nil
    }

    private func customerUnitPriceCents(_ item: ShoppingListItem) -> Int? {
        if let productItem {
            let sellPrice = productItem.productSellPriceCents
            if sellPrice > 0 {
                return sellPrice
            }
        }

        if let sellPrice = dataBaseItem?.sellPrice,
           sellPrice > 0 {
            return Int(sellPrice.rounded())
        }

        return item.plannedUnitPriceCents
    }

    private func customerTotalPriceCents(_ item: ShoppingListItem) -> Int? {
        let quantity = Double(item.quantity ?? "") ?? 1

        if let productItem {
            let sellPrice = productItem.productSellPriceCents
            if sellPrice > 0 {
                return Int((Double(sellPrice) * quantity).rounded())
            }
        }

        if let sellPrice = dataBaseItem?.sellPrice,
           sellPrice > 0 {
            return Int((sellPrice * quantity).rounded())
        }

        return item.plannedTotalPriceCents
    }

    private func itemIcon(_ item: ShoppingListItem) -> String {
        switch item.subCategory {
        case .product:
            return "shippingbox.fill"

        case .chemical:
            return "drop"

        case .part:
            return "wrench.and.screwdriver"

        case .custom:
            return "shippingbox"

        case .dataBase:
            return "tray.full"
        }
    }
    private func statusTint(_ item: ShoppingListItem) -> Color {
        item.status.shoppingTint
    }
}

// Reads live invoice links without coupling the shopping/purchase Codable models to billing.
private struct ShoppingListItemEditSheet: View {
    private enum Operation {
        case save, delete
    }

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var masterDataManager: MasterDataManager

    let item: ShoppingListItem
    let itemName: String
    let companyId: String
    let shoppingVM: ShoppingListViewModel
    let onSave: (String) -> Void
    let onDelete: () -> Void

    @State private var description: String
    @State private var operation: Operation?
    @State private var showDeleteConfirmation = false
    @State private var errorMessage: String?

    init(
        item: ShoppingListItem,
        itemName: String,
        companyId: String,
        shoppingVM: ShoppingListViewModel,
        onSave: @escaping (String) -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.item = item
        self.itemName = itemName
        self.companyId = companyId
        self.shoppingVM = shoppingVM
        self.onSave = onSave
        self.onDelete = onDelete
        _description = State(initialValue: item.description)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "Edit Shopping Item", systemImage: "cart", subtitle: itemName)

                WorkspacePanel(title: "Description", systemImage: "note.text") {
                    TextField("Description", text: $description, axis: .vertical)
                        .lineLimit(3...8)
                        .modifier(WorkspaceInputSurface())
                }

                Button(role: .destructive) {
                    showDeleteConfirmation = true
                } label: {
                    HStack {
                        if operation == .delete {
                            ProgressView()
                        }
                        Label(operation == .delete ? "Deleting…" : "Delete Item", systemImage: "trash")
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .rose))
            }
            .padding(14)
            .disabled(operation != nil)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceEditActions(
                isSaving: operation == .save,
                canSave: description != item.description,
                cancel: { dismiss() },
                save: { Task { await perform(.save) } }
            )
            .disabled(operation == .delete)
        }
        .interactiveDismissDisabled(operation != nil)
        .alert("Delete Shopping Item?", isPresented: $showDeleteConfirmation) {
            Button("Delete", role: .destructive) {
                Task { await perform(.delete) }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This will permanently delete \(itemName) from the shopping list.")
        }
        .alert("Shopping Item", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func perform(_ action: Operation) async {
        guard operation == nil, masterDataManager.currentCompany?.id == companyId else { return }
        operation = action
        defer { operation = nil }

        do {
            switch action {
            case .save:
                try await shoppingVM.updateShoppingListDescription(
                    companyId: companyId,
                    shoppingListItemId: item.id,
                    newDescription: description
                )
                onSave(description)
            case .delete:
                try await shoppingVM.deleteShoppingListItem(companyId: companyId, shoppingListItemId: item.id)
                onDelete()
            }
            dismiss()
        } catch {
            errorMessage = error.userFacingMessage
        }
    }
}

struct PartInvoiceStatusCard: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    let companyId: String
    let collection: String
    let recordId: String
    @State private var invoiceId = ""
    @State private var status = ""
    @State private var workflow = ""
    @State private var message = ""
    @State private var observedPath = ""
    @State private var listener: ListenerRegistration?
    @State private var canRecordOffline = false
    @State private var offlineAction = ""
    @State private var offlineValue = ""
    @State private var showingOfflinePrompt = false
    @State private var savingOffline = false
    private var path: String { "companies/\(companyId)/\(collection)/\(recordId)" }
    private var invoiceURL: URL? {
        let base = AppEnvironment.current == .dev ? "https://the-pool-app-dev.web.app" : "https://dripdrop-poolapp.com"
        return URL(string: base)?.appendingPathComponent("company/sales/invoices").appendingPathComponent(invoiceId)
    }
    var body: some View {
        Group {
            if !invoiceId.isEmpty || !workflow.isEmpty || !message.isEmpty || canRecordOffline {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Invoice", systemImage: "doc.text").font(.headline)
                    if !status.isEmpty || !workflow.isEmpty {
                        Text(billingStatusText).font(.subheadline)
                    }
                    if canRecordOffline {
                        Button("Invoiced externally") { openOfflinePrompt("externalInvoice") }.disabled(savingOffline)
                        Button("Cash received") { openOfflinePrompt("cashReceived") }.disabled(savingOffline)
                    }
                    if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.orange) }
                    if !invoiceId.isEmpty, let invoiceURL {
                        Link("Open Invoice in Sales", destination: invoiceURL)
                            .buttonStyle(WorkspaceOutlinedButtonStyle())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .task(id: path) {
            listener?.remove()
            let requestedPath = path
            observedPath = requestedPath
            invoiceId = ""; status = ""; workflow = ""; message = ""
            listener = Firestore.firestore().document(requestedPath).addSnapshotListener { snapshot, error in
                Task { @MainActor in
                    guard observedPath == requestedPath else { return }
                    if let error { message = error.userFacingMessage; return }
                    let data = snapshot?.data() ?? [:]
                    invoiceId = data["salesInvoiceId"] as? String ?? data["invoiceId"] as? String ?? ""
                    status = data["invoiceStatus"] as? String ?? ""
                    workflow = data["billingAutomationStatus"] as? String ?? ""
                    message = data["billingAutomationError"] as? String ?? ""
                    canRecordOffline = collection == "shoppingList" && (invoiceId.isEmpty || status == "draft") &&
                        masterDataManager.hasCompanyPermission("404") && data["invoiced"] as? Bool != true &&
                        [data["jobId"], data["workOrderId"], data["assignedJobId"]].allSatisfy { ($0 as? String ?? "").isEmpty } &&
                        (data["customerId"] as? String ?? "").isEmpty == false && data["materialUsageOnly"] as? Bool != true
                }
            }
        }
        .alert(offlineAction == "cashReceived" ? "Cash received" : "Invoiced externally", isPresented: $showingOfflinePrompt) {
            TextField(offlineAction == "cashReceived" ? "Amount in dollars" : "Invoice reference", text: $offlineValue)
            Button("Cancel", role: .cancel) {}
            Button("Record") { Task { await recordOffline() } }
        }
        .onDisappear { observedPath = ""; listener?.remove(); listener = nil }
    }
    private var billingStatusText: String {
        switch workflow {
        case "awaitingNextBill": return "Queued for the next recurring service bill."
        case "nextBillAttached": return "Included on the recurring service invoice."
        case "awaitingDelivery": return "Invoice will be created after delivery or installation."
        case "awaitingExternalBilling": return "Awaiting external billing."
        case "cashReceived": return "Cash received"
        case "externalInvoice": return "Invoiced externally"
        case "includedOnJobInvoice": return "Included on job invoice"
        default: return status.isEmpty ? workflow : status
        }
    }

    private func openOfflinePrompt(_ action: String) {
        offlineAction = action
        offlineValue = ""
        showingOfflinePrompt = true
    }

    private func recordOffline() async {
        guard !savingOffline else { return }
        savingOffline = true
        defer { savingOffline = false }
        let value = offlineValue.trimmingCharacters(in: .whitespacesAndNewlines)
        var data: [String: Any] = ["companyId": companyId, "shoppingItemId": recordId, "action": offlineAction]
        if offlineAction == "cashReceived" {
            guard let decimal = Decimal(string: value, locale: .current) else {
                message = "Enter the cash amount received."
                return
            }
            let cents = NSDecimalNumber(decimal: decimal * 100).doubleValue
            guard cents.isFinite, cents > 0, cents <= 999999999999, cents.rounded() == cents else {
                message = "Enter a positive amount in dollars and cents."
                return
            }
            data["amountCents"] = Int(cents)
        } else {
            data["reference"] = value
        }
        do {
            _ = try await Functions.functions().httpsCallable("recordPartOfflineBilling").call(data)
        } catch {
            message = error.userFacingMessage
        }
    }

}
