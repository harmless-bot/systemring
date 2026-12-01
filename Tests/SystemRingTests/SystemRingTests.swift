import XCTest
import AppKit
import AVFoundation
import ImageIO
@testable import SystemRing

final class SystemRingTests: XCTestCase {
    func testEightCompassTargetsAndFanCenters() {
        for side in [320.0,590.0,800.0] {
            let g = WheelGeometry(side:side)
            for i in 0..<8 {
                for offset in [-0.37,0,0.37] { XCTAssertEqual(g.info(g.point(g.slot(i)+offset,0.79)).index,i) }
                for count in 1...8 {
                    for j in 0..<count {
                        let p = g.fan(j,count,i)
                        XCTAssertEqual(g.bubble(p,count:count,slot:i),j)
                        XCTAssertTrue(CGRect(x:0,y:0,width:side,height:side).insetBy(dx:g.radius*0.2,dy:g.radius*0.2).contains(p))
                    }
                }
            }
        }
    }
    func testCatalogAndAtomicPersistence() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("library.json")
        defer { try? FileManager.default.removeItem(at:url.deletingLastPathComponent()) }
        let store = DialStore(file:url)
        try store.library.validate()
        XCTAssertEqual(store.library.rings.count,6)
        let browser = "com.example.Browser"
        XCTAssertEqual(store.ring(for: browser).id, "everyday")
        XCTAssertTrue(store.update {
            $0.rings[1].apps = [browser]
            $0.rings[1].enabled = true
        })
        XCTAssertEqual(store.ring(for: browser).id, "browser")
        let saved = try Data(contentsOf:url)
        XCTAssertFalse(store.update { $0.rings[1].slots.removeLast() })
        XCTAssertEqual(try Data(contentsOf:url),saved)
        XCTAssertEqual(DialStore(file:url).library,store.library)
        let copy = try RingFiles.decode(DialStore.json(store.library.rings[1]))
        XCTAssertNotEqual(copy.id,"browser"); XCTAssertFalse(copy.enabled); XCTAssertEqual(copy.slots,store.library.rings[1].slots)
        try Data("truncated".utf8).write(to:url)
        let recovered = DialStore(file:url)
        XCTAssertTrue(recovered.needsRecovery); XCTAssertFalse(recovered.update { $0.preferences.enabled = false })
        XCTAssertEqual(try String(contentsOf:url,encoding:.utf8),"truncated")
        try recovered.replace(with:store.library); XCTAssertFalse(recovered.needsRecovery)
    }
    func testRingImportPreservesGroupsAndCustomKnobs() throws {
        let chord = Chord(keyCode: 30, modifiers: 0)
        let custom = Slice(kind: .customKnob, title: "Brush", symbol: "paintbrush",
                           decrease: chord, increase: chord, detents: 10)
        let group = Slice.group("Tools", "circle", [Catalog.tool("darkMode"), Catalog.tool("volume")])
        var ring = Catalog.rings()[0]
        ring.center = custom.fresh()
        ring.slots[0] = group
        ring.slots[1] = custom
        let imported = try RingFiles.decode(DialStore.json(ring))
        XCTAssertFalse(imported.enabled)
        XCTAssertEqual(imported.center.kind, .customKnob)
        XCTAssertEqual(imported.slots[0].children.map(\.command), ["darkMode", "volume"])
        XCTAssertEqual(imported.slots[1].increase?.keyCode, 30)
        XCTAssertEqual(imported.slots[1].detents, 10)
        ring.slots.removeLast()
        XCTAssertThrowsError(try RingFiles.decode(DialStore.json(ring)))
    }
    @MainActor func testFanCrossingAndPracticeCommitNeverChangesSystem() async throws {
        let e = ControlEngine(), wheel = WheelSession(Catalog.rings()[0],DialPreferences(),engine:e,practice:true)
        let g = WheelGeometry(side:590), hardware = try? SoundDevice.level(false)
        var fired: [(String,Int?)] = []
        wheel.onPractice = { fired.append(($0.command,$1)) }
        wheel.select(3,immediately:true)
        XCTAssertEqual(wheel.choices,[5,15,25,45].map(WheelChoice.level))
        wheel.hover(g.fan(1,4,3),side:590); wheel.commit()
        XCTAssertEqual(fired.last?.0,"timer"); XCTAssertEqual(fired.last?.1,15); XCTAssertEqual(e.seconds,0)
        wheel.select(5,immediately:true)
        wheel.hover(g.fan(0,4,5),side:590); XCTAssertEqual(wheel.item.command,"captureDisplay")
        wheel.select(6); wheel.commit(release:true); XCTAssertEqual(fired.last?.0,"darkMode")
        wheel.select(0,immediately:true); fired.removeAll()
        wheel.turn(5); XCTAssertEqual(wheel.value,55); XCTAssertTrue(fired.isEmpty)
        wheel.commit(); XCTAssertEqual(fired.count,1); XCTAssertEqual(fired[0].1,55)
        XCTAssertEqual(try? SoundDevice.level(false),hardware)
    }
    @MainActor func testTimerPauseResumeAndCancel() async throws {
        let engine = ControlEngine(); engine.wind(1); XCTAssertEqual(engine.seconds,60)
        engine.pauseTimer(); XCTAssertTrue(engine.paused); engine.pauseTimer(); XCTAssertFalse(engine.paused)
        engine.wind(0); XCTAssertEqual(engine.seconds,0); XCTAssertFalse(engine.paused)
    }
    func testCircleSpinDirectionAndStraightSlide() {
        var tracker = SpinTracker(), sum = 0
        for i in 0...120 { let a = Double(i)*2 * .pi/120; sum += tracker.sample(CGPoint(x:0.53+0.19*cos(a),y:0.5-0.28*sin(a)),degrees:15) }
        XCTAssertGreaterThan(sum,12)
        tracker.reset(); sum = 0
        for i in 0...60 { sum += tracker.sample(CGPoint(x:0.5,y:0.12+Double(i)/100),degrees:15) }; XCTAssertEqual(sum,0)
    }
    func testImagePDFAndCollisionSafeConversions() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:dir) }
        let source = dir.appendingPathComponent("Transparency.png")
        let cg = CGContext(data:nil,width:37,height:23,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        cg.setFillColor(CGColor(red:0.15,green:0.8,blue:0.9,alpha:1)); cg.fill(CGRect(x:5,y:5,width:10,height:7))
        let dst = CGImageDestinationCreateWithURL(source as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(dst,cg.makeImage()!,nil); XCTAssertTrue(CGImageDestinationFinalize(dst))
        let original = try Data(contentsOf:source)
        let jpg = try await Conversion.run(source,format:"JPG"), next = try await Conversion.run(source,format:"JPG")
        XCTAssertEqual(jpg.lastPathComponent,"Transparency 2.jpg"); XCTAssertEqual(next.lastPathComponent,"Transparency 3.jpg")
        let raster = try Conversion.bitmap(jpg)
        XCTAssertEqual(raster.width,37)
        let pngRep = NSBitmapImageRep(cgImage:raster)
        XCTAssertGreaterThan(pngRep.colorAt(x:0,y:0)?.usingColorSpace(.deviceRGB)?.redComponent ?? 0,0.9)
        let pdf = try await Conversion.run(source,format:"PDF")
        let back = try await Conversion.run(pdf,format:"PNG")
        XCTAssertEqual(try Conversion.bitmap(back).width,74)
        XCTAssertEqual(try Data(contentsOf:source),original)
    }
    func testMovieAndAudioConversions() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let movie = dir.appendingPathComponent("Sample.mov")
        let audio = dir.appendingPathComponent("Tone.wav")
        try await writeMovieFixture(to: movie)
        try writeAudioFixture(to: audio)
        for (format, input) in [("MP4", movie), ("GIF", movie), ("M4A", audio), ("WAV", audio)] {
            let output = try await Conversion.run(input, format: format)
            XCTAssertGreaterThan(try Data(contentsOf: output).count, 64, "Empty \(format)")
            if format == "GIF" {
                let source = try XCTUnwrap(CGImageSourceCreateWithURL(output as CFURL, nil))
                XCTAssertGreaterThan(CGImageSourceGetCount(source), 1)
            } else {
                let duration = try await AVURLAsset(url: output).load(.duration)
                XCTAssertGreaterThan(duration.seconds, 0.1)
            }
        }
    }

    private func writeMovieFixture(to url: URL) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 96, AVVideoHeightKey: 64
        ])
        let frames = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
            kCVPixelBufferWidthKey as String: 96, kCVPixelBufferHeightKey as String: 64
        ])
        writer.add(input)
        guard writer.startWriting() else { throw try XCTUnwrap(writer.error) }
        writer.startSession(atSourceTime: .zero)
        let pool = try XCTUnwrap(frames.pixelBufferPool)
        for index in 0..<6 {
            let deadline = Date().addingTimeInterval(2)
            while !input.isReadyForMoreMediaData && writer.status == .writing && Date() < deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            guard input.isReadyForMoreMediaData else { throw DialError("Video fixture writer stopped accepting frames.") }
            var pixelBuffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer)
            let frame = try XCTUnwrap(pixelBuffer)
            CVPixelBufferLockBaseAddress(frame, [])
            if let address = CVPixelBufferGetBaseAddress(frame) {
                memset(address, Int32(40 * index), CVPixelBufferGetBytesPerRow(frame) * CVPixelBufferGetHeight(frame))
            }
            CVPixelBufferUnlockBaseAddress(frame, [])
            guard frames.append(frame, withPresentationTime: CMTime(value: Int64(index), timescale: 12))
            else { throw DialError("Could not add a video fixture frame.") }
        }
        writer.endSession(atSourceTime: CMTime(value: 6, timescale: 12))
        input.markAsFinished()
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed)
    }

    private func writeAudioFixture(to url: URL) throws {
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 22_050))
        buffer.frameLength = buffer.frameCapacity
        let samples = try XCTUnwrap(buffer.floatChannelData?[0])
        for index in 0..<Int(buffer.frameLength) {
            samples[index] = Float(sin(2 * Double.pi * 440 * Double(index) / format.sampleRate) * 0.2)
        }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
    }
}
