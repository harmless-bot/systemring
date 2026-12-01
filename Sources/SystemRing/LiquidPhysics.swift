import Foundation

struct DialSpring {
    var x = 0.0, v = 0.0
    mutating func advance(to target: Double, stiffness: Double, damping: Double, dt: Double) -> Double {
        v += ((target - x)*stiffness - v*damping)*dt
        x += v*dt
        if abs(target-x) < 0.00015 && abs(v) < 0.003 { x = target; v = 0 }
        return abs(x-target) + abs(v)*0.04
    }
}

struct LiquidBody {
    static let count = 72
    static let angles = (0..<count).map { Double($0)*2*Double.pi/Double(count) }
    var rim = Array(repeating:0.0,count:count)
    private var velocity = Array(repeating:0.0,count:count)
    private var targets = Array(repeating:0.0,count:count)
    var aimX = DialSpring(), aimY = DialSpring(), presence = DialSpring(x:1), press = DialSpring(), pulse = DialSpring()
    var focus = Array(repeating:DialSpring(),count:8), petals = Array(repeating:DialSpring(),count:8)
    var petalFocus = Array(repeating: DialSpring(), count: 8)
    var pointer = CGPoint.zero
    var focusIndex: Int? {
        didSet {
            guard let index = focusIndex else { return }
            let angle = Double(index) * .pi / 4
            let delta = atan2(sin(angle - focusBearing.x), cos(angle - focusBearing.x))
            bearingTarget = focusBearing.x + delta
            if oldValue == nil && (focus.map(\.x).max() ?? 0) < 0.01 {
                focusBearing = DialSpring(x: bearingTarget)
            }
        }
    }
    var childIndex: Int?
    var focusBearing = DialSpring()
    private var bearingTarget = 0.0
    var show = true, down = false, quiet = false, rigid = false
    var theme: RingTheme = .liquid
    private(set) var effectTime = 0.0
    private(set) var effect: ThemeBurst?
    var opening = RingTransition.bloom, closing = RingTransition.bloom
    var transition: RingTransition { show ? opening : closing }
    var fanCount = 0, age = 0.0
    private var targetX = 0.0, targetY = 0.0
    private static let normals = angles.map { CGPoint(x: sin($0), y: -cos($0)) }
    var pull: Double { hypot(aimX.x, aimY.x) }

    mutating func aim(_ point: CGPoint, fan: Bool) {
        pointer = point
        let length = hypot(point.x, point.y)
        let direction = length > 0.0001 ? CGPoint(x: point.x / length, y: point.y / length) : .zero
        let reach = min(1.44, length)
        targetX = direction.x * reach
        targetY = direction.y * reach

        // The glass first leans as a disc. Only the part beyond the icon pulls a local tip.
        let contact = Self.ease((reach - 0.31) / 0.40)
        let extensionAmount = Self.ease((reach - 0.60) / 0.84)
        let stretch = theme.design.motion.stretch
        let strength = (rigid || quiet) ? 0 : contact * (0.046 + 0.237 * extensionAmount) * (fan ? 0.22 : 1) * stretch
        for i in targets.indices {
            let normal = Self.normals[i]
            let separation = max(0, 1 - direction.x * normal.x - direction.y * normal.y)
            let tip = exp(-separation / 0.040)
            let shoulders = exp(-separation / 0.185)
            targets[i] = strength * (1.19 * tip - 0.19 * shoulders)
        }
    }

