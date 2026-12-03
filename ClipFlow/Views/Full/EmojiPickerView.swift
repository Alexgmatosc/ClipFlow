import SwiftUI

struct EmojiPickerView: View {
    let entries: [PickerEntry]
    let selectedIndex: Int
    let onHoverIndex: (Int) -> Void
    let onSelect: (String) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        if entries.isEmpty {
            EmptyStateView(
                title: String(localized: "Sin coincidencias"),
                subtitle: String(localized: "Prueba con otro término de búsqueda.")
            )
        } else {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    PickerCellButton(
                        character: entry.char,
                        keywords: entry.keywords,
                        font: DesignTokens.Typography.emojiCell,
                        isSelected: index == selectedIndex,
                        onHover: { onHoverIndex(index) },
                        onTap: { onSelect(entry.char) }
                    )
                    .id(entry.id)
                }
            }
        }
    }
}

struct PickerCellButton: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let character: String
    let keywords: String
    let font: Font
    let isSelected: Bool
    let onHover: () -> Void
    let onTap: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onTap) {
            Text(character)
                .font(font)
                .frame(maxWidth: .infinity)
                .frame(height: DesignTokens.Dimensions.pickerCellHeight)
                .background(
                    (isSelected || isHovered)
                        ? DesignTokens.Colors.selectedBackground(for: colorScheme)
                        : DesignTokens.Colors.cardBackground(for: colorScheme, reduceTransparency: reduceTransparency),
                    in: RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                )
                .overlay {
                    if isSelected || isHovered {
                        RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                            .strokeBorder(DesignTokens.Colors.accent, lineWidth: isSelected ? 1 : 0.5)
                    } else {
                        RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                            .strokeBorder(DesignTokens.Colors.cardSpecularBorder(for: colorScheme), lineWidth: 0.5)
                    }
                }
        }
        .buttonStyle(.plain)
        .help(keywords)
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                onHover()
            }
        }
    }
}
