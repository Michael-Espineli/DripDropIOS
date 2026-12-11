//
//  AddBodyOfWaterView.swift
//  BuisnessSide
//
//  Created by Michael Espineli on 12/2/23.
//


//
//  AddServiceLocationView.swift
//  BuisnessSide
//
//  Created by Michael Espineli on 12/2/23.
//

import SwiftUI

struct AddBodyOfWaterView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @EnvironmentObject var masterDataManager : MasterDataManager
    @State var serviceLocation:ServiceLocation
    @StateObject var bodyofWaterVM : BodyOfWaterViewModel
    init(dataService:any ProductionDataServiceProtocol,serviceLocation:ServiceLocation){
        _bodyofWaterVM = StateObject(wrappedValue: BodyOfWaterViewModel(dataService: dataService))
        _serviceLocation = State(wrappedValue: serviceLocation)
    }
    
//Body Of Water
    @State var shapes:[String] = ["Square","Rectangle","Kidney","Circular"]

    @State var name:String = "Main"
    @State var gallons:String = "16000"
    @State var material:String = BodyOfWaterMaterial.plaster.rawValue
    @State var notes:String = ""
    @State var shape:String = ""
    
    @State var length1:String = ""
    @State var depth1:String = ""
    @State var width1:String = ""
    
    @State var length2:String = ""
    @State var depth2:String = ""
    @State var width2:String = ""
    @State var lastFilled:Date = Date()

    //Alerts
    @State var showAlert:Bool = false
    @State var alertMessage:String = ""
    @State var showBodyOfWaterSheet:Bool = false
    
    @State var showTreeSheet:Bool = false
    @State var showBushSheet:Bool = false
    @State var showOtherSheet:Bool = false
    @State private var showDimensions:Bool = false
    @State private var isSaving:Bool = false

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    WorkspaceCreateHeader(title: "New Body of Water", systemImage: "drop.fill", subtitle: serviceLocationName)
                    bodyOfWater
                    dimensions
                    notesSection
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: isSaving ? nil : { dismiss() }) {
                submitButton
            }
        }
        .interactiveDismissDisabled(isSaving)
        .alert(alertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) { }
        }
    }
}

extension AddBodyOfWaterView {
    var bodyOfWater: some View {
        VStack(alignment: .leading, spacing: 12) {
            WorkspaceSectionHeading(title: "Details", systemImage: "list.bullet.rectangle")

            formTextField(
                title: "Name",
                placeholder: "Main",
                text: $name
            )

            LazyVGrid(columns: fieldColumns, spacing: 10) {
                formTextField(
                    title: "Gallons",
                    placeholder: "16000",
                    text: $gallons,
                    keyboardType: .numberPad
                )

                shapePicker

                formTextField(
                    title: "Material",
                    placeholder: "Plaster",
                    text: $material
                )

                lastFilledPicker
            }
        }
        .modifier(WorkspacePanelSurface())
    }

    var dimensions: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                WorkspaceSectionHeading(title: "Measurements", systemImage: "ruler")

