import SwiftUI

struct StorageWarningBannerView: View {
    let message: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.system(size: 14))
                .foregroundStyle(DesignTokens.Colors.destructive)

            Text(message)
                .font(DesignTokens.Typography.banner)
                .foregroundStyle(DesignTokens.Colors.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(DesignTokens.Colors.destructive.opacity(0.14))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(DesignTokens.Colors.destructive.opacity(0.30))
                .frame(height: 0.5)
        }
    }
}
