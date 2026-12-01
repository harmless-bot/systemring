import AppKit
import XCTest
@testable import SystemRing

final class NextFeatureTests: XCTestCase {
    @MainActor func testQuickLevelsSurviveRingImportAndRejectInvalidPresets() throws {
        var ring = Catalog.rings()[0]
        ring.slots[0].quickLevels = [12, 31, 72]
        let imported = try RingFiles.decode(DialStore.json(ring))
        let wheel = WheelSession(imported, DialPreferences(), engine: ControlEngine(), practice: true)
        wheel.motion.manual = true
        wheel.select(0, immediately: true)
        XCTAssertEqual(wheel.choices, [12, 31, 72].map(WheelChoice.level))
        ring.slots[0].quickLevels = [12, 12]
        XCTAssertThrowsError(try ring.validate())
        ring.slots[0].quickLevels = [101]
        XCTAssertThrowsError(try ring.validate())
        ring.slots[0].quickLevels = []
        XCTAssertNoThrow(try ring.validate())
        XCTAssertEqual(ring.slots[0].availableStops, [])
    }

    @MainActor func testFineScrollAccumulatesWithoutChangingDirection() {
        let wheel = WheelSession(Catalog.rings()[0], DialPreferences(), engine: ControlEngine(), practice: true)
        wheel.motion.manual = true
        wheel.select(0)
        wheel.scroll(18, precise: true, fine: true)
        XCTAssertEqual(wheel.value, 50)
        wheel.scroll(18, precise: true, fine: true)
        XCTAssertEqual(wheel.value, 51)
        wheel.scroll(-36, precise: true, fine: true)
        XCTAssertEqual(wheel.value, 50)
    }

    @MainActor func testKeyboardAimTurnAndRingSwitch() throws {
        let rings = Catalog.rings()
        let wheel = WheelSession(rings[0], DialPreferences(), engine: ControlEngine(), practice: true)
        wheel.motion.manual = true
        wheel.ringChoices = Array(rings.prefix(3))
        func key(_ code: UInt16, _ value: String, _ modifiers: NSEvent.ModifierFlags = []) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                timestamp: 0, windowNumber: 0, context: nil, characters: value,
                charactersIgnoringModifiers: value, isARepeat: false, keyCode: code))
            XCTAssertTrue(wheel.handleKey(event))
        }
        try key(126, "")
        XCTAssertEqual(wheel.selected, 0)
        try key(24, "+")
        XCTAssertEqual(wheel.value, 51)
        try key(48, "\t")
        XCTAssertEqual(wheel.ring.id, "browser")
        try key(48, "\t", .shift)
        XCTAssertEqual(wheel.ring.id, "everyday")
        try key(126, "")
        XCTAssertEqual(wheel.value, 50)
        try key(124, "", .shift)
        XCTAssertEqual(wheel.selected, 1)
    }

    @MainActor func testDisplayPreviewReflectsAndRollsBackChanges() {
        let wheel = WheelSession(Catalog.rings()[0], DialPreferences(), engine: ControlEngine(), practice: true)
        wheel.motion.manual = true
        wheel.select(1)
        wheel.turn(-35)
        XCTAssertGreaterThan(wheel.simulation.shade, 0.2)
        wheel.cancel()
        XCTAssertEqual(wheel.simulation.shade, 0, accuracy: 0.0001)

        let geometry = WheelGeometry(side: 400)
        wheel.hover(geometry.point(.pi / 2, 0.73), side: geometry.side)
        wheel.turn(30)
        wheel.commit(release: true)
        XCTAssertGreaterThan(wheel.simulation.shade, 0.22)
        wheel.resetSimulation()
        XCTAssertEqual(wheel.simulation.shade, 0, accuracy: 0.0001)
    }

    func testRecentAppsAndExclusionsUseBundleIdentifiers() throws {
        var recent = RecentApps()
        for i in 1...21 { recent.record("example.app\(i)") }
        recent.record("example.app9")
        XCTAssertEqual(recent.identifiers.count, 16)
        XCTAssertEqual(recent.identifiers.first, "example.app9")
        XCTAssertEqual(recent.identifiers[1], "example.app21")
        XCTAssertEqual(Set(recent.identifiers).count, 16)

        var prefs = DialPreferences()
        XCTAssertFalse(prefs.excludes("example.app9"))
        prefs.excludedApplications = ["example.app9"]
        let restored = try JSONDecoder().decode(DialPreferences.self, from: JSONEncoder().encode(prefs))
        XCTAssertTrue(restored.excludes("example.app9"))
        XCTAssertFalse(restored.excludes("example.app90"))
        XCTAssertFalse(restored.excludes(nil))
    }

    func testNextDisplayPlacementPreservesRelativeCenterAndFitsSmallScreens() {
        let left = CGRect(x: -1600, y: 20, width: 1600, height: 900)
        let right = CGRect(x: 0, y: 30, width: 1000, height: 700)
        let window = CGRect(x: -1500, y: 100, width: 1200, height: 800)
        XCTAssertEqual(WindowGeometry.bestDisplay(for: window, in: [right, left]), 1)
        let moved = WindowGeometry.transfer(window, from: left, to: right)
        XCTAssertEqual(moved, right)
        let box = CGRect(x: -1000, y: 370, width: 400, height: 200)
        let centered = WindowGeometry.transfer(box, from: left, to: right)
        XCTAssertEqual(centered.midX, right.midX, accuracy: 0.01)
        XCTAssertEqual(centered.midY, right.midY, accuracy: 0.01)
        XCTAssertTrue(right.contains(centered))
    }

    @MainActor func testFocusAndBreakActionsShareThePausableTimer() async throws {
        let engine = ControlEngine()
        defer { engine.tearDown() }
        try await engine.execute(Catalog.tool("focusSession"))
        XCTAssertEqual(engine.timerTitle, "Focus")
        XCTAssertEqual(engine.seconds, 1_500)
        engine.pauseTimer()
        XCTAssertTrue(engine.paused)
        try await engine.execute(Catalog.tool("shortBreak"))
        XCTAssertEqual(engine.timerTitle, "Break")
        XCTAssertEqual(engine.seconds, 300)
        XCTAssertFalse(engine.paused)
    }
}
