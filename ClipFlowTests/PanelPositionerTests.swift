import CoreGraphics
import Testing
@testable import ClipFlow

@Suite("Panel Positioner Tests")
struct PanelPositionerTests {
    private let fullSize = CGSize(width: 360, height: 480)
    private let compactSize = CGSize(width: 580, height: 372)
    private let mainScreen = CGRect(x: 0, y: 0, width: 1440, height: 900)

    @Test("Full panel stays 100% inside visibleFrame from all 4 screen corners")
    func fullPanelClampedFromAllFourCorners() {
        let corners: [CGPoint] = [
            CGPoint(x: 0, y: 0),
            CGPoint(x: 1440, y: 0),
            CGPoint(x: 0, y: 900),
            CGPoint(x: 1440, y: 900)
        ]

        for corner in corners {
            let frame = PanelPositioner.frame(
                panelSize: fullSize,
                mode: .full,
                mouseLocation: corner,
                screenVisibleFrame: mainScreen
            )

            #expect(mainScreen.contains(frame))
            #expect(frame.minX >= mainScreen.minX + PanelPositioner.defaultMargin)
            #expect(frame.maxX <= mainScreen.maxX - PanelPositioner.defaultMargin)
            #expect(frame.minY >= mainScreen.minY + PanelPositioner.defaultMargin)
            #expect(frame.maxY <= mainScreen.maxY - PanelPositioner.defaultMargin)
        }
    }

    @Test("Supports secondary left monitor with negative X coordinates")
    func negativeOriginSecondaryMonitor() {
        let leftScreen = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let cursorOnLeftEdge = CGPoint(x: -1915, y: 20)

        let fullFrame = PanelPositioner.frame(
            panelSize: fullSize,
            mode: .full,
            mouseLocation: cursorOnLeftEdge,
            screenVisibleFrame: leftScreen
        )
        #expect(leftScreen.contains(fullFrame))
        #expect(fullFrame.minX >= leftScreen.minX + PanelPositioner.defaultMargin)

        let compactFrame = PanelPositioner.frame(
            panelSize: compactSize,
            mode: .compact,
            mouseLocation: cursorOnLeftEdge,
            screenVisibleFrame: leftScreen
        )
        #expect(leftScreen.contains(compactFrame))
        #expect(abs(compactFrame.midX - leftScreen.midX) < 1)
    }

    @Test("Compact mode is horizontally centered in the upper third of visibleFrame")
    func compactModeCenteredInUpperThird() {
        let frame = PanelPositioner.frame(
            panelSize: compactSize,
            mode: .compact,
            mouseLocation: CGPoint(x: 100, y: 100),
            screenVisibleFrame: mainScreen
        )

        #expect(mainScreen.contains(frame))
        #expect(abs(frame.midX - mainScreen.midX) < 1)
        // Top of compact panel should be in the upper third (between 66% and 100% of screen height in Cocoa coords)
        #expect(frame.maxY >= mainScreen.minY + mainScreen.height * 0.66)
        #expect(frame.maxY <= mainScreen.maxY - PanelPositioner.defaultMargin)
    }
}
