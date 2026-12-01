import SwiftUI
import AppKit

enum StageSurface { case mountain, tide, warm }
struct StageGlass { let surface: StageSurface, size: CGSize }
private struct GlassCutout: Shape {
    let outline: Path
    func path(in rect: CGRect) -> Path { outline }
}

private enum FrostTexture {
    static let mountain = Artwork.url("Alpine-frost").flatMap(NSImage.init(contentsOf:))
    static let tide = Artwork.url("Tide-frost").flatMap(NSImage.init(contentsOf:))
    static let glass = ShaderLibrary(url: BuildIdentity.resource("RingGlass", extension: "metallib")!)
}
private struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context:Context) -> NSVisualEffectView {
        let v = NSVisualEffectView(); v.blendingMode = .behindWindow; v.material = .hudWindow; v.state = .active; v.appearance = NSAppearance(named:.darkAqua); return v
    }
    func updateNSView(_ v:NSVisualEffectView,context:Context) {}
}

struct WheelView: View {
    @ObservedObject var session: WheelSession
    var interactive = true
    var stage: StageGlass? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("calmMotion") private var calm = false
    var body: some View {
        GeometryReader { box in
            let side = min(box.size.width,box.size.height)
            ZStack {
                if !session.practiceClosed {
                    AnimatedGlass(session:session,motion:session.motion,stage:stage,side:side)
                        .allowsHitTesting(false).accessibilityHidden(!interactive)
                }
                WheelInputView(session: session, interactive: interactive).accessibilityHidden(true)
            }.frame(width:side,height:side).frame(maxWidth:.infinity,maxHeight:.infinity)
        }.aspectRatio(1,contentMode:.fit).environment(\.colorScheme,.dark)
        .onAppear { if !session.motion.manual { session.appear(quiet:calm || reduceMotion) } }
        .onChange(of:session.prefs.selectedTheme) { _,theme in
            session.motion.setTheme(theme, quiet: calm || reduceMotion)
        }
        .onChange(of:calm || reduceMotion) { _,v in session.motion.setQuiet(v) }
        .onDisappear { session.motion.stop() }
    }
}

