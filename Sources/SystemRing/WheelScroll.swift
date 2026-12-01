import AppKit

struct DetentAccumulator {
    private var remainder: CGFloat = 0

    mutating func consume(_ delta: CGFloat, precise: Bool, fine: Bool) -> Int {
        guard delta.isFinite else { return 0 }
        let moderated = min(150, max(-150, delta))
        remainder += moderated / (precise ? 9 : 1) * (fine ? 0.25 : 1)
        let full = Int(remainder.rounded(.towardZero))
        remainder -= CGFloat(full)
        return min(16, max(-16, full))
    }
}

struct KnobSwipe {
    let target: UUID
    private var horizontal: Bool?
    private var movement = CGPoint.zero

    init(target: UUID) { self.target = target }

    mutating func sample(x: CGFloat, y: CGFloat) -> CGFloat {
        if let horizontal { return horizontal ? x : y }
        movement.x += x
        movement.y += y
        guard max(abs(movement.x), abs(movement.y)) >= 3 else { return 0 }
        let horizontal = abs(movement.x) > abs(movement.y)
        self.horizontal = horizontal
        return horizontal ? movement.x : movement.y
    }
}
