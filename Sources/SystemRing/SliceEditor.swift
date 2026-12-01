import SwiftUI
import UniformTypeIdentifiers

struct SliceEditor: View {
    @Environment(\.dismiss) var dismiss
    @State var draft: Slice
    @State private var query = ""
    @State private var nested: Int?
    @State private var category = "All"
    @State private var customLevels: Bool
    @State private var levelsText: String
    var heading: String, input: RingInput, child: Bool, save: (Slice)->Void
    init(initial:Slice,title:String,input:RingInput,child:Bool = false,save:@escaping (Slice)->Void) {
        _draft = State(initialValue: initial)
        _customLevels = State(initialValue: initial.quickLevels != nil)
        _levelsText = State(initialValue: initial.availableStops.map(String.init).joined(separator: ", "))
        heading = title; self.input = input; self.child = child; self.save = save
    }
    private let kindNames: [SliceKind:String] = [.tool:"Built-in tool",.group:"Group",.customKnob:"Custom knob",.keys:"Keystroke",.app:"App",.link:"Link",.folder:"Folder",.shortcut:"Apple Shortcut",.menu:"App menu command",.scene:"Scene",.smart:"Smart group",.empty:"Empty"]
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            Text(heading).font(.title2.bold())
            Picker("Type",selection:Binding(get:{ draft.kind },set:{ type in replace(type) })) {
                ForEach(SliceKind.allCases.filter { !child || ![.group,.scene,.smart].contains($0) },id:\.self) { Text(kindNames[$0]!).tag($0) }
            }
            if draft.kind == .tool {
                HStack { TextField("Search tools",text:$query); Picker("Category",selection:$category) { Text("All").tag("All"); ForEach(Catalog.sections,id:\.0) { Text($0.0).tag($0.0) } }.labelsHidden().fixedSize() }
                List { ForEach(Catalog.sections.filter { category == "All" || category == $0.0 },id:\.0) { section in
                    let rows = section.1.filter { query.isEmpty || $0.1.localizedCaseInsensitiveContains(query) || $0.0.localizedCaseInsensitiveContains(query) }
                    if !rows.isEmpty { Section(section.0) { ForEach(rows,id:\.0) { row in
                        Button { draft = Catalog.tool(row.0) } label: { HStack { Label(row.1,systemImage:row.2); Spacer(); if draft.command==row.0 { Image(systemName:"checkmark").foregroundStyle(.tint) } }.contentShape(Rectangle()) }.buttonStyle(.plain)
                    } } }
                } }.frame(minHeight:140)
            }
            if draft.kind != .empty {
                TextField("Slice title",text:$draft.title)
                TextField("SF Symbol",text:$draft.symbol)
            }
            if draft.isKnob {
                Toggle("Use custom quick levels", isOn: $customLevels)
                if customLevels {
                    TextField("Quick levels", text: $levelsText, prompt: Text("25, 50, 75"))
                    Text("Up to 8 between \(draft.bounds.lowerBound) and \(draft.bounds.upperBound). Leave empty to hide quick levels.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            switch draft.kind {
            case .keys: ChordRecorder(label:"Shortcut",chord:$draft.press,input:input)
            case .customKnob:
                ChordRecorder(label:"Turn left",chord:$draft.decrease,input:input)
                ChordRecorder(label:"Turn right",chord:$draft.increase,input:input)
                ChordRecorder(label:"Press",chord:$draft.press,input:input)
            case .group,.scene:
                List { ForEach(Array(draft.children.enumerated()),id:\.element.id) { i,s in
                    HStack { Button(s.title) { nested = i }.buttonStyle(.link); Spacer()
                        if draft.kind == .scene && s.isKnob { TextField("Level",value:Binding(get:{ draft.children[i].level ?? 0 },set:{ draft.children[i].level = $0 }),format:.number).frame(width:52) }
                        Button { if i > 0 { draft.children.swapAt(i,i-1) } } label:{ Image(systemName:"chevron.up") }.disabled(i==0)
                        Button { draft.children.remove(at:i) } label:{ Image(systemName:"minus") }
                    }
                } }.frame(minHeight:105)
                Button(draft.kind == .group ? "Add Tool" : "Add Step") { draft.children.append(Catalog.tool("volume")); nested = draft.children.count-1 }.disabled(draft.children.count >= (draft.kind == .group ? 8 : 4))
            case .smart:
                Picker("List",selection:$draft.command) { ForEach([("outputs","Sound Outputs"),("audioApps","Audio Apps"),("apps","Running Apps"),("recentApps","Recent Apps"),("clips","Recent Clips")],id:\.0) { Text($0.1).tag($0.0) } }
            case .app,.folder,.link,.shortcut,.menu:
                if draft.kind == .menu { TextField("Application bundle ID",text:$draft.command) }
                HStack { TextField(draft.kind == .app ? "Application bundle ID" : draft.kind == .folder ? "Folder path" : draft.kind == .link ? "URL" : draft.kind == .shortcut ? "Shortcut name" : "Menu > Submenu > Command",text:$draft.argument)
                    if draft.kind == .folder || draft.kind == .app { Button("Choose…") { choose() } }
                }
            default: EmptyView()
            }
            Spacer(minLength:0)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save Slice") {
                    draft.quickLevels = draft.isKnob && customLevels ? parsedLevels : nil
                    save(draft)
                    dismiss()
                }.keyboardShortcut(.defaultAction).disabled(invalid)
            }
        }.padding(20).frame(width:470,height:draft.kind == .tool ? 560 : 430)
            .onChange(of: draft.id) { _, _ in
                customLevels = draft.quickLevels != nil
                levelsText = draft.availableStops.map(String.init).joined(separator: ", ")
            }
            .sheet(isPresented:Binding(get:{ nested != nil },set:{ if !$0 { nested = nil } })) {
                if let i = nested,draft.children.indices.contains(i) { SliceEditor(initial:draft.children[i],title:"Tool \(i+1)",input:input,child:true) { s in draft.children[i] = s; if draft.kind == .scene && s.isKnob { draft.children[i].level = s.level ?? 50 }; nested = nil } }
            }
    }
    var invalid: Bool {
        draft.title.trimmingCharacters(in:.whitespaces).isEmpty ||
        (draft.isKnob && customLevels && parsedLevels == nil) ||
        (draft.kind == .keys && draft.press == nil) || (draft.kind == .customKnob && (draft.increase == nil || draft.decrease == nil)) ||
        ([.group,.scene].contains(draft.kind) && draft.children.isEmpty) ||
        ([.app,.folder,.link,.shortcut,.menu].contains(draft.kind) && draft.argument.isEmpty)
    }
    private var parsedLevels: [Int]? {
        if levelsText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return [] }
        let tokens = levelsText.split(separator: ",", omittingEmptySubsequences: false)
        let levels = tokens.compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        guard tokens.count == levels.count, levels.count <= 8, Set(levels).count == levels.count,
              levels.allSatisfy(draft.bounds.contains) else { return nil }
        return levels
    }
    private func replace(_ kind: SliceKind) {
        if kind == .tool { draft = Catalog.tool("volume"); return }
        let icons: [SliceKind:String] = [.group:"square.grid.2x2",.smart:"rectangle.3.group",.app:"app",.menu:"menubar.rectangle",.scene:"play.rectangle.on.rectangle",.customKnob:"dial.medium",.keys:"keyboard",.link:"link",.shortcut:"square.2.layers.3d",.folder:"folder",.empty:"circle.dotted"]
        draft = Slice(kind:kind,title:kindNames[kind]!,symbol:icons[kind]!,command:kind == .smart ? "outputs" : "")
    }
    private func choose() {
        let p = NSOpenPanel(); p.canChooseDirectories = draft.kind == .folder; p.canChooseFiles = draft.kind == .app
        if draft.kind == .app { p.allowedContentTypes = [.application]; p.directoryURL = URL(fileURLWithPath:"/Applications") }
        if p.runModal() == .OK,let url = p.url { draft.argument = draft.kind == .folder ? url.path : Bundle(url:url)?.bundleIdentifier ?? ""; draft.title = url.deletingPathExtension().lastPathComponent }
    }
}

