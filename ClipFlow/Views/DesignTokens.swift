import AppKit
import SwiftUI

/// 1:1 SwiftUI mapping of all `--swiftui-*` tokens from `docs/design/clipflow_macos_ui.html`,
/// with explicit Light/Dark adaptation for crisp readability on non-activating NSPanels.
enum DesignTokens {
    enum Radius {
        static let panel: CGFloat = 14
        static let card: CGFloat = 10
        static let control: CGFloat = 7
        static let badge: CGFloat = 5
    }

    enum Dimensions {
        static let fullWidth: CGFloat = 360
        static let fullHeight: CGFloat = 480
        static let compactWidth: CGFloat = 580
        static let pillWidth: CGFloat = 36
        static let pillHeight: CGFloat = 4
        static let cardImageHeight: CGFloat = 86
        static let compactMiniThumbWidth: CGFloat = 28
        static let compactMiniThumbHeight: CGFloat = 20
        static let pickerCellHeight: CGFloat = 38
    }

    enum Colors {
        static let primary = Color.primary
        static let secondary = Color.secondary
        static let tertiary = Color(nsColor: .tertiaryLabelColor)
        static let accent = Color.accentColor
        static let separator = Color(nsColor: .separatorColor)
        static let controlBg = Color(nsColor: .controlBackgroundColor)
        static let cardBg = Color(nsColor: .controlBackgroundColor).opacity(0.72)
        static let cardHover = Color.primary.opacity(0.06)
        static let selectedBg = Color.accentColor.opacity(0.16)
        static let warning = Color.orange
        static let warningBg = Color.orange.opacity(0.14)
        static let warningBorder = Color.orange.opacity(0.30)
        static let destructive = Color.red
        static let destructiveHoverBg = Color.red.opacity(0.12)
        static let success = Color.green
        static let hairlineLight = Color.white.opacity(0.75)
        static let hairlineDark = Color.white.opacity(0.16)
        static let outerBorder = Color.primary.opacity(0.12)
        static let codeBg = Color.primary.opacity(0.055)
        static let dimensionsBadgeBg = Color.black.opacity(0.65)

        static func panelTint(for scheme: ColorScheme) -> Color {
            scheme == .dark ? Color(white: 0.12).opacity(0.35) : Color.white.opacity(0.58)
        }

        static func panelTintGradient(for scheme: ColorScheme) -> LinearGradient {
            if scheme == .dark {
                return LinearGradient(
                    colors: [Color.white.opacity(0.05), Color.black.opacity(0.16), Color.black.opacity(0.24)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            return LinearGradient(
                colors: [Color.white.opacity(0.56), Color.white.opacity(0.38)],
                startPoint: .top,
                endPoint: .bottom
            )
        }

        static func specularBorder(for scheme: ColorScheme) -> LinearGradient {
            if scheme == .dark {
                return LinearGradient(
                    colors: [Color.white.opacity(0.30), Color.white.opacity(0.10), Color.white.opacity(0.04)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            return LinearGradient(
                colors: [Color.white.opacity(0.92), Color.white.opacity(0.45), Color.white.opacity(0.20)],
                startPoint: .top,
                endPoint: .bottom
            )
        }

        static func cardSpecularBorder(for scheme: ColorScheme) -> LinearGradient {
            if scheme == .dark {
                return LinearGradient(
                    colors: [Color.white.opacity(0.18), Color.white.opacity(0.06)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            return LinearGradient(
                colors: [Color.white.opacity(0.85), Color.black.opacity(0.08)],
                startPoint: .top,
                endPoint: .bottom
            )
        }

        static func glassDivider(for scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.08)
        }

        static func keycapBackground(for scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.65)
        }

        static func cardBackground(for scheme: ColorScheme, reduceTransparency: Bool = false) -> Color {
            if reduceTransparency {
                return Color(nsColor: .controlBackgroundColor)
            }
            return scheme == .dark ? Color.white.opacity(0.055) : Color.white.opacity(0.62)
        }

        static func cardHoverBackground(for scheme: ColorScheme, reduceTransparency: Bool = false) -> Color {
            if reduceTransparency {
                return scheme == .dark ? Color(white: 0.24) : Color(white: 0.94)
            }
            return scheme == .dark ? Color.white.opacity(0.105) : Color.white.opacity(0.82)
        }

        static func selectedBackground(for scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.accentColor.opacity(0.26) : Color.accentColor.opacity(0.16)
        }

        static func cardBorder(for scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.09)
        }

        static func searchBackground(for scheme: ColorScheme, reduceTransparency: Bool = false) -> Color {
            if reduceTransparency {
                return Color(nsColor: .textBackgroundColor)
            }
            return scheme == .dark ? Color.black.opacity(0.20) : Color.black.opacity(0.045)
        }

        static func controlSubtleFill(for scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.055)
        }

        static func codeBackground(for scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.black.opacity(0.32) : Color.black.opacity(0.05)
        }

        static func outerBorder(for scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.black.opacity(0.45) : Color.black.opacity(0.14)
        }

        static func hairline(for scheme: ColorScheme) -> Color {
            scheme == .dark ? hairlineDark : hairlineLight
        }
    }

    enum Materials {
        static let panel: Material = .ultraThinMaterial
        static let popover: Material = .regularMaterial
    }

    enum Typography {
        static let sectionTitle = Font.system(size: 14, weight: .semibold)
        static let cardText = Font.system(size: 12.5)
        static let cardCode = Font.system(size: 11, design: .monospaced)
        static let cardURL = Font.system(size: 12)
        static let cardMeta = Font.system(size: 10.5)
        static let cardDimensions = Font.system(size: 10, weight: .semibold)
        static let searchFull = Font.system(size: 12)
        static let searchCompact = Font.system(size: 13.5)
        static let keycap = Font.system(size: 10.5, weight: .semibold)
        static let banner = Font.system(size: 11)
        static let bannerCTA = Font.system(size: 10.5, weight: .semibold)
        static let clearAll = Font.system(size: 11, weight: .medium)
        static let compactRow = Font.system(size: 12.5)
        static let compactRowCode = Font.system(size: 11.5, design: .monospaced)
        static let compactFooter = Font.system(size: 10.5)
        static let emojiCell = Font.system(size: 19)
        static let symbolCell = Font.system(size: 14, weight: .medium)
    }
}
