import SwiftUI

struct WheelGeometry {
    let side: CGFloat
    var center: CGPoint { CGPoint(x:side/2,y:side/2) }
    var radius: CGFloat { side * 0.297 }
    func point(_ angle: Double,_ ratio: CGFloat) -> CGPoint {
        CGPoint(x:center.x + sin(angle)*radius*ratio,y:center.y - cos(angle)*radius*ratio)
    }
    func slot(_ i: Int) -> Double { Double(i) * .pi/4 }
    func fan(_ i: Int,_ n: Int,_ slotIndex: Int) -> CGPoint {
        let gap = min(0.59, 3.85 / Double(max(1,n-1)))
        return point(slot(slotIndex) + (Double(i)-Double(n-1)/2)*gap,1.36)
    }
    func info(_ p: CGPoint) -> (index:Int, reach:CGFloat) {
        let x = p.x-center.x, y = p.y-center.y
        let a = atan2(x,-y)
        return ((Int(floor(a / (.pi/4) + 0.5)) + 8) % 8, hypot(x,y)/radius)
    }
    func bubble(_ p: CGPoint, count: Int, slot: Int) -> Int? {
        (0..<count).first { let c = fan($0,count,slot); return hypot(c.x-p.x,c.y-p.y) <= radius * min(0.24,count > 5 ? 0.22 : 0.24) }
    }
}

struct GlassLayout {
    let geometry: WheelGeometry, body: LiquidBody
    let plates: Bool
    var r: CGFloat { geometry.radius }
    var missing: CGFloat { 1 - body.presence.x }
    var envelope: CGSize {
        let p = missing
        switch body.transition {
        case .bloom: return CGSize(width: 1 - 0.53*p, height: 1 - 0.60*p)
        case .rise: return CGSize(width: 1 - 0.15*p, height: 1 - 0.27*p)
        case .unfold: return CGSize(width: 1 - 0.31*p, height: 1 - 0.51*p)
        case .snap: return CGSize(width: 1 - 0.10*p, height: 1 - 0.10*p)
        }
    }
    private var lean: CGFloat { body.quiet || body.rigid ? 0 : r * 0.048 / max(1, body.pull) }
    var center: CGPoint { CGPoint(x: geometry.center.x + body.aimX.x * lean, y: geometry.center.y + body.aimY.x * lean) }
    var hub: CGPoint { CGPoint(x: center.x - body.aimX.x * lean * 0.54, y: center.y - body.aimY.x * lean * 0.54) }
    func point(_ a:Double,_ magnitude:CGFloat) -> CGPoint {
        CGPoint(x:center.x+sin(a)*r*magnitude,y:center.y-cos(a)*r*magnitude)
    }
    func rim(_ a:Double) -> CGPoint { point(a,1+body.displacement(a)) }
    func icon(_ i:Int) -> CGPoint {
        let a = geometry.slot(i) - (body.transition == .unfold ? missing * 0.58 : 0), f = body.focus[i].x
        let home = point(a, 0.70 - (body.transition == .bloom ? missing * 0.20 : 0))
        guard !body.quiet, !body.rigid else { return home }
        let dx = body.aimX.x - sin(a) * 0.70
        let dy = body.aimY.x + cos(a) * 0.70
        let magnet = min(0.15, 0.058 / max(0.001, hypot(dx, dy))) * f * r
        return CGPoint(x: home.x + dx * magnet, y: home.y + dy * magnet)
    }
    func petal(_ i:Int, count:Int, slot:Int) -> (CGPoint,CGFloat) {
        let t = max(0,min(1.12,body.petals[i].x)), g = geometry
        let dest = g.fan(i,count,slot), root = point(g.slot(slot),0.81)
        let bow = sin(Double.pi*min(1,t))*0.095*r*(Double(i)-Double(count-1)/2)/Double(count)
        let center = CGPoint(x:root.x+(dest.x-root.x)*t+cos(g.slot(slot))*bow,y:root.y+(dest.y-root.y)*t+sin(g.slot(slot))*bow)
        let follow = body.quiet ? 0 : body.petalFocus[i].x
        let dx = g.center.x + body.pointer.x * r - dest.x
        let dy = g.center.y + body.pointer.y * r - dest.y
        let influence = follow * min(0.23, r * 0.032 / max(1, hypot(dx, dy)))
        return (CGPoint(x: center.x + dx * influence, y: center.y + dy * influence),
                r * (0.035 + 0.166 * t) * (1 + 0.065 * follow))
    }
    func outline() -> Path {
        let points = LiquidBody.angles.map(rim)
        return Self.spline(points)
    }
    static func spline(_ p:[CGPoint]) -> Path {
        var result = Path(); let n = p.count
        guard n >= 3 else { return result }
        result.move(to:p[0])
        for i in 0..<n {
            let a = p[(i+n-1)%n], b = p[i], c = p[(i+1)%n], d = p[(i+2)%n]
            result.addCurve(to:c,control1:CGPoint(x:b.x+(c.x-a.x)/6,y:b.y+(c.y-a.y)/6),control2:CGPoint(x:c.x-(d.x-b.x)/6,y:c.y-(d.y-b.y)/6))
        }
        result.closeSubpath(); return result
    }
    var fanProgress: Double { max(0, min(1, body.petals.map(\.x).max() ?? 0)) }
    func mask(slot:Int?, count:Int, outline: Path) -> Path {
        var mask = Path()
        if plates {
            mask.addEllipse(in:disc(hub,r*0.455))
            for i in 0..<8 { mask.addEllipse(in:disc(icon(i),r*(0.24+body.focus[i].x*0.018))) }
        } else { mask = outline }
        if let slot {
            for i in 0..<count where body.petals[i].x > 0.02 {
                let (c,rad) = petal(i,count:count,slot:slot); mask.addEllipse(in:disc(c,rad))
                let t = body.petals[i].x
                if t > 0.18 && t < 0.79 && !plates {
                    // A neck briefly joins each drop to the deformed rim during separation.
                    let a = atan2(c.x-center.x,center.y-c.y), root = point(a,0.97), dx = cos(a), dy = sin(a)
                    let w = r*0.12*(1-t), b = rad*0.66
                    var neck = Path()
                    neck.move(to:CGPoint(x:root.x-dx*w,y:root.y-dy*w))
                    neck.addQuadCurve(to:CGPoint(x:c.x-dx*b,y:c.y-dy*b),control:CGPoint(x:(root.x+c.x)/2-dx*w*0.22,y:(root.y+c.y)/2-dy*w*0.22))
                    neck.addLine(to:CGPoint(x:c.x+dx*b,y:c.y+dy*b))
                    neck.addQuadCurve(to:CGPoint(x:root.x+dx*w,y:root.y+dy*w),control:CGPoint(x:(root.x+c.x)/2+dx*w*0.22,y:(root.y+c.y)/2+dy*w*0.22))
                    neck.closeSubpath(); mask.addPath(neck)
                }
            }
        }
        return mask
    }
    func disc(_ p:CGPoint,_ radius:CGFloat) -> CGRect { CGRect(x:p.x-radius,y:p.y-radius,width:radius*2,height:radius*2) }
}
