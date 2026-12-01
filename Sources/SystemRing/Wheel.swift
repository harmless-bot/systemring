import AppKit
import SwiftUI

enum WheelChoice: Equatable { case slice(Slice), level(Int) }

@MainActor
final class WheelSession: ObservableObject {
    @Published var ring: Ring
    var ringChoices: [Ring] = []
    let motion = LiquidMotion()
    var closing = false
    var dispatchAfterClosing: (@escaping () -> Void) -> Void = { $0() }
    @Published var selected: Int?
    @Published var fanIndex: Int?
    @Published var choices: [WheelChoice] = []
    @Published var childIndex: Int?
    @Published var value: Int?
    @Published var hint: String?
    @Published var turned = false
    var prefs: DialPreferences
    let practice: Bool
    let engine: ControlEngine
    var onFinish: () -> Void = {}
    var onPractice: (Slice,Int?) -> Void = { _,_ in }
    var onFeedback: () -> Void = {}
    var tutorial = false
    var closePracticeOnFinish = false
    @Published private(set) var practiceClosed = false
    @Published private(set) var practiceResult: String?
    @Published private(set) var simulation = PracticeSimulation()
    var practiceDarkMode: Bool { simulation.dark }
    var engagementChanged: () -> Void = {}
    @Published private(set) var latched: Slice?
    private(set) var pointerIsDown = false
    private var pressedKnob: UUID?
    private var pressedLevel: Int?
    var focusedSlot: Int? {
        if let selected { return selected }
        guard let latched else { return nil }
        return ring.slots.firstIndex { $0.isKnob && $0.command == latched.command && !$0.command.isEmpty }
    }
    private var beforeTurn: Int?
    private var pointerInHub = true
    private var crossedRimWhileLatched = false
    private var fanTask: Task<Void,Never>?
    private var restPoint: CGPoint?
    private var detents = DetentAccumulator()
    private var swipe: KnobSwipe?
    init(_ ring: Ring,_ prefs: DialPreferences,engine: ControlEngine,practice: Bool) {
        self.ring = ring; self.prefs = prefs; self.engine = engine; self.practice = practice
    }
    var parent: Slice { selected.map { ring.slots[$0] } ?? ring.center }
    var item: Slice {
        if let latched { return latched }
        if let childIndex,choices.indices.contains(childIndex),case .slice(let child) = choices[childIndex] { return child }
        return parent
    }
    var previewLevel: Int? {
        if let i = childIndex,choices.indices.contains(i),case .level(let n) = choices[i] { return n }; return nil
    }
    var unit: String { Catalog.knobs[item.command]?.unit ?? (item.command.hasPrefix("appVolume/") ? "%" : "") }
    func marker(in layout: GlassLayout) -> CGPoint? {
        let body = layout.body
        guard focusedSlot != nil, body.pull > 0.42, !closing else { return nil }
        let point = CGPoint(x: layout.geometry.center.x + layout.r * body.aimX.x,
                            y: layout.geometry.center.y + layout.r * body.aimY.x)
        if let slot = motion.fanSlot, let childIndex, motion.fanChoices.indices.contains(childIndex) {
            let (center, radius) = layout.petal(childIndex, count: motion.fanChoices.count, slot: slot)
            let dx = point.x - center.x, dy = point.y - center.y
            let scale = min(1, radius * 0.82 / max(0.01, hypot(dx, dy)))
            return CGPoint(x: center.x + dx * scale, y: center.y + dy * scale)
        }
        let dx = point.x - layout.center.x, dy = point.y - layout.center.y
        let bearing = atan2(dx, -dy)
        let reach = min(hypot(dx, dy) / layout.r, 1 + body.displacement(bearing) - 0.075)
        return layout.point(bearing, reach)
    }
    func resetSimulation() {
        simulation = PracticeSimulation()
        reset()
    }

