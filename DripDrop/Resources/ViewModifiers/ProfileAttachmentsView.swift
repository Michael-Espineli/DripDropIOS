import FirebaseFirestore
import SwiftUI

struct ProfileAttachment: Identifiable {
    let id: String
    var name: String
    var url: String
    var description: String

    static func webURL(_ value: String) -> URL? {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"^https?://[^/\s?#@\\]+(?:[/?#][^\s\\]*)?$"#
        guard value.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil,
              let components = URLComponents(string: value),
              let host = components.host, !host.isEmpty,
              let url = components.url, url.absoluteString.utf16.count <= 2048 else { return nil }
        return url
    }
}

struct ProfileAttachmentsView: View {
    @EnvironmentObject private var dataService: ProductionDataService
    let profile: DocumentReference
    let canEdit: Bool

    @State private var links: [ProfileAttachment]?
    @State private var editor: ProfileAttachment?
    @State private var toRemove: ProfileAttachment?
    @State private var removingLink = false
    @State private var loadError = false
    @State private var removeError = false
    @State private var reloadCount = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if loadError {
                Text("Could not load attachments.")
                    .foregroundStyle(.secondary)
                Button("Try again") { reloadCount += 1 }
            } else if let links {
                if links.isEmpty {
                    Text("No attachment links yet.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                ForEach(links) { attachment in
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            if let url = ProfileAttachment.webURL(attachment.url) {
                                Link(destination: url) {
                                    Label(attachment.name, systemImage: "arrow.up.right.square")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(minHeight: 44, alignment: .leading)
                                }
                            } else {
                                Text("\(attachment.name) (invalid link)")
                                    .font(.subheadline.weight(.semibold))
                            }
                            if !attachment.description.isEmpty {
                                Text(attachment.description)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                        if canEdit {
                            Menu {
                                Button { editor = attachment } label: { Label("Edit link", systemImage: "pencil") }
                                Button(role: .destructive) { toRemove = attachment } label: { Label("Remove link", systemImage: "trash") }
                            } label: {
                                Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Actions for \(attachment.name)")
                            .disabled(removingLink)
                        }
                    }
                }
            } else {
                ProgressView("Loading attachments…")
            }

            if canEdit && !loadError {
                Button {
                    editor = ProfileAttachment(id: UUID().uuidString, name: "", url: "", description: "")
                } label: {
                    Label("Add link", systemImage: "plus")
                        .modifier(AddButtonModifier())
                }
                .disabled(removingLink)
            }
        }
        .task(id: reloadCount) {
            loadError = false
            do {
                for try await links in dataService.profileAttachments(profile: profile) {
                    self.links = links
                }
            } catch {
                if !Task.isCancelled { loadError = true }
            }
        }
        .sheet(item: $editor) { attachment in
            ProfileAttachmentEditor(attachment: attachment, isNew: attachment.name.isEmpty) { attachment, isNew in
                try await dataService.saveProfileAttachment(profile: profile, attachment: attachment, isNew: isNew)
            }
        }
        .confirmationDialog("Remove attachment link?", isPresented: Binding(
            get: { toRemove != nil },
            set: { if !$0 { toRemove = nil } }
        ), titleVisibility: .visible, presenting: toRemove) { attachment in
            Button("Remove link", role: .destructive) {
                Task { await remove(attachment) }
            }
        } message: { attachment in
            Text("Remove “\(attachment.name)” from this profile?")
        }
        .alert("Could not remove this link.", isPresented: $removeError) {
            Button("OK", role: .cancel) { }
        }
    }

    private func remove(_ attachment: ProfileAttachment) async {
        guard canEdit, !removingLink else { return }
        removingLink = true
        defer { removingLink = false }
        do {
            try await dataService.removeProfileAttachment(profile: profile, attachmentId: attachment.id)
        } catch {
            removeError = true
        }
    }
}

private struct ProfileAttachmentEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var attachment: ProfileAttachment
    let isNew: Bool
    let save: (ProfileAttachment, Bool) async throws -> Void

    @State private var isSaving = false
    @State private var errorMessage = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $attachment.name)
                TextField("Link URL", text: $attachment.url)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Description (optional)", text: $attachment.description, axis: .vertical)
                    .lineLimit(2...5)
                if !errorMessage.isEmpty {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .disabled(isSaving)
            .navigationTitle(isNew ? "Add attachment link" : "Edit attachment link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : "Save") { Task { await submit() } }
                        .disabled(isSaving)
                }
            }
        }
        .interactiveDismissDisabled(isSaving)
    }

    private func submit() async {
        guard !isSaving else { return }
        var link = attachment
        link.name = link.name.trimmingCharacters(in: .whitespacesAndNewlines)
        link.description = link.description.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !link.name.isEmpty, link.name.utf16.count <= 120 else {
            errorMessage = "Enter a name between 1 and 120 characters."
            return
        }
        guard let url = ProfileAttachment.webURL(link.url) else {
            errorMessage = "Enter a valid link beginning with https:// or http://."
            return
        }
        guard link.description.utf16.count <= 1000 else {
            errorMessage = "Use 1,000 characters or fewer for the description."
            return
        }
        link.url = url.absoluteString

        isSaving = true
        errorMessage = ""
        defer { isSaving = false }
        do {
            try await save(link, isNew)
            dismiss()
        } catch {
            errorMessage = "Could not save this link. Try again."
        }
    }
}

extension ProductionDataService {
    func profileAttachments(profile: DocumentReference) -> AsyncThrowingStream<[ProfileAttachment], Error> {
        AsyncThrowingStream { continuation in
            let listener = profile
                .collection("attachments")
                .order(by: "name")
                .addSnapshotListener { snapshot, error in
                    if let error {
                        continuation.finish(throwing: error)
                        return
                    }
                    let links = snapshot?.documents.compactMap { document -> ProfileAttachment? in
                        let data = document.data()
                        guard let name = data["name"] as? String, let url = data["url"] as? String else { return nil }
                        return ProfileAttachment(id: document.documentID, name: name, url: url, description: data["description"] as? String ?? "")
                    } ?? []
                    continuation.yield(links)
                }
            continuation.onTermination = { _ in listener.remove() }
        }
    }

    func saveProfileAttachment(profile: DocumentReference, attachment: ProfileAttachment, isNew: Bool) async throws {
        let reference = profile.collection("attachments").document(attachment.id)
        let fields: [String: Any] = ["name": attachment.name, "url": attachment.url, "description": attachment.description]
        if isNew {
            try await reference.setData(fields)
        } else {
            try await reference.updateData(fields)
        }
    }

    func removeProfileAttachment(profile: DocumentReference, attachmentId: String) async throws {
        try await profile.collection("attachments").document(attachmentId).delete()
    }
}
