//
//  IndustryTypePicker.swift
//  ThePoolApp
//
//  Created by Michael Espineli on 12/14/23.
//

import SwiftUI
import Contacts

struct IndustryTypePicker: View {
    private let dataService: any ProductionDataServiceProtocol
    @StateObject private var VM: IndustryTypePickerViewModel
    @FocusState private var isZipFocused: Bool

    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
        _VM = StateObject(wrappedValue: IndustryTypePickerViewModel(dataService: dataService))
    }

    var body: some View {
        SignUpPage(title: "Set Up Your Company", systemImage: "building.2") {
            services
            regions
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar {
                NavigationLink {
                    SignUpView(
                        dataService: dataService,
                        services: VM.selectedIndustryTypes,
                        serviceZipCodes: VM.selectedZipCodes
                    )
                } label: {
                    Label("Next", systemImage: "arrow.right")
                }
                .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
                .disabled(VM.selectedIndustryTypes.isEmpty || VM.selectedZipCodes.isEmpty)
            }
        }
        .task(id: VM.zipCode) {
            try? await VM.getCityFromZip()
        }
    }

    private var services: some View {
        WorkspacePanel(title: "Services Offered", systemImage: "checklist") {
            Text("Select at least one service.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            ForEach(VM.industryTypes, id: \.self) { type in
                let isSelected = VM.selectedIndustryTypes.contains(type)
                Button {
                    if isSelected {
                        VM.selectedIndustryTypes.removeAll { $0 == type }
                    } else {
                        VM.selectedIndustryTypes.append(type)
                    }
                } label: {
                    HStack {
                        Text(type)
                        Spacer(minLength: 8)
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                            .accessibilityHidden(true)
                    }
                    .modifier(WorkspaceInputSurface())
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var regions: some View {
        WorkspacePanel(title: "Service Area", systemImage: "mappin.and.ellipse") {
            Text("Add at least one service ZIP code.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack(alignment: .bottom, spacing: 10) {
                WorkspaceEditField(title: "ZIP Code") {
                    TextField("Enter ZIP code", text: $VM.zipCode)
                        .keyboardType(.numberPad)
                        .textContentType(.postalCode)
                        .focused($isZipFocused)
                }

                Button {
                    isZipFocused = false
                    Task { try? await VM.addZipToList() }
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .emerald))
                .disabled(!VM.canAddZip)
            }

            if let address = VM.placemark?.postalAddress {
                Text([address.city, address.state].filter { !$0.isEmpty }.joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !VM.selectedZipCodes.isEmpty {
                zipCodes("Selected ZIP Codes", codes: VM.selectedZipCodes, systemImage: "xmark") { zip in
                    VM.selectedZipCodes.removeAll { $0 == zip }
                }
            }

            let availableZipCodes = VM.commonZipCodes.filter { !VM.selectedZipCodes.contains($0) }
            if !availableZipCodes.isEmpty {
                zipCodes("Recently Added", codes: availableZipCodes, systemImage: "plus") { zip in
                    VM.selectedZipCodes.append(zip)
                }
            }

            if let location = VM.placemark?.location {
                MiniMapView(coordinates: location.coordinate)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }

    private func zipCodes(_ title: String, codes: [String], systemImage: String, action: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(codes, id: \.self) { zip in
                        Button {
                            action(zip)
                        } label: {
                            Label(zip, systemImage: systemImage)
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 10)
                                .frame(minHeight: 44)
                                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(systemImage == "xmark" ? "Remove ZIP code \(zip)" : "Add ZIP code \(zip)")
                    }
                }
            }
        }
    }
}
