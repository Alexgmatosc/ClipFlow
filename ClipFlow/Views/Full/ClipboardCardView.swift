import AppKit
import SwiftUI

struct ClipboardCardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let item: ClipboardItem
    let isSelected: Bool
    let imageStorage: ImageStorageManager?
    let onPaste: () -> Void
    let onPastePlainText: () -> Void
    let onTogglePin: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false
    @State private var loadedThumbnail: NSImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 6) {
                cardBody
                    .frame(maxWidth: .infinity, alignment: .leading)

                Menu {
                    if item.type != .image {
                        Button {
                            onPastePlainText()
                        } label: {
                            Label("Pegar como texto plano", systemImage: "text.alignleft")
                        }
                    }

                    Button {
                        onTogglePin()
                    } label: {
                        Label(
                            item.isPinned ? String(localized: "Desfijar") : String(localized: "Fijar"),
                            systemImage: item.isPinned ? "pin.fill" : "pin"
                        )
                    }

                    Divider()

                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label("Eliminar", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(DesignTokens.Colors.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Más opciones")
            }

            HStack(spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: item.sfSymbolName)
                        .font(.system(size: 11))

                    Text(item.sourceAppName ?? "ClipFlow")
                        .fontWeight(.medium)
                        .lineLimit(1)

                    Text("·")

                    Text(item.relativeTimeLabel())
                        .lineLimit(1)
                }
                .font(DesignTokens.Typography.cardMeta)
                .foregroundStyle(DesignTokens.Colors.secondary)

                Spacer(minLength: 4)

                Button {
                    onTogglePin()
                } label: {
                    Image(systemName: item.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 12))
                        .foregroundStyle(
                            item.isPinned ? DesignTokens.Colors.accent : DesignTokens.Colors.tertiary
                        )
                        .frame(width: 22, height: 22)
                        .background(
                            item.isPinned ? DesignTokens.Colors.selectedBg : Color.clear,
                            in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
                .help(item.isPinned ? String(localized: "Desfijar elemento") : String(localized: "Fijar elemento"))
            }
        }
        .padding(.horizontal, 11)
        .padding(.top, 10)
        .padding(.bottom, 9)
        .background {
            if isSelected || colorScheme == .light {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                    .fill(backgroundColor)
                    .shadow(
                        color: isSelected
                            ? DesignTokens.Colors.accent.opacity(colorScheme == .dark ? 0.22 : 0.14)
                            : Color.black.opacity(0.05),
                        radius: isSelected ? 4 : 3,
                        y: isSelected ? 0 : 1
                    )
            } else {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                    .fill(backgroundColor)
            }
        }
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                    .strokeBorder(DesignTokens.Colors.accent, lineWidth: 1)
            } else {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                    .strokeBorder(DesignTokens.Colors.cardSpecularBorder(for: colorScheme), lineWidth: 0.75)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous))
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
        return DesignTokens.Colors.cardBackground(for: colorScheme, reduceTransparency: reduceTransparency)
    }

    @ViewBuilder
    private var cardBody: some View {
        switch item.type {
        case .code:
            Text(item.cardPreviewText)
                .font(DesignTokens.Typography.cardCode)
                .foregroundStyle(DesignTokens.Colors.primary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    reduceTransparency
                        ? AnyShapeStyle(DesignTokens.Colors.codeBackground(for: colorScheme))
                        : AnyShapeStyle(.ultraThinMaterial),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(DesignTokens.Colors.cardSpecularBorder(for: colorScheme), lineWidth: 0.5)
                )

        case .url:
            HStack(spacing: 6) {
                Image(systemName: "link")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DesignTokens.Colors.accent)

                Text(item.cardPreviewText)
                    .font(DesignTokens.Typography.cardURL)
                    .foregroundStyle(DesignTokens.Colors.accent)
                    .lineLimit(2)
            }

        case .image:
            let displayImage = loadedThumbnail
                ?? item.imageFilename.flatMap { imageStorage?.cachedThumbnail(for: $0, maxPixelSize: 640) }
            VStack(alignment: .leading, spacing: 4) {
                ZStack(alignment: .bottomTrailing) {
                    if let nsImage = displayImage {
                        Image(nsImage: nsImage)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: DesignTokens.Dimensions.cardImageHeight)
                            .clipped()
                    } else {
                        Rectangle()
                            .fill(DesignTokens.Colors.codeBg)
                            .frame(height: DesignTokens.Dimensions.cardImageHeight)
                            .overlay {
                                Image(systemName: "photo")
                                    .font(.system(size: 22))
                                    .foregroundStyle(DesignTokens.Colors.tertiary)
                            }
                    }

                    Text(item.imageDimensions ?? "PNG")
                        .font(DesignTokens.Typography.cardDimensions)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            DesignTokens.Colors.dimensionsBadgeBg,
                            in: RoundedRectangle(cornerRadius: DesignTokens.Radius.badge, style: .continuous)
                        )
                        .padding(6)
                }
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                        .strokeBorder(DesignTokens.Colors.separator, lineWidth: 0.5)
                )

                if let caption = item.textContent, !caption.isEmpty {
                    Text(caption)
                        .font(.system(size: 11))
                        .foregroundStyle(DesignTokens.Colors.secondary)
                        .lineLimit(1)
                }
            }
            .task(id: item.imageFilename) {
                guard let filename = item.imageFilename, let storage = imageStorage else {
                    loadedThumbnail = nil
                    return
                }
                if let cached = storage.cachedThumbnail(for: filename, maxPixelSize: 640) {
                    loadedThumbnail = cached
                    return
                }
                loadedThumbnail = await storage.loadThumbnail(for: filename, maxPixelSize: 640)
            }

        case .text:
            Text(item.cardPreviewText)
                .font(DesignTokens.Typography.cardText)
                .foregroundStyle(DesignTokens.Colors.primary)
                .lineLimit(3)
        }
    }
}
