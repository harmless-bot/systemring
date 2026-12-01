import AppKit
import SwiftUI
import XCTest
@testable import SystemRing

final class PointerInteractionTests: XCTestCase {
    @MainActor func testPracticeDarkModeTogglesWithoutClosingTheRing() {
        let wheel = WheelSession(Catalog.rings()[0], DialPreferences(), engine: ControlEngine(), practice: true)
        wheel.motion.manual = true
        wheel.closePracticeOnFinish = true
        let geometry = WheelGeometry(side: 400)
        let moon = geometry.point(geometry.slot(6), 0.71)

        for dark in [false, true] {
            wheel.hover(moon, side: geometry.side)
            wheel.pointerDown()
            wheel.pointerUp()
            XCTAssertEqual(wheel.practiceDarkMode, dark)
            XCTAssertEqual(wheel.practiceResult, dark ? "Dark Mode on · Practice" : "Dark Mode off · Practice")
            XCTAssertFalse(wheel.closing)
            XCTAssertFalse(wheel.practiceClosed)
        }
    }

    func testModifierPointingHookNeedsACompletedLoopToBecomeASpin() {
        var tracker = SpinTracker()
        var ticks = 0
        for i in 0...180 {
            let a = Double(i) * 2 * .pi / 120
            ticks += tracker.sample(CGPoint(x: 0.5 + 0.16 * sin(a), y: 0.5 + 0.24 * cos(a)),
                                    degrees: 15, requireLoop: true)
            if i <= 80 { XCTAssertEqual(ticks, 0) }
        }
        XCTAssertGreaterThan(ticks, 8)
    }
    func testRimFollowsTwoPointsInTheSameSliceAndSettles() {
        for hz in [60.0, 120.0] {
            var body = LiquidBody()
            let offset = 0.21
            body.aim(CGPoint(x: sin(offset) * 1.35, y: cos(offset) * 1.35), fan: false)
            for _ in 0..<Int(hz / 2) { _ = body.advance(1 / hz) }
            let first = body.displacement(.pi - offset)
            XCTAssertGreaterThan(first, 0.18)
            XCTAssertLessThan(first, 0.26)
            XCTAssertLessThan(abs(body.displacement(0)), 0.002)
            body.aim(CGPoint(x: -sin(offset) * 1.35, y: cos(offset) * 1.35), fan: false)
            _ = body.advance(1 / hz)
            XCTAssertGreaterThan(body.displacement(.pi - offset), body.displacement(.pi + offset))
            for _ in 0..<Int(hz / 3) { _ = body.advance(1 / hz) }
            XCTAssertEqual(body.displacement(.pi + offset), first, accuracy: 0.008)
            body.aim(.zero, fan: false)
            for _ in 0..<Int(hz) { _ = body.advance(1 / hz) }
            XCTAssertFalse(body.advance(1 / hz))
            XCTAssertLessThan(body.rim.map(abs).max() ?? 1, 0.0005)
        }
    }

    func testCalmMotionKeepsSelectionAndStopsTheRim() {
        var body = LiquidBody()
        body.focusIndex = 4
        body.aim(CGPoint(x: 0.17, y: 1.32), fan: false)
        for _ in 0..<12 { _ = body.advance(1 / 60) }
        XCTAssertGreaterThan(body.rim.max() ?? 0, 0.1)
        body.quiet = true
        body.aim(body.pointer, fan: false)
        XCTAssertFalse(body.advance(1 / 60))
        XCTAssertEqual(body.rim, Array(repeating: 0, count: LiquidBody.count))
        XCTAssertEqual(body.focus[4].x, 1)
    }

