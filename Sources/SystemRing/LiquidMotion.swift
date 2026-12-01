import AppKit
import QuartzCore
import SwiftUI

@MainActor
final class LiquidMotion: NSObject,ObservableObject {
    var body = LiquidBody()
    private var displayLink: CADisplayLink?
    private var clock = 0.0
    private var aimChanged = false
    private var closeDeadline: Task<Void, Never>?
    weak var surface: NSView?
    var manual = false
    private(set) var fanSlot: Int?
    private(set) var fanChoices: [WheelChoice] = []
    var hidden: (() -> Void)?
    var running: Bool { displayLink != nil }
    func appear(quiet: Bool, rigid: Bool, theme: RingTheme = .liquid,
                opening: RingTransition = .bloom, closing: RingTransition = .bloom) {
        closeDeadline?.cancel()
        hidden = nil
        body = LiquidBody(); body.quiet = quiet; body.rigid = rigid
        body.theme = theme
        body.opening = opening; body.closing = closing
        body.presence.x = quiet ? 1 : 0; body.presence.v = quiet ? 0 : 2.6
        aimChanged = true; fanSlot = nil; fanChoices = []; wake()
    }
    func setQuiet(_ value: Bool) {
        body.quiet = value
        if value { body.clearEffect() }
        aimChanged = true
        wake()
    }
    func setTheme(_ theme: RingTheme, quiet: Bool) {
        body.theme = theme
        body.rigid = theme == .classic
        body.clearEffect()
        setQuiet(quiet)
    }
    func aim(_ point: CGPoint) {
        guard abs(body.pointer.x-point.x)+abs(body.pointer.y-point.y) > 0.001 else { return }
        body.pointer = point
        aimChanged = true
        wake()
    }
    func focus(_ i: Int?) {
        guard body.focusIndex != i else { return }
        body.focusIndex = i
        wake()
    }
    func child(_ i: Int?) {
        guard body.childIndex != i else { return }
        body.childIndex = i
        wake()
    }
    func fan(_ i: Int?,_ choices: [WheelChoice]) {
        guard i != fanSlot || body.fanCount != choices.count || (!choices.isEmpty && choices != fanChoices) else { return }
        if let i,!choices.isEmpty {
            if body.fanCount == 0 || i != fanSlot { body.startFanEffect(at: i) }
            if i != fanSlot { body.petals = Array(repeating:DialSpring(),count:8) }
            fanSlot = i; fanChoices = choices; body.age = 0
        }
        body.childIndex = nil
        body.fanCount = choices.count
        aimChanged = true
        wake()
    }
    func touch(_ down: Bool) { body.down = down; if !down { body.impact(1.15) }; wake() }
    func tick() { body.impact(1.9); wake() }
    func dismiss(_ completion:@escaping ()->Void) {
        closeDeadline?.cancel()
        body.clearEffect()
        guard !body.quiet else { completion(); return }
        hidden = completion; body.show = false; body.down = false; fan(nil,[]); wake()
        guard !manual, hidden != nil else { return }
        closeDeadline = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(390))
            if !Task.isCancelled { self?.completeClose() }
        }
    }
    func stop() {
        closeDeadline?.cancel()
        displayLink?.invalidate()
        displayLink = nil
        hidden = nil
    }
    private func completeClose() {
        guard let completion = hidden else { return }
        closeDeadline?.cancel()
        objectWillChange.send()
        body.presence = DialSpring(x: 0)
        hidden = nil
        completion()
    }
    private func wake() {
        guard !manual,displayLink == nil else { return }
        let screen = surface?.window?.screen ?? NSScreen.main
        guard let link = surface?.window?.displayLink(target: self, selector: #selector(frame(_:)))
                ?? screen?.displayLink(target: self, selector: #selector(frame(_:))) else {
            _ = advance(1.0 / 60)
            return
        }
        let maximum = Float(max(1, screen?.maximumFramesPerSecond ?? 60))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, maximum), maximum: maximum, preferred: maximum)
        clock = 0; displayLink = link
        link.add(to:.main,forMode:.common)
    }
    @objc private func frame(_ link:CADisplayLink) {
        let now = link.targetTimestamp
        let dt = clock > 0 ? now - clock : now - link.timestamp
        clock = now
        if !advance(dt) { link.invalidate(); if displayLink === link { displayLink = nil } }
    }
    @discardableResult func advance(_ interval:Double) -> Bool {
        objectWillChange.send()
        if aimChanged {
            aimChanged = false
            body.aim(body.pointer, fan: body.fanCount > 0)
        }
        let moving = body.advance(interval)
        if body.fanCount == 0 && body.petals.allSatisfy({ $0.x < 0.008 }) { fanSlot = nil; fanChoices = [] }
        if !body.show && (body.presence.x < 0.035 || !moving), hidden != nil {
            completeClose()
            return false
        }
        return moving
    }
}
