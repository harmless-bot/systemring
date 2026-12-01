import SwiftUI

@MainActor
final class WelcomeNavigation: ObservableObject {
    @Published var step: Int
    init(_ step:Int) { self.step = step }
}

struct WelcomeView: View {
    @ObservedObject var nav: WelcomeNavigation
    @ObservedObject var store: DialStore
    let state: StudioState
    let done: ()->Void
    @StateObject var wheel: WheelSession
    @State private var warm = false
    @State private var started = false
    @State private var seconds = 45
    @State private var targetIndex = 0
    @State private var clock: Task<Void,Never>?
    @AppStorage("welcomeSound") private var sound = true
    @AppStorage("calmMotion") private var calm = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    private let orange = Color(red:0.96,green:0.53,blue:0.31)
    private let titles = ["Welcome to SystemRing","Spin & Flick","Ring Practice","Open at your pointer","Give your apps their own ring","Edge Sliders","Appearance","Global input","Your ring is ready"]
    private let goals = ["Flick to Dark Mode and click","Pick 15 minutes on the Wind-Up Timer","Turn Volume to 55% and click"]
    init(nav:WelcomeNavigation,state:StudioState,done:@escaping ()->Void) {
        self.nav = nav; store = state.store; self.state = state; self.done = done
        _wheel = StateObject(wrappedValue:WheelSession(Catalog.rings()[0],state.store.prefs,engine:state.engine,practice:true))
    }
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:6) {
                ForEach(0..<titles.count,id:\.self) { i in Capsule().fill(i <= nav.step ? orange.opacity(0.55) : .white.opacity(0.07)).frame(width:nav.step == i ? 22 : 7,height:4.5) }
            }.padding(.top,20).padding(.bottom,20).accessibilityLabel("Step \(nav.step+1) of \(titles.count)")
            if nav.step == 1 || nav.step == 2 {
                if nav.step == 1 { gameHeader }
                else {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Practice · Simulated values", systemImage: "graduationcap.fill")
                            .font(.callout.weight(.semibold)).foregroundStyle(orange)
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(wheel.ring.name + " · Practice").font(.system(size: 19, weight: .bold, design: .rounded))
                                Text("Swipe with two fingers or scroll to turn a knob.").foregroundStyle(.secondary)
                            }
                            Spacer()
                            Picker("Backdrop", selection: $warm) {
                                Text("Teal").tag(false)
                                Text("Warm").tag(true)
                            }.labelsHidden().pickerStyle(.segmented).frame(width: 104)
                        }
                    }.padding(.horizontal, 22).padding(.top, 8)
                }
                GeometryReader { geometry in
                    let side = max(1, min(geometry.size.width - 42, geometry.size.height - 12, nav.step == 2 ? 332 : 356))
                    let wheelSide = side * min(0.95, (nav.step == 2 ? 1.03 : 1.15) * store.prefs.ringScale)
                    let gameCover = nav.step == 1 && (!started || seconds == 0 || targetIndex == goals.count)
                    ZStack {
                        if let photo = Self.tide {
                            Image(nsImage: photo).resizable().scaledToFill().hueRotation(.degrees(nav.step == 2 && warm ? 173 : 0))
                                .brightness(wheel.practiceDarkMode ? 0 : 0.12)
                                .overlay(.black.opacity(wheel.simulation.shade))
                                .animation(reduced ? nil : .easeInOut(duration: 0.26), value: wheel.practiceDarkMode)
                        } else { Color(red: 0.035, green: 0.27, blue: 0.31) }
                        WheelView(session: wheel, interactive: !gameCover, stage: StageGlass(surface: nav.step == 2 && warm ? .warm : .tide, size: CGSize(width:side,height:side)))
                            .frame(width:wheelSide,height:wheelSide).blur(radius: gameCover ? 3 : 0).opacity(gameCover ? 0.28 : 1)
                        if gameCover { gameOverlay }
                    }.frame(width:side,height:side)
                        .clipShape(RoundedRectangle(cornerRadius:16))
                        .overlay(RoundedRectangle(cornerRadius:16).stroke(.white.opacity(0.10),lineWidth:0.6).allowsHitTesting(false))
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                }
                if nav.step == 2 {
                    PracticeCommands(wheel: wheel).padding(.horizontal, 22)
                    Text("Let go sets the current knob or runs the selected action. Reset opens a fresh ring.")
                        .font(.callout).foregroundStyle(.secondary).padding(.vertical, 9)
                } else {
                    HStack(spacing:13) {
                        Toggle("Sound",isOn:$sound).toggleStyle(.switch)
                        Toggle("Calm motion",isOn:$calm).toggleStyle(.switch)
                        Spacer()
                        ForEach(Array([("Ice",Color.cyan),("Amber",.orange),("Vermilion",Color(red:1,green:0.34,blue:0.15)),("Mint",.mint),("Graphite",.white)].enumerated()),id:\.offset) { _,entry in
                            Button { store.update { $0.preferences.accent = entry.0 }; wheel.prefs = store.prefs; wheel.objectWillChange.send() } label:{
                                Circle().fill(entry.1).frame(width:15,height:15).padding(2).overlay(Circle().stroke(store.prefs.accent == entry.0 ? entry.1 : .clear,lineWidth:1.8))
                            }.buttonStyle(.plain).accessibilityLabel(entry.0).help(entry.0)
                        }
                    }.controlSize(.small).font(.system(size:12,weight:.medium)).frame(maxWidth:450).padding(.horizontal,24).padding(.vertical,8)
                }
            } else {
                VStack(alignment:.leading,spacing:16) {
                    Image(systemName:["dial.medium","scope","circle.hexagongrid","keyboard","square.grid.2x2","slider.horizontal.3","circle.lefthalf.filled","hand.raised","checkmark.circle"][nav.step]).font(.system(size:38,weight:.light)).foregroundStyle(orange)
                    Text(titles[nav.step]).font(.system(size:26,weight:.bold,design:.rounded))
                    switch nav.step {
                    case 0,8: Text("Hold \(store.prefs.triggerLabel), aim at a slice, then release. Turn a knob with the scroll wheel or a one-finger spin.").foregroundStyle(.secondary)
                    case 3: Picker("Hold to open",selection:state.preference(\.trigger)) { ForEach([("fn","Fn / Globe"),("rightCommand","Right Command"),("rightOption","Right Option"),("controlOption","Control + Option"),("controlCommand","Control + Command"),("option","Option")],id:\.0) { Text($0.1).tag($0.0) } }
                    case 4: ForEach(store.library.rings.filter { ["browser","media","design","code","convert"].contains($0.id) }) { ring in
                        Toggle(ring.name,isOn:Binding(get:{ ring.enabled },set:{ value in var r = ring; r.enabled = value; r.ownLook = value; store.save(r) }))
                    }
                    case 5: Text("Slide one finger along the left trackpad edge for brightness or the right edge for volume.").foregroundStyle(.secondary); Toggle("Enable Edge Sliders",isOn:state.preference(\.edges))
                    case 6:
                        Picker("Theme", selection: state.preference(\.theme)) {
                            ForEach(RingTheme.allCases) { theme in Text(theme.rawValue).tag(theme.rawValue) }
                        }
                    case 7: Text("Practice works immediately. Allow Accessibility to use your ring while another app has focus.").foregroundStyle(.secondary)
                        Button("Open Accessibility Settings") { NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!) }
                    default: EmptyView()
                    }
                }.frame(maxWidth:410,maxHeight:.infinity,alignment:.leading).padding(30)
            }
            Divider()
            HStack {
                Button { nav.step = max(0,nav.step-1) } label:{ Label("Back",systemImage:"chevron.left") }.disabled(nav.step == 0)
                Spacer()
                if nav.step < 2 { Button("Skip to Practice") { nav.step = 2 } }
                Button(nav.step == 8 ? "Open SystemRing" : "Continue") { if nav.step < 8 { nav.step += 1 } else { done() } }.keyboardShortcut(.defaultAction)
            }.controlSize(.large).buttonStyle(.bordered).buttonBorderShape(.capsule).font(.system(size:14,weight:.semibold)).padding(.horizontal,22).padding(.vertical,12)
        }.foregroundStyle(Color(white:0.91)).tint(orange).background(Color(red:0.124,green:0.119,blue:0.119)).environment(\.colorScheme,.dark)
        .onAppear { enter() }.onChange(of:nav.step) { _,_ in enter() }
        .onDisappear { clock?.cancel(); if state.input.practiceSession === wheel { state.input.practiceSession = nil } }
    }
    private var gameHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Spin & Flick").font(.system(size: 22, weight: .bold, design: .rounded))
                Text("Simulated").font(.caption.bold()).foregroundStyle(.secondary)
                Spacer()
                Text(String(format: "%d:%02d", seconds / 60, seconds % 60)).font(.system(size: 22, weight: .bold, design: .rounded)).monospacedDigit()
            }
            HStack {
                Text("Point and click to run or pick. Scroll on a knob, then click to set.")
                Spacer()
                ForEach(0..<goals.count, id: \.self) { i in Circle().fill(i < targetIndex ? orange : .white.opacity(0.18)).frame(width: 5, height: 5) }
            }.font(.callout).foregroundStyle(.secondary)
            HStack {
                Image(systemName: "scope").foregroundStyle(orange)
                Text(goals[min(targetIndex, goals.count - 1)]).fontWeight(.semibold)
                Spacer()
            }.padding(.horizontal, 12).frame(height: 36).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        }.frame(maxWidth: 520).padding(.horizontal, 24)
    }

    private var gameOverlay: some View {
        ZStack {
            Color.black.opacity(0.56)
            VStack(spacing: 10) {
                Text(!started ? "Spin & Flick" : targetIndex == goals.count ? "All three targets cleared" : "Time’s up · \(targetIndex) of 3")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                if !started { Text("Three targets in 45 seconds").foregroundStyle(.secondary) }
                Button(started ? "Play Again" : "Start Game") { start() }
                    .keyboardShortcut(.space, modifiers: []).buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
            }
        }
    }

    private static let tide = Artwork.url("Tide").flatMap(NSImage.init(contentsOf:))
    private func enter() {
        clock?.cancel()
        started = false; seconds = 45; targetIndex = 0
        wheel.prefs = store.prefs; wheel.tutorial = true
        wheel.ringChoices = nav.step == 2 ? store.ringChoices(startingWith: wheel.ring, includeInactive: true) : []
        if nav.step == 1, wheel.ring.id != "everyday" {
            wheel.reset(store.library.rings.first { $0.id == "everyday" } ?? Catalog.rings()[0])
        }
        wheel.closePracticeOnFinish = nav.step == 2
        wheel.resetSimulation()
        if nav.step == 2 { state.input.practiceSession = wheel } else if state.input.practiceSession === wheel { state.input.practiceSession = nil }
        wheel.onFeedback = { var p = store.prefs; if !sound { p.sound = "Silent" }; state.input.feedback.tick(p) }
        wheel.onPractice = { s,value in
            guard nav.step == 1, started, seconds > 0,targetIndex < 3 else { return }
            if (targetIndex == 0 && s.command == "darkMode") || (targetIndex == 1 && s.command == "timer" && value == 15) || (targetIndex == 2 && s.command == "volume" && value == 55) {
                targetIndex += 1; if targetIndex == 3 { clock?.cancel(); state.input.practiceSession = nil }
            }
        }
    }
    private func start() {
        clock?.cancel()
        started = true; seconds = 45; targetIndex = 0; wheel.resetSimulation()
        state.input.practiceSession = wheel
        let end = Date().addingTimeInterval(45)
        clock = Task { @MainActor in
            while !Task.isCancelled,seconds > 0 {
                try? await Task.sleep(nanoseconds:250_000_000)
                guard !Task.isCancelled else { return }; let left = max(0,Int(ceil(end.timeIntervalSinceNow)))
                if left != seconds { seconds = left }
                if left == 0 { state.input.practiceSession = nil }
            }
        }
    }
}
