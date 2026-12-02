import AppKit
import SwiftUI

struct AccessibilityBannerView: View {
    var onOpenSettings: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.system(size: 14))
                .foregroundStyle(DesignTokens.Colors.warning)

            Text("Activa Accesibilidad para pegar automáticamente con ⌘V.")
                .font(DesignTokens.Typography.banner)
                .foregroundStyle(DesignTokens.Colors.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

            Button("Abrir Ajustes") {
                if let onOpenSettings {
                    onOpenSettings()
                } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(.plain)
            .font(DesignTokens.Typography.bannerCTA)
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                DesignTokens.Colors.warning,
                in: RoundedRectangle(cornerRadius: DesignTokens.Radius.badge, style: .continuous)
            )
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(DesignTokens.Colors.warningBg)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(DesignTokens.Colors.warningBorder)
                .frame(height: 0.5)
        }
    }
}