    func reset(_ newRing: Ring? = nil) {
        let reopen = practiceClosed || closing
        clearDwell()
        endContact()
        if let newRing { ring = newRing }
        selected = nil
        fanIndex = nil
        childIndex = nil
        choices = []
        value = nil
        hint = nil
        latched = nil
        beforeTurn = nil
        turned = false
        pointerInHub = true
        crossedRimWhileLatched = false
        clearSwipe()
        practiceResult = nil
        practiceClosed = false
        closing = false
        if reopen && practice {
            appear(quiet: motion.body.quiet)
        } else {
            motion.focus(nil)
            motion.fan(nil, [])
            motion.aim(.zero)
        }
    }
    func appear(quiet: Bool) {
        let theme = prefs.selectedTheme
        motion.appear(quiet: quiet, rigid: theme == .classic, theme: theme,
                      opening: prefs.openMotion ?? .bloom, closing: prefs.closeMotion ?? .bloom)
    }
    private func read(_ s: Slice) {
        value = nil; hint = nil
        guard s.isKnob else { return }
        if practice { value = simulation[s] }
        else { do { value = try engine.read(s) } catch { hint = error.localizedDescription } }
    }
    func select(_ i: Int?, immediately: Bool = false) {
        guard !practiceClosed, !closing, latched == nil, i != selected || immediately else { return }
        clearDwell(); selected = i; fanIndex = nil; childIndex = nil; choices = []; turned = false
        clearSwipe()
        motion.focus(i); motion.fan(nil,[])
        read(parent)
        guard let i else { return }
        let s = parent
        guard s.isGroup || !s.availableStops.isEmpty else { return }
        if immediately { expand(i) }
    }
    private func clearDwell() {
        fanTask?.cancel()
        fanTask = nil
        restPoint = nil
    }
    private func waitForRest(at point: CGPoint, slot: Int) {
        if let restPoint, hypot(point.x - restPoint.x, point.y - restPoint.y) < 0.045 { return }
        clearDwell()
        restPoint = point
        guard !motion.manual else { return }
        fanTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(125))
            guard !Task.isCancelled else { return }
            self?.expand(slot)
        }
    }
    func expand(_ i: Int) {
        guard !closing, !practiceClosed, latched == nil, selected == i else { return }
        clearDwell()
        let s = ring.slots[i]
        switch s.kind {
        case .group: choices = s.children.map(WheelChoice.slice)
        case .smart:
            let items: [Slice]
            if practice {
                items = s.command == "outputs" ? [Slice(kind:.tool,title:"Mac speakers",symbol:"hifispeaker",command:"output/demo")] :
                s.command == "clips" ? [Slice(kind:.tool,title:"Practice clip",symbol:"clipboard",command:"clip/0")] :
                [Slice(kind:.app,title:"Sample App",symbol:"app",argument:"example.practice.app")]
            } else { items = engine.smart(s.command) }
            choices = items.map(WheelChoice.slice)
            if choices.isEmpty { hint = s.command == "clips" ? "No recent clips. Enable history in Settings." : "No active items." }
        default: choices = s.availableStops.map(WheelChoice.level)
        }
        fanIndex = choices.isEmpty ? nil : i
        motion.fan(fanIndex,choices)
    }
    func hover(_ p: CGPoint, side: CGFloat) {
        guard side > 0, !closing, !practiceClosed else { return }
        let geometry = WheelGeometry(side:side), hit = geometry.info(p)
        let previous = motion.body.pointer
        let aim = CGPoint(x:(p.x-geometry.center.x)/geometry.radius,y:(p.y-geometry.center.y)/geometry.radius)
        let previousSlot = selected
        motion.aim(aim)
        pointerInHub = hit.reach <= 0.44
        if latched != nil {
            if hit.reach > 0.55 { crossedRimWhileLatched = true }
            return
        }
        if let f = fanIndex,hit.reach > 1.01 {
            let child = geometry.bubble(p,count:choices.count,slot:f)
            if child != childIndex { childIndex = child; motion.child(child); clearSwipe(); read(item) }
            let direction = atan2(p.x-geometry.center.x,geometry.center.y-p.y)-geometry.slot(f)
            let halfFan = min(0.59,3.85/Double(max(1,choices.count-1)))*Double(choices.count-1)/2 + 0.18
            if child != nil || hit.index == f || (hit.reach > 1.08 && abs(atan2(sin(direction),cos(direction))) < halfFan) { return }
        }
        if childIndex != nil { childIndex = nil; motion.child(nil); clearSwipe(); read(parent) }
        if hit.reach <= 0.44 {
            if selected != nil { select(nil); value = nil }; return
        }
        select(hit.index)
        guard fanIndex == nil, parent.isGroup || !parent.availableStops.isEmpty else { return }
        // A radial push can open the fan immediately. Crossing a sector sideways only aims.
        let previousReach = hypot(previous.x, previous.y)
        let dx = aim.x - previous.x, dy = aim.y - previous.y
        let outward = (dx * aim.x + dy * aim.y) / max(0.001, hypot(dx, dy) * hit.reach)
        if previousSlot == hit.index, previousReach < 1.05, hit.reach >= 1.05, outward > 0.75 {
            expand(hit.index)
        } else {
            waitForRest(at: aim, slot: hit.index)
        }
    }
    // Scroll events and unpressed pointer events take separate paths. Inertial scrolling or a
    // gesture that began outside this surface cannot arm a knob just by crossing it.
    func scrollEvent(_ event: NSEvent) {
        guard event.momentumPhase.isEmpty else { return }
        let precise = event.hasPreciseScrollingDeltas
        var x = event.scrollingDeltaX, y = event.scrollingDeltaY
        if !precise, let cgEvent = event.cgEvent {
            let horizontalLines = cgEvent.getIntegerValueField(.scrollWheelEventDeltaAxis2)
            let verticalLines = cgEvent.getIntegerValueField(.scrollWheelEventDeltaAxis1)
            if x != 0, horizontalLines != 0 { x = CGFloat(signOf: x, magnitudeOf: CGFloat(horizontalLines)) }
            if y != 0, verticalLines != 0 { y = CGFloat(signOf: y, magnitudeOf: CGFloat(verticalLines)) }
        }
        scrollSample(x: x, y: y, precise: precise, phase: event.phase,
                     invertedFromDevice: event.isDirectionInvertedFromDevice,
                     fine: event.modifierFlags.contains(.shift))
    }

    func scrollSample(x: CGFloat, y: CGFloat, precise: Bool, phase: NSEvent.Phase, invertedFromDevice: Bool, fine: Bool = false) {
        // AppKit reports positive deltas toward the top and left, then inverts both
        // for Natural Scrolling. A knob increases with upward or rightward device motion.
        let direction: CGFloat = invertedFromDevice ? -1 : 1
        let rightward = -x * direction
        let upward = y * direction
        if !precise || phase.isEmpty {
            scroll(abs(x) > abs(y) ? rightward : upward, precise: precise, fine: fine)
            return
        }
        if !phase.intersection([.mayBegin, .ended, .cancelled]).isEmpty {
            clearSwipe()
            return
        }
        if phase.contains(.began) {
            clearSwipe()
            if item.isKnob { swipe = KnobSwipe(target: item.id) }
        }
        guard swipe?.target == item.id, let delta = swipe?.sample(x: rightward, y: upward) else { return }
        scroll(delta, precise: true, fine: fine)
    }
    private func clearSwipe() {
        swipe = nil
        detents = DetentAccumulator()
    }

    func pointerDown() {
        guard !closing, !practiceClosed else { return }
        pointerIsDown = true
        pressedKnob = item.isKnob ? item.id : nil
        pressedLevel = previewLevel
        motion.touch(true)
        engagementChanged()
    }
    func pointerUp() {
        guard pointerIsDown else { return }
        if let level = previewLevel, pressedLevel != level || pressedKnob != item.id {
            endContact()
            return
        }
        commit()
    }
    private func endContact() {
        guard pointerIsDown else { return }
        pointerIsDown = false
        pressedKnob = nil
        pressedLevel = nil
        motion.touch(false)
        engagementChanged()
    }
    func spin(_ steps: Int, heldGesture: Bool = false) {
        guard heldGesture || (pointerIsDown && pressedKnob == item.id) else { return }
        turn(steps)
    }

    func scroll(_ delta: CGFloat, precise: Bool, fine: Bool = false) {
        guard delta != 0, item.isKnob, !closing, !practiceClosed else { return }
        turn(detents.consume(delta, precise: precise, fine: fine))
    }
    func pointerExited() {
        clearDwell()
        clearSwipe()
        guard practice, !closing, !practiceClosed else { return }
        motion.aim(.zero)
        if latched == nil && !closePracticeOnFinish { select(nil) }
    }

    private func latch(_ slice: Slice) {
        guard latched == nil else { return }
        clearDwell()
        if value == nil { read(slice) }
        beforeTurn = value
        latched = slice
        motion.focus(focusedSlot)
        crossedRimWhileLatched = !pointerInHub
        fanIndex = nil
        childIndex = nil
        choices = []
        motion.fan(nil, [])
    }

    func turn(_ steps: Int) {
        let slice = item
        guard slice.isKnob, steps != 0, !closing, !practiceClosed else { return }
        latch(slice)
        guard let start = value else { return }
        let size = Catalog.knobs[slice.command]?.step ?? 1
        set(slice, to: start + steps * size, from: start)
    }

    @discardableResult private func set(_ slice: Slice, to newValue: Int, from old: Int) -> Bool {
        do {
            let limits = slice.bounds
            let bounded = min(limits.upperBound, max(limits.lowerBound, newValue))
            guard bounded != old else { return true }
            if practice {
                value = bounded
                simulation[slice] = bounded
            } else if slice.command == "timer" || slice.command == "awakeDial" {
                // Arming a timer or assertion belongs to release. Its existing clock keeps running while aiming.
                value = bounded
            } else {
                value = try engine.adjust(slice, to: bounded, from: old)
            }
            turned = true
            hint = nil
            if value != old { motion.tick(); onFeedback() }
            return true
        } catch {
            hint = error.localizedDescription
            return false
        }
    }

    func rollback() {
        if turned, let slice = latched, let initial = beforeTurn, let current = value, initial != current {
            if practice {
                simulation[slice] = initial
            } else if slice.command != "timer" && slice.command != "awakeDial" {
                do { _ = try engine.adjust(slice, to: initial, from: current) }
                catch { engine.notice(error.localizedDescription) }
            }
        }
        latched = nil
        beforeTurn = nil
        turned = false
    }

    func cancel() {
        guard !closing, !practiceClosed else { return }
        rollback()
        practiceResult = practice ? "Cancelled" : nil
        finish()
    }

    private func acceptLevel(_ slice: Slice) {
        guard let value else { cancel(); return }
        if !practice && turned {
            if slice.command == "timer" { engine.wind(value) }
            if slice.command == "awakeDial" { engine.setAwake(value) }
        }
        if practice {
            let units = slice.command == "timer" ? " min" : unit
            practiceResult = "\(slice.title) · \(value)\(units)"
            onPractice(slice, value)
        }
        latched = nil
        beforeTurn = nil
        turned = false
        finish()
    }

    func commit(press: Bool = false, release: Bool = false) {
        guard !closing, !practiceClosed else { return }
        endContact()
        clearDwell()
        let slice = item
        if !press, pointerInHub, (latched == nil || crossedRimWhileLatched) {
            cancel()
            return
        }
        if !press, let level = previewLevel {
            latch(slice)
            if let previous = value, set(slice, to: level, from: previous) { acceptLevel(slice) }
            return
        }
        if slice.isGroup {
            if release { cancel() }
            else if let selected { expand(selected) }
            return
        }
        if slice.isKnob && !press {
            if value == nil { read(slice) }
            if latched != nil || value != nil { acceptLevel(slice) }
            else { finish() }
            return
        }
        if slice.kind == .empty { cancel(); return }
        if practice {
            if slice.command == "darkMode" {
                simulation.dark.toggle()
                practiceResult = practiceDarkMode ? "Dark Mode on · Practice" : "Dark Mode off · Practice"
                onPractice(slice, nil)
                finish(keepPracticeOpen: !release)
                return
            }
            if press, ["volume", "micGain"].contains(slice.command) {
                let level = simulation.mute(slice)
                value = level
                practiceResult = level == 0 ? "Muted" : "Unmuted"
            } else { practiceResult = slice.title }
            onPractice(slice, nil)
            finish()
            return
        }
        // A press explicitly accepts any adjustment before dispatching its secondary action.
        if latched != nil && turned, let value {
            if slice.command == "timer" { engine.wind(value) }
            if slice.command == "awakeDial" { engine.setAwake(value) }
        }
        latched = nil
        beforeTurn = nil
        turned = false
        let appliedTarget = engine.target
        dispatchAfterClosing { [engine] in
            Task { do { try await engine.execute(slice, at: appliedTarget) } catch { engine.notice(error.localizedDescription) } }
        }
    }

    private func finish(keepPracticeOpen: Bool = false) {
        endContact()
        clearDwell()
        if !practice { onFinish(); return }
        if closePracticeOnFinish && !keepPracticeOpen {
            closing = true
            motion.dismiss { [weak self] in
                self?.practiceClosed = true
                self?.closing = false
            }
        } else {
            // Game and appearance previews accept the next gesture immediately.
            let result = practiceResult
            reset()
            practiceResult = result
        }
    }
    func activateSlot(_ index: Int) {
        pointerInHub = false
        select(index, immediately: true)
        commit()
    }

    func number(_ n: Int) {
        guard (0..<8).contains(n), !closing, !practiceClosed else { return }
        pointerInHub = false
        if fanIndex != nil && choices.indices.contains(n) { childIndex = n; motion.child(n); read(item); commit() }
        else { select(n,immediately:true); if !parent.isGroup && !parent.isKnob { commit() } }
    }

    func cycleRing(backward: Bool) {
        guard !closing, !practiceClosed, ringChoices.count > 1,
              let index = ringChoices.firstIndex(where: { $0.id == ring.id }) else { return }
        let next = (index + (backward ? -1 : 1) + ringChoices.count) % ringChoices.count
        rollback()
        reset(ringChoices[next])
        motion.tick()
    }

    func handleKey(_ event: NSEvent, triggerHeld: Bool = false) -> Bool {
        guard !closing, !practiceClosed,
              triggerHeld || event.modifierFlags.intersection([.command, .control]).isEmpty else { return false }
        let shift = event.modifierFlags.contains(.shift)
        switch event.keyCode {
        case 53: cancel()
        case 49: commit(press: true)
        case 36, 76:
            if item.isGroup, previewLevel == nil { commit() } else { commit(release: true) }
        case 48:
            guard ringChoices.count > 1 else { return false }
            cycleRing(backward: shift)
        case 123...126:
            if latched != nil { rollback() }
            let index = [shift ? 5 : 6, shift ? 1 : 2, shift ? 3 : 4, shift ? 7 : 0][Int(event.keyCode) - 123]
            let geometry = WheelGeometry(side: 1)
            hover(geometry.point(geometry.slot(index), 0.76), side: 1)
            select(index, immediately: true)
        default:
            let text = event.charactersIgnoringModifiers ?? ""
            if ["=", "+", "-"].contains(text), item.isKnob {
                turn(text == "-" ? -1 : 1)
            } else if let number = Int(text), (1...8).contains(number) {
                self.number(number - 1)
            } else { return false }
        }
        return true
    }
}

extension WheelChoice {
    var label: String { switch self { case .slice(let s):return s.title; case .level(let n):return String(n) } }
}
