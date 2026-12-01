struct PracticeSimulation {
    private var levels = [
        "volume": 50, "brightness": 100, "dimmer": 0, "timer": 25,
        "micGain": 50, "speed": 100, "windowScale": 100
    ]
    private var unmuted: [String: Int] = [:]
    var dark = true

    var shade: Double {
        let brightness = levels["brightness"] ?? 100
        let dimmer = Double(levels["dimmer"] ?? 0) / 100
        let exposure = Double(max(0, brightness)) / 100
        let subZero = Double(max(0, -brightness)) / 80
        return 1 - (0.22 + exposure * 0.78 - subZero * 0.18) * (1 - dimmer * 0.92)
    }

    subscript(_ slice: Slice) -> Int {
        get { levels[key(for: slice)] ?? 0 }
        set { levels[key(for: slice)] = newValue }
    }

    mutating func mute(_ slice: Slice) -> Int {
        let current = self[slice]
        let identifier = key(for: slice)
        if current > 0 { unmuted[identifier] = current }
        let newValue = current > 0 ? 0 : unmuted[identifier] ?? 50
        self[slice] = newValue
        return newValue
    }

    private func key(for slice: Slice) -> String { slice.command.isEmpty ? slice.id.uuidString : slice.command }
}
