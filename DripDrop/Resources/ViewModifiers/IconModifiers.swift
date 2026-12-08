//
//  IconModifiers.swift
//  DripDrop
//
//  Created by Michael Espineli on 6/2/25.
//
import SwiftUI

enum ListAction {
    case filter, add, search, refresh, templates

    var systemImage: String {
        switch self {
        case .filter: "slider.horizontal.3"
        case .add: "plus"
        case .search: "magnifyingglass"
        case .refresh: "arrow.clockwise"
        case .templates: "square.stack.3d.up"
        }
    }

    var tint: Color {
        switch self {
        case .filter: .orange
        case .add: .poolGreen
        case .search: .poolBlue
        case .refresh: .purple
        case .templates: .teal
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .filter: "Filter"
        case .add: "Add"
        case .search: "Search"
        case .refresh: "Refresh"
        case .templates: "Templates"
        }
    }
}

struct ListActionIcon: View {
    static let size: CGFloat = 40

    let action: ListAction
    var isSelected: Bool
    var title: LocalizedStringKey?

    init(_ action: ListAction, isSelected: Bool = false, title: LocalizedStringKey? = nil) {
        self.action = action
        self.isSelected = isSelected
        self.title = title
    }

    var body: some View {
        Image(systemName: action.systemImage)
            .font(.body.weight(.semibold))
            .foregroundStyle(isSelected ? Color.white : action.tint)
            .frame(width: Self.size, height: Self.size)
            .background(isSelected ? action.tint : action.tint.opacity(0.13), in: Circle())
            .contentShape(Circle())
            .accessibilityLabel(title ?? action.title)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct ListActionDock<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        VStack(spacing: 10) { content }
            .buttonStyle(.plain)
            .padding(7)
            .background(.regularMaterial, in: shape)
            .overlay { shape.stroke(Color.primary.opacity(0.08), lineWidth: 1) }
            .padding(.trailing, 14)
            .padding(.bottom, UIDevice.isIPhone ? 18 : 14)
    }
}

extension View {
    func listActionDock<Actions: View>(
        isVisible: Bool = true,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        safeAreaInset(edge: .bottom, alignment: .trailing, spacing: 0) {
            if isVisible {
                ListActionDock { actions() }
            }
        }
    }
}

struct ListActionSearchField: View {
    let prompt: LocalizedStringKey
    @Binding var text: String
    var focusesOnAppear = true
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: ListAction.search.systemImage)
                .foregroundStyle(ListAction.search.tint)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($isFocused)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(10)
        .background(WorkspaceCardBackground(light: .background), in: RoundedRectangle(cornerRadius: 8))
        .onAppear { isFocused = focusesOnAppear }
    }
}

struct SearchIconModifer:ViewModifier{
    @Environment(\.colorScheme) var colorScheme

    func body(content: Content) -> some View {
        content
            .font(.headline)
            .foregroundColor(Color.white)
            .padding(8)
            .background(Color.poolBlue)
            .cornerRadius(5)
    }
}
struct FilterIconModifer:ViewModifier{
    @Environment(\.colorScheme) var colorScheme

    func body(content: Content) -> some View {
        content
            .font(.headline)
            .foregroundColor(Color.white)
            .padding(8)
            .background(Color.orange)
            .cornerRadius(5)
    }
}
struct PlusIconModifer:ViewModifier{
    @Environment(\.colorScheme) var colorScheme

    func body(content: Content) -> some View {
        content
            .font(.headline)
            .foregroundColor(Color.white)
            .padding(8)
            .background(Color.poolGreen)
            .cornerRadius(5)
    }
}
