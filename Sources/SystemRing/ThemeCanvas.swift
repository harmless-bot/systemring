import SwiftUI

struct ThemeCanvas: View {
    let theme: RingTheme
    let layout: GlassLayout
    let mask: Path
    let fanSlot: Int?
    let fanCount: Int
    var thumbnail = false

    var body: some View {
        Canvas { context, _ in
            ThemePaint(theme: theme, layout: layout, thumbnail: thumbnail)
                .draw(in: &context, mask: mask, fanSlot: fanSlot, fanCount: fanCount)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct ThemePaint {
    let theme: RingTheme
    let layout: GlassLayout
    let thumbnail: Bool

    var colors: ThemeColors { theme.design.colors }
    var radius: CGFloat { layout.r }
    var time: Double { layout.body.effectTime * theme.design.motion.tempo }
    var bearing: Double { layout.body.pull > 0.08 ? atan2(layout.body.aimX.x, -layout.body.aimY.x) : -0.68 }
    var pull: Double { min(1, layout.body.pull) }
    var energy: Double { layout.body.effect?.strength(remaining: theme.design.motion.duration) ?? 0 }

    func draw(in context: inout GraphicsContext, mask: Path, fanSlot: Int?, fanCount: Int) {
        var glass = context
        glass.clip(to: mask)
        glass.fill(mask, with: .linearGradient(
            Gradient(colors: [colors.highlight.opacity(thumbnail ? 0.30 : 0.16),
                              colors.pigment.opacity(0.36), colors.shadow.opacity(0.67)]),
            startPoint: point(-0.72, -0.86), endPoint: point(0.78, 1.15)))

        switch theme {
        case .liquid: glow(in: &glass, at: point(-0.55, -0.64), size: 1.1, color: .white.opacity(0.24))
        case .classic:
            for index in 0..<8 {
                arc(in: &glass, center: layout.center, scale: 0.88, angle: Double(index) * .pi / 4,
                    sweep: 0.70, width: 0.009, color: .white.opacity(0.25))
            }
        case .aurora: aurora(in: &glass)
        case .ember: ember(in: &glass)
        case .ocean: ocean(in: &glass)
        case .storm: storm(in: &glass)
        case .cosmos: cosmos(in: &glass)
        case .eclipse: eclipse(in: &glass)
        case .prism: prism(in: &glass)
        case .holographic: holographic(in: &glass)
        case .neon: neon(in: &glass)
        case .mercury: mercury(in: &glass)
        case .marble: marble(in: &glass)
        case .jade: jade(in: &glass)
        case .roseQuartz: quartz(in: &glass)
        case .obsidian: obsidian(in: &glass)
        case .dune: dune(in: &glass)
        case .copper: copper(in: &glass)
        case .carbon: carbon(in: &glass)
        case .ink: ink(in: &glass)
        case .blueprint: blueprint(in: &glass)
        case .forest: forest(in: &glass)
        }
        if !thumbnail {
            edgeLight(in: &context, fanSlot: fanSlot, fanCount: fanCount)
            drawBurst(in: &context)
        }
    }

    func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: layout.center.x + radius * (x + layout.body.aimX.x * 0.045 * y),
                y: layout.center.y + radius * (y - layout.body.aimY.x * 0.027 * x))
    }

    func curve(_ count: Int = 32, closes: Bool = false, _ sample: (Double) -> CGPoint) -> Path {
        var path = Path()
        path.move(to: sample(0))
        for i in 1...count { path.addLine(to: sample(Double(i) / Double(count))) }
        if closes { path.closeSubpath() }
        return path
    }

    func line(_ points: [CGPoint], closes: Bool = false) -> Path {
        guard let head = points.first else { return Path() }
        var path = Path()
        path.move(to: head)
        path.addLines(Array(points.dropFirst()))
        if closes { path.closeSubpath() }
        return path
    }

    func stroke(_ path: Path, in context: inout GraphicsContext, width: Double, color: Color) {
        context.stroke(path, with: .color(color),
                       style: StrokeStyle(lineWidth: max(thumbnail ? 0.25 : 0.42, radius * width), lineCap: .round, lineJoin: .round))
    }

    func dot(in context: inout GraphicsContext, at center: CGPoint, size: Double, color: Color) {
        context.fill(Path(ellipseIn: layout.disc(center, max(0.32, radius * size))), with: .color(color))
    }

    func glow(in context: inout GraphicsContext, at center: CGPoint, size: Double, color: Color) {
        let extent = radius * size
        context.fill(Path(ellipseIn: layout.disc(center, extent)),
                     with: .radialGradient(Gradient(colors: [color, color.opacity(0.42), .clear]),
                                           center: center, startRadius: 0, endRadius: extent))
    }

    func arc(in context: inout GraphicsContext, center: CGPoint, scale: Double, angle: Double, sweep: Double,
             width: Double, color: Color) {
        var path = Path()
        path.addArc(center: center, radius: radius * scale, startAngle: .radians(angle - sweep / 2 - .pi / 2),
                    endAngle: .radians(angle + sweep / 2 - .pi / 2), clockwise: false)
        stroke(path, in: &context, width: width, color: color)
    }

    func seed(_ i: Int, _ salt: Int) -> Double {
        let square = i * i * (salt + 7)
        let offset = i * 41 + salt * 19
        return Double((square + offset) % 997) / 997
    }

    private func edgeLight(in context: inout GraphicsContext, fanSlot: Int?, fanCount: Int) {
        let focus = Double(layout.body.focus.map(\.x).max() ?? 0)
        let sweep = 0.64 + pull * 0.70
        if !layout.plates {
            let edge = curve(34) { layout.rim(bearing + ($0 - 0.5) * sweep) }
            stroke(edge, in: &context, width: 0.061, color: colors.signal.opacity(focus * (0.11 + energy * 0.22)))
            let left = layout.rim(bearing - sweep / 2)
            let right = layout.rim(bearing + sweep / 2)
            context.stroke(edge, with: .linearGradient(
                Gradient(stops: [.init(color: .clear, location: 0), .init(color: colors.highlight.opacity(focus * 0.87), location: 0.42),
                                 .init(color: colors.signal.opacity(focus * 0.92), location: 0.63), .init(color: .clear, location: 1)]),
                startPoint: left, endPoint: right),
                style: StrokeStyle(lineWidth: max(0.6, radius * 0.014), lineCap: .round))
        }
        if let fanSlot {
            for index in 0..<fanCount {
                let progress = min(1, max(0, layout.body.petals[index].x))
                guard progress > 0.10 else { continue }
                let (center, width) = layout.petal(index, count: fanCount, slot: fanSlot)
                let lit = max(0, min(1, layout.body.petalFocus[index].x))
                arc(in: &context, center: center, scale: width / radius * 0.97,
                    angle: -0.64 + energy * 0.45, sweep: 1.54, width: 0.010,
                    color: colors.highlight.opacity(progress * (0.64 + lit * 0.29)))
            }
        }
    }

    private func drawBurst(in context: inout GraphicsContext) {
        guard let effect = layout.body.effect, energy > 0 else { return }
        let elapsed = effect.elapsed
        let origin = layout.rim(effect.bearing)
        for i in 0..<(effect.fan ? 13 : 8) {
            let vector = effect.bearing + (seed(i, 41) - 0.5) * (effect.fan ? 1.8 : 1.05)
            let travel = radius * elapsed * (0.45 + seed(i, 13) * 0.76)
            let drift = theme.design.collection == .weather && theme != .ember ? 0.42 : -0.26
            let p = CGPoint(x: origin.x + sin(vector) * travel,
                            y: origin.y - cos(vector) * travel + radius * elapsed * elapsed * drift)
            let size = 0.009 + 0.019 * seed(i, 29)
            let color = (i % 3 == 0 ? colors.highlight : colors.signal).opacity(min(1, energy * (i.isMultiple(of: 2) ? 0.9 : 0.52)))
            switch theme {
            case .ocean, .mercury, .jade, .ink:
                arc(in: &context, center: p, scale: size * 1.4, angle: bearing, sweep: 5.0, width: 0.006, color: color)
            case .prism, .roseQuartz, .obsidian:
                let w = radius * size
                let chip = line([CGPoint(x: p.x - w, y: p.y), CGPoint(x: p.x + w * 0.4, y: p.y - w),
                                 CGPoint(x: p.x + w, y: p.y + w * 0.8)], closes: true)
                context.fill(chip, with: .color(color))
            case .neon, .blueprint, .holographic, .eclipse, .carbon, .copper, .storm:
                let length = radius * size * 2.5
                stroke(line([p, CGPoint(x: p.x + sin(vector) * length, y: p.y - cos(vector) * length)]),
                       in: &context, width: 0.008, color: color)
            default:
                dot(in: &context, at: p, size: size * 0.73, color: color)
            }
        }
    }
}
