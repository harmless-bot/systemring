import SwiftUI

extension ThemePaint {
    func aurora(in context: inout GraphicsContext) {
        for band in 0..<3 {
            let altitude = -0.70 + Double(band) * 0.37
            let color = [colors.signal, colors.highlight, Color(red: 0.42, green: 0.83, blue: 0.96)][band]
            let wave = curve(38) { t in
                let x = t * 2.8 - 1.4
                let y = altitude + 0.19 * sin(x * (3.7 + Double(band)) + time * 1.2 + Double(band) * 1.6)
                return point(x, y + sin(x * 1.7 + bearing) * pull * 0.13)
            }
            stroke(wave, in: &context, width: 0.22, color: color.opacity(0.12))
            stroke(wave, in: &context, width: 0.09, color: color.opacity(0.23))
            stroke(wave, in: &context, width: 0.015, color: color.opacity(0.66 + energy * 0.19))
        }
        for i in 0..<26 {
            let p = point(seed(i, 13) * 2.7 - 1.35, seed(i, 41) * 1.5 - 1.12)
            dot(in: &context, at: p, size: 0.004 + 0.008 * seed(i, 53),
                color: .white.opacity(0.32 + 0.29 * seed(i, 21)))
        }
    }

    func ember(in context: inout GraphicsContext) {
        glow(in: &context, at: point(-0.37, 0.63), size: 1.0, color: colors.highlight.opacity(0.38))
        for i in 0..<9 {
            let direction = Double(i) * .pi * 2 / 9 + 0.15
            let crack = curve(9) { t in
                let angle = direction + sin(t * 15 + Double(i)) * 0.087
                let length = 0.33 + t * (0.60 + 0.20 * seed(i, 7))
                return point(sin(angle) * length, cos(angle) * length)
            }
            stroke(crack, in: &context, width: 0.038, color: colors.shadow.opacity(0.81))
            stroke(crack, in: &context, width: 0.012, color: colors.highlight.opacity(0.36 + energy * 0.43))
        }
        for i in 0..<26 {
            let lift = (seed(i, 7) + time * (0.09 + seed(i, 11) * 0.13)).truncatingRemainder(dividingBy: 1)
            let x = seed(i, 39) * 2.65 - 1.325 + sin(time + Double(i)) * 0.13
            let p = point(x, 1.26 - lift * 2.51)
            dot(in: &context, at: p, size: 0.007 + 0.014 * seed(i, 31),
                color: colors.signal.opacity((0.35 + seed(i, 17) * 0.52) * (1 - lift * 0.60)))
        }
    }

    func ocean(in context: inout GraphicsContext) {
        glow(in: &context, at: point(0.46, -0.51), size: 1.15, color: colors.highlight.opacity(0.44))
        for i in 0..<9 {
            let level = Double(i) * 0.23 - 1.0
            let crest = curve(43) { t in
                let x = t * 3.0 - 1.5
                let y = level + 0.13 * sin(x * 6.2 - time * 2 + Double(i) * 0.29)
                    + 0.045 * sin(x * 15 + time * 1.4)
                return point(x, y)
            }
            stroke(crest, in: &context, width: 0.046, color: colors.highlight.opacity(0.11))
            stroke(crest, in: &context, width: 0.011, color: colors.signal.opacity(0.33 + energy * 0.27))
        }
        for i in 0..<13 {
            let position = (seed(i, 17) + time * 0.075).truncatingRemainder(dividingBy: 1)
            arc(in: &context, center: point(seed(i, 61) * 2.5 - 1.25, 1.20 - position * 2.52),
                scale: 0.023 + seed(i, 5) * 0.057, angle: -0.59, sweep: 5.6, width: 0.008, color: colors.signal.opacity(0.56))
        }
    }

    func storm(in context: inout GraphicsContext) {
        for i in 0..<5 {
            glow(in: &context, at: point(seed(i, 19) * 2.12 - 1.06, seed(i, 35) * 1.8 - 1.1),
                 size: 0.56 + 0.28 * seed(i, 21), color: (i.isMultiple(of: 2) ? colors.highlight : colors.shadow).opacity(0.36))
        }
        for i in 0..<32 {
            let y = (seed(i, 47) + time * 0.54).truncatingRemainder(dividingBy: 1) * 2.7 - 1.35
            let x = seed(i, 19) * 2.8 - 1.4 - y * 0.36
            stroke(line([point(x, y), point(x - 0.048, y + 0.15)]), in: &context,
                   width: 0.006, color: colors.signal.opacity(0.19 + energy * 0.46))
        }
        let bolt = line([point(0.23, -1.1), point(0.10, -0.67), point(0.35, -0.60), point(0.25, -0.26),
                         point(0.72, -0.29), point(0.53, 0.26), point(0.81, 0.19), point(0.66, 0.68)])
        let branch = line([point(0.53, 0.26), point(0.18, 0.35), point(0.23, 0.68), point(-0.04, 0.82)])
        stroke(bolt, in: &context, width: 0.077, color: colors.highlight.opacity(0.13 + energy * 0.42))
        stroke(bolt, in: &context, width: 0.012, color: colors.signal.opacity(0.40 + energy * 0.57))
        stroke(branch, in: &context, width: 0.010, color: colors.highlight.opacity(0.28 + energy * 0.55))
    }

    func cosmos(in context: inout GraphicsContext) {
        glow(in: &context, at: point(0.55, -0.57), size: 0.86, color: colors.highlight.opacity(0.45))
        glow(in: &context, at: point(-0.52, 0.44), size: 0.96, color: Color(red: 0.38, green: 0.36, blue: 0.88).opacity(0.56))
        let angle = bearing * 0.14 + time * 0.23 - 0.54
        for i in 0..<4 {
            let major = 0.73 + Double(i) * 0.18
            let orbit = curve(46, closes: true) { t in
                let phase = t * .pi * 2
                let x = cos(phase) * major, y = sin(phase) * major * 0.44
                return point(x * cos(angle) - y * sin(angle) + 0.19, x * sin(angle) + y * cos(angle) - 0.10)
            }
            stroke(orbit, in: &context, width: 0.008, color: colors.signal.opacity(0.39 - Double(i) * 0.054))
        }
        for i in 0..<39 {
            let p = point(seed(i, 29) * 2.64 - 1.32, seed(i, 53) * 2.52 - 1.26)
            let size = 0.004 + seed(i, 11) * 0.015
            let light = Color.white.opacity(0.33 + 0.38 * abs(cos(time + Double(i))))
            dot(in: &context, at: p, size: size, color: light)
            if i.isMultiple(of: 5) {
                let width = radius * size * 2.3
                stroke(line([CGPoint(x: p.x - width, y: p.y), CGPoint(x: p.x + width, y: p.y)]),
                       in: &context, width: 0.004, color: light)
                stroke(line([CGPoint(x: p.x, y: p.y - width), CGPoint(x: p.x, y: p.y + width)]),
                       in: &context, width: 0.004, color: light)
            }
        }
    }
}
