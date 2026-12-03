import KeyboardShortcuts
import SwiftUI

struct CompactClipboardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Bindable var viewModel: PanelViewModel
    var updateService: UpdateService?
    var storageRecoveryWarning: String?
    let items: [ClipboardItem]
    let focusTrigger: UUID
    let searchFocusTrigger: UUID
    let onToggleViewMode: () -> Void
    let onOpenSettings: () -> Void
    let onPasteItem: (ClipboardItem, Bool) -> Void
    let onOpenAccessibilitySettings: () -> Void

    @FocusState private var isSearchFocused: Bool
    @State private var isExpandHovered = false
    @State private var isSettingsHovered = false

    private var visibleItems: [ClipboardItem] {
        viewModel.filteredItems(from: items)
    }

    private var currentShortcutLabel: String {
        KeyboardShortcuts.getShortcut(for: .toggleClipFlow)?.description ?? "⌥⌘V"
    }

    var body: some View {
        VStack(spacing: 0) {
            if let storageRecoveryWarning {
                StorageWarningBannerView(message: storageRecoveryWarning)
            }

            if !viewModel.hasAccessibilityPermission {
                AccessibilityBannerView(onOpenSettings: onOpenAccessibilitySettings)
            }

            if let updateService, updateService.shouldShowBanner, let release = updateService.availableRelease {
                UpdateBannerView(
                    version: release.version,
                    isUpdating: updateService.isUpdating,
                    onUpdate: {
                        Task { @MainActor in
                            await updateService.installAvailableUpdate()
                        }
                    },
                    onDismiss: {
                        updateService.dismissBanner()
                    }
                )
            }

            compactHeader
            glassDivider
            compactList
            Spacer(minLength: 0)
            glassDivider
            compactFooter
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
        .onChange(of: focusTrigger) { _, _ in
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
        .onChange(of: searchFocusTrigger) { _, _ in
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
    }

    private var glassDivider: some View {
        Rectangle()
            .fill(DesignTokens.Colors.glassDivider(for: colorScheme))
            .frame(height: 0.5)
            .blendMode(colorScheme == .dark && !reduceTransparency ? .plusLighter : .normal)
    }

    private var compactHeader: some View {
        HStack(spacing: 8) {
            SearchFieldView(
                text: $viewModel.searchQuery,
                placeholder: String(localized: "Buscar y pegar al instante..."),
                font: DesignTokens.Typography.searchCompact,
                iconSize: 14.5,
                isFramed: false,
                isFocused: $isSearchFocused,
                onClear: { viewModel.clearSearch() }
            )

            Text(currentShortcutLabel)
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

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isSettingsHovered ? DesignTokens.Colors.primary : DesignTokens.Colors.secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        isSettingsHovered ? DesignTokens.Colors.controlSubtleFill(for: colorScheme) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ajustes")
            .help("Ajustes (⌘,)")
            .onHover { isSettingsHovered = $0 }

            Button(action: onToggleViewMode) {
                Image(systemName: "rectangle.expand.vertical")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(isExpandHovered ? DesignTokens.Colors.primary : DesignTokens.Colors.secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        isExpandHovered ? DesignTokens.Colors.cardHover : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cambiar a Vista Completa")
            .help("Vista Completa (Tab)")
            .onHover { isExpandHovered = $0 }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var compactList: some View {
        Group {
            if visibleItems.isEmpty {
                EmptyStateView(
                    title: String(localized: "Sin resultados"),
                    subtitle: viewModel.searchQuery.isEmpty
                        ? String(localized: "Copia texto, código o imágenes para verlos aquí.")
                        : String(localized: "Prueba con otra búsqueda.")
                )
            } else {
                LazyVStack(spacing: 2) {
                    ForEach(Array(visibleItems.enumerated()), id: \.element.id) { index, item in
                        CompactRowView(
                            item: item,
                            slotNumber: index + 1,
                            isSelected: index == viewModel.selectedIndex,
                            imageStorage: viewModel.imageStorage,
                            onPaste: { onPasteItem(item, false) },
                            onTogglePin: {
                                viewModel.togglePin(item, totalCountAfter: visibleItems.count)
                            },
                            onDelete: {
                                viewModel.deleteItem(item, totalCountAfter: max(0, visibleItems.count - 1))
                            }
                        )
                        .onHover { hovering in
                            if hovering {
                                viewModel.selectedIndex = index
                            }
                        }
                    }
                }
                .padding(6)
            }
        }
    }

    private var compactFooter: some View {
        HStack(spacing: 14) {
            HStack(spacing: 4) {
                Image(systemName: "return")
                    .font(.system(size: 10.5))
                Text("Pegar")
            }

            Text("⌥↵ Texto plano")

            HStack(spacing: 4) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 10.5))
                Text("Navegar")
            }

            Spacer()

            Text("Tab Vista completa · Esc Cerrar")
        }
        .font(DesignTokens.Typography.compactFooter)
        .foregroundStyle(DesignTokens.Colors.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}
