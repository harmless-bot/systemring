import AppKit
import ApplicationServices

enum WindowGeometry {
    static func bestDisplay(for window: CGRect, in displays: [CGRect]) -> Int? {
        displays.indices.max { overlap(window, displays[$0]) < overlap(window, displays[$1]) }
    }

    static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let area = a.intersection(b)
        return area.isNull ? 0 : area.width * area.height
    }

    static func fit(_ rect: CGRect, inside area: CGRect) -> CGRect {
        let width = min(rect.width, area.width), height = min(rect.height, area.height)
        return CGRect(x: min(max(area.minX, rect.minX), area.maxX - width),
                      y: min(max(area.minY, rect.minY), area.maxY - height),
                      width: width, height: height)
    }

    static func transfer(_ window: CGRect, from source: CGRect, to destination: CGRect) -> CGRect {
        let width = min(window.width, destination.width), height = min(window.height, destination.height)
        let horizontal = (window.midX - source.minX) / max(1, source.width)
        let vertical = (window.midY - source.minY) / max(1, source.height)
        return fit(CGRect(x: destination.minX + horizontal * destination.width - width / 2,
                          y: destination.minY + vertical * destination.height - height / 2,
                          width: width, height: height), inside: destination)
    }
}

@MainActor
final class WindowPlacement {
    private struct Change {
        let window: AXUIElement
        let original: CGRect
        let applied: CGRect
    }
    private var changes: [Change] = []

    func apply(_ action: String, to target: Target, scale: Int = 100) throws {
        let window = try MacTools.window(target)
        guard let original = MacTools.frame(window) else { throw DialError("This window does not report its frame.") }
        let screens = NSScreen.screens
        guard let primary = screens.first else { throw DialError("No display is available.") }
        func accessibleFrame(_ screen: NSScreen) -> CGRect {
            let rect = screen.visibleFrame
            return CGRect(x: rect.minX, y: primary.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
        }
        let displays = screens.map(accessibleFrame)
        let current = WindowGeometry.bestDisplay(for: original, in: displays) ?? 0
        let prior = changes.firstIndex { CFEqual($0.window, window) }
        let area = accessibleFrame(target.screen)
        var destination = area

        switch action {
        case "restoreWindow":
            guard let prior else { throw DialError("This window has no saved position.") }
            let restored = changes[prior].original
            destination = displays.contains { WindowGeometry.overlap(restored, $0) > 0 }
                ? restored : WindowGeometry.fit(restored, inside: displays[current])
        case "nextDisplay":
            guard displays.count > 1 else { throw DialError("Connect another display to move the window.") }
            destination = WindowGeometry.transfer(original, from: displays[current], to: displays[(current + 1) % displays.count])
        case "snapLeft", "snapRight":
            destination.size.width /= 2
            if action == "snapRight" { destination.origin.x += destination.width }
        case "snapTop", "snapBottom":
            destination.size.height /= 2
            if action == "snapBottom" { destination.origin.y += destination.height }
        case "center", "windowScale":
            let fraction = Double(scale) / 100
            destination.size = action == "center" ? original.size
                : CGSize(width: area.width * fraction, height: area.height * fraction)
            destination.origin = CGPoint(x: area.midX - destination.width / 2, y: area.midY - destination.height / 2)
        default: break
        }

        guard destination != original else { return }
        do {
            try setFrame(destination, window: window, resize: destination.size != original.size)
        } catch {
            if let partial = MacTools.frame(window), partial != original {
                try? setFrame(original, window: window, resize: partial.size != original.size)
            }
            throw error
        }
        if action == "restoreWindow", let prior { changes.remove(at: prior); return }
        var saved = original
        if let prior {
            if changes[prior].applied == original { saved = changes[prior].original }
            changes.remove(at: prior)
        }
        changes.insert(Change(window: window, original: saved, applied: MacTools.frame(window) ?? destination), at: 0)
        if changes.count > 32 { changes.removeLast() }
    }

    private func setFrame(_ rect: CGRect, window: AXUIElement, resize: Bool) throws {
        var origin = rect.origin, size = rect.size
        guard let positionValue = AXValueCreate(.cgPoint, &origin),
              let sizeValue = AXValueCreate(.cgSize, &size) else { throw DialError("Invalid window frame.") }
        if resize { try MacTools.setAX(window, kAXSizeAttribute, sizeValue) }
        try MacTools.setAX(window, kAXPositionAttribute, positionValue)
        if resize { try MacTools.setAX(window, kAXSizeAttribute, sizeValue) }
    }
}
