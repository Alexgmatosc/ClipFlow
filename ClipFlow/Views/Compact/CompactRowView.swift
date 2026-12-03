import AppKit
import SwiftUI

struct CompactRowView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let item: ClipboardItem
    let slotNumber: Int
    let isSelected: Bool
    let imageStorage: ImageStorageManager?
    let onPaste: () -> Void
    let onTogglePin: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false
    @State private var isDeleteHovered = false
    @State private var loadedThumbnail: NSImage?

    var body: some View {
        HStack(spacing: 9) {
            leadingVisual

            Text(item.singleLinePreview)
                .font(item.type == .code ? DesignTokens.Typography.compactRowCode : DesignTokens.Typography.compactRow)
                .foregroundStyle(item.type == .url ? DesignTokens.Colors.accent : DesignTokens.Colors.primary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            if item.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.Colors.accent)
                    .help("Fijado")
            }

            if isHovered {
                HStack(spacing: 2) {
                    Button(action: onTogglePin) {
                        Image(systemName: item.isPinned ? "pin.fill" : "pin")
                            .font(.system(size: 12))
                            .foregroundStyle(
                                item.isPinned ? DesignTokens.Colors.accent : DesignTokens.Colors.secondary
                            )
                            .frame(width: 22, height: 22)
                            .background(
                                DesignTokens.Colors.cardHover,
                                in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(item.isPinned ? String(localized: "Desfijar") : String(localized: "Fijar"))

                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 12))
                            .foregroundStyle(
                                isDeleteHovered ? DesignTokens.Colors.destructive : DesignTokens.Colors.secondary
                            )
                            .frame(width: 22, height: 22)
                            .background(
                                isDeleteHovered ? DesignTokens.Colors.destructiveHoverBg : DesignTokens.Colors.cardHover,
                                in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Eliminar")
                    .onHover { isDeleteHovered = $0 }
                }
            } else {
                Text(item.sourceAppName ?? "ClipFlow")
                    .font(DesignTokens.Typography.cardMeta)
                    .foregroundStyle(DesignTokens.Colors.tertiary)
                    .lineLimit(1)
            }

            Text("⌘\(slotNumber)")
                .font(DesignTokens.Typography.keycap)
                .foregroundStyle(DesignTokens.Colors.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    DesignTokens.Colors.keycapBackground(for: colorScheme),
                    in: RoundedRectangle(cornerRadius: DesignTokens.Radius.badge, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.badge, style: .continuous)
                        .strokeBorder(DesignTokens.Colors.cardSpecularBorder(for: colorScheme), lineWidth: 0.5)
                )
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            backgroundColor,
            in: RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
        )
        .contentShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous))
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            onPaste()
        }
    }

    private var backgroundColor: Color {
        if isSelected {
            return DesignTokens.Colors.selectedBackground(for: colorScheme)
        }
        if isHovered {
            return DesignTokens.Colors.cardHoverBackground(for: colorScheme, reduceTransparency: reduceTransparency)
        }
        return .clear
    }

    @ViewBuilder
    private var leadingVisual: some View {
        let displayImage = item.type == .image
            ? (loadedThumbnail ?? item.imageFilename.flatMap { imageStorage?.cachedThumbnail(for: $0, maxPixelSize: 96) })
            : nil
        Group {
            if let nsImage = displayImage {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFill()
                    .frame(
                        width: DesignTokens.Dimensions.compactMiniThumbWidth,
                        height: DesignTokens.Dimensions.compactMiniThumbHeight
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(DesignTokens.Colors.separator, lineWidth: 0.5)
                    )
            } else {
                Image(systemName: item.sfSymbolName)
                    .font(.system(size: 12))
                    .foregroundStyle(isSelected ? .white : DesignTokens.Colors.secondary)
                    .frame(width: 22, height: 22)
                    .background(
                        isSelected ? DesignTokens.Colors.accent : DesignTokens.Colors.cardHover,
                        in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                    )
            }
        }
        .task(id: item.imageFilename) {
            guard item.type == .image, let filename = item.imageFilename, let storage = imageStorage else {
                loadedThumbnail = nil
                return
            }
            if let cached = storage.cachedThumbnail(for: filename, maxPixelSize: 96) {
                loadedThumbnail = cached
                return
            }
            loadedThumbnail = await storage.loadThumbnail(for: filename, maxPixelSize: 96)
        }
    }
}
