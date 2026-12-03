import SwiftUI

struct SymbolPickerView: View {
    let entries: [PickerEntry]
    let selectedIndex: Int
    let onHoverIndex: (Int) -> Void
    let onSelect: (String) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 6)

    var body: some View {
        if entries.isEmpty {
            EmptyStateView(
                title: String(localized: "Sin coincidencias"),
                subtitle: String(localized: "Prueba con otro término de búsqueda.")
            )
        } else {
            LazyVGrid(columns: columns, spacing: 5) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    PickerCellButton(
                        character: entry.char,
                        keywords: entry.keywords,
                        font: DesignTokens.Typography.symbolCell,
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
