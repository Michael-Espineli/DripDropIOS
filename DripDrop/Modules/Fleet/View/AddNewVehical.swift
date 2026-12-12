//
//  AddNewVehical.swift
//  DripDrop
//
//  Created by Michael Espineli on 7/6/24.
//

import SwiftUI

struct AddNewVehical: View {
    @EnvironmentObject var masterDataManager: MasterDataManager
    @Environment(\.dismiss) private var dismiss
    @StateObject var VM : FleetViewModel

    init(dataService: any ProductionDataServiceProtocol) {
        _VM = StateObject(wrappedValue: FleetViewModel(dataService: dataService))
    }
    @FocusState private var focusedField: NewVehicalFormLabels?
//Form
    @State var nickName:String = ""
    @State var vehicalType:VehicalType = .truck
    @State var year:String = ""
    @State var make:String = ""
    @State var model:String = ""
    @State var color:String = ""
    @State var plate:String = ""
    @State var datePurchased:Date = Date()
    @State var miles:String = "0"
    @State var status:VehicalStatus = .active

    //Alert
    @State var alertMessage:String = ""
    @State var showAlert:Bool = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                WorkspaceCreateHeader(title: "New Vehicle", systemImage: "car")
                form
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceCreateActionBar(cancel: { dismiss() }) {
                submitButton
            }
        }
        .alert(alertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) { }
        }
    }
}

//#Preview {
//    AddNewVehical()
//}
extension AddNewVehical {
    private var form: some View {
        VStack(spacing: 14) {
            WorkspacePanel(title: "Vehicle Details", systemImage: "car") {
                vehicleField("Nickname", text: $nickName, field: .nickName)

                Picker("Vehicle Type", selection: $vehicalType) {
                    ForEach(VehicalType.allCases, id: \.self) { type in
                        Text(type.rawValue).tag(type)
                    }
                }
                .pickerStyle(.segmented)

                vehicleField("Year", text: $year, field: .year)
                vehicleField("Make", text: $make, field: .make)
                vehicleField("Model", text: $model, field: .model)
                vehicleField("Color", text: $color, field: .color)
                vehicleField("License Plate", text: $plate, field: .plate)
            }

            WorkspacePanel(title: "Purchase & Status", systemImage: "gauge.with.dots.needle.bottom.50percent") {
                vehicleField("Mileage", text: $miles, field: .miles)
                DatePicker("Purchase Date", selection: $datePurchased, in: ...Date(), displayedComponents: .date)
                Picker("Status", selection: $status) {
                    ForEach(VehicalStatus.allCases, id: \.self) { status in
                        Text(status.rawValue).tag(status)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
        .onSubmit {
            switch focusedField {
            case .nickName: focusedField = .year
            case .year: focusedField = .make
            case .make: focusedField = .model
            case .model: focusedField = .color
            case .color: focusedField = .plate
            case .plate: focusedField = .miles
            default: focusedField = nil
            }
        }
    }

    private func vehicleField(_ title: String, text: Binding<String>, field: NewVehicalFormLabels) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            TextField(title, text: text)
                .keyboardType(field == .miles ? .decimalPad : .default)
                .focused($focusedField, equals: field)
                .submitLabel(field == .miles ? .done : .next)
                .modifier(WorkspaceInputSurface())
        }
    }

    var submitButton: some View {
        Button(action: {
            Task{
                guard let milesNum = Double(miles) else {
                    alertMessage = "miles are not a number"
                    print(alertMessage)
                    showAlert = true
                    return
                }
                if let selectedCompany = masterDataManager.currentCompany {
                    do {
                        try await VM.addNewVehical(
                            companyId:selectedCompany.id,
                            vehical:Vehical(
                                id: UUID().uuidString,
                                nickName: nickName,
                                vehicalType: vehicalType,
                                year: year,
                                make: make,
                                model: model,
                                color: color,
                                plate: plate,
                                datePurchased: datePurchased,
                                miles: milesNum,
                                status: status
                            )
                        )
                        alertMessage = "Successfully Added"
                        print(alertMessage)
                        showAlert = true
                        nickName = ""
                        vehicalType = .truck
                        year = ""
                        make = ""
                        model = ""
                        color = ""
                        plate = ""
                        miles = "0"
                        datePurchased = Date()
                        
                        dismiss()
                    } catch {
                        alertMessage = "Failed"
                        print(alertMessage)
                        showAlert = true
                        print(error)
                    }
                }
            }
        },
               label: {
            Label("Add Vehicle", systemImage: "checkmark")
        })
        .buttonStyle(WorkspaceCreatePrimaryButtonStyle())
    }
}
