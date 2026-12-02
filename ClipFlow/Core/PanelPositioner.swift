import CoreGraphics
import Foundation

enum PanelPositioner: Sendable {
    static let defaultMargin: CGFloat = 12

    static func frame(
        panelSize: CGSize,
        mode: ViewMode,
        mouseLocation: CGPoint,
        screenVisibleFrame: CGRect,
        margin: CGFloat = defaultMargin
    ) -> CGRect {
        let clampedWidth = min(panelSize.width, max(0, screenVisibleFrame.width))
        let clampedHeight = min(panelSize.height, max(0, screenVisibleFrame.height))
        let size = CGSize(width: clampedWidth, height: clampedHeight)

        let rawOrigin: CGPoint
        switch mode {
        case .compact:
            // Centered horizontally in the upper third of the visible screen (Spotlight-style).
            let x = screenVisibleFrame.midX - size.width / 2
            let topOffset = screenVisibleFrame.height * 0.18
            let y = screenVisibleFrame.maxY - topOffset - size.height
            rawOrigin = CGPoint(x: x, y: y)

        case .full:
            // Anchored near the cursor (Win + V style).
            let x = mouseLocation.x - size.width * 0.15
            let y = mouseLocation.y - size.height + 24
            rawOrigin = CGPoint(x: x, y: y)
        }

        let effectiveMarginX = (size.width + margin * 2 <= screenVisibleFrame.width) ? margin : 0
        let effectiveMarginY = (size.height + margin * 2 <= screenVisibleFrame.height) ? margin : 0

        let minX = screenVisibleFrame.minX + effectiveMarginX
        let maxX = screenVisibleFrame.maxX - effectiveMarginX - size.width
        let minY = screenVisibleFrame.minY + effectiveMarginY
        let maxY = screenVisibleFrame.maxY - effectiveMarginY - size.height

        let clampedX = min(max(rawOrigin.x, minX), maxX)
        let clampedY = min(max(rawOrigin.y, minY), maxY)

        return CGRect(origin: CGPoint(x: clampedX, y: clampedY), size: size)
    }
}
