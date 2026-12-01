import Foundation

struct SpinTracker {
    private var last: CGPoint?
    private var origin: CGPoint?
    private var heading: Double?
    private var pending = 0.0
    private var winding = 0.0
    private var totalCurvature = 0.0
    private var distance = 0.0
    private var recognized = false

    mutating func reset() { self = SpinTracker() }

    mutating func sample(_ point: CGPoint, degrees: Double, requireLoop: Bool = false) -> Int {
        guard let last else { origin = point; self.last = point; return 0 }
        let dx = (point.x - last.x) * 1.55, dy = point.y - last.y
        let travel = hypot(dx, dy)
        guard travel >= 0.012 else { return 0 }
        self.last = point
        let angle = atan2(dy, dx)
        let previousHeading = heading
        heading = angle
        guard let heading = previousHeading else { return 0 }
        let change = atan2(sin(heading - angle), cos(heading - angle))
        if abs(change) > 1.45 || travel > 0.20 {
            reset()
            origin = point; self.last = point
            return 0
        }
        if !recognized {
            winding += change
            totalCurvature += abs(change)
            distance += travel
            guard distance >= 0.10, abs(winding) >= .pi * 0.60, abs(winding) >= totalCurvature * 0.82 else { return 0 }
            // With only a keyboard modifier down, a curved aiming stroke is common. Wait
            // for the finger to return toward its starting point before emitting any detent.
            if requireLoop, let origin {
                let chord = hypot((point.x - origin.x) * 1.55, point.y - origin.y)
                guard abs(winding) >= .pi * 1.5, chord <= distance * 0.25 else { return 0 }
            }
            recognized = true
            return winding > 0 ? 1 : -1
        }
        pending += change
        let tick = max(8, degrees) * .pi / 180
        let steps = Int(pending / tick)
        pending -= Double(steps) * tick
        return steps
    }

}
