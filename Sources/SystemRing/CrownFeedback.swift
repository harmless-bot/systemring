import AppKit

@MainActor
final class CrownFeedback {
    private var voices: [NSSound] = []
    private var prepared: String?

    func prepare(_ name: String) {
        guard prepared != name else { return }
        prepared = name
        voices = []
        guard name != "Silent" else { return }
        let data = waveform(name)
        voices = (0..<3).compactMap { _ in NSSound(data: data) }
        voices.forEach { $0.volume = 0.27 }
    }

    func tick(_ prefs: DialPreferences) {
        if prefs.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.alignment,performanceTime:.now) }
        guard prefs.sound != "Silent" else { return }
        prepare(prefs.sound)
        voices.first { !$0.isPlaying }?.play()
    }
    private func waveform(_ name: String) -> Data {
        let frequencies: [String:Double] = ["Wooden ratchet":730,"Watch crown":1900,"Studio encoder":360,"Camera aperture":1200,"Soft bubble":590]
        let hz = frequencies[name] ?? 900
        let rate = 44100, count = 1750
        var wave = Data()
        func ascii(_ s: String) { wave.append(contentsOf:s.utf8) }
        func little<T:FixedWidthInteger>(_ x: T) { var v = x.littleEndian; withUnsafeBytes(of:&v) { wave.append(contentsOf:$0) } }
        ascii("RIFF"); little(UInt32(36+count*2)); ascii("WAVEfmt "); little(UInt32(16)); little(UInt16(1)); little(UInt16(1))
        little(UInt32(rate)); little(UInt32(rate*2)); little(UInt16(2)); little(UInt16(16)); ascii("data"); little(UInt32(count*2))
        for i in 0..<count {
            let t = Double(i)/Double(rate)
            let phase: Double = 2.0 * Double.pi * hz * t
            let tone = sin(phase * (1.0-t*4.0)) + 0.22 * sin(phase * 2.71)
            little(Int16(tone*exp(-t*(name=="Soft bubble" ? 115 : 205))*19000))
        }
        return wave
    }
}
