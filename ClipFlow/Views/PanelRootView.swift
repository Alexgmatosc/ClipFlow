import AppKit
import SwiftData
import SwiftUI

struct PanelRootView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @Bindable var viewModel: PanelViewModel
    var updateService: UpdateService?
    var storageRecoveryWarning: String?
    @Query(sort: [SortDescriptor(\ClipboardItem.lastUsedAt, order: .reverse)])
    private var items: [ClipboardItem]

    let focusTrigger: UUID
    let searchFocusTrigger: UUID
    let onClose: () -> Void
    let onOpenSettings: () -> Void
    let onPasteItem: (ClipboardItem, Bool) -> Void
    let onPasteCharacter: (String) -> Void
    let onOpenAccessibilitySettings: () -> Void

    private var modeTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        return .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.985)),
            removal: .opacity
        )
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch viewModel.viewMode {
                case .full:
                    FullClipboardView(
                        viewModel: viewModel,
                        updateService: updateService,
                        storageRecoveryWarning: storageRecoveryWarning,
                        items: items,
                        searchFocusTrigger: searchFocusTrigger,
                        onToggleViewMode: {
                            viewModel.toggleViewMode(availableItems: items)
                        },
                        onOpenSettings: onOpenSettings,
                        onClose: onClose,
                        onPasteItem: onPasteItem,
                        onPasteCharacter: onPasteCharacter,
                        onOpenAccessibilitySettings: onOpenAccessibilitySettings
                    )
                    .transition(modeTransition)
                case .compact:
                    CompactClipboardView(
                        viewModel: viewModel,
                        updateService: updateService,
                        storageRecoveryWarning: storageRecoveryWarning,
                        items: items,
                        focusTrigger: focusTrigger,
                        searchFocusTrigger: searchFocusTrigger,
                        onToggleViewMode: {
                            viewModel.toggleViewMode(availableItems: items)
                        },
                        onOpenSettings: onOpenSettings,
                        onPasteItem: onPasteItem,
                        onOpenAccessibilitySettings: onOpenAccessibilitySettings
                    )
                    .transition(modeTransition)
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
                .background {
                    if reduceTransparency {
                        Capsule().fill(Color(nsColor: .windowBackgroundColor))
                    } else {
                        Capsule().fill(DesignTokens.Materials.popover)
                    }
                }
                .overlay(
                    Capsule()
                        .strokeBorder(DesignTokens.Colors.specularBorder(for: colorScheme), lineWidth: 0.75)
                )
                .shadow(color: Color.black.opacity(0.18), radius: 8, y: 3)
                .padding(.bottom, 12)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            panelBackground
        }
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.panel, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.panel, style: .continuous)
                .strokeBorder(DesignTokens.Colors.specularBorder(for: colorScheme), lineWidth: 1)
                .blendMode(colorScheme == .dark && !reduceTransparency ? .plusLighter : .normal)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.panel, style: .continuous)
                .strokeBorder(DesignTokens.Colors.outerBorder(for: colorScheme), lineWidth: 0.5)
        )
        .animation(
            reduceMotion ? .easeInOut(duration: 0.12) : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.22),
            value: viewModel.viewMode
        )
        .animation(.easeOut(duration: 0.16), value: viewModel.toastMessage)
    }

    @ViewBuilder
    private var panelBackground: some View {
        if reduceTransparency {
            Color(nsColor: .windowBackgroundColor)
        } else {
            #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                WindowDragHandleView()
                    .glassEffect(
                        .regular,
                        in: RoundedRectangle(cornerRadius: DesignTokens.Radius.panel, style: .continuous)
                    )
            } else {
                legacyGlassBackground
            }
            #else
            legacyGlassBackground
            #endif
        }
    }

    @ViewBuilder
    private var legacyGlassBackground: some View {
        ZStack {
            VisualEffectBackground(
                material: colorScheme == .dark ? .hudWindow : .popover,
                blendingMode: .behindWindow,
                cornerRadius: DesignTokens.Radius.panel
            )
            DesignTokens.Colors.panelTintGradient(for: colorScheme)
        }
    }
}
