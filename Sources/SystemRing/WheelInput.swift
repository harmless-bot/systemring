import AppKit
import SwiftUI

struct WheelInputView: NSViewRepresentable {
    let session: WheelSession
    var interactive = true
    func makeNSView(context: Context) -> WheelInput {
        let view = WheelInput()
        view.session = session
        view.interactive = interactive
        return view
    }
    func updateNSView(_ view: WheelInput, context: Context) {
        view.session = session
        view.interactive = interactive
        if !interactive || session.closing || session.practiceClosed || session.focusedSlot == nil {
            view.setMarkerCursor(false)
        }
    }
}

final class WheelInput: NSView {
    weak var session: WheelSession?
    var interactive = true
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { interactive }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { interactive ? super.hitTest(point) : nil }
    private var area: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let tracking = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect, .enabledDuringMouseDrag], owner: self, userInfo: nil)
        addTrackingArea(tracking)
        area = tracking
    }

    private var pointerMonitor: Any?
    private static let clearCursor = NSCursor(image: NSImage(size: NSSize(width: 12, height: 12)), hotSpot: .zero)
    private var useMarker = false
    override func resetCursorRects() {
        super.resetCursorRects()
        if interactive && useMarker { addCursorRect(visibleRect, cursor: Self.clearCursor) }
    }
    private func track(_ point: NSPoint) {
        guard interactive, bounds.width > 0, let session else { return }
        session.hover(point, side: bounds.width)
        let reach = WheelGeometry(side: bounds.width).info(point).reach
        setMarkerCursor(!session.closing && !session.practiceClosed && session.focusedSlot != nil && reach > 0.46 && reach < 1.65)
    }
    fileprivate func setMarkerCursor(_ enabled: Bool) {
        guard useMarker != enabled else { return }
        useMarker = enabled
        window?.invalidateCursorRects(for: self)
    }
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if let pointerMonitor { NSEvent.removeMonitor(pointerMonitor); self.pointerMonitor = nil }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        window.acceptsMouseMovedEvents = true
        session?.motion.surface = self
        // Hosting views and decorative overlays can own the AppKit hit-test. Observe local
        // pointer positions in this window before dispatch so every unpressed move reaches the rim.
        pointerMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .keyDown]) { [weak self] event in
            guard let self, self.interactive, event.window === self.window else { return event }
            if event.type == .keyDown {
                guard let window = self.window, window.isKeyWindow,
                      !(window.firstResponder is NSTextView) else { return event }
                let pointer = self.convert(window.mouseLocationOutsideOfEventStream, from: nil)
                let active = window.firstResponder === self || self.bounds.contains(pointer)
                return active && self.session?.practice == true && self.session?.handleKey(event) == true ? nil : event
            }
            let point = self.convert(event.locationInWindow, from: nil)
            if self.bounds.contains(point) { self.track(point) }
            return event
        }
        if session?.practice == true {
            RingInput.current?.practiceSurface = self
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window, self.window === window, window.isKeyWindow, self.interactive else { return }
                window.makeFirstResponder(self)
            }
        }
    }

    override func mouseMoved(with event: NSEvent) {
        guard interactive else { return }
        track(convert(event.locationInWindow, from: nil))
    }
    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseDragged(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) { if interactive { setMarkerCursor(false); session?.pointerExited() } }
    override func mouseDown(with event: NSEvent) {
        guard interactive else { return }
        window?.makeFirstResponder(self)
        mouseMoved(with: event)
        session?.pointerDown()
    }
    override func mouseUp(with event: NSEvent) {
        guard interactive, session?.pointerIsDown == true else { return }
        mouseMoved(with: event)
        session?.pointerUp()
        if session?.closing == true || session?.focusedSlot == nil { setMarkerCursor(false) }
    }
    override func scrollWheel(with event: NSEvent) {
        guard interactive, event.momentumPhase.isEmpty else { return }
        mouseMoved(with: event)
        session?.scrollEvent(event)
    }
    override func rotate(with event: NSEvent) { session?.scroll(-CGFloat(event.rotation)/10, precise: false) }
    override func keyDown(with event: NSEvent) {
        if session?.handleKey(event) != true { super.keyDown(with: event) }
    }
}
