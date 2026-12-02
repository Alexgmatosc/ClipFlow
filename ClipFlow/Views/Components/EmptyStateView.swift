import SwiftUI

struct EmptyStateView: View {
    let title: String
    let subtitle: String
    var systemImage: String = "doc.on.clipboard"

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(DesignTokens.Colors.secondary)

            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DesignTokens.Colors.primary)
                .padding(.top, 4)

            Text(subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(DesignTokens.Colors.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
        .padding(.horizontal, 24)
    }
}
