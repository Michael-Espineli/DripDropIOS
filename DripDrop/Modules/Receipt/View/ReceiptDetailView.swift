//
//  ReceiptDetailView.swift
//  Pool-Sec-Mac-V2
//
//  Created by Michael Espineli on 8/16/23.
//

import SwiftUI
import ContactsUI
#if os(iOS)

import UIKit
enum FilePickerType:Identifiable{
    case photo, file, contact
    var id:Int {
        hashValue
    }
}
struct ReceiptDetailView: View {
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @StateObject private var receiptFileVM = ReceiptFileViewModel()

    let receipt: Receipt
    @State private var selectedReceipt: Receipt?
    @State private var showAttachmentPicker = false
    @State private var pickerType: FilePickerType?
    @State private var attachmentTarget: (companyID: String, receipt: Receipt)?
    @State private var selectedImage: UIImage?
    @State private var selectedDocumentURL: URL?
    @State private var selectedContact: CNContact?

    private var displayedReceipt: Receipt { selectedReceipt ?? receipt }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WorkspaceIdentityHeader(
                    title: displayedReceipt.storeName.flatMap { $0.isEmpty ? nil : $0 } ?? "Receipt",
                    eyebrow: "Purchase receipt",
                    subtitle: displayedReceipt.date.map { fullDate(date: $0) } ?? "",
                    systemImage: "receipt"
                )
                summary
                attachments
                items
            }
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Receipt Details")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: masterDataManager.selectedReceipt) { selection in
            guard let selection else { return }
            selectedReceipt = selection
        }
        .onChange(of: receipt.id) { _ in selectedReceipt = nil }
        .onChange(of: displayedReceipt.id) { _ in
            selectedImage = nil
            selectedDocumentURL = nil
        }
        .onChange(of: selectedImage) { image in
            guard let target = attachmentTarget, let image else { return }
            receiptFileVM.saveReceiptPhoto(companyId: target.companyID, receipt: target.receipt, receiptPhoto: image)
        }
        .onChange(of: selectedDocumentURL) { url in
            guard let target = attachmentTarget, let url else { return }
            receiptFileVM.saveReceiptFile(companyId: target.companyID, receipt: target.receipt, documentUrl: url)
        }
        .sheet(item: $pickerType) { type in
            NavigationView {
                switch type {
                case .photo:
                    ImagePicker(image: $selectedImage)
                case .file:
                    DocumentPicker(filePath: $selectedDocumentURL)
                case .contact:
                    ContactPicker(selectedContact: $selectedContact)
                }
            }
        }
    }

    private var summary: some View {
        WorkspacePanel(title: "Receipt Summary", systemImage: "list.bullet.rectangle") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), alignment: .topLeading)], alignment: .leading, spacing: 12) {
                WorkspaceDetailField(title: "Total After Tax", value: PurchaseMoneyFormatter.string(fromStoredCents: displayedReceipt.costAfterTax))
                WorkspaceDetailField(title: "Subtotal", value: PurchaseMoneyFormatter.string(fromStoredCents: displayedReceipt.cost))
                WorkspaceDetailField(title: "Items", value: displayedReceipt.numberOfItems.formatted())
                WorkspaceDetailField(title: "Reference", value: displayedReceipt.invoiceNum ?? "")
                WorkspaceDetailField(title: "Technician", value: displayedReceipt.tech ?? "")
                WorkspaceDetailField(title: "Receipt ID", value: displayedReceipt.id)
            }
        }
    }

    private var attachments: some View {
        WorkspacePanel(title: "Attachments", systemImage: "paperclip") {
            if let urls = displayedReceipt.pdfUrlList, !urls.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(urls, id: \.self) { url in
                            ImageDisplayPopUp(urlString: url)
                                .frame(width: 128, height: 128)
                                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            } else if selectedImage == nil && selectedDocumentURL == nil {
                Text("No attachments yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if let selectedImage {
                Image(uiImage: selectedImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 160)
                    .accessibilityLabel("Selected receipt photo")
            }

            if let selectedDocumentURL {
                Label(selectedDocumentURL.lastPathComponent, systemImage: "doc")
                    .font(.subheadline)
            }

            Button { showAttachmentPicker = true } label: {
                Label("Add Attachment", systemImage: "plus")
            }
            .buttonStyle(WorkspaceOutlinedButtonStyle())
            .disabled(masterDataManager.currentCompany == nil)
            .confirmationDialog("Add Attachment", isPresented: $showAttachmentPicker) {
                Button("Photo") { openAttachmentPicker(.photo) }
                Button("File") { openAttachmentPicker(.file) }
            }
        }
    }

    private func openAttachmentPicker(_ type: FilePickerType) {
        guard let companyID = masterDataManager.currentCompany?.id else { return }
        attachmentTarget = (companyID, displayedReceipt)
        pickerType = type
    }

    private var items: some View {
        WorkspacePanel(title: "Purchased Items", systemImage: "cart") {
            if let itemIDs = displayedReceipt.purchasedItemIds, !itemIDs.isEmpty {
                ForEach(itemIDs, id: \.self) { id in
                    Label(id, systemImage: "tag")
                        .font(.subheadline)
                        .textSelection(.enabled)
                        .padding(.vertical, 3)
                }
            } else {
                Text("No linked purchased items.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
#endif
