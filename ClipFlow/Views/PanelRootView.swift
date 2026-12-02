import AppKit
import SwiftData
import SwiftUI

struct PanelRootView: View {
    @Bindable var viewModel: PanelViewModel
    var updateService: UpdateService?
    @Query(sort: [SortDescriptor(\ClipboardItem.lastUsedAt, order: .reverse)])
    private var items: [ClipboardItem]

    let focusTrigger: UUID
    let onClose: () -> Void
    let onPasteItem: (ClipboardItem, Bool) -> Void
    let onPasteCharacter: (String) -> Void
    let onOpenAccessibilitySettings: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch viewModel.viewMode {
                case .full:
                    FullClipboardView(
                        viewModel: viewModel,
                        updateService: updateService,
                        items: items,
                        onToggleViewMode: {
                            viewModel.toggleViewMode(availableItems: items)
                        },
                        onClose: onClose,
                        onPasteItem: onPasteItem,
                        onPasteCharacter: onPasteCharacter,
                        onOpenAccessibilitySettings: onOpenAccessibilitySettings
                    )
                case .compact:
                    CompactClipboardView(
                        viewModel: viewModel,
                        updateService: updateService,
                        items: items,
                        focusTrigger: focusTrigger,
                        onToggleViewMode: {
                            viewModel.toggleViewMode(availableItems: items)
                        },
                        onPasteItem: onPasteItem,
                        onOpenAccessibilitySettings: onOpenAccessibilitySettings
                    )
                }
            }

            if let toast = viewModel.toastMessage {
                HStack(spacing: 8) {
                    Circle()
                        .fill(viewModel.toastIsWarning ? DesignTokens.Colors.warning : DesignTokens.Colors.success)
                        .frame(width: 8, height: 8)

                    Text(toast)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DesignTokens.Colors.primary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(DesignTokens.Materials.popover, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(DesignTokens.Colors.outerBorder, lineWidth: 0.5)
                )
                .padding(.bottom, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.22, dampingFraction: 0.86), value: viewModel.viewMode)
        .animation(.easeOut(duration: 0.16), value: viewModel.toastMessage)
    }
}
