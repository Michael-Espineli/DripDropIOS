//
//  StopDataReadingInputView.swift
//  BuisnessSide
//
//  Created by Michael Espineli on 12/5/23.
//

import SwiftUI

struct StopDataReadingInputView: View {
    @Binding var stopDataList:[StopData]
    var template:SavedReadingsTemplate
    var bodyOfWaterId:String
    @State var input:String = ""
    @Binding var selectedId:String
    let selectedIdList:[String]
    @Binding var stopData:StopData
    
    var serviceStopId:String
    var serviceDate:Date
    var customerId:String
    var serviceLocationId:String
    @FocusState var chemicalInput:Bool
    @State private var isSyncingInput = false


    var body: some View {
        WaterReadingEntryCard(
            name: template.name,
            unit: template.UOM,
            amounts: template.amount,
            input: $input,
            selectedAmount: currentReading?.amount,
            isExpanded: isExpanded,
            inputFocus: $chemicalInput,
            onOpen: { selectedId = template.readingsTemplateId },
            onSelectAmount: { input = $0 }
        )
        .onChange(of: stopData, perform: { datum in
            syncInput(from: datum)
        })
        .onAppear(perform: {
            syncInput(from: stopData)
        })
        .onChange(of: bodyOfWaterId, perform: { id in
            syncInput(from: stopData)
        })
        .onChange(of: selectedId, perform: { change in
            chemicalInput = false
        })
        .onChange(of: input, perform: { change in
            guard !isSyncingInput, !chemicalInput else { return }

            advanceSelectedInput()
            upsertReading(amount: change)
        })
        .onChange(of: chemicalInput, perform: { change in
            if !change {
                upsertReading(amount: input)
            }
        })
    }
}

private extension StopDataReadingInputView {
    var isExpanded: Bool {
        selectedId == template.readingsTemplateId
    }

    var currentReading: Reading? {
        reading(in: stopData)
    }

    func syncInput(from data: StopData) {
        let storedAmount = reading(in: data)?.amount ?? ""
        guard input != storedAmount else { return }

        isSyncingInput = true
        input = storedAmount
        DispatchQueue.main.async {
            isSyncingInput = false
        }
    }

    func reading(in data: StopData) -> Reading? {
        data.readings.first(where: readingMatchesCurrentBodyOfWater)
    }

    func readingMatchesCurrentBodyOfWater(_ reading: Reading) -> Bool {
        itemMatchesBodyOfWater(reading.bodyOfWaterId) && readingMatchesTemplate(reading)
    }

    func readingMatchesTemplate(_ reading: Reading) -> Bool {
        let templateKeys = [
            template.id,
            template.readingsTemplateId,
            template.name
        ]

        return templateKeys.contains { key in
            matches(key, reading.templateId) ||
            matches(key, reading.universalTemplateId) ||
            matches(key, reading.name)
        }
    }

    func upsertReading(amount: String) {
        let trimmedAmount = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        stopData.readings.removeAll(where: readingMatchesCurrentBodyOfWater)

        guard !trimmedAmount.isEmpty else { return }

        stopData.readings.append(Reading(
            id: UUID().uuidString,
            templateId: template.id,
            universalTemplateId: template.readingsTemplateId,
            dosageType: template.chemType,
            name: template.name,
            amount: trimmedAmount,
            UOM: template.UOM,
            bodyOfWaterId: bodyOfWaterId
        ))
    }

    func advanceSelectedInput() {
        guard let index = selectedIdList.firstIndex(where: { $0 == selectedId }) else { return }
        let totalIndex = selectedIdList.count - 1

        if index == totalIndex {
            selectedId = ""
        } else {
            selectedId = selectedIdList[index + 1]
        }
    }

    func matches(_ lhs: String?, _ rhs: String?) -> Bool {
        let left = normalizedTemplateKey(lhs)
        let right = normalizedTemplateKey(rhs)

        return !left.isEmpty && left == right
    }

    func itemMatchesBodyOfWater(_ itemBodyOfWaterId: String) -> Bool {
        let itemId = normalizedTemplateKey(itemBodyOfWaterId)
        let selectedId = normalizedTemplateKey(bodyOfWaterId)

        return itemId.isEmpty || itemId == selectedId
    }

    func normalizedTemplateKey(_ value: String?) -> String {
        (value ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }
}

struct WaterReadingEntryCard: View {
    let name: String
    let unit: String
    let amounts: [String]
    @Binding var input: String
    let selectedAmount: String?
    let isExpanded: Bool
    let inputFocus: FocusState<Bool>.Binding
    let onOpen: () -> Void
    let onSelectAmount: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onOpen) {
                header
            }
            .buttonStyle(.plain)

            if isExpanded {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(amounts, id: \.self) { amount in
                            Button {
                                onSelectAmount(amount)
                            } label: {
                                amountChip(amount, isSelected: selectedAmount == amount)
                            }
                            .buttonStyle(.plain)
                        }

                        readingInputField
                    }
                    .padding(.vertical, 1)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.listColor.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isExpanded ? Color.poolBlue.opacity(0.35) : Color.black.opacity(0.05), lineWidth: 1)
        )
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "testtube.2")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(statusTint)
                .frame(width: 34, height: 34)
                .background(statusTint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if !unit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(unit)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            if hasValue {
                Text(displayValue)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.poolGreen)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.poolGreen.opacity(0.12), in: Capsule())
            }

            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }

    private var trimmedInput: String {
        input.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasValue: Bool {
        !trimmedInput.isEmpty
    }

    private var displayValue: String {
        guard hasValue else { return "-" }
        return trimmedInput
    }

    private var statusTint: Color {
        if hasValue { return Color.poolGreen }
        if isExpanded { return Color.poolBlue }
        return Color.secondary.opacity(0.75)
    }

    private var readingInputField: some View {
        TextField("Input", text: $input)
            .accessibilityLabel("\(name) reading")
            .focused(inputFocus)
            .keyboardType(.decimalPad)
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .frame(width: 88, height: 36)
            .background(WorkspaceCardBackground(light: Color(.systemBackground)), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(inputFocus.wrappedValue ? Color.poolBlue.opacity(0.55) : Color.secondary.opacity(0.18), lineWidth: 1)
            }
    }

    private func amountChip(_ amount: String, isSelected: Bool) -> some View {
        Text(amount)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(minWidth: 44, minHeight: 36)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? AnyShapeStyle(Color.poolGreen) : AnyShapeStyle(WorkspaceCardBackground(light: Color(.systemBackground))))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSelected ? Color.poolGreen : Color.secondary.opacity(0.18), lineWidth: 1)
            }
    }

}