    private static func ease(_ input: Double) -> Double {
        let t = min(1, max(0, input))
        return t * t * (3 - 2 * t)
    }
    mutating func impact(_ amount: Double) {
        guard !quiet else { return }
        let adjusted = amount * theme.design.motion.recoil
        pulse.v = max(-10,min(10,pulse.v+adjusted))
        let angle = atan2(pointer.x,-pointer.y)
        for i in 0..<Self.count {
            let d = atan2(sin(Self.angles[i]-angle),cos(Self.angles[i]-angle))
            let ripple = exp(-d*d/0.085) - 0.38 * exp(-pow(abs(d) - 0.34, 2) / 0.023)
            velocity[i] += rigid ? 0 : adjusted * 0.63 * ripple
        }
        startEffect(at: angle)
    }
    mutating func startFanEffect(at slot: Int) {
        startEffect(at: Double(slot) * .pi / 4, fan: true)
    }
    mutating func clearEffect() { effect = nil }
    private mutating func startEffect(at angle: Double, fan: Bool = false) {
        guard !quiet, show, theme.hasCustomSurface else { return }
        if fan || effect == nil || (effect?.elapsed ?? 0) >= 0.105 {
            effect = ThemeBurst(bearing: angle, fan: fan)
        }
    }
    mutating func advance(_ elapsed: Double) -> Bool {
        if quiet {
            clearEffect()
            aimX = DialSpring(x: targetX)
            aimY = DialSpring(x: targetY)
            focusBearing = DialSpring(x: bearingTarget)
            presence = DialSpring(x: show ? 1 : 0)
            pulse = DialSpring()
            press = DialSpring()
            for i in rim.indices { rim[i] = 0; velocity[i] = 0 }
            for i in focus.indices {
                focus[i] = DialSpring(x: focusIndex == i ? 1 : 0)
                petals[i] = DialSpring(x: i < fanCount ? 1 : 0)
                petalFocus[i] = DialSpring(x: childIndex == i ? 1 : 0)
            }
            return false
        }
        let interval = min(1.0 / 15, max(0, elapsed))
        let steps = max(1, Int(ceil(interval * 240)))
        let dt = interval / Double(steps)
        let damping = 31 * theme.design.motion.damping
        let petalDamping = 29 * theme.design.motion.damping
        var energy = 0.0
        for _ in 0..<steps {
            age += dt
            energy = aimX.advance(to: targetX, stiffness: 880, damping: 46, dt: dt)
            energy += aimY.advance(to: targetY, stiffness: 880, damping: 46, dt: dt)
            energy += focusBearing.advance(to: bearingTarget, stiffness: 790, damping: 42, dt: dt)
            energy += pulse.advance(to: 0, stiffness: 560, damping: 29, dt: dt)
            energy += press.advance(to: down ? 1 : 0, stiffness: 720, damping: 39, dt: dt)
            let snap = transition == .snap
            energy += presence.advance(to: show ? 1 : 0, stiffness: snap ? 1050 : show ? 340 : 560,
                                       damping: snap ? 55 : show ? 26 : 35, dt: dt)

            // The elastic rim has its own velocity at each angle. A reversal leaves a short
            // wake at the previous contact, even when both positions lie in the same slice.
            for i in rim.indices {
                let left = rim[(i + Self.count - 1) % Self.count], right = rim[(i + 1) % Self.count]
                let force = 700 * (targets[i] - rim[i]) + 595 * (left + right - 2 * rim[i])
                velocity[i] += (force - damping * velocity[i]) * dt
                energy = max(energy, abs(force / 700) + abs(velocity[i]) * 0.04)
            }
            for i in rim.indices { rim[i] += velocity[i] * dt }
            for i in focus.indices {
                let open = i < fanCount && age >= Double(i) * 0.009
                energy += focus[i].advance(to: focusIndex == i ? 1 : 0, stiffness: 650, damping: 39, dt: dt)
                energy += petals[i].advance(to: open ? 1 : 0, stiffness: open ? 670 : 820, damping: open ? petalDamping : 39, dt: dt)
                energy += petalFocus[i].advance(to: childIndex == i ? 1 : 0, stiffness: 740, damping: 40, dt: dt)
            }
        }
        let moving = energy > 0.0009 || (fanCount > 1 && age < Double(fanCount) * 0.009)
        if theme.hasCustomSurface && show {
            if moving || effect != nil { effectTime += interval }
            if let elapsed = effect?.elapsed {
                if elapsed + interval >= theme.design.motion.duration { clearEffect() } else { effect?.elapsed += interval }
            }
        } else { clearEffect() }
        return moving || effect != nil
    }
    func displacement(_ angle: Double) -> Double {
        var phase = (angle/(2 * .pi)).truncatingRemainder(dividingBy:1)
        if phase < 0 { phase += 1 }
        let f = phase*Double(Self.count), i = Int(f)%Self.count, t = f-floor(f)
        return rim[i]*(1-t)+rim[(i+1)%Self.count]*t
    }
}

struct ThemeBurst {
    let bearing: Double
    let fan: Bool
    var elapsed = 0.0

    func strength(remaining duration: Double) -> Double {
        pow(max(0, 1 - elapsed / duration), 1.45)
    }
}
