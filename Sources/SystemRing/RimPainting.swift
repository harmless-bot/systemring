import SwiftUI

struct RimPainting: View, Animatable {
    let layout:GlassLayout
    let session:WheelSession
    let rim: Path, mask: Path
    let accent:Color
    var gauge: Double

    var animatableData: Double {
        get { gauge }
        set { gauge = newValue }
    }
    var body: some View {
        Canvas { ctx,_ in
            let l = layout,r = l.r,b = l.body,g = l.geometry
            var glass = ctx; glass.clip(to:mask)
            let sheen = CGPoint(x:l.center.x+(b.aimX.x*0.38-0.4)*r,y:l.center.y+(b.aimY.x*0.34-0.6)*r)
            glass.fill(mask,with:.radialGradient(Gradient(colors:[.white.opacity(0.085),.white.opacity(0.013),.clear]),center:sheen,startRadius:0,endRadius:r*1.1))
            if !l.plates {
                ctx.stroke(rim,with:.linearGradient(Gradient(colors:[.white.opacity(0.37),.white.opacity(0.065),.white.opacity(0.20)]),startPoint:l.point(-0.9,1),endPoint:l.point(2.6,1)),lineWidth:max(0.42,r*0.0031))
            }
            let own = session.ring.ownLook ? session.ring.family : ""
            if own == "media" {
                for i in 0..<22 { let radius = r*(0.48+Double(i)*0.022); glass.stroke(Path(ellipseIn:l.disc(l.center,radius)),with:.color(.white.opacity(i%4 == 0 ? 0.13 : 0.052)),lineWidth:0.6) }
            } else if own == "code" {
                for i in stride(from:-r,through:r,by:4) { var line = Path(); line.move(to:CGPoint(x:0,y:l.center.y+i)); line.addLine(to:CGPoint(x:g.side,y:l.center.y+i)); glass.stroke(line,with:.color(.green.opacity(0.057)),lineWidth:0.7) }
            } else if own == "design" {
                ctx.stroke(rim,with:.conicGradient(Gradient(colors:[.red,.orange,.yellow,.green,.cyan,.blue,.purple,.red]),center:l.center),lineWidth:r*0.012)
            }
            for i in 0..<8 {
                let a = g.slot(i), f = max(0,min(1,b.focus[i].x))
                if f > 0.002 {
                    let at = l.point(a,0.77+b.displacement(a)*0.44)
                    let glow = session.prefs.theme == "Classic" ? accent : Color.white
                    glass.fill(mask,with:.radialGradient(Gradient(colors:[glow.opacity(f*0.16),glow.opacity(f*0.036),.clear]),center:at,startRadius:0,endRadius:r*0.48))
                }
                if !l.plates {
                    var line = Path(); let ang = a-Double.pi/8; line.move(to:l.point(ang,0.453)); line.addLine(to:l.rim(ang))
                    ctx.stroke(line,with:.color(.white.opacity(0.19)),lineWidth:r*0.0036)
                } else { ctx.stroke(Path(ellipseIn:l.disc(l.icon(i),r*(0.24+f*0.018))),with:.color(.white.opacity(0.18+f*0.3)),lineWidth:0.6) }
            }
            if !l.plates && b.pull > 0.43 {
                let pointerBearing = atan2(b.aimX.x, -b.aimY.x)
                let toFocus = atan2(sin(b.focusBearing.x - pointerBearing), cos(b.focusBearing.x - pointerBearing))
                wetEdge(in: &ctx, layout: l, bearing: pointerBearing + toFocus * l.fanProgress,
                        intensity: min(1, (b.pull - 0.43) * 3))
            }
            let hub = l.hub, collar = r*0.455, core = r*0.401
            ctx.fill(Path(ellipseIn:l.disc(hub,collar)),with:.linearGradient(Gradient(colors:[.init(red:0.056,green:0.086,blue:0.11),.init(red:0.037,green:0.075,blue:0.091)]),startPoint:l.point(-0.75,0.55),endPoint:l.point(2.4,0.55)))
            ctx.fill(Path(ellipseIn:l.disc(hub,core)),with:.radialGradient(Gradient(colors:[.init(red:0.043,green:0.077,blue:0.089),.init(red:0.018,green:0.045,blue:0.055)]),center:CGPoint(x:hub.x-r*0.1,y:hub.y-r*0.19),startRadius:0,endRadius:r*0.62))
            ctx.stroke(Path(ellipseIn:l.disc(hub,core)),with:.linearGradient(Gradient(colors:[.white.opacity(0.51),.white.opacity(0.08),.white.opacity(0.02)]),startPoint:l.point(-0.7,0.44),endPoint:l.point(2.5,0.44)),lineWidth:r*0.0036)
            let focusAmount = min(1, max(0, b.focus.map(\.x).max() ?? 0))
            if focusAmount > 0.005 {
                let bearing = b.focusBearing.x - .pi / 2
                var arc = Path()
                arc.addArc(center:hub,radius:r*0.420,startAngle:.radians(bearing-0.37),endAngle:.radians(bearing+0.37),clockwise:false)
                ctx.stroke(arc,with:.color(.white.opacity(0.29*focusAmount)),style:.init(lineWidth:r*0.014,lineCap:.round))
            }
            if abs(gauge) > 0.0001, session.focusedSlot != nil || session.turned {
                let sweep = max(-359.9, min(359.9, gauge * 359.9))
                var arc = Path()
                arc.addArc(center: hub, radius: r * 0.427, startAngle: .degrees(-90),
                           endAngle: .degrees(-90 + sweep), clockwise: sweep < 0)
                ctx.stroke(arc, with: .color(.white.opacity(0.22)),
                           style: StrokeStyle(lineWidth: r * 0.039, lineCap: .round))
                ctx.stroke(arc, with: .color(.white.opacity(0.76)),
                           style: StrokeStyle(lineWidth: r * 0.013, lineCap: .round))
            }
        }.allowsHitTesting(false)
    }
    private func wetEdge(in context: inout GraphicsContext, layout: GlassLayout, bearing: Double, intensity: Double) {
        guard intensity > 0.005 else { return }
        let halfWidth = 0.40
        let left = layout.rim(bearing - halfWidth)
        let right = layout.rim(bearing + halfWidth)
        var path = Path()
        path.move(to: left)
        for i in 1...40 {
            path.addLine(to: layout.rim(bearing + (Double(i) / 20 - 1) * halfWidth))
        }
        let light = Gradient(stops: [
            .init(color: .white.opacity(intensity * 0.13), location: 0),
            .init(color: .white.opacity(intensity * 0.78), location: 0.22),
            .init(color: .white.opacity(intensity * 0.48), location: 0.58),
            .init(color: .white.opacity(intensity * 0.72), location: 0.86),
            .init(color: .white.opacity(intensity * 0.12), location: 1)
        ])
        context.stroke(path, with: .linearGradient(light, startPoint: left, endPoint: right),
                       style: StrokeStyle(lineWidth: max(0.55, layout.r * 0.010), lineCap: .round))
    }

}