    @MainActor func testUnpressedNativePointerAndOneFingerMotionCannotTurnVolume() throws {
        _ = NSApplication.shared
        let initial: Int
        do { initial = try SoundDevice.level(false) }
        catch { throw XCTSkip("The current sound output has no readable volume control.") }
        for practice in [false, true] {
            let ring = Catalog.rings()[0]
            let wheel = WheelSession(ring, DialPreferences(), engine: ControlEngine(), practice: practice)
            wheel.motion.manual = true
            let side = 400.0
            let view = WheelInput(frame: NSRect(x: 0, y: 0, width: side, height: side))
            view.session = wheel
            let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = view
            defer { window.contentView = nil; window.close(); wheel.motion.stop() }

            let geometry = WheelGeometry(side: side)
            var feedback = 0
            wheel.onFeedback = { feedback += 1 }
            var tracker = SpinTracker()
            var physicalDetents = 0
            // Simulate a real pointing finger drawing a full circle while its cursor crosses
            // Volume. Even a recognized circular path cannot turn an unarmed knob.
            for frame in 0...120 {
                let t = Double(frame) / 120
                let desired = geometry.point(-0.31 + 0.62 * t, 0.66 + t * 0.70)
                let local = view.convert(desired, to: nil)
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: .mouseMoved, location: local, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: frame, clickCount: 0, pressure: 0))
                view.mouseMoved(with: event)
                let steps = tracker.sample(CGPoint(x: 0.5 + 0.18 * sin(2 * .pi * t), y: 0.5 + 0.27 * cos(2 * .pi * t)), degrees: 15)
                physicalDetents += abs(steps)
                if steps != 0 { wheel.spin(steps) }
                _ = wheel.motion.advance(1 / 120)
            }
            XCTAssertGreaterThan(physicalDetents, 8)
            XCTAssertEqual(wheel.selected, 0)
            XCTAssertGreaterThan(wheel.motion.body.rim.max() ?? 0, 0.15)
            XCTAssertNil(wheel.latched)
            XCTAssertFalse(wheel.turned)
            XCTAssertEqual(feedback, 0)
            XCTAssertEqual(try SoundDevice.level(false), initial)
        }
        print("Native hover and full-circle contact preserved CoreAudio output at " + String(initial) + "%.")
    }

    @MainActor func testExplicitKnobEngagementAndRollback() {
        let wheel = WheelSession(Catalog.rings()[0], DialPreferences(), engine: ControlEngine(), practice: true)
        wheel.motion.manual = true
        let g = WheelGeometry(side: 400)
        wheel.hover(g.point(0, 0.75), side: g.side)
        wheel.pointerDown()
        wheel.spin(5)
        wheel.hover(g.point(.pi / 2, 0.85), side: g.side)
        XCTAssertEqual(wheel.item.command, "volume")
        XCTAssertEqual(wheel.value, 55)
        wheel.cancel()
        wheel.hover(g.point(0, 0.75), side: g.side)
        XCTAssertEqual(wheel.value, 50)
        XCTAssertNil(wheel.latched)
        wheel.turn(4)
        wheel.commit(release: true)
        wheel.hover(g.point(0, 0.75), side: g.side)
        XCTAssertEqual(wheel.value, 54)
    }

    @MainActor func testScrollAndClickDoNotArmSubsequentPointing() {
        let wheel = WheelSession(Catalog.rings()[0], DialPreferences(), engine: ControlEngine(), practice: true)
        wheel.motion.manual = true
        let g = WheelGeometry(side: 400)
        wheel.hover(g.center, side: g.side)
        wheel.scroll(-8, precise: false)
        XCTAssertEqual(wheel.value, 42)
        XCTAssertEqual(wheel.focusedSlot, 0)
        wheel.hover(g.point(.pi, 1.22), side: g.side)
        wheel.spin(9)
        XCTAssertEqual(wheel.value, 42)
        wheel.commit(release: true)
        wheel.hover(g.point(0, 0.75), side: g.side)
        wheel.pointerDown()
        wheel.commit()
        XCTAssertNil(wheel.latched)
        XCTAssertFalse(wheel.pointerIsDown)
        wheel.hover(g.point(0, 0.75), side: g.side)
        wheel.spin(4)
        XCTAssertEqual(wheel.value, 42)
    }

    @MainActor func testTrackpadSwipeKeepsItsStartingKnobAndAxis() throws {
        let wheel = WheelSession(Catalog.rings()[0], DialPreferences(), engine: ControlEngine(), practice: true)
        wheel.motion.manual = true
        func scroll(_ phase: CGScrollPhase?, x: Int32 = 0, y: Int32 = 0, momentum: Int64 = 0) throws {
            let cg = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                                           wheel1: y, wheel2: x, wheel3: 0))
            cg.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase?.rawValue ?? 0))
            cg.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
            let event = try XCTUnwrap(NSEvent(cgEvent: cg))
            XCTAssertTrue(event.hasPreciseScrollingDeltas)
            wheel.scrollEvent(event)
        }
        wheel.select(6)
        try scroll(.began)
        wheel.select(0)
        try scroll(.changed, x: 45)
        try scroll(.ended)
        try scroll(nil, y: 45, momentum: 1)
        XCTAssertFalse(wheel.turned)
        XCTAssertEqual(wheel.value, 50)

        try scroll(.mayBegin, x: 45)
        XCTAssertEqual(wheel.value, 50)
        try scroll(.began)
        try scroll(.changed, x: -2, y: 1)
        XCTAssertEqual(wheel.value, 50)
        try scroll(.changed, x: -7, y: 1)
        XCTAssertEqual(wheel.value, 51)
        try scroll(.changed, x: -9, y: 27)
        XCTAssertEqual(wheel.value, 52)
        try scroll(.ended)
        try scroll(nil, x: 45, momentum: 1)
        XCTAssertEqual(wheel.value, 52)

        try scroll(.began)
        try scroll(.changed, y: -18)
        XCTAssertEqual(wheel.value, 50)
        try scroll(.cancelled)
        try scroll(.changed, y: -18)
        XCTAssertEqual(wheel.value, 50)
    }

    @MainActor func testPhysicalScrollDirectionWithNaturalScrollingOnAndOff() {
        for inverted in [false, true] {
            let wheel = WheelSession(Catalog.rings()[0], DialPreferences(), engine: ControlEngine(), practice: true)
            wheel.motion.manual = true
            wheel.select(0)
            let sign: CGFloat = inverted ? -1 : 1

            func swipe(x: CGFloat, y: CGFloat) {
                wheel.scrollSample(x: 0, y: 0, precise: true, phase: .began, invertedFromDevice: inverted)
                wheel.scrollSample(x: x * sign, y: y * sign, precise: true, phase: .changed, invertedFromDevice: inverted)
                wheel.scrollSample(x: 0, y: 0, precise: true, phase: .ended, invertedFromDevice: inverted)
            }
            swipe(x: 0, y: 18)
            XCTAssertEqual(wheel.value, 52)
            swipe(x: -18, y: 0)
            XCTAssertEqual(wheel.value, 54)
            swipe(x: 0, y: -18)
            swipe(x: 18, y: 0)
            XCTAssertEqual(wheel.value, 50)

            wheel.scrollSample(x: 0, y: sign, precise: false, phase: [], invertedFromDevice: inverted)
            XCTAssertEqual(wheel.value, 51)
            wheel.scrollSample(x: 0, y: -sign, precise: false, phase: [], invertedFromDevice: inverted)
            XCTAssertEqual(wheel.value, 50)
            wheel.scrollSample(x: -sign, y: 0, precise: false, phase: [], invertedFromDevice: inverted)
            XCTAssertEqual(wheel.value, 51)
            wheel.scrollSample(x: sign, y: 0, precise: false, phase: [], invertedFromDevice: inverted)
            XCTAssertEqual(wheel.value, 50)
        }
    }

    @MainActor func testDraggingAcrossAPresetDoesNotApplyIt() {
        let wheel = WheelSession(Catalog.rings()[0], DialPreferences(), engine: ControlEngine(), practice: true)
        wheel.motion.manual = true
        let geometry = WheelGeometry(side: 400)
        let zeroPercent = geometry.fan(0, 4, 0)
        let twentyFivePercent = geometry.fan(1, 4, 0)

        wheel.hover(geometry.point(0, 0.75), side: geometry.side)
        wheel.expand(0)
        wheel.pointerDown()
        wheel.hover(zeroPercent, side: geometry.side)
        XCTAssertEqual(wheel.previewLevel, 0)
        wheel.pointerUp()
        XCTAssertNil(wheel.practiceResult)
        XCTAssertFalse(wheel.turned)
        XCTAssertEqual(wheel.value, 50)

        wheel.hover(twentyFivePercent, side: geometry.side)
        wheel.pointerDown()
        wheel.pointerUp()
        XCTAssertEqual(wheel.practiceResult, "Volume · 25%")

        wheel.select(0, immediately: true)
        wheel.hover(geometry.fan(2, 4, 0), side: geometry.side)
        wheel.commit(release: true)
        XCTAssertEqual(wheel.practiceResult, "Volume · 50%")
    }

    @MainActor func testHostedPracticeReceivesHoverAndAnimatesWithoutAButton() async throws {
        _ = NSApplication.shared
        guard NSScreen.main != nil else { throw XCTSkip("Requires a WindowServer display") }
        let wheel = WheelSession(Catalog.rings()[0], DialPreferences(), engine: ControlEngine(), practice: true)
        let side = 360.0
        let g = WheelGeometry(side: side)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: side, height: side), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: WheelView(session: wheel).frame(width: side, height: side))
        window.orderFront(nil)
        defer { window.orderOut(nil); window.contentView = nil; window.close(); wheel.motion.stop() }
        window.contentView?.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(80))
        let input = try XCTUnwrap(wheel.motion.surface as? WheelInput)
        XCTAssertEqual(input.bounds.width, side, accuracy: 0.5)
        func move(_ point: CGPoint) throws {
            let location = input.convert(point, to: nil)
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: .mouseMoved, location: location, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: 0, pressure: 0))
            NSApp.sendEvent(event)
        }
        try move(g.center)
        try move(g.point(.pi + 0.17, 1.32))
        try await Task.sleep(for: .milliseconds(240))
        XCTAssertEqual(wheel.selected, 4)
        if !wheel.motion.body.quiet {
            XCTAssertGreaterThan(wheel.motion.body.displacement(.pi + 0.17), 0.15)
        }
        try move(g.point(0, 0.76))
        XCTAssertEqual(wheel.selected, 0)
        XCTAssertNil(wheel.fanIndex)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(wheel.choices, [0, 25, 50, 100].map(WheelChoice.level))
        XCTAssertEqual(wheel.value, 50)
        XCTAssertFalse(wheel.turned)
        XCTAssertGreaterThan(wheel.motion.body.petals[3].x, 0.80)
    }

    @MainActor func testLiveTimerOnlyStartsOnRelease() {
        let engine = ControlEngine()
        defer { engine.wind(0) }
        let wheel = WheelSession(Catalog.rings()[0], DialPreferences(), engine: engine, practice: false)
        wheel.motion.manual = true
        wheel.select(3)
        wheel.turn(7)
        XCTAssertEqual(engine.seconds, 0)
        wheel.cancel()
        XCTAssertEqual(engine.seconds, 0)
        wheel.select(3, immediately: true)
        wheel.turn(3)
        wheel.commit(release: true)
        XCTAssertEqual(engine.seconds, 180)
    }
}
