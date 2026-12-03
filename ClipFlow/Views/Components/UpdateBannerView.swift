import SwiftUI

struct UpdateBannerView: View {
    let version: String
    let isUpdating: Bool
    let onUpdate: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 14))
                .foregroundStyle(DesignTokens.Colors.accent)

            Text(
                isUpdating
                    ? String(localized: "Descargando v\(version)…")
                    : String(localized: "Hay una actualización disponible (v\(version)).")
            )
            .font(DesignTokens.Typography.banner)
            .foregroundStyle(DesignTokens.Colors.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)

            if isUpdating {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button("Actualizar", action: onUpdate)
                    .buttonStyle(.plain)
                    .font(DesignTokens.Typography.bannerCTA)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        DesignTokens.Colors.accent,
                        in: RoundedRectangle(cornerRadius: DesignTokens.Radius.badge, style: .continuous)
                    )

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(DesignTokens.Colors.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ocultar aviso de actualización")
                .help("Ocultar aviso")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(DesignTokens.Colors.accent.opacity(0.14))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(DesignTokens.Colors.accent.opacity(0.30))
                .frame(height: 0.5)
        }
    }
}
