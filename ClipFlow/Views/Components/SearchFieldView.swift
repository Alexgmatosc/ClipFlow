import SwiftUI

struct SearchFieldView: View {
    @Binding var text: String
    let placeholder: String
    var font: Font = DesignTokens.Typography.searchFull
    var iconSize: CGFloat = 12.5
    var isFramed: Bool = true
    var isFocused: FocusState<Bool>.Binding?
    var onClear: (() -> Void)?

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: iconSize, weight: .medium))
                .foregroundStyle(DesignTokens.Colors.secondary)

            textField
                .textFieldStyle(.plain)
                .font(font)
                .foregroundStyle(DesignTokens.Colors.primary)

            if !text.isEmpty {
                Button {
                    text = ""
                    onClear?()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: iconSize + 0.5))
                        .foregroundStyle(DesignTokens.Colors.tertiary)
                }
                .buttonStyle(.plain)
                .help("Limpiar búsqueda")
            }
        }
        .modifier(SearchFieldChromeModifier(isFramed: isFramed, isFocused: isFocused?.wrappedValue ?? false))
    }

    @ViewBuilder
    private var textField: some View {
        if let isFocused {
            TextField(placeholder, text: $text)
                .focused(isFocused)
        } else {
            TextField(placeholder, text: $text)
        }
    }
}

private struct SearchFieldChromeModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let isFramed: Bool
    let isFocused: Bool

    func body(content: Content) -> some View {
        if isFramed {
            content
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    DesignTokens.Colors.searchBackground(for: colorScheme),
                    in: RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                        .strokeBorder(
                            isFocused ? DesignTokens.Colors.accent : DesignTokens.Colors.cardBorder(for: colorScheme),
                            lineWidth: isFocused ? 1 : 0.5
                        )
                )
        } else {
            content
        }
    }
}
