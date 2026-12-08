//
//  CreateShoppingListItemView.swift
//  DripDrop
//
//  Created by Michael Espineli on 5/22/25.
//

import SwiftUI

struct CreateShoppingListItemView: View {
    @EnvironmentObject var dataService : ProductionDataService
    @Binding var itemType : ShoppingListSubCategory
    @Binding var name : String
    @Binding var quantity : String
    @Binding var addNewItem:Bool
    @Binding var dataBaseItem:DataBaseItem
    @Binding var productItem: GenericItem

    init(
        itemType: Binding<ShoppingListSubCategory>,
        name: Binding<String>,
        quantity: Binding<String>,
        addNewItem: Binding<Bool>,
        dataBaseItem: Binding<DataBaseItem>,
        productItem: Binding<GenericItem> = .constant(.emptyProductCatalogItem)
    ) {
        _itemType = itemType
        _name = name
        _quantity = quantity
        _addNewItem = addNewItem
        _dataBaseItem = dataBaseItem
        _productItem = productItem
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Item Type", selection: $itemType) {
                Text(ShoppingListSubCategory.product.rawValue).tag(ShoppingListSubCategory.product)
                Text(ShoppingListSubCategory.custom.rawValue).tag(ShoppingListSubCategory.custom)
            }
            .pickerStyle(.segmented)

            switch itemType {
            case .product:
                Button {
                    addNewItem.toggle()
                } label: {
                    pickerLabel(
                        productItem.id.isEmpty ? "Select Product" : productItem.productDisplayName,
                        systemImage: "shippingbox"
                    )
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $addNewItem) {
                    ProductCatalogPicker(dataService: dataService, product: $productItem, onlyPartPurchaseAvailable: true)
                }
            case .chemical:
                Text("chemical View")
            case .part:
                Text("part View")
            case .custom:
                itemField("Item Name", text: $name)
            case .dataBase:
                Button {
                    addNewItem.toggle()
                } label: {
                    pickerLabel(
                        dataBaseItem.id.isEmpty ? "Select Vendor Item" : dataBaseItem.name,
                        systemImage: "tag"
                    )
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $addNewItem) {
                    ReceiptDataBaseItemPicker(dataService: dataService, addNewItem: $addNewItem, dBItem: $dataBaseItem)
                }
            }

            itemField("Quantity", text: $quantity, keyboard: .decimalPad)
        }
    }

    private func pickerLabel(_ value: String, systemImage: String) -> some View {
        HStack(spacing: 10) {
            Label(value, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .modifier(WorkspaceInputSurface())
        .contentShape(Rectangle())
    }

    private func itemField(_ title: String, text: Binding<String>, keyboard: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            TextField(title, text: text)
                .keyboardType(keyboard)
                .modifier(WorkspaceInputSurface())
        }
    }
}