private struct AnimatedGlass: View {
    @ObservedObject var session: WheelSession
    @ObservedObject var motion: LiquidMotion
    let stage: StageGlass?, side: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var theme: RingTheme { session.prefs.selectedTheme }
    var accent: Color {
        switch session.prefs.accent { case "Amber":return .orange; case "Mint":return .mint; case "Vermilion":return Color(red:1,green:0.34,blue:0.15); case "Graphite":return Color(white:0.93); case "Rose":return .pink
        case "Theme": return theme.design.colors.signal
        default:return Color(red:0.20,green:0.76,blue:1.0) }
    }
    private var classic: Bool { theme == .classic }
    private var own: String { session.ring.ownLook ? session.ring.family : "" }
    private var tint: Color {
        if theme.hasCustomSurface {
            return session.prefs.material == "Solid" ? theme.design.colors.shadow : theme.design.colors.pigment
        }
        if own == "code" { return Color(red:0.034,green:0.16,blue:0.11) }
        if classic { return Color(white:0.12) }
        if stage?.surface == .warm { return Color(red:0.22,green:0.12,blue:0.085) }
        if stage?.surface == .tide { return Color(red:0.022,green:0.16,blue:0.19) }
        return Color(red:0.075,green:0.13,blue:0.235)
    }
    var body: some View {
        let layout = GlassLayout(geometry:WheelGeometry(side:side),body:motion.body,plates:session.prefs.style == "Floating plates")
        let outline = layout.outline()
        let cutout = layout.mask(slot: motion.fanSlot, count: motion.fanChoices.count, outline: outline)
        let mask = GlassCutout(outline: cutout)
        let presence = motion.body.presence.x
        ZStack(alignment:.topLeading) {
            if !layout.plates {
                Circle().fill(.black.opacity(0.25)).frame(width:layout.r*2,height:layout.r*2)
                    .blur(radius:layout.r*0.057).offset(y:layout.r*0.025)
                    .position(layout.geometry.center)
            }
            backdrop(mask,layout)
            if theme.hasCustomSurface {
                ThemeCanvas(theme: theme, layout: layout, mask: cutout, fanSlot: motion.fanSlot, fanCount: motion.fanChoices.count)
            }
            RimPainting(layout: layout, session: session, rim: outline, mask: cutout, accent: accent, gauge: gauge)
                .animation(motion.body.quiet ? nil : .spring(response: 0.22, dampingFraction: 0.79), value: gauge)
            icons(layout)
            hub(layout)
            fans(layout)
            pointerMarker(layout)
        }.frame(width:side,height:side)
        .scaleEffect(x:layout.envelope.width-motion.body.press.x*0.040+motion.body.pulse.x*0.044,
                     y:layout.envelope.height-motion.body.press.x*0.031-motion.body.pulse.x*0.032)
        .rotationEffect(.radians(motion.body.transition == .unfold ? -0.30*layout.missing : 0))
        .offset(y:motion.body.transition == .rise ? layout.r*0.33*layout.missing : 0)
        .opacity(min(1,max(0,presence*1.45)))
    }
    private var gauge: Double {
        guard let value = session.previewLevel ?? session.value,
              session.item.isKnob, session.item.bounds.lowerBound >= -80 else { return 0 }
        let limit = value < 0 ? abs(session.item.bounds.lowerBound) : session.item.bounds.upperBound
        return Double(value) / Double(max(1, limit))
    }
    @ViewBuilder private func backdrop(_ mask:GlassCutout,_ l:GlassLayout) -> some View {
        if classic || reduceTransparency || session.prefs.material == "Solid" { mask.fill(tint) }
        else if let stage,let image = stage.surface == .mountain ? FrostTexture.mountain : FrostTexture.tide {
            let liquid = session.prefs.material == "Glass"
            let tilt = l.body.quiet ? CGPoint.zero : CGPoint(x: l.body.aimX.x, y: l.body.aimY.x)
            let shader = FrostTexture.glass.ringGlass(.float2(l.center), .float(l.r), .float2(tilt),
                                                      .floatArray(l.body.rim.map(Float.init)), .floatArray(lensDiscs(l)),
                                                      .float(theme.design.refraction), .float(theme.design.dispersion))
            Image(nsImage: image).resizable().scaledToFill()
                .frame(width:stage.size.width,height:stage.size.height).clipped()
                .frame(width:side,height:side).clipped()
                .colorMultiply(stage.surface == .mountain && session.practiceDarkMode ? Color(red:0.57,green:0.70,blue:0.98) : .white)
                .brightness(stage.surface != .mountain && !session.practiceDarkMode ? 0.12 : 0)
                .hueRotation(.degrees(stage.surface == .warm ? 173 : 0))
                .layerEffect(shader, maxSampleOffset: CGSize(width:l.r*0.34,height:l.r*0.34), isEnabled:liquid)
                .overlay(.black.opacity(session.simulation.shade * 0.79))
                .overlay(tint.opacity(liquid ? (stage.surface == .mountain ? 0.57 : 0.64) : 0.76))
                .overlay(LinearGradient(colors:[.white.opacity(0.035),.clear,.black.opacity(0.23)],startPoint:.topLeading,endPoint:.bottomTrailing))
                .mask(mask)
        } else if #available(macOS 26.0,*),session.prefs.material == "Glass" {
            mask.fill(tint.opacity(0.18)).glassEffect(.regular.tint(tint.opacity(0.31)),in:mask)
        } else {
            BehindWindowBlur().overlay(tint.opacity(0.39)).mask(mask)
        }
    }
    private func lensDiscs(_ l: GlassLayout) -> [Float] {
        var discs: [Float] = []
        func add(_ center: CGPoint, _ radius: CGFloat) {
            discs.append(contentsOf: [Float(center.x), Float(center.y), Float(radius)])
        }
        if l.plates {
            add(l.hub, l.r * 0.455)
            for i in 0..<8 { add(l.icon(i), l.r * (0.24 + l.body.focus[i].x * 0.018)) }
        }
        if let slot = motion.fanSlot {
            for i in motion.fanChoices.indices where l.body.petals[i].x > 0.02 {
                let (center, radius) = l.petal(i, count: motion.fanChoices.count, slot: slot)
                add(center, radius)
            }
        }
        return discs
    }
    @ViewBuilder private func pointerMarker(_ l: GlassLayout) -> some View {
        let b = l.body
        if let point = session.marker(in: l) {
            let radius = l.r * 0.020
            Circle().fill(accent)
                .overlay(Circle().strokeBorder(.white.opacity(0.65), lineWidth: max(0.45, radius * 0.16)))
                .frame(width: radius * 2, height: radius * 2)
                .shadow(color: accent.opacity(0.72), radius: radius * 1.15)
                .opacity(min(1, max(0, (b.pull - 0.40) * 6)))
                .position(point).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
    @ViewBuilder private func icons(_ l:GlassLayout) -> some View {
        ForEach(Array(session.ring.slots.enumerated()),id:\.offset) { i,s in
            let f = l.body.focus[i].x, active = session.focusedSlot == i
            if s.kind != .empty {
                let selectedChild = session.childIndex != nil
                let lit = active && !selectedChild
                let pos = l.icon(i)
                VStack(spacing:l.r*0.023) {
                    WheelGlyph(slice:s,size:l.r*0.163,color:lit ? accent : Color(white:0.95),badge:own == "convert")
                        .shadow(color:lit ? accent.opacity(0.57) : .black.opacity(0.18),radius:lit ? l.r*0.048 : l.r*0.014)
                    if s.isKnob { Circle().trim(from:0.115,to:0.885).stroke(.white.opacity(0.53),style:StrokeStyle(lineWidth:max(0.7,l.r*0.0062),lineCap:.round)).rotationEffect(.degrees(90)).frame(width:l.r*0.061,height:l.r*0.061) }
                    else if s.isGroup { Circle().fill(.white.opacity(0.56)).frame(width:l.r*0.020,height:l.r*0.020).padding(.top,l.r*0.014) }
                    if session.prefs.labels { Text(s.title).font(.system(size:max(7,l.r*0.052),weight:.medium)).lineLimit(1) }
                }
                .scaleEffect(l.body.quiet ? 1 : 1 + f*(selectedChild ? 0.035 : 0.09) - l.body.press.x*f*0.06)
                .opacity(active ? 1 : 1 - 0.60 * l.fanProgress)
                .position(x:pos.x,y:pos.y - (s.isKnob || s.isGroup ? 0 : l.r*0.034))
                .accessibilityElement(children:.ignore).accessibilityLabel(s.title).accessibilityAddTraits(.isButton)
                .accessibilityAction { session.activateSlot(i) }
            }
        }
    }
    @ViewBuilder private func hub(_ l:GlassLayout) -> some View {
        let idle = session.selected == nil && session.latched == nil && !session.turned
        let preview = session.previewLevel
        let number = preview ?? session.value
        let show = !idle && number != nil && session.item.isKnob
        let r = l.r
        let title = idle ? session.ring.name : session.item.title
        let help: String = {
            if preview != nil { return "CLICK TO SET" }
            if session.latched != nil {
                if ["volume", "micGain"].contains(session.item.command) { return "SPACE TO MUTE" }
                return session.practice ? "CLICK TO SET" : "RELEASE TO SET"
            }
            if idle { return "SCROLL FOR " + session.ring.center.title.uppercased() }
            if session.item.isGroup { return "PICK ONE" }
            if session.item.isKnob { return session.item.availableStops.isEmpty ? "SCROLL TO TURN" : "SCROLL OR PICK" }
            return session.practice ? "CLICK TO RUN" : "RELEASE TO RUN"
        }()
        VStack(spacing:r*0.021) {
            if own == "browser" && (idle || session.item.command == "tabs") {
                ZStack { ForEach(0..<3) { i in RoundedRectangle(cornerRadius:2.5).fill(Color(white:0.13+Double(i)*0.11)).overlay(RoundedRectangle(cornerRadius:2.5).stroke(.white.opacity(0.35),lineWidth:0.6)).frame(width:r*0.18,height:r*0.11).offset(x:CGFloat(i-1)*3,y:CGFloat(i-1)*2) } }.rotationEffect(.degrees(Double((number ?? 0)%3)*4))
            }
            if own == "code" && idle { TimelineView(.periodic(from:.now,by:0.75)) { context in Text(Int(context.date.timeIntervalSince1970/0.75)%2 == 0 || l.body.quiet ? "> _" : ">  ").font(.system(size:r*0.073,design:.monospaced)).foregroundStyle(.green) } }
            if own == "design" && session.item.command == "brush" { Circle().stroke(.white.opacity(0.8)).frame(width:min(r*0.22,max(3,Double(number ?? 6))),height:min(r*0.22,max(3,Double(number ?? 6)))) }
            if show, let number {
                Text(String(number) + (session.item.command == "timer" && session.tutorial ? "" : session.unit))
                    .font(.system(size:r*0.137,weight:.semibold,design:.monospaced)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                    .contentTransition(.numericText(value: Double(number)))
                    .animation(l.body.quiet ? nil : .easeOut(duration: 0.17), value: number)
            }
            Text(title + (session.item.command == "timer" && !idle && session.tutorial ? "\n· min" : "")).font(.system(size:r*(show ? 0.067 : 0.089),weight:.semibold)).minimumScaleFactor(0.65).lineLimit(2)
            Text(session.hint ?? help).font(.system(size:r*(session.hint == nil ? 0.050 : 0.057),weight:.medium,design:session.hint == nil ? .monospaced : .default))
                .tracking(session.hint == nil ? r*0.004 : 0).lineLimit(3).minimumScaleFactor(0.70)
        }.multilineTextAlignment(.center).foregroundStyle(.white).frame(width:r*0.75,height:r*0.68)
        .scaleEffect(1 + l.body.pulse.x*0.14 - l.body.press.x*0.026).position(l.hub).accessibilityElement(children:.combine)
    }
    @ViewBuilder private func fans(_ l:GlassLayout) -> some View {
        if let slot = motion.fanSlot {
            ForEach(Array(motion.fanChoices.enumerated()),id:\.offset) { i,choice in
                let (p,r) = l.petal(i,count:motion.fanChoices.count,slot:slot), t = l.body.petals[i].x
                let sel = session.childIndex == i
                ZStack {
                    Circle().fill(theme.hasCustomSurface ? theme.design.colors.shadow.opacity(0.26) : .black.opacity(0.23))
                    Circle().fill(RadialGradient(colors:[(sel ? accent : .white).opacity(sel ? 0.18 : 0.055),.clear],center:UnitPoint(x:0.31,y:0.20),startRadius:0,endRadius:max(1,r*1.6)))
                    Circle().strokeBorder((theme.hasCustomSurface ? theme.design.colors.highlight : .white).opacity(sel ? 0.55 : 0.17),lineWidth:sel ? 0.85 : 0.5)
                    switch choice {
                    case .level(let n):Text(String(n).replacingOccurrences(of:"-",with:"−")).font(.system(size:l.r*0.123,weight:.semibold,design:.rounded)).foregroundStyle(sel ? accent : .white)
                    case .slice(let s):WheelGlyph(slice:s,size:l.r*0.15,color:sel ? accent : .white,badge:own=="convert")
                    }
                }.frame(width:max(1,2*r),height:max(1,2*r)).opacity(max(0,min(1,(t-0.15)/0.65))).position(p)
                    .accessibilityElement(children:.ignore).accessibilityLabel(choice.label).accessibilityAddTraits(.isButton)
                    .accessibilityAction { session.childIndex = i; session.commit() }
            }
        }
    }
}

private struct WheelGlyph: View {
    let slice: Slice, size:CGFloat, color:Color, badge:Bool
    var body: some View {
        if slice.command.hasPrefix("convert") {
            let colors: [String:Color] = ["PDF":.red,"MP4":.purple,"GIF":.pink,"M4A":.orange,"WAV":.orange]
            let label = String(slice.command.dropFirst(7))
            Text(label).font(.system(size:size*0.59,weight:.bold,design:.rounded)).padding(.horizontal,5).padding(.vertical,2).background((badge ? colors[label] ?? .blue : .white).opacity(badge ? 0.5 : 0.13),in:Capsule()).foregroundStyle(color)
        } else if slice.symbol == "viewfinder.circle" {
            ZStack { Image(systemName:"viewfinder"); Circle().stroke(lineWidth:size*0.084).frame(width:size*0.32,height:size*0.32) }.font(.system(size:size,weight:.medium)).foregroundStyle(color)
        } else { Image(systemName:slice.symbol).font(.system(size:size,weight:.medium)).foregroundStyle(color) }
    }
}
