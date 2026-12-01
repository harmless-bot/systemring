import SwiftUI

extension ThemePaint {
    func copper(in context: inout GraphicsContext) {
        let center = layout.center
        let movingLight = layout.point(bearing - 0.17, 0.77)
        glow(in: &context, at: movingLight, size: 0.70, color: colors.highlight.opacity(0.47))
        for i in 0..<22 {
            let ratio = 0.445 + Double(i) * 0.024
            let mark = i.isMultiple(of: 4)
            arc(in: &context, center: center, scale: ratio, angle: 0, sweep: 6.26, width: mark ? 0.009 : 0.004,
                color: (mark ? colors.signal : colors.shadow).opacity(mark ? 0.48 : 0.42))
        }
        arc(in: &context, center: center, scale: 0.968, angle: 0, sweep: 6.26, width: 0.019, color: colors.signal.opacity(0.72))
        for i in 0..<8 {
            let angle = Double(i) * .pi / 4 + .pi / 8
            let p = layout.point(angle, 0.88)
            dot(in: &context, at: p, size: 0.029, color: colors.shadow.opacity(0.88))
            dot(in: &context, at: CGPoint(x: p.x - radius * 0.003, y: p.y - radius * 0.005),
                size: 0.018, color: colors.highlight.opacity(0.83))
            let side = radius * 0.013
            stroke(line([CGPoint(x: p.x - side, y: p.y + side), CGPoint(x: p.x + side, y: p.y - side)]),
                   in: &context, width: 0.004, color: colors.shadow.opacity(0.90))
        }
    }

    func carbon(in context: inout GraphicsContext) {
        let step = 0.16
        var warp = Path(), weft = Path(), threads = Path()
        for y in -8...8 {
            for x in -8...8 {
                let originX = Double(x) * step + Double(y) * step * 0.50
                let originY = Double(y) * step
                guard abs(originX) < 1.5 else { continue }
                let skew = step * 0.35
                let strip = line([point(originX - skew, originY), point(originX + step - skew, originY),
                                  point(originX + step + skew, originY + step * 0.90),
                                  point(originX + skew, originY + step * 0.90)], closes: true)
                if (x + y * 3).isMultiple(of: 4) {
                    warp.addPath(strip)
                    threads.move(to: point(originX + 0.024, originY + 0.04))
                    threads.addLine(to: point(originX + 0.135, originY + 0.10))
                } else { weft.addPath(strip) }
            }
        }
        context.fill(weft, with: .color(colors.shadow.opacity(0.56)))
        context.fill(warp, with: .linearGradient(
            Gradient(colors: [colors.highlight.opacity(0.48), colors.pigment.opacity(0.40), colors.shadow.opacity(0.63)]),
            startPoint: layout.point(bearing - 0.25, 0.98), endPoint: layout.point(bearing + .pi, 1.08)))
        stroke(threads, in: &context, width: 0.004, color: colors.highlight.opacity(0.23))
        for i in 0..<32 {
            let a = Double(i) * .pi / 16
            let visible = i.isMultiple(of: 4)
            stroke(line([layout.point(a, 0.975), layout.point(a, visible ? 0.89 : 0.935)]),
                   in: &context, width: visible ? 0.016 : 0.006,
                   color: colors.signal.opacity(visible ? 0.79 : 0.36 + energy * 0.22))
        }
    }

    func ink(in context: inout GraphicsContext) {
        glow(in: &context, at: point(-0.59, -0.60), size: 1.30, color: colors.highlight.opacity(0.61))
        for band in 0..<4 {
            let width = [0.25, 0.14, 0.048, 0.014][band]
            let brush = curve(43) { t in
                let x = t * 2.92 - 1.46
                let drift = sin(x * 5.3 + time * 0.51 + Double(band) * 0.21) * 0.16 + sin(x * 13.7) * 0.036
                return point(x, x * -0.54 + drift - 0.13 + Double(band) * 0.087)
            }
            stroke(brush, in: &context, width: width, color: colors.shadow.opacity(0.37 + Double(band) * 0.15))
        }
        for i in 0..<61 {
            let p = point(seed(i, 29) * 2.64 - 1.32, seed(i, 89) * 2.61 - 1.30)
            let paper = i.isMultiple(of: 3)
            dot(in: &context, at: p, size: 0.004 + seed(i, 47) * 0.009,
                color: (paper ? colors.signal : colors.shadow).opacity(paper ? 0.50 : 0.32))
        }
        glow(in: &context, at: layout.point(bearing, 0.87), size: 0.56, color: colors.shadow.opacity(energy * 0.43))
    }

    func blueprint(in context: inout GraphicsContext) {
        for i in -10...10 {
            let offset = Double(i) * 0.134
            let strong = i.isMultiple(of: 4)
            let color = colors.highlight.opacity(strong ? 0.42 : 0.20)
            stroke(line([point(offset, -1.38), point(offset, 1.38)]), in: &context, width: strong ? 0.010 : 0.005, color: color)
            stroke(line([point(-1.38, offset), point(1.38, offset)]), in: &context, width: strong ? 0.010 : 0.005, color: color)
        }
        for i in 0..<8 {
            let angle = Double(i) * .pi / 4
            let hub = layout.point(angle + .pi / 8, 0.88)
            let color = colors.signal.opacity(0.64)
            dot(in: &context, at: hub, size: 0.013, color: color)
            let cross = radius * 0.031
            stroke(line([CGPoint(x: hub.x - cross, y: hub.y), CGPoint(x: hub.x + cross, y: hub.y)]),
                   in: &context, width: 0.006, color: color)
            stroke(line([CGPoint(x: hub.x, y: hub.y - cross), CGPoint(x: hub.x, y: hub.y + cross)]),
                   in: &context, width: 0.006, color: color)
            let label = Text(String(format: "%03d°", i * 45))
                .font(.system(size: max(3, radius * 0.063), design: .monospaced))
                .foregroundStyle(colors.signal.opacity(0.70))
            context.draw(label, at: layout.point(angle + .pi / 8, 0.75))
        }
        let ray = line([layout.point(bearing, 0.475), layout.point(bearing, 1.08)])
        stroke(ray, in: &context, width: 0.013, color: colors.signal.opacity(0.48 + energy * 0.44))
    }

    func forest(in context: inout GraphicsContext) {
        glow(in: &context, at: point(0.41, -0.58), size: 1.17, color: colors.highlight.opacity(0.42))
        let shift = pull * sin(bearing) * 0.11
        for i in 0..<10 {
            let ring = 0.43 + Double(i) * 0.075
            let band = curve(44, closes: true) { t in
                let a = t * .pi * 2
                let warp = ring + sin(a * 3 + Double(i) * 0.41) * 0.07 + sin(a * 5) * 0.037
                return point(cos(a) * warp + shift - 0.17, sin(a) * warp * 0.79 + 0.18)
            }
            stroke(band, in: &context, width: i.isMultiple(of: 3) ? 0.016 : 0.008,
                   color: (i.isMultiple(of: 3) ? colors.signal : colors.highlight).opacity(0.32))
        }
        for i in 0..<33 {
            let tumble = (seed(i, 5) + time * 0.045).truncatingRemainder(dividingBy: 1)
            let p = point(seed(i, 37) * 2.6 - 1.3 + sin(time + Double(i)) * 0.069, 1.27 - tumble * 2.56)
            dot(in: &context, at: p, size: 0.005 + seed(i, 11) * 0.015, color: colors.signal.opacity(0.26 + tumble * 0.36))
        }
    }
}
