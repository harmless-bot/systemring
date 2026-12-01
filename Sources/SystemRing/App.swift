import AppKit
import SwiftUI
import Combine
import CoreAudio

@main
enum SystemRingApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate; app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    let store = DialStore(), engine = ControlEngine()
    lazy var input = RingInput(store:store,engine:engine)
    lazy var studio = StudioState(store:store,input:input,engine:engine)
    var item: NSStatusItem!, window: NSWindow?, hud: NSPanel?, hideHUD: Task<Void,Never>?
    var changes: AnyCancellable?, observers: [NSObjectProtocol] = []
    var welcome: NSWindow?, welcomeNav: WelcomeNavigation?
    private var outputWatch = SoundDevice.address(kAudioHardwarePropertyDefaultOutputDevice)
    private var outputListener: AudioObjectPropertyListenerBlock?
    private var menuActions: [() -> Void] = []
    private let menu = NSMenu()
    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName:"dial.medium",accessibilityDescription:"SystemRing")
        item.button?.imagePosition = .imageLeading; item.button?.toolTip = "SystemRing"
        item.menu = menu; menu.delegate = self
        engine.notice = { [weak self] text in self?.notify(text) }; engine.runtimeChanged = { [weak self] in self?.refreshStatus() }
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName:NSWorkspace.didWakeNotification,object:nil,queue:.main) { [weak self] _ in MainActor.assumeIsolated { self?.input.wake() } })
        observers.append(center.addObserver(forName:NSWorkspace.willSleepNotification,object:nil,queue:.main) { [weak self] _ in MainActor.assumeIsolated { self?.input.close(); self?.engine.resetAudio() } })
        observers.append(center.addObserver(forName:NSWorkspace.didActivateApplicationNotification,object:nil,queue:.main) { [weak self] n in
            MainActor.assumeIsolated {
                guard let self, let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                self.input.frontApplicationChanged(app)
                if app.activationPolicy == .regular { self.engine.appActivated(app) }
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName:NSApplication.didChangeScreenParametersNotification,object:nil,queue:.main) { [weak self] _ in MainActor.assumeIsolated { self?.input.wake() } })
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _,_ in MainActor.assumeIsolated { self?.engine.resetAudio() } }
        if AudioObjectAddPropertyListenerBlock(SoundDevice.system,&outputWatch,.main,listener) == noErr { outputListener = listener }
        changes = store.$library.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.input.refresh(); self?.refreshStatus() } }
        if let app = NSWorkspace.shared.frontmostApplication, app.activationPolicy == .regular { engine.appActivated(app) }
        input.refresh(); refreshStatus()
        studio.openGame = { [weak self] in self?.showWelcome() }
        if CommandLine.arguments.contains("--practice") { showStudio(.practice) }
        else if !UserDefaults.standard.bool(forKey:"completedWelcome") || CommandLine.arguments.contains("--welcome") { showWelcome() }
    }
    func showWelcome() {
        input.close()
        window?.close()
        if welcome == nil {
            let nav = WelcomeNavigation(1)
            let w = NSWindow(contentRect:CGRect(x:0,y:0,width:700,height:624),styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
            w.title = "Welcome to SystemRing"; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true
            w.backgroundColor = NSColor(srgbRed:0.124,green:0.119,blue:0.119,alpha:1); w.appearance = NSAppearance(named:.darkAqua)
            w.isReleasedWhenClosed = false; w.delegate = self
            w.contentView = NSHostingView(rootView:WelcomeView(nav:nav,state:studio) { [weak self] in
                UserDefaults.standard.set(true,forKey:"completedWelcome"); self?.welcome?.close(); self?.showStudio(.practice)
            })
            w.center(); welcome = w; welcomeNav = nav
        } else { welcomeNav?.step = 1 }
        NSApp.activate(ignoringOtherApps:true); welcome?.makeKeyAndOrderFront(nil)
    }
    func applicationDidResignActive(_ n:Notification) { input.configurePad() }
    func applicationDidBecomeActive(_ n: Notification) { if item != nil { input.refresh() } }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows:Bool) -> Bool { showStudio(.practice); return true }
    func application(_ sender:NSApplication,open urls:[URL]) { showStudio(.rings); urls.forEach(studio.importFile) }
    func applicationWillTerminate(_ n:Notification) {
        input.stop(); engine.tearDown()
        for o in observers { NSWorkspace.shared.notificationCenter.removeObserver(o); NotificationCenter.default.removeObserver(o) }
        if let outputListener { AudioObjectRemovePropertyListenerBlock(SoundDevice.system,&outputWatch,.main,outputListener) }
    }
    func refreshStatus() { item?.button?.title = engine.seconds > 0 ? " " + engine.remaining : ""; item?.button?.appearsDisabled = !store.prefs.enabled }
    func showStudio(_ page:StudioState.Page) {
        input.close(); welcome?.close(); studio.page = page
        if window == nil {
            let w = NSWindow(contentRect:CGRect(x:0,y:0,width:940,height:650),styleMask:[.titled,.closable,.resizable,.miniaturizable,.fullSizeContentView],backing:.buffered,defer:false)
            w.title = "SystemRing"; w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden
            w.contentView = NSHostingView(rootView:StudioView(state:studio,store:store).padding(.top,22))
            w.minSize = CGSize(width:820,height:595); w.isReleasedWhenClosed = false; w.delegate = self
            w.setFrameAutosaveName("SystemRingStudio"); if !w.setFrameUsingName("SystemRingStudio") { w.center() }; window = w
        }
        NSApp.activate(ignoringOtherApps:true); window?.makeKeyAndOrderFront(nil)
    }
    func windowWillClose(_ notification:Notification) {
        guard let w = notification.object as? NSWindow else { return }
        input.practiceSession = nil
        w.contentView = nil
        if w === window { window = nil }
        if w === welcome { welcome = nil; welcomeNav = nil }
    }
    func menuNeedsUpdate(_ m:NSMenu) {
        menu.removeAllItems(); menuActions.removeAll()
        func row(_ text:String,_ symbol:String? = nil,_ action:@escaping ()->Void) {
            let it = NSMenuItem(title:text,action:#selector(performRow(_:)),keyEquivalent:"")
            it.tag = menuActions.count; menuActions.append(action); it.target = self
            if let symbol { it.image = NSImage(systemSymbolName:symbol,accessibilityDescription:nil) }
            menu.addItem(it)
        }
        func heading(_ s:String) { menu.addItem(.sectionHeader(title:s)) }
        if BuildIdentity.practiceOnly { heading("Practice only") }
        else if !store.prefs.enabled { heading("SystemRing is paused") }
        else if input.excludedFrontApp { heading("Automatic triggers paused for this app") }
        else { heading(input.monitoring ? "Ready · Hold \(store.prefs.triggerLabel)" : "Global input needs Accessibility") }
        row(store.prefs.enabled ? "Pause SystemRing" : "Resume SystemRing","power") { self.store.update { $0.preferences.enabled.toggle() } }
        if !input.monitoring && store.prefs.enabled { row("Input Permissions…","hand.raised") { self.showStudio(.permissions) } }
        menu.addItem(.separator())
        if !BuildIdentity.practiceOnly { row("Open Ring at Pointer","dial.medium") { self.input.show(.menu) } }
        row("Ring Practice…","circle.hexagongrid") { self.showStudio(.practice) }
        row("Spin & Flick…","timer") { self.showWelcome() }
        row("Edit Rings…","circle.grid.2x2") { self.showStudio(.rings) }
        row("Appearance…","circle.lefthalf.filled") { self.showStudio(.appearance) }
        row("Triggers & Feel…","computermouse") { self.showStudio(.triggers) }
        row(store.prefs.edges ? "Turn Edge Sliders Off" : "Turn Edge Sliders On","slider.horizontal.3") { self.store.update { $0.preferences.edges.toggle() } }
        menu.addItem(.separator()); heading("Focus timers")
        row("Start 25-Minute Focus", "timer") { self.engine.start(.focus) }
        row("Start 5-Minute Break", "cup.and.saucer") { self.engine.start(.shortBreak) }
        if engine.seconds > 0 || engine.keepingAwake || engine.shade.room > 0 || engine.shade.subZero > 0 {
            menu.addItem(.separator()); heading("Running")
            if engine.seconds > 0 {
                row("\(engine.paused ? "Resume" : "Pause") \(engine.timerTitle) · \(engine.remaining)", "timer") { self.engine.pauseTimer() }
                row("Cancel \(engine.timerTitle)") { self.engine.wind(0) }
            }
            if engine.keepingAwake { row("Stop Keeping Awake","cup.and.saucer") { self.engine.setAwake(0) } }
            if engine.shade.room > 0 { row("Clear Room Dimmer · \(engine.shade.room)%","lightbulb") { self.engine.shade.set(room:0) } }
            if engine.shade.subZero > 0 { row("Clear Sub-Zero · −\(engine.shade.subZero)%","sun.max") { self.engine.shade.set(subZero:0) } }
        }
        menu.addItem(.separator())
        row("Quit SystemRing") { NSApp.terminate(nil) }
    }
    @objc private func performRow(_ sender:NSMenuItem) {
        guard menuActions.indices.contains(sender.tag) else { return }
        let action = menuActions[sender.tag]; DispatchQueue.main.async { action() }
    }
    func notify(_ text:String) {
        hideHUD?.cancel()
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.screens[0]
        let w = hud ?? NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.ignoresMouseEvents = true; w.level = .popUpMenu
        w.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
        let root = Text(text).font(.system(size:14,weight:.medium)).multilineTextAlignment(.center).padding(.horizontal,16).padding(.vertical,10).background(.regularMaterial,in:RoundedRectangle(cornerRadius:13))
        let host = NSHostingView(rootView:root); w.contentView = host
        let size = host.fittingSize, width = min(440,max(120,size.width))
        let rect = CGRect(x:screen.visibleFrame.midX-width/2,y:screen.visibleFrame.minY+42,width:width,height:max(42,ceil(size.width/width)*size.height))
        w.setFrame(rect,display:true); w.orderFrontRegardless(); hud = w
        hideHUD = Task { [weak self] in try? await Task.sleep(nanoseconds:2_700_000_000); if !Task.isCancelled { self?.hud?.orderOut(nil) } }
    }
}

extension DialPreferences {
    var triggerLabel:String { ["fn":"Fn","rightCommand":"Right ⌘","rightOption":"Right ⌥","controlOption":"⌃⌥","controlCommand":"⌃⌘","option":"⌥"][trigger] ?? trigger }
}
