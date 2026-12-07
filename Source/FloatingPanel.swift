import Cocoa
import SwiftUI

class FloatingPanel: NSPanel {
    init() {
        super.init(
            contentRect: NSRect(x: 100, y: 100, width: 310, height: 280),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        self.level = .statusBar
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        self.titleVisibility = .hidden
        self.titlebarAppearsTransparent = true
        self.isMovableByWindowBackground = false
        self.hasShadow = true
        self.isOpaque = false
        self.backgroundColor = .clear

        // Setup Visual Effect (Blur background)
        let visualEffect = NSVisualEffectView()
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.material = .hudWindow
        visualEffect.autoresizingMask = [.width, .height]

        self.contentView = visualEffect
    }

    override var canBecomeKey: Bool {
        return false
    }

    override var canBecomeMain: Bool {
        return false
    }

    func show(at point: CGPoint, content: NSView) {
        let fittingSize = content.fittingSize
        let width: CGFloat = 310
        let height = max(80, fittingSize.height)
        let newSize = NSSize(width: width, height: height)

        // Set content view of visualEffect
        if let visualEffect = self.contentView as? NSVisualEffectView {
            visualEffect.subviews.forEach { $0.removeFromSuperview() }
            visualEffect.frame = NSRect(origin: .zero, size: newSize)
            content.frame = visualEffect.bounds
            content.autoresizingMask = [.width, .height]
            visualEffect.addSubview(content)
        }

        var frame = NSRect(origin: self.frame.origin, size: newSize)

        // Position it just below the caret point
        frame.origin.x = point.x - newSize.width / 2
        frame.origin.y = point.y - newSize.height - 8

        // Clamp to the screen containing the caret point (supports multi-monitor setups)
        let targetScreen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main
        if let screen = targetScreen {
            let screenFrame = screen.visibleFrame
            if frame.origin.x < screenFrame.origin.x {
                frame.origin.x = screenFrame.origin.x + 8
            } else if frame.origin.x + newSize.width > screenFrame.origin.x + screenFrame.size.width {
                frame.origin.x = screenFrame.origin.x + screenFrame.size.width - newSize.width - 8
            }

            if frame.origin.y < screenFrame.origin.y {
                // If it goes below screen, show it above the caret instead
                frame.origin.y = point.y + 16
            }
            if frame.origin.y + newSize.height > screenFrame.origin.y + screenFrame.size.height {
                frame.origin.y = screenFrame.origin.y + screenFrame.size.height - newSize.height - 8
            }
        }

        self.setFrame(frame, display: true)
        self.makeKeyAndOrderFront(nil)
        self.orderFrontRegardless()
    }

    func hidePanel() {
        self.orderOut(nil)
    }
}
