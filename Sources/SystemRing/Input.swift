import AppKit
import SwiftUI
import PadSensor

final class RingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class RingInput {
    enum Source { case modifier, mouse, toggle, wheel, corner, menu }
    let store: DialStore, engine: ControlEngine
    let feedback = CrownFeedback()
    private(set) var panel: RingPanel?
    private(set) var session: WheelSession?
    var practiceSession: WheelSession? {
        didSet {
            guard oldValue !== practiceSession else { return }
            oldValue?.engagementChanged = {}
            practiceSession?.engagementChanged = { [weak self] in self?.engagementChanged() }
            engagementChanged()
        }
    }
    weak var practiceSurface: WheelInput?
    private var outsideMonitor: Any?
    var recording = false
    var statusChanged: () -> Void = {}
    private var source: Source?, tap: CFMachPort?, loop: CFRunLoopSource?
    var monitoring: Bool { tap.map(CGEvent.tapIsEnabled(tap:)) ?? false }
    private var pending: Task<Void,Never>?, held = false, lastTyped = -100.0
    private var mouseDownAt = 0.0
    private var cornerTask: Task<Void,Never>?, inCorner = false, isSpinning = false
    private var edge = "", previousY: Double?, edgeRemainder = 0.0
    private var spin = SpinTracker()
    private var spinCandidate: UUID?
    private var lastPrefs: DialPreferences?
    private var frontBundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    var excludedFrontApp: Bool { store.prefs.excludes(frontBundle) }
    static weak var current: RingInput?
    init(store: DialStore,engine: ControlEngine) { self.store = store; self.engine = engine; Self.current = self }
    func refresh() {
        let prefs = store.prefs
        if !prefs.enabled { close(); stopMonitor() }
        else if tap == nil && !BuildIdentity.practiceOnly { installTap() }
        if prefs.trigger != lastPrefs?.trigger { held = false; pending?.cancel() }
        if prefs.recentClips != lastPrefs?.recentClips { engine.clipboard(prefs.recentClips) }
        if prefs.sound != lastPrefs?.sound { feedback.prepare(prefs.sound) }
        lastPrefs = prefs; configurePad(); statusChanged()
    }
    func frontApplicationChanged(_ app: NSRunningApplication) {
        frontBundle = app.bundleIdentifier
        if excludedFrontApp {
            pending?.cancel()
            held = false
            if source != .menu { close() }
            clearTouches()
        }
        configurePad()
    }
    func wake() {
        close(); stopMonitor(); ODStopPad(); clearTouches(); held = false; pending?.cancel()
        engine.resetAudio(); engine.shade.render(); refresh()
    }
    func stopMonitor() {
        if let tap { CGEvent.tapEnable(tap:tap,enable:false); CFMachPortInvalidate(tap) }
        if let loop { CFRunLoopRemoveSource(CFRunLoopGetMain(),loop,.commonModes) }
        tap = nil; loop = nil
    }
    func stop() { close(); pending?.cancel(); clearTouches(); stopMonitor(); practiceSession = nil; ODStopPad() }
    private func installTap() {
        guard AXIsProcessTrusted() else { return }
        let types: [CGEventType] = [.flagsChanged,.keyDown,.keyUp,.otherMouseDown,.otherMouseUp,.otherMouseDragged,.scrollWheel,.leftMouseDown,.leftMouseUp,.leftMouseDragged,.mouseMoved,.rightMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let cb: CGEventTapCallBack = { _,type,event,ctx in
            guard let ctx else { return Unmanaged.passUnretained(event) }
            let owner = Unmanaged<RingInput>.fromOpaque(ctx).takeUnretainedValue()
            return MainActor.assumeIsolated {
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let port = owner.tap { CGEvent.tapEnable(tap:port,enable:true) }
                    owner.held = false; owner.pending?.cancel(); owner.close(); return Unmanaged.passUnretained(event)
                }
                return owner.handle(type,event) ? nil : Unmanaged.passUnretained(event)
            }
        }
        guard let port = CGEvent.tapCreate(tap:.cgSessionEventTap,place:.headInsertEventTap,options:.defaultTap,eventsOfInterest:mask,callback:cb,userInfo:Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap = port; loop = CFMachPortCreateRunLoopSource(kCFAllocatorDefault,port,0)
        CFRunLoopAddSource(CFRunLoopGetMain(),loop,.commonModes); CGEvent.tapEnable(tap:port,enable:true)
    }
    private func modifier(_ flags: CGEventFlags) -> Bool {
        switch store.prefs.trigger {
        case "rightCommand": return flags.rawValue & 0x10 != 0
        case "rightOption": return flags.rawValue & 0x40 != 0
        case "controlOption": return flags.contains([.maskControl,.maskAlternate])
        case "controlCommand": return flags.contains([.maskControl,.maskCommand])
        case "option": return flags.contains(.maskAlternate)
        default: return flags.contains(.maskSecondaryFn)
        }
    }
    private func handle(_ type: CGEventType,_ event: CGEvent) -> Bool {
        guard !recording,store.prefs.enabled,event.getIntegerValueField(.eventSourceUserData) != MacTools.eventMark else { return false }
        // Normal pointer traffic does not cause WindowServer queries while the ring is closed.
        if [.mouseMoved,.leftMouseDragged,.otherMouseDragged].contains(type) {
            if session != nil && !isSpinning { aim(event.location) }
            return false
        }
        // The frontmost practice window owns its input, even if the physical trigger is held.
        if session == nil, inPracticeWindow {
            if held { held = false; pending?.cancel() }
            return false
        }
        if session == nil && excludedFrontApp { return false }
        let now = ProcessInfo.processInfo.systemUptime
        if type == .flagsChanged {
            let down = modifier(event.flags)
            if down && !held {
                held = true; pending?.cancel()
                if now-lastTyped >= 0.35 && session == nil {
                    pending = Task { [weak self] in
                        try? await Task.sleep(nanoseconds:190_000_000)
                        if let self,!Task.isCancelled,self.held,self.session == nil { self.show(.modifier) }
                    }
                }
            } else if !down && held {
                held = false; pending?.cancel()
                if source == .modifier || source == .wheel { releaseAtPointer() }
            }
            return false
        }
        if type == .keyDown {
            let code = UInt16(event.getIntegerValueField(.keyboardEventKeycode)), prefs = store.prefs
            let mask: CGEventFlags = [.maskCommand,.maskControl,.maskShift,.maskAlternate]
            if code == prefs.toggle.keyCode,event.flags.intersection(mask) == prefs.toggle.flags.intersection(mask) {
                pending?.cancel()
                if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                    if let session { session.commit(release:true) } else { show(.toggle) }
                }; return true
            }
            if let session, let keyEvent = NSEvent(cgEvent: event),
               session.handleKey(keyEvent, triggerHeld: held && modifier(event.flags)) { return true }
            pending?.cancel(); lastTyped = now; return false
        }
        if [.otherMouseDown,.otherMouseUp].contains(type),Int(event.getIntegerValueField(.mouseEventButtonNumber)) == store.prefs.mouseButton {
            if type == .otherMouseDown {
                mouseDownAt = now
                if session != nil { session?.commit(release:true) } else { show(.mouse) }
            } else if source == .mouse && (now-mouseDownAt > 0.23 || session?.selected != nil) { releaseAtPointer() }
            return true
        }
        if type == .scrollWheel {
            guard let e = NSEvent(cgEvent: event), e.momentumPhase.isEmpty else { return session != nil }
            let hasTravel = e.scrollingDeltaY != 0 || e.scrollingDeltaX != 0
            if session == nil, store.prefs.modifierScroll, modifier(event.flags),
               e.phase.contains(.began) || (e.phase.isEmpty && hasTravel) {
                pending?.cancel()
                show(.wheel)
                if source == .wheel { held = true }
            }
            guard let session else { return false }
            session.scrollEvent(e)
            return true
        }
        if let session {
            if type == .rightMouseDown { session.cancel(); return true }
            if type == .leftMouseDown || type == .leftMouseUp {
                if let panel,!panel.frame.contains(cocoa(event.location)) { session.cancel(); return false }
                if !isSpinning { aim(event.location) }
                if type == .leftMouseDown { session.pointerDown() }
                else { session.pointerUp() }
                return true
            }
        }
        return false
    }
    private func cocoa(_ point: CGPoint) -> CGPoint { CGPoint(x:point.x,y:NSScreen.screens[0].frame.maxY-point.y) }
    private func aim(_ point: CGPoint) {
        guard let panel,let session else { return }
        aim(cocoa(point), in: panel, session: session)
    }
    private func aim(_ cursor: CGPoint, in panel: RingPanel, session: WheelSession) {
        session.hover(CGPoint(x:cursor.x-panel.frame.minX,y:panel.frame.maxY-cursor.y),side:panel.frame.width)
    }
    private func releaseAtPointer() {
        guard let panel, let session else { return }
        if !isSpinning { aim(NSEvent.mouseLocation, in: panel, session: session) }
        session.commit(release: true)
    }
    func show(_ mode: Source, ring override: Ring? = nil) {
        guard store.prefs.enabled, session == nil, !BuildIdentity.practiceOnly,
              mode == .menu || (!inPracticeWindow && !excludedFrontApp) else { return }
        let point = NSEvent.mouseLocation,t = Target()
        engine.begin(t,at:point)
        let s = WheelSession(override ?? store.ring(for:t.bundle),store.prefs,engine:engine,practice:false)
        s.ringChoices = store.ringChoices(startingWith: s.ring)
        session = s; source = mode
        s.engagementChanged = { [weak self] in self?.engagementChanged() }
        s.onFinish = { [weak self] in self?.animateClose() }
        s.dispatchAfterClosing = { [weak self] action in self?.animateClose(after:action) }
        s.onFeedback = { [weak self] in guard let self else { return }; self.feedback.tick(self.store.prefs) }
        let visible = t.screen.visibleFrame
        let side = min(590 * store.prefs.ringScale,visible.height-4,visible.width-4)
        let x = min(max(point.x-side/2,visible.minX),visible.maxX-side),y = min(max(point.y-side/2,visible.minY),visible.maxY-side)
        let frame = CGRect(x:x,y:y,width:side,height:side)
        let panel = RingPanel(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false; panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false; panel.level = .popUpMenu; panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        panel.contentView = NSHostingView(rootView:WheelView(session:s,interactive:!monitoring))
        panel.setFrame(frame,display:false); self.panel = panel
        if abs(frame.midX-point.x) > 1 || abs(frame.midY-point.y) > 1 { CGWarpMouseCursorPosition(cocoa(CGPoint(x:frame.midX,y:frame.midY))) }
        panel.orderFrontRegardless(); configurePad()
        if !monitoring {
            outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown]) { [weak self] _ in self?.close() }
        }
    }
    private func animateClose(after: @escaping ()->Void = {}) {
        guard let session,!session.closing else { return }
        session.closing = true
        session.motion.dismiss { [weak self] in self?.close(); after() }
    }
    func close() {
        guard let current = session else { return }
        if let outsideMonitor { NSEvent.removeMonitor(outsideMonitor); self.outsideMonitor = nil }
        panel?.orderOut(nil); panel?.close(); panel = nil
        current.rollback(); current.reset(); current.motion.stop(); session = nil; source = nil; spin.reset(); isSpinning = false; configurePad()
    }
    func configurePad() {
        let spinArmed = session?.pointerIsDown == true || source == .corner || (source == .modifier && held)
            || (inPracticeWindow && practiceSession?.pointerIsDown == true)
        let watchEdges = session == nil && !inPracticeWindow && !excludedFrontApp && !BuildIdentity.practiceOnly && store.prefs.enabled && (store.prefs.edges || store.prefs.cornerThumb)
        ODWatchWholePad(spinArmed)
        if spinArmed || watchEdges {
            _ = ODStartPad { _,count,_,x,y,x2,y2 in
                DispatchQueue.main.async { RingInput.current?.touch(Int(count),CGPoint(x:CGFloat(x),y:CGFloat(y)),CGPoint(x:CGFloat(x2),y:CGFloat(y2))) }
            }
        } else { ODStopPad() }
    }
    private func engagementChanged() {
        spin.reset()
        spinCandidate = nil
        isSpinning = false
        configurePad()
    }
    private var inPracticeWindow: Bool {
        NSApp.isActive && practiceSurface?.window?.isKeyWindow == true
    }
    private func clearTouches() {
        cornerTask?.cancel(); cornerTask = nil; inCorner = false; edge = ""; previousY = nil; edgeRemainder = 0; spin.reset(); spinCandidate = nil; isSpinning = false
    }
    private func touch(_ count: Int,_ p: CGPoint,_ q: CGPoint) {
        let pref = store.prefs
        if count == 0 {
            if source == .corner { releaseAtPointer() }; clearTouches(); return
        }
        let corner: (CGPoint)->Bool = { a in
            let x = pref.corner.contains("left") ? a.x : 1-a.x, y = pref.corner.contains("Bottom") ? a.y : 1-a.y
            return x < 0.105 && y < 0.17
        }
        let anchor = corner(p) || (count == 2 && corner(q))
        if !inPracticeWindow,!excludedFrontApp,!BuildIdentity.practiceOnly,pref.enabled,pref.cornerThumb,anchor {
            if !inCorner {
                inCorner = true
                cornerTask = Task { [weak self] in
                    try? await Task.sleep(nanoseconds:280_000_000)
                    if let self,!Task.isCancelled,self.inCorner { self.show(.corner) }
                }
            }
        } else if inCorner {
            inCorner = false; cornerTask?.cancel()
            if source == .corner { releaseAtPointer() }
        }
        let practice = practiceSurface.flatMap { view -> WheelSession? in
            guard NSApp.isActive,let w = view.window,w.isKeyWindow,!w.isMiniaturized,view.session === practiceSession else { return nil }
            let pos = view.convert(w.convertPoint(fromScreen:NSEvent.mouseLocation),from:nil)
            return view.bounds.contains(pos) ? practiceSession : nil
        }
        if let active = session ?? practice {
            let cornerSpin = source == .corner && count == 2 && anchor
            let heldGesture = cornerSpin || (source == .modifier && held && count == 1)
            guard active.item.isKnob, active.pointerIsDown || heldGesture,
                  count == 1 || cornerSpin, source != .corner || cornerSpin else {
                spin.reset(); spinCandidate = nil; return
            }
            if active.item.id != spinCandidate {
                spin.reset()
                spinCandidate = active.item.id
            }
            let finger = count == 2 && corner(p) ? q : p
            let steps = spin.sample(finger,degrees:active.item.detents.map(Double.init) ?? pref.sensitivity,
                                    requireLoop: !cornerSpin)
            if steps != 0 {
                active.spin(steps, heldGesture: heldGesture)
                isSpinning = true
            }
            return
        }
        guard !inPracticeWindow, !excludedFrontApp, !BuildIdentity.practiceOnly, pref.enabled,pref.edges,nowCanAdjustEdges,count == 1,!inCorner else { previousY = nil; edge = ""; return }
        let side = p.x < 0.065 ? pref.leftEdge : p.x > 0.935 ? pref.rightEdge : "Off"
        guard side != "Off",Catalog.knobs[side] != nil else { previousY = nil; edge = ""; return }
        guard side == edge,let prev = previousY else { edge = side; previousY = p.y; edgeRemainder = 0; return }
        previousY = p.y; edgeRemainder += (p.y-prev)*(side == "tabs" ? 9 : 27)
        let steps = Int(edgeRemainder)
        guard steps != 0 else { return }; edgeRemainder -= Double(steps)
        let tool = Catalog.tool(side)
        do {
            engine.target = Target()
            let level = try engine.read(tool)
            let set = try engine.adjust(tool,to:level + (side == "tabs" ? steps : steps*5),from:level)
            engine.notice(tool.title + "  " + String(set) + (Catalog.knobs[side]?.unit ?? ""))
        } catch { engine.notice(error.localizedDescription) }
    }
    private var nowCanAdjustEdges: Bool { ProcessInfo.processInfo.systemUptime - lastTyped > 0.35 }
}
