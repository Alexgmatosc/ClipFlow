import SwiftUI

struct GlassIconButton: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let systemName: String
    var iconSize: CGFloat = 12
    var buttonSize: CGFloat = 24
    let accessibilityLabel: LocalizedStringKey
    let helpText: LocalizedStringKey
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .medium))
                .foregroundStyle(isHovered ? DesignTokens.Colors.primary : DesignTokens.Colors.secondary)
                .frame(width: buttonSize, height: buttonSize)
                .background(
                    isHovered
                        ? (reduceTransparency
                            ? DesignTokens.Colors.cardHoverBackground(for: colorScheme, reduceTransparency: true)
                            : DesignTokens.Colors.controlSubtleFill(for: colorScheme))
                        : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .help(helpText)
        .onHover { isHovered = $0 }
    }
}

struct ClosePanelButton: View {
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color(red: 1.0, green: 0.373, blue: 0.341))
                    .frame(width: 12, height: 12)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.black.opacity(0.18), lineWidth: 0.5)
                    )

                if isHovered {
                    Image(systemName: "xmark")
                        .font(.system(size: 6.5, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.55))
                }
            }
            .frame(width: 24, height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Cerrar ventana")
        .help("Cerrar (Esc)")
        .onHover { isHovered = $0 }
    }
}

struct ClearAllHistoryButton: View {
    let isConfirming: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        let highlighted = isConfirming || isHovered
        Button(action: action) {
            Text(isConfirming ? String(localized: "¿Seguro?") : String(localized: "Borrar todo"))
                .font(DesignTokens.Typography.clearAll)
                .foregroundStyle(highlighted ? DesignTokens.Colors.destructive : DesignTokens.Colors.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
                .background(
                    highlighted ? DesignTokens.Colors.destructiveHoverBg : DesignTokens.Colors.cardHover,
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            highlighted ? DesignTokens.Colors.destructive.opacity(0.35) : DesignTokens.Colors.separator,
                            lineWidth: 0.5
                        )
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