                Spacer()

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showDimensions.toggle()
                    }
                } label: {
                    Label(showDimensions ? "Hide" : "Add", systemImage: showDimensions ? "chevron.up" : "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.poolGreen)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.poolGreen.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if showDimensions {
                LazyVGrid(columns: fieldColumns, spacing: 10) {
                    formTextField(title: "Length 1", placeholder: "Feet", text: $length1, keyboardType: .decimalPad)
                    formTextField(title: "Length 2", placeholder: "Feet", text: $length2, keyboardType: .decimalPad)
                    formTextField(title: "Depth 1", placeholder: "Feet", text: $depth1, keyboardType: .decimalPad)
                    formTextField(title: "Depth 2", placeholder: "Feet", text: $depth2, keyboardType: .decimalPad)
                    formTextField(title: "Width 1", placeholder: "Feet", text: $width1, keyboardType: .decimalPad)
                    formTextField(title: "Width 2", placeholder: "Feet", text: $width2, keyboardType: .decimalPad)
                }
            } else {
                Text("Optional length, width, and depth values can support future volume estimates.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .modifier(WorkspacePanelSurface())
    }

    var notesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            WorkspaceSectionHeading(title: "Notes", systemImage: "note.text")

            formTextField(
                title: "Service Notes",
                placeholder: "Add surface, access, or water condition notes...",
                text: $notes,
                lineLimit: 3...6
            )
        }
        .modifier(WorkspacePanelSurface())
    }

    var submitButton: some View {
        Button(action: saveBodyOfWater) {
            if isSaving {
                HStack {
                    ProgressView().tint(.white)
                    Text("Saving...")
                }
            } else {
                Label("Create Body of Water", systemImage: "checkmark")
            }
        }
        .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
        .disabled(isSaving)
    }

    var shapePicker: some View {
        menuField(
            title: "Shape",
            value: shape,
            placeholder: "Not specified"
        ) {
            Button("Not specified") {
                shape = ""
            }

            ForEach(shapes, id: \.self) { shapeOption in
                Button(shapeOption) {
                    shape = shapeOption
                }
            }
        }
    }

    var lastFilledPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Last Filled")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.primary.opacity(0.72))

            HStack {
                Image(systemName: "calendar")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.poolBlue)

                DatePicker("", selection: $lastFilled, in: ...Date(), displayedComponents: .date)
                    .labelsHidden()

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(WorkspaceInputSurface())
        }
    }

    var fieldColumns: [GridItem] {
        if horizontalSizeClass == .compact {
            return [GridItem(.flexible(), spacing: 10)]
        }

        return [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    }

    var serviceLocationName: String {
        let nickname = serviceLocation.nickName.trimmingCharacters(in: .whitespacesAndNewlines)
        let street = serviceLocation.address.streetAddress.trimmingCharacters(in: .whitespacesAndNewlines)

        if !nickname.isEmpty {
            return nickname
        }

        if !street.isEmpty {
            return street
        }

        return serviceLocation.customerName.isEmpty ? "Service location" : serviceLocation.customerName
    }

    func saveBodyOfWater() {
        guard !isSaving else { return }
        guard let company = masterDataManager.currentCompany else {
            alertMessage = "Select a company before adding a body of water."
            showAlert = true
            return
        }
        guard masterDataManager.hasCompanyPermission("52") else {
            alertMessage = PermissionErrorPresentation.companyPermission("52", action: "create bodies of water").userFacingMessage
            showAlert = true
            return
        }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            alertMessage = "Enter a name for this body of water."
            showAlert = true
            return
        }

        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await bodyofWaterVM.addBOWToLocationWithValidation(serviceLocation: serviceLocation,
                                                                       companyId: company.id,
                                                                       name: trimmedName,
                                                                       gallons: gallons,
                                                                       material: material,
                                                                       customerId: serviceLocation.customerId,
                                                                       serviceLocationId: serviceLocation.id,
                                                                       notes: notes,
                                                                       shape: shape,
                                                                       length: [length1,length2],
                                                                       depth: [depth1,depth2],
                                                                       width: [width1,width2],
                                                                       lastFilled: lastFilled)
                dismiss()
            } catch BodyOfWaterError.invalidCustomerId {
                alertMessage = "This service location is missing its customer."
                showAlert = true
            } catch {
                alertMessage = "Unable to add this body of water. \(error.userFacingMessage)"
                showAlert = true
            }
        }
    }

    func formTextField(
        title: String,
        placeholder: String,
        text: Binding<String>,
        keyboardType: UIKeyboardType = .default,
        lineLimit: ClosedRange<Int>? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.primary.opacity(0.72))

            Group {
                if let lineLimit {
                    TextField(placeholder, text: text, axis: .vertical)
                        .lineLimit(lineLimit)
                } else {
                    TextField(placeholder, text: text)
                }
            }
            .keyboardType(keyboardType)
            .modifier(WorkspaceInputSurface())
        }
    }

    func menuField<Content: View>(
        title: String,
        value: String,
        placeholder: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.primary.opacity(0.72))

            Menu {
                content()
            } label: {
                HStack(spacing: 8) {
                    Text(trimmedValue.isEmpty ? placeholder : trimmedValue)
                        .foregroundStyle(trimmedValue.isEmpty ? .secondary : .primary)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(WorkspaceInputSurface())
            }
            .buttonStyle(.plain)
        }
    }
}
