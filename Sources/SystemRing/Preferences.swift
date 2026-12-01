import SwiftUI
import ApplicationServices

struct PreferencesView: View {
    @ObservedObject var state: StudioState
    @ObservedObject var store: DialStore
    @State private var trusted = AXIsProcessTrusted()
    @State private var replay = false
    @State private var browsingThemes = false
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            Text(state.page.rawValue).font(.system(size:24,weight:.semibold)).padding(.horizontal,22).padding(.top,20)
            Form {
                if state.page == .appearance {
                    Section("Ring") {
                        HStack {
                            pick("Theme", \.theme, RingTheme.allCases.map(\.rawValue))
                            Button("Browse Themes…") { browsingThemes = true }
                        }
                        pick("Style",\.style,["Segmented glass","Floating plates"])
                        pick("Material",\.material,["Glass","Frost","Solid"])
                        pick("Accent",\.accent,["Theme","Ice","Amber","Vermilion","Mint","Graphite","Rose"])
                        Slider(value:state.preference(\.size),in:DialPreferences.sizeRange,step:0.01) {
                            Text("Ring size · \(store.prefs.ringScale, format: .percent.precision(.fractionLength(0)))")
                        }
                        Toggle("Show slice labels",isOn:state.preference(\.labels))
                        transition("Open motion", \.openMotion)
                        transition("Close motion", \.closeMotion)
                        Button("Replay Appearance") { replay = true }
                    }
                } else if state.page == .triggers {
                    Section("Open the ring") {
                        Toggle("Enable SystemRing",isOn:state.preference(\.enabled))
                        Picker("Hold to open",selection:state.preference(\.trigger)) {
                            ForEach([("fn","Fn / Globe"),("rightCommand","Right Command"),("rightOption","Right Option"),("controlOption","Control + Option"),("controlCommand","Control + Command"),("option","Option")],id:\.0) { Text($0.1).tag($0.0) }
                        }
                        Picker("Mouse button",selection:state.preference(\.mouseButton)) { Text("Off").tag(-1); Text("Middle").tag(2); Text("Back").tag(3); Text("Forward").tag(4) }
                        Toggle("Modifier + scroll wheel",isOn:state.preference(\.modifierScroll))
                        ChordRecorder(label:"Toggle shortcut",chord:Binding(get:{ store.prefs.toggle },set:{ c in if let c { store.update { $0.preferences.toggle = c } } }),input:state.input)
                        Toggle("Corner Thumb",isOn:state.preference(\.cornerThumb))
                        if store.prefs.cornerThumb { pick("Trackpad corner",\.corner,["Bottom left","Bottom right","Top left","Top right"]) }
                    }
                    Section("Turn feedback") {
                        pick("Crown sound",\.sound,["Wooden ratchet","Watch crown","Studio encoder","Camera aperture","Soft bubble","Silent"])
                        Toggle("Taptic feedback",isOn:state.preference(\.haptics))
                        Picker("Trackpad detents",selection:state.preference(\.sensitivity)) { Text("Fine · 10°").tag(10.0); Text("Medium · 15°").tag(15.0); Text("Coarse · 24°").tag(24.0) }
                    }
                    Section("Keyboard") {
                        LabeledContent("Aim", value: "Arrows · ⇧ for diagonals")
                        LabeledContent("Turn", value: "+ / −")
                        LabeledContent("Switch rings", value: "Tab / ⇧ Tab")
                        LabeledContent("Commit or cancel", value: "Return / Esc")
                    }
                    ExcludedAppsView(store: store)
                    Section("Edge Sliders") {
                        Toggle("Enable Edge Sliders",isOn:state.preference(\.edges))
                        if store.prefs.edges { edge("Left edge",\.leftEdge); edge("Right edge",\.rightEdge) }
                    }
                } else {
                    Section("Global input") {
                        LabeledContent("Accessibility",value:trusted ? "Allowed" : "Permission needed")
                        Text("Allow SystemRing to open the ring over other apps, send your shortcuts and arrange windows.").font(.callout).foregroundStyle(.secondary)
                        HStack { Button("Open Accessibility Settings") { let key = "AXTrustedCheckOptionPrompt" as CFString
                            _ = AXIsProcessTrustedWithOptions([key:true] as CFDictionary); settings("Privacy_Accessibility") }
                            Button("Check Again") { check() } }
                    }
                    Section("Action permissions") {
                        permission("Automation","Control Finder, media players and System Events.","Privacy_Automation")
                        permission("Screen & System Audio Recording","Capture screenshots, read selected text and adjust per-app audio.","Privacy_ScreenCapture")
                        Toggle("Remember recent text clips",isOn:state.preference(\.recentClips))
                        Text("Recent Clips keeps up to eight text items in memory while enabled.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.formStyle(.grouped)
        }.onAppear { check() }.onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in check() }
        .sheet(isPresented:$replay) { ReplayView(state:state,store:store) }
        .sheet(isPresented:$browsingThemes) { ThemeGallery(state:state,store:store) }
    }
    private func check() { trusted = AXIsProcessTrusted(); state.input.refresh() }
    private func settings(_ section: String) { if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?"+section) { NSWorkspace.shared.open(url) } }
    private func permission(_ title:String,_ help:String,_ section:String) -> some View {
        HStack { VStack(alignment:.leading) { Text(title); Text(help).font(.caption).foregroundStyle(.secondary) }; Spacer(); Button("Open") { settings(section) } }
    }
    private func pick(_ name:String,_ path:WritableKeyPath<DialPreferences,String>,_ items:[String]) -> some View {
        Picker(name,selection:state.preference(path)) { ForEach(items,id:\.self) { Text($0).tag($0) } }
    }
    private func edge(_ name:String,_ path:WritableKeyPath<DialPreferences,String>) -> some View {
        Picker(name,selection:state.preference(path)) { ForEach(["Off","volume","brightness","dimmer","tabs"],id:\.self) { Text(Catalog.names[$0]?.0 ?? "Off").tag($0) } }
    }
    private func transition(_ title: String, _ path: WritableKeyPath<DialPreferences, RingTransition?>) -> some View {
        Picker(title, selection: Binding(get: { store.prefs[keyPath: path] ?? .bloom },
                                         set: { value in store.update { $0.preferences[keyPath: path] = value } })) {
            ForEach(RingTransition.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
    }
}

struct ReplayView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var wheel: WheelSession
    init(state:StudioState,store:DialStore) { _wheel = StateObject(wrappedValue:WheelSession(state.ring,store.prefs,engine:state.engine,practice:true)) }
    var body: some View {
        VStack(spacing:0) {
            ZStack { MountainStage(dark: wheel.practiceDarkMode); WheelView(session:wheel,stage:StageGlass(surface:.mountain,size:CGSize(width:500,height:430))) }.frame(width:500,height:430).clipped()
            HStack {
                Button(wheel.practiceClosed ? "Open ring" : "Close ring") {
                    if wheel.practiceClosed { wheel.reset() } else { wheel.cancel() }
                }.disabled(wheel.closing)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }.padding(12)
        }.onAppear { wheel.closePracticeOnFinish = true }
    }
}
