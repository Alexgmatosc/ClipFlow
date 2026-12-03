import SwiftUI

struct FullClipboardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Bindable var viewModel: PanelViewModel
    var updateService: UpdateService?
    var storageRecoveryWarning: String?
    let items: [ClipboardItem]
    let searchFocusTrigger: UUID
    let onToggleViewMode: () -> Void
    let onOpenSettings: () -> Void
    let onClose: () -> Void
    let onPasteItem: (ClipboardItem, Bool) -> Void
    let onPasteCharacter: (String) -> Void
    let onOpenAccessibilitySettings: () -> Void

    @FocusState private var isSearchFocused: Bool
    @State private var isConfirmingClearAll = false
    @State private var clearConfirmTask: Task<Void, Never>?

    private var hasUnpinnedItems: Bool {
        items.contains { !$0.isPinned }
    }

    var body: some View {
        let visible = viewModel.filteredItems(from: items)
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

            topChrome
            tabBar
            Rectangle()
                .fill(DesignTokens.Colors.glassDivider(for: colorScheme))
                .frame(height: 0.5)
                .blendMode(colorScheme == .dark && !reduceTransparency ? .plusLighter : .normal)
            sectionHeader
            searchBar
            scrollContent(visibleItems: visible)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: searchFocusTrigger) { _, _ in
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
        .onChange(of: viewModel.activeTab) { _, _ in
            cancelClearConfirmation()
        }
        .onDisappear {
            cancelClearConfirmation()
        }
    }

    private var topChrome: some View {
        ZStack {
            WindowDragHandleView()

            Capsule()
                .fill(DesignTokens.Colors.tertiary)
                .frame(
                    width: DesignTokens.Dimensions.pillWidth,
                    height: DesignTokens.Dimensions.pillHeight
                )
                .allowsHitTesting(false)

            HStack(spacing: 0) {
                ClosePanelButton(action: onClose)

                Spacer()

                HStack(spacing: 2) {
                    GlassIconButton(
                        systemName: "gearshape",
                        iconSize: 12,
                        buttonSize: 24,
                        accessibilityLabel: "Ajustes",
                        helpText: "Ajustes (⌘,)",
                        action: onOpenSettings
                    )

                    GlassIconButton(
                        systemName: "rectangle.compress.vertical",
                        iconSize: 12.5,
                        buttonSize: 24,
                        accessibilityLabel: "Cambiar a Vista Compacta",
                        helpText: "Vista Compacta (Tab)",
                        action: onToggleViewMode
                    )
                }
            }
            .padding(.horizontal, 8)
        }
        .frame(height: 26)
    }

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(FullViewTab.allCases) { tab in
                let isActive = viewModel.activeTab == tab
                Button {
                    viewModel.selectTab(tab)
                } label: {
                    ZStack(alignment: .bottom) {
                        Image(systemName: tab.sfSymbol(isActive: isActive))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(isActive ? DesignTokens.Colors.accent : DesignTokens.Colors.secondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .background(
                                isActive ? DesignTokens.Colors.selectedBackground(for: colorScheme) : Color.clear,
                                in: RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                            )
                            .overlay {
                                if isActive {
                                    RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                                        .strokeBorder(DesignTokens.Colors.cardSpecularBorder(for: colorScheme), lineWidth: 0.5)
                                }
                            }

                        if isActive {
                            Capsule()
                                .fill(DesignTokens.Colors.accent)
                                .frame(width: 20, height: 2.5)
                                .offset(y: 4)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.label)
                .help(tab.label)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 2)
        .padding(.bottom, 6)
    }

    private var sectionHeader: some View {
        HStack(spacing: 8) {
            Text(viewModel.activeTab.sectionTitle)
                .font(DesignTokens.Typography.sectionTitle)
                .foregroundStyle(DesignTokens.Colors.primary)

            Spacer()

            if !viewModel.isPickerTab && hasUnpinnedItems {
                ClearAllHistoryButton(isConfirming: isConfirmingClearAll) {
                    handleClearAllTap()
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private var searchBar: some View {
        SearchFieldView(
            text: $viewModel.searchQuery,
            placeholder: viewModel.activeTab.searchPlaceholder,
            font: DesignTokens.Typography.searchFull,
            iconSize: 12.5,
            isFramed: true,
            isFocused: $isSearchFocused,
            onClear: { viewModel.clearSearch() }
        )
        .padding(.horizontal, 12)
        .padding(.top, 2)
        .padding(.bottom, 8)
    }

    private func scrollContent(visibleItems: [ClipboardItem]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                Group {
                    if viewModel.activeTab == .emojis {
                        EmojiPickerView(
                            entries: viewModel.filteredPickerEntries(),
                            selectedIndex: viewModel.selectedIndex,
                            onHoverIndex: { viewModel.selectedIndex = $0 },
                            onSelect: { onPasteCharacter($0) }
                        )
                    } else if viewModel.activeTab == .symbols {
                        SymbolPickerView(
                            entries: viewModel.filteredPickerEntries(),
                            selectedIndex: viewModel.selectedIndex,
                            onHoverIndex: { viewModel.selectedIndex = $0 },
                            onSelect: { onPasteCharacter($0) }
                        )
                    } else if visibleItems.isEmpty {
                        EmptyStateView(
                            title: emptyTitle,
                            subtitle: emptySubtitle
                        )
                    } else {
                        LazyVStack(spacing: 8) {
                            ForEach(Array(visibleItems.enumerated()), id: \.element.id) { index, item in
                                ClipboardCardView(
                                    item: item,
                                    isSelected: index == viewModel.selectedIndex,
                                    imageStorage: viewModel.imageStorage,
                                    onPaste: { onPasteItem(item, false) },
                                    onPastePlainText: { onPasteItem(item, true) },
                                    onTogglePin: {
                                        let nextCount = viewModel.activeTab == .pinned
                                            ? max(0, visibleItems.count - 1)
                                            : visibleItems.count
                                        viewModel.togglePin(item, totalCountAfter: nextCount)
                                    },
                                    onDelete: {
                                        viewModel.deleteItem(item, totalCountAfter: max(0, visibleItems.count - 1))
                                    }
                                )
                                .id(item.id)
                                .onHover { hovering in
                                    if hovering {
                                        viewModel.selectedIndex = index
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 2)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.automatic)
            .onChange(of: viewModel.keyboardScrollTrigger) { _, _ in
                if viewModel.isPickerTab {
                    let entries = viewModel.filteredPickerEntries()
                    guard entries.indices.contains(viewModel.selectedIndex) else { return }
                    let targetID = entries[viewModel.selectedIndex].id
                    if reduceMotion {
                        proxy.scrollTo(targetID, anchor: .center)
                    } else {
                        withAnimation(.easeOut(duration: 0.14)) {
                            proxy.scrollTo(targetID, anchor: .center)
                        }
                    }
                    return
                }

                guard visibleItems.indices.contains(viewModel.selectedIndex) else {
                    return
                }
                let targetID = visibleItems[viewModel.selectedIndex].id
                if reduceMotion {
                    proxy.scrollTo(targetID, anchor: .center)
                } else {
                    withAnimation(.easeOut(duration: 0.14)) {
                        proxy.scrollTo(targetID, anchor: .center)
                    }
                }
            }
        }
    }

    private func handleClearAllTap() {
        if isConfirmingClearAll {
            cancelClearConfirmation()
            viewModel.clearUnpinned()
            return
        }
        isConfirmingClearAll = true
        clearConfirmTask?.cancel()
        clearConfirmTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            isConfirmingClearAll = false
        }
    }

    private func cancelClearConfirmation() {
        clearConfirmTask?.cancel()
        clearConfirmTask = nil
        isConfirmingClearAll = false
    }

    private var emptyTitle: String {
        switch viewModel.activeTab {
        case .pinned: return String(localized: "Sin elementos fijados")
        case .images: return String(localized: "Sin imágenes guardadas")
        default: return String(localized: "Historial vacío")
        }
    }

    private var emptySubtitle: String {
        if !viewModel.searchQuery.isEmpty {
            return String(localized: "No se encontraron coincidencias para tu filtro.")
        }
        return String(localized: "Copia texto, código o imágenes para verlos aquí.")
    }
}
