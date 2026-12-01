import SwiftUI

extension ThemePaint {
    func marble(in context: inout GraphicsContext) {
        glow(in: &context, at: point(-0.4, -0.62), size: 1.54, color: colors.highlight.opacity(0.49))
        for i in 0..<7 {
            let separation = (Double(i) - 3) * 0.36
            let path = curve(42) { t in
                let x = t * 2.92 - 1.46
                let bend = sin(x * (3.4 + 0.17 * Double(i)) + Double(i) * 1.1) * 0.16
                return point(x, separation + x * 0.44 + bend + 0.038 * sin(x * 11 + Double(i)))
            }
            stroke(path, in: &context, width: 0.086, color: colors.highlight.opacity(0.17))
            stroke(path, in: &context, width: 0.016, color: colors.shadow.opacity(0.66))
            if i.isMultiple(of: 2) {
                stroke(path, in: &context, width: 0.004, color: colors.signal.opacity(0.59 + energy * 0.24))
            }
        }
        arc(in: &context, center: layout.center, scale: 0.92, angle: bearing + time * 0.18, sweep: 0.92,
            width: 0.015, color: colors.signal.opacity(0.63))
    }

    func jade(in context: inout GraphicsContext) {
        for i in 0..<11 {
            let p = point(seed(i, 11) * 2.41 - 1.2, seed(i, 47) * 2.18 - 1.09)
            let color = i.isMultiple(of: 3) ? colors.shadow : colors.highlight
            glow(in: &context, at: p, size: 0.47 + seed(i, 31) * 0.35, color: color.opacity(0.36))
        }
        for i in 0..<6 {
            let a = Double(i) * .pi / 3 + 0.21
            let vein = curve(26) { t in
                let theta = a + t * 0.62 + sin(t * 12 + Double(i)) * 0.07
                let dist = 0.40 + t * 0.70
                return point(sin(theta) * dist, cos(theta) * dist)
            }
            stroke(vein, in: &context, width: 0.006, color: colors.signal.opacity(0.30))
        }
        arc(in: &context, center: layout.hub, scale: 0.55, angle: 0, sweep: 6.25, width: 0.011, color: colors.signal.opacity(0.49))
        glow(in: &context, at: layout.point(bearing, 0.87), size: 0.61,
             color: colors.signal.opacity(0.15 + pull * 0.23 + energy * 0.26))
    }

    func quartz(in context: inout GraphicsContext) {
        glow(in: &context, at: point(0.28, -0.42), size: 1.33, color: colors.highlight.opacity(0.53))
        for i in 0..<12 {
            let a = Double(i) * .pi / 6 + 0.02
            let vertices = [layout.point(a - 0.26, 1.17), layout.point(a + 0.26, 1.17),
                            layout.point(a + 0.17, 0.55 + seed(i, 11) * 0.28)]
            let color = i.isMultiple(of: 3) ? colors.signal : colors.highlight
            let reflect = max(0, cos(a - bearing - time * 0.3))
            context.fill(line(vertices, closes: true), with: .linearGradient(
                Gradient(colors: [color.opacity(0.07 + reflect * 0.35), colors.shadow.opacity(0.36)]),
                startPoint: vertices[0], endPoint: vertices[2]))
            stroke(line(vertices), in: &context, width: 0.008, color: color.opacity(0.35 + reflect * 0.41))
        }
        for i in 0..<27 {
            let p = point(seed(i, 71) * 2.56 - 1.28, seed(i, 19) * 2.56 - 1.28)
            dot(in: &context, at: p, size: 0.006 + seed(i, 41) * 0.009, color: .white.opacity(0.25))
        }
    }

    func obsidian(in context: inout GraphicsContext) {
        glow(in: &context, at: point(-0.36, -0.60), size: 1.08, color: colors.highlight.opacity(0.24))
        let origin = point(0.22, 0.32)
        for i in 0..<8 {
            let angle = Double(i) * .pi / 4 + 0.48
            let fracture = [origin, layout.point(angle - 0.16, 0.52), layout.point(angle + 0.061, 0.65),
                            layout.point(angle + 0.051, 0.86), layout.point(angle - 0.05, 1.30)]
            let light = max(0, cos(angle - bearing))
            stroke(line(fracture), in: &context, width: 0.010,
                   color: colors.highlight.opacity(0.26 + light * (0.27 + energy * 0.33)))
            if i.isMultiple(of: 2) {
                let branch = [fracture[2], layout.point(angle - 0.18, 0.76), layout.point(angle - 0.32, 0.89)]
                stroke(line(branch), in: &context, width: 0.005, color: colors.signal.opacity(0.49))
            }
        }
        arc(in: &context, center: layout.center, scale: 0.91, angle: bearing + 0.4, sweep: 0.82,
            width: 0.018, color: colors.signal.opacity(0.52 + energy * 0.34))
    }

    func dune(in context: inout GraphicsContext) {
        glow(in: &context, at: point(0.61, -0.72), size: 1.27, color: colors.highlight.opacity(0.58))
        for row in 0..<13 {
            let height = (Double(row) - 6) * 0.22
            let ridge = curve(38) { t in
                let x = t * 2.90 - 1.45
                let drift = sin(x * 2.77 + height * 0.68 + time * 0.25) * 0.25 + x * x * 0.15
                return point(x, height + drift + x * 0.24 + pull * sin(bearing + x) * 0.09)
            }
            stroke(ridge, in: &context, width: 0.043, color: colors.shadow.opacity(0.26))
            stroke(ridge, in: &context, width: 0.008, color: colors.signal.opacity(0.38 + energy * 0.19))
        }
        for i in 0..<35 {
            let x = (seed(i, 17) + 0.055 * time).truncatingRemainder(dividingBy: 1) * 2.7 - 1.35
            let p = point(x, seed(i, 73) * 2.51 - 1.25)
            dot(in: &context, at: p, size: 0.005 + 0.009 * seed(i, 33), color: colors.signal.opacity(0.28))
        }
    }
}