struct ChordRecorder: View {
    let label: String; @Binding var chord: Chord?; let input: RingInput
    @State private var monitor: Any?
    var body: some View {
        HStack { Text(label); Spacer()
            Button(monitor != nil ? "Press a shortcut…" : chord.map(Self.string) ?? "Record…") {
                if monitor != nil { stop(); return }; input.recording = true
                monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { e in
                    if e.keyCode != 53 { chord = Chord(keyCode:e.keyCode,modifiers:UInt64(e.modifierFlags.intersection([.command,.shift,.control,.option]).rawValue)) }
                    stop(); return nil
                }
            }
        }.onDisappear { stop() }
    }
    private func stop() { if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }; input.recording = false }
    static func string(_ c: Chord) -> String {
        let flags = c.flags
        let name: String
        switch c.keyCode { case 49:name = "Space"; case 36:name = "Return"; case 48:name = "Tab"; case 123:name = "←"; case 124:name = "→"; case 125:name = "↓"; case 126:name = "↑"
        default:name = (Array("abcdefghijklmnopqrstuvwxyz0123456789[]-=,. /").first { (try? MacTools.keyCode(for:String($0))) == c.keyCode }.map { String($0).uppercased() }) ?? "Key \(c.keyCode)" }
        return (flags.contains(.maskControl) ? "⌃" : "")+(flags.contains(.maskAlternate) ? "⌥" : "")+(flags.contains(.maskShift) ? "⇧" : "")+(flags.contains(.maskCommand) ? "⌘" : "")+name
    }
}
