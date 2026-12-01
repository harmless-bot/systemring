import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class StudioState: ObservableObject {
    enum Page: String,CaseIterable { case practice = "Practice", rings = "Ring Studio", appearance = "Appearance", triggers = "Triggers & Feel", permissions = "Permissions" }
    @Published var page = Page.practice
    @Published var ringID = "everyday"
    var openGame: ()->Void = {}
    let store: DialStore, input: RingInput, engine: ControlEngine
    init(store: DialStore,input: RingInput,engine: ControlEngine) { self.store = store; self.input = input; self.engine = engine }
    var ring: Ring { store.library.rings.first { $0.id == ringID } ?? store.library.rings[0] }
    func preference<T>(_ path: WritableKeyPath<DialPreferences,T>) -> Binding<T> {
        Binding(get:{ self.store.prefs[keyPath:path] },set:{ new in self.store.update { $0.preferences[keyPath:path] = new } })
    }
    func importFile(_ url: URL) {
        do {
            let data = try RingFiles.data(url)
            if url.pathExtension.lowercased() == "systemringbackup" { try store.replace(with:JSONDecoder().decode(Library.self,from:data)); ringID = "everyday" }
            else { let r = try RingFiles.decode(data); store.save(r); ringID = r.id }
            page = .rings
        } catch { store.issue = error.localizedDescription }
    }
    func browseImport(backup: Bool = false) {
        let panel = NSOpenPanel()
        let exts = backup ? ["systemringbackup"] : ["systemring","json"]
        panel.allowedContentTypes = exts.compactMap { UTType(filenameExtension:$0) }; panel.allowsMultipleSelection = false
        if panel.runModal() == .OK,let url = panel.url { importFile(url) }
    }
    func export(backup: Bool = false) {
        let panel = NSSavePanel(), ext = backup ? "systemringbackup" : "systemring"
        panel.allowedContentTypes = [UTType(filenameExtension:ext) ?? .json]
        panel.nameFieldStringValue = (backup ? "SystemRing Backup" : ring.name) + "." + ext
        if panel.runModal() == .OK,let url = panel.url {
            do { let data = try backup ? DialStore.json(store.library) : DialStore.json(ring); try data.write(to:url,options:.atomic) }
            catch { store.issue = error.localizedDescription }
        }
    }
}

struct StudioView: View {
    @ObservedObject var state: StudioState
    @ObservedObject var store: DialStore
    let symbols = ["circle.hexagongrid","circle.grid.2x2","circle.lefthalf.filled","computermouse","hand.raised"]
    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:4) {
                HStack(spacing:9) { Image(systemName:"dial.medium").font(.title2).foregroundStyle(.cyan); Text("SystemRing").font(.system(size:17,weight:.semibold)) }.padding(.bottom,26).padding(.leading,9)
                ForEach(Array(StudioState.Page.allCases.enumerated()),id:\.offset) { i,p in
                    Button { state.page = p } label: {
                        HStack(spacing:9) { Image(systemName:symbols[i]).frame(width:17); Text(p.rawValue); Spacer() }
                            .padding(.horizontal,9).padding(.vertical,8).background(state.page == p ? Color.primary.opacity(0.105) : .clear,in:RoundedRectangle(cornerRadius:7))
                    }.buttonStyle(.plain)
                }
                Spacer()
                Menu {
                    Button("Export Backup…") { state.export(backup:true) }
                    Button("Restore Backup…") { state.browseImport(backup:true) }
                } label: { Label("Library backup",systemImage:"externaldrive") }.menuStyle(.borderlessButton).padding(.horizontal,6)
            }.padding(.horizontal,12).padding(.top,26).padding(.bottom,18).frame(width:167)
            .background(.thinMaterial)
            Divider()
            Group {
                switch state.page {
                case .practice: PracticeView(state:state,store:store)
                case .rings: RingsView(state:state,store:store)
                case .appearance,.triggers,.permissions: PreferencesView(state:state,store:store)
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        }.frame(minWidth:800,minHeight:540)
        .alert("SystemRing",isPresented:Binding(get:{ store.issue != nil },set:{ if !$0 { store.issue = nil } })) { Button("OK") { store.issue = nil } } message: { Text(store.issue ?? "") }
    }
}

