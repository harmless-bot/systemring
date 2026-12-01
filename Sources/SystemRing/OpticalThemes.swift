import SwiftUI

extension ThemePaint {
    func eclipse(in context: inout GraphicsContext) {
        let center = point(-sin(bearing) * 0.10, cos(bearing) * 0.10)
        glow(in: &context, at: center, size: 1.15, color: colors.shadow.opacity(0.92))
        let direction = bearing + time * 0.27
        for i in 0..<3 {
            let spread = 1.72 + Double(i) * 0.37
            arc(in: &context, center: center, scale: 0.88 + Double(i) * 0.036, angle: direction,
                sweep: spread, width: [0.087, 0.034, 0.012][i], color: colors.highlight.opacity([0.22, 0.58, 0.91][i]))
        }
        arc(in: &context, center: center, scale: 0.68, angle: direction + .pi, sweep: 2.4,
            width: 0.009, color: colors.signal.opacity(0.31))
        for i in -5...5 {
            let angle = direction + Double(i) * 0.19
            let p = layout.point(angle, 0.90)
            let q = layout.point(angle, 1.16 + energy * (0.08 + seed(i + 5, 27) * 0.13))
            stroke(line([p, q]), in: &context, width: 0.007, color: colors.signal.opacity(0.31 + energy * 0.54))
        }
    }

    func prism(in context: inout GraphicsContext) {
        let spectrum = [Color(red: 1, green: 0.55, blue: 0.62), .orange, .yellow, .mint, .cyan,
                        Color(red: 0.52, green: 0.58, blue: 1), .purple, .pink]
        for i in 0..<8 {
            let angle = Double(i) * .pi / 4 + 0.17
            let phase = angle - bearing + time * 0.64
            let pointA = layout.point(angle - 0.38, 0.967)
            let pointB = layout.point(angle + 0.38, 0.967)
            let inner = layout.point(angle + 0.12, 0.46)
            let facet = line([pointA, pointB, inner], closes: true)
            let tint = spectrum[i]
            context.fill(facet, with: .linearGradient(
                Gradient(colors: [tint.opacity(0.34 + 0.12 * cos(phase)), .clear]),
                startPoint: pointA, endPoint: inner))
            stroke(line([pointA, inner, pointB]), in: &context, width: 0.008, color: colors.highlight.opacity(0.45))
            arc(in: &context, center: layout.center, scale: 0.957, angle: angle, sweep: 0.74, width: 0.023, color: tint.opacity(0.79))
        }
        let split = bearing + 0.72
        for i in 0..<7 {
            let offset = Double(i) * 0.034 - 0.102
            let ray = line([layout.point(split + offset, 1.01), layout.point(split - offset * 0.5, 0.46)])
            stroke(ray, in: &context, width: 0.005, color: spectrum[i].opacity(0.37 + 0.33 * energy))
        }
    }

    func holographic(in context: inout GraphicsContext) {
        glow(in: &context, at: point(-0.29, -0.33), size: 1.30, color: colors.highlight.opacity(0.39))
        for i in 0..<13 {
            let altitude = (Double(i) - 6) * 0.21
            let band = curve(30) { t in
                let x = t * 2.9 - 1.45
                let y = altitude + x * 0.36 + sin(x * 5.3 + altitude * 3.7 + time * 1.5 + bearing * 0.7) * 0.13
                return point(x, y)
            }
            let color = i.isMultiple(of: 2) ? colors.signal : colors.highlight
            stroke(band, in: &context, width: 0.039, color: color.opacity(0.18))
            stroke(band, in: &context, width: 0.008, color: color.opacity(0.63))
        }
        for y in -5...5 {
            for x in -5...5 where (x + y).isMultiple(of: 2) {
                let position = point(Double(x) * 0.19 + Double(y) * 0.018, Double(y) * 0.19)
                dot(in: &context, at: position, size: 0.005, color: .white.opacity(0.28))
            }
        }
        if energy > 0.003 {
            let lineY = -1.05 + min(2.14, (layout.body.effect?.elapsed ?? 0) * 3.3)
            let scan = line([point(-1.27, lineY - 0.19), point(1.27, lineY + 0.19)])
            stroke(scan, in: &context, width: 0.034, color: colors.signal.opacity(energy * 0.62))
        }
    }

    func neon(in context: inout GraphicsContext) {
        let center = layout.center
        for i in 0..<4 {
            let angle = Double(i) * .pi / 2 - 0.21
            let color = i.isMultiple(of: 2) ? colors.signal : colors.highlight
            arc(in: &context, center: center, scale: 0.94, angle: angle, sweep: 1.35,
                width: 0.095, color: color.opacity(0.18))
            arc(in: &context, center: center, scale: 0.94, angle: angle, sweep: 1.35,
                width: 0.021, color: color.opacity(0.87))
            arc(in: &context, center: center, scale: 0.87, angle: angle + 0.16, sweep: 1.05,
                width: 0.009, color: color.opacity(0.49 + energy * 0.25))
        }
        let lead = bearing + (layout.body.effect?.elapsed ?? 0) * 8.0
        for i in 0..<32 {
            let angle = Double(i) * .pi / 16
            let relative = atan2(sin(lead - angle), cos(lead - angle))
            let chase = max(0, 1 - abs(relative) * 1.2)
            dot(in: &context, at: layout.point(angle, 0.52), size: 0.009 + chase * energy * 0.011,
                color: colors.signal.opacity(0.30 + chase * max(0.2, energy) * 0.65))
        }
    }

    func mercury(in context: inout GraphicsContext) {
        let tilt = pull * sin(bearing) * 0.33 + sin(time * 1.9) * 0.093
        let surface = Path(ellipseIn: layout.disc(layout.center, radius * 1.62))
        let dark = colors.shadow
        let bright = colors.highlight
        let bands = Gradient(stops: [
            .init(color: dark.opacity(0.91), location: 0),
            .init(color: bright.opacity(0.28), location: 0.26),
            .init(color: bright.opacity(0.89), location: 0.42),
            .init(color: dark.opacity(0.91), location: 0.51),
            .init(color: bright.opacity(0.68), location: 0.61),
            .init(color: colors.pigment.opacity(0.37), location: 0.78),
            .init(color: dark.opacity(0.87), location: 1)
        ])
        context.fill(surface, with: .linearGradient(bands,
                    startPoint: point(-0.61 + tilt, -1.17), endPoint: point(0.69 + tilt, 1.17)))
        for i in 0..<3 {
            let highlight = curve(36) { t in
                let x = t * 2.64 - 1.32
                return point(x, -0.31 + Double(i) * 0.42 + x * 0.29 + sin(x * 3 + time * 2) * 0.095 + tilt)
            }
            stroke(highlight, in: &context, width: 0.010, color: bright.opacity(0.69 - Double(i) * 0.16))
        }
        for i in 0..<9 {
            let angle = Double(i) * .pi * 2 / 9 + time * 0.17
            let p = layout.point(angle, 0.93)
            glow(in: &context, at: p, size: 0.053, color: bright.opacity(0.48 + 0.25 * cos(angle - bearing)))
        }
    }
}
