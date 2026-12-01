import SwiftUI
import XCTest
@testable import SystemRing

final class ThemeTests: XCTestCase {
    func testThemeNamesRoundTripAndUnknownValuesRenderAsLiquid() throws {
        XCTAssertEqual(RingTheme.allCases.count, 22)
        XCTAssertEqual(RingTheme.allCases.filter(\.hasCustomSurface).count, 20)
        for theme in RingTheme.allCases {
            var original = DialPreferences()
            original.theme = theme.rawValue
            let restored = try JSONDecoder().decode(DialPreferences.self, from: JSONEncoder().encode(original))
            XCTAssertEqual(restored.selectedTheme, theme)
            XCTAssertFalse(theme.design.detail.isEmpty)
            XCTAssertFalse(theme.design.response.isEmpty)
        }
        var unknown = DialPreferences()
        unknown.theme = "Theme From A Future Version"
        XCTAssertEqual(unknown.selectedTheme, .liquid)
    }

    @MainActor func testAllGalleryThumbnailsRenderAndAreDistinct() throws {
        var images = Set<Data>()
        for theme in RingTheme.allCases {
            let renderer = ImageRenderer(content: ThemeThumbnail(theme: theme).frame(width: 128, height: 128))
            renderer.scale = 1
            let image = try XCTUnwrap(renderer.cgImage, "Could not render \(theme.rawValue)")
            let pixelData = try XCTUnwrap(image.dataProvider?.data as Data?)
            XCTAssertEqual(image.width, 128)
            XCTAssertEqual(image.height, 128)
            XCTAssertTrue(images.insert(pixelData).inserted, "\(theme.rawValue) duplicates another theme.")
        }
    }

    @MainActor func testThemeEffectsSettleAtBothDisplayRatesAndRespectReducedMotion() {
        for theme in RingTheme.allCases where theme.hasCustomSurface {
            for rate in [60.0, 120.0] {
                let motion = LiquidMotion()
                motion.manual = true
                motion.appear(quiet: false, rigid: false, theme: theme)
                motion.aim(CGPoint(x: 0.42, y: -1.28))
                motion.tick()
                XCTAssertNotNil(motion.body.effect, theme.rawValue)
                motion.fan(1, [0, 25, 50, 100].map(WheelChoice.level))
                XCTAssertEqual(motion.body.effect?.fan, true, theme.rawValue)
                for _ in 0..<Int(rate * 1.45) { _ = motion.advance(1 / rate) }
                XCTAssertNil(motion.body.effect, theme.rawValue)
                XCTAssertFalse(motion.advance(1 / rate), theme.rawValue)
                let idleTime = motion.body.effectTime
                _ = motion.advance(1 / rate)
                XCTAssertEqual(motion.body.effectTime, idleTime)
                XCTAssertTrue(motion.body.rim.allSatisfy(\.isFinite))

                motion.setQuiet(true)
                motion.tick()
                motion.fan(2, [25, 50].map(WheelChoice.level))
                XCTAssertFalse(motion.advance(1 / rate))
                XCTAssertNil(motion.body.effect)
                XCTAssertEqual(motion.body.petals[0].x, 1)
                XCTAssertEqual(motion.body.rim.map(abs).max(), 0)
            }
        }
    }
}