struct PracticeView: View {
    @ObservedObject var state: StudioState
    @ObservedObject var store: DialStore
    @StateObject private var wheel: WheelSession
    init(state: StudioState,store: DialStore) {
        self.state = state; self.store = store
        _wheel = StateObject(wrappedValue:WheelSession(state.ring,store.prefs,engine:state.engine,practice:true))
    }
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:14) {
                VStack(alignment:.leading,spacing:2) { Text("Ring Practice").font(.system(size:23,weight:.semibold))
                    Text("Swipe or scroll to turn. Hold ⇧ for fine turns. Pause for quick levels.").foregroundStyle(.secondary).font(.callout) }
                Spacer()
                Button("Spin & Flick") { state.openGame() }

            }.padding(.horizontal,22).padding(.vertical,17)
            ZStack {
                MountainStage(dark: wheel.practiceDarkMode)
                    .overlay(.black.opacity(wheel.simulation.shade))
                GeometryReader { proxy in
                    let d = min(proxy.size.width,proxy.size.height) * min(1.14,store.prefs.ringScale)
                    WheelView(session:wheel,stage:StageGlass(surface:.mountain,size:proxy.size)).frame(width:d,height:d).frame(maxWidth:.infinity,maxHeight:.infinity)
                }

            }.clipped()
            PracticeCommands(wheel: wheel).padding(.horizontal, 20).padding(.top, 9)
            HStack {
                Picker("Ring",selection:$state.ringID) { ForEach(store.library.rings) { r in Text(r.name).tag(r.id) } }.fixedSize()
                Spacer()
                Button("Edit Ring") { state.page = .rings }
                Button("Open at Pointer") { state.input.show(.menu,ring:state.ring) }.disabled(!store.prefs.enabled || BuildIdentity.practiceOnly)
            }.padding(14).padding(.horizontal,7)
        }.onAppear {
            wheel.closePracticeOnFinish = true
            sync()
            wheel.onFeedback = { state.input.feedback.tick(store.prefs) }
            state.input.practiceSession = wheel
        }
        .onDisappear { if state.input.practiceSession === wheel { state.input.practiceSession = nil } }
        .onChange(of: state.ringID) { _, id in
            if wheel.ring.id != id { sync() }
        }
        .onChange(of: wheel.ring.id) { _, id in
            if state.ringID != id { state.ringID = id }
        }
        .onChange(of: store.library) { _, _ in sync() }
    }
    private func sync() {
        wheel.prefs = store.prefs
        wheel.ringChoices = store.ringChoices(startingWith: state.ring, includeInactive: true)
        wheel.reset(state.ring)
    }
}
struct PracticeCommands: View {
    @ObservedObject var wheel: WheelSession
    var body: some View {
        HStack(spacing: 8) {
            Button("Let go") { wheel.commit(release: true) }.disabled(wheel.practiceClosed || wheel.closing)
            Button("Cancel") { wheel.cancel() }.disabled(wheel.practiceClosed || wheel.closing)
            Button { wheel.resetSimulation() } label: { Label("Reset", systemImage: "arrow.counterclockwise") }
            Spacer()
            Text(wheel.practiceResult ?? "Simulated values").lineLimit(1).foregroundStyle(.secondary)
        }.buttonBorderShape(.capsule).controlSize(.regular)
    }
}

struct MountainStage: View {
    var dark = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let photo: NSImage? = {
        guard let url = Artwork.url("Alpine") else { return nil }
        return NSImage(contentsOf:url)
    }()
    var body: some View {
        GeometryReader { box in
            ZStack {
                Color(red:0.38,green:0.53,blue:0.66)
                if let image = Self.photo {
                    Image(nsImage:image).resizable().scaledToFill().saturation(dark ? 0.78 : 0.92)
                        .colorMultiply(dark ? Color(red:0.54,green:0.67,blue:0.90) : .white)
                        .frame(width:box.size.width,height:box.size.height).clipped()
                }
                LinearGradient(colors:[Color(red:0.015,green:0.06,blue:0.18).opacity(0.79),Color(red:0.017,green:0.075,blue:0.16).opacity(0.38),Color(red:0.012,green:0.045,blue:0.08).opacity(0.69)],startPoint:.top,endPoint:.bottom)
                    .opacity(dark ? 1 : 0.15)
            }
        }.animation(reduceMotion ? nil : .easeInOut(duration: 0.26), value: dark).accessibilityHidden(true)
    }
}

struct RingsView: View {
    @ObservedObject var state: StudioState
    @ObservedObject var store: DialStore
    @State private var editing: Int?
    @State private var name = ""
    @State private var apps = ""
    static let directions = ["Top","Upper right","Right","Lower right","Bottom","Lower left","Left","Upper left"]
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack { Text("Ring Studio").font(.system(size:24,weight:.semibold)); Spacer()
                Menu { Button("New Ring") { duplicate(blank:true) }; Button("Duplicate Ring") { duplicate(blank:false) }
                    Button("Import Ring…") { state.browseImport() }; Button("Export This Ring…") { state.export() }
                    Divider()
                    if Catalog.rings().contains(where:{ $0.id == state.ringID }) {
                        Button("Restore Default Layout…") { if MacTools.confirm("Restore the default \(state.ring.name) ring?"),let r = Catalog.rings().first(where:{ $0.id == state.ringID }) { store.save(r); sync() } }
                    } else { Button("Delete Ring…") { let id = state.ringID; if MacTools.confirm("Delete \(state.ring.name)?") { state.ringID = "everyday"; store.update { $0.rings.removeAll { $0.id == id }; if $0.preferences.defaultRing == id { $0.preferences.defaultRing = "everyday" } }; sync() } } }
                } label: { Image(systemName:"ellipsis.circle") }.fixedSize().accessibilityLabel("Manage rings")
            }
            HStack { Picker("Ring",selection:$state.ringID) { ForEach(store.library.rings) { Text($0.name).tag($0.id) } }.labelsHidden()
                Button { duplicate(blank:true) } label:{ Image(systemName:"plus") }.accessibilityLabel("New ring")
                Spacer(); Button("Practice") { state.page = .practice }
            }
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    HStack { TextField("Ring name",text:$name).onSubmit { change { $0.name = name } }; Button("Rename") { change { $0.name = name } }.disabled(name.isEmpty || name == state.ring.name) }
                    LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:8) {
                        ForEach(Array(state.ring.slots.enumerated()),id:\.offset) { i,s in
                            Button { editing = i } label: {
                                HStack(spacing:12) { Image(systemName:s.symbol).font(.title3).frame(width:28).foregroundStyle(.cyan)
                                    VStack(alignment:.leading,spacing:2) { Text(Self.directions[i]).font(.caption).foregroundStyle(.secondary); Text(s.title).font(.system(size:13,weight:.medium)) }
                                    Spacer(); Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.tertiary)
                                }.padding(10).background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:8))
                            }.buttonStyle(.plain).draggable(String(i)).dropDestination(for:String.self) { values,_ in
                                guard let text = values.first,let j = Int(text),(0..<8).contains(j),j != i else { return false }
                                change { $0.slots.swapAt(i,j) }; return true
                            }
                        }
                    }
                    HStack { Label("Center knob",systemImage:"dial.medium"); Spacer()
                        Menu(state.ring.center.title) {
                            ForEach(Catalog.sections[0].1,id:\.0) { row in Button(row.1) { change { $0.center = Catalog.tool(row.0) } } }
                            ForEach(state.ring.slots.filter { $0.kind == .customKnob }) { s in Button(s.title) { change { $0.center = s.fresh() } } }
                        }.fixedSize()
                    }
                    Divider()
                    if state.ring.id != "everyday" {
                        Toggle("Use this ring in assigned apps",isOn:Binding(get:{ state.ring.enabled },set:{ v in change { $0.enabled = v } }))
                        HStack { TextField("App bundle IDs, separated by commas",text:$apps).onSubmit { assign() }; Button("Save Apps") { assign() }; Button { chooseApp() } label:{ Image(systemName:"plus.app") }.accessibilityLabel("Choose application") }
                    }
                    if ["browser","media","design","code","convert"].contains(state.ring.family) {
                        Toggle("Own Look",isOn:Binding(get:{ state.ring.ownLook },set:{ v in change { $0.ownLook = v } }))
                    }
                    Picker("Default ring",selection:state.preference(\.defaultRing)) { ForEach(store.library.rings) { Text($0.name).tag($0.id) } }
                }.padding(.trailing,3)
            }
        }.padding(22).onAppear { sync() }.onChange(of:state.ringID) { _,_ in sync() }
            .sheet(isPresented:Binding(get:{ editing != nil },set:{ if !$0 { editing = nil } })) {
                if let i = editing { SliceEditor(initial:state.ring.slots[i],title:Self.directions[i],input:state.input) { s in change { $0.slots[i] = s }; editing = nil } }
            }
    }
    private func change(_ f: (inout Ring)->Void) { var r = state.ring; f(&r); store.save(r) }
    private func sync() { name = state.ring.name; apps = state.ring.apps.joined(separator:", ") }
    private func assign() { change { $0.apps = apps.components(separatedBy:",").map { $0.trimmingCharacters(in:.whitespacesAndNewlines) }.filter { !$0.isEmpty } } }
    private func chooseApp() {
        let p = NSOpenPanel(); p.allowedContentTypes = [.application]; p.directoryURL = URL(fileURLWithPath:"/Applications")
        if p.runModal() == .OK,let url = p.url,let id = Bundle(url:url)?.bundleIdentifier {
            var list = state.ring.apps; if !list.contains(id) { list.append(id) }; change { $0.apps = list }; sync()
        }
    }
    private func duplicate(blank: Bool) {
        var r = blank ? Catalog.rings()[0] : state.ring
        r.id = UUID().uuidString; r.name = blank ? "Untitled Ring" : r.name + " Copy"; r.enabled = false; r.apps = []
        if blank { r.slots = (0..<8).map { _ in Slice(kind:.empty,title:"Empty",symbol:"circle.dotted") }; r.family = "custom" }
        store.save(r); state.ringID = r.id; sync()
    }
}
