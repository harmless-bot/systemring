import AppKit
import Carbon
import ApplicationServices
import PadSensor

struct Target {
    let app: NSRunningApplication?
    let screen: NSScreen
    let point: CGPoint
    var bundle: String { app?.bundleIdentifier ?? "" }
    var pid: pid_t { app?.processIdentifier ?? 0 }
    init(app: NSRunningApplication? = NSWorkspace.shared.frontmostApplication, screen: NSScreen? = nil, point: CGPoint = NSEvent.mouseLocation) {
        self.app = app
        self.point = point
        self.screen = screen ?? NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.screens[0]
    }
}

enum MacTools {
    static func run(_ executable: String,_ args: [String]) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: executable); process.arguments = args
            process.standardOutput = pipe; process.standardError = pipe
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let result = String(decoding: data,as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            guard process.terminationStatus == 0 else { throw DialError(result.isEmpty ? "The operation was cancelled or unavailable." : result) }
            return result
        }.value
    }
    static func script(_ body: String,_ args: [String] = []) async throws -> String {
        try await run("/usr/bin/osascript",["-e",body,"--"] + args)
    }
    static func selection() async throws -> [URL] {
        let json = try await run("/usr/bin/osascript",["-l","JavaScript","-e","JSON.stringify(Application('Finder').selection().map(x => x.url()))"])
        let items = try JSONDecoder().decode([String].self,from: Data(json.utf8)).compactMap(URL.init(string:)).filter(\.isFileURL)
        guard !items.isEmpty else { throw DialError("Select one or more files in Finder.") }
        return items
    }
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text,forType: .string)
    }

    static let eventMark: Int64 = 0x4f52424954
    static func key(_ code: UInt16, flags: CGEventFlags = [], target: pid_t = 0) throws {
        guard AXIsProcessTrusted() else { throw DialError("Allow SystemRing in Accessibility to send shortcuts.") }
        let source = CGEventSource(stateID: .combinedSessionState)
        for down in [true,false] {
            guard let event = CGEvent(keyboardEventSource: source,virtualKey: CGKeyCode(code),keyDown: down) else { throw DialError("Couldn’t create a key event.") }
            event.flags = flags; event.setIntegerValueField(.eventSourceUserData,value: eventMark)
            if target > 0 { event.postToPid(target) } else { event.post(tap: .cghidEventTap) }
        }
    }
    static func keyCode(for character: String) throws -> UInt16 {
        let layout = TISCopyCurrentASCIICapableKeyboardLayoutInputSource().takeRetainedValue()
        guard let raw = TISGetInputSourceProperty(layout,kTISPropertyUnicodeKeyLayoutData) else { throw DialError("No keyboard layout is available.") }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
        let keyboard = UnsafeRawPointer(CFDataGetBytePtr(data)!).assumingMemoryBound(to: UCKeyboardLayout.self)
        for key in UInt16(0)..<128 {
            var dead: UInt32 = 0, length = 0, result = [UniChar](repeating: 0,count: 8)
            let err = UCKeyTranslate(keyboard,key,UInt16(kUCKeyActionDisplay),0,UInt32(LMGetKbdType()),OptionBits(kUCKeyTranslateNoDeadKeysMask),&dead,result.count,&length,&result)
            if err == noErr, String(utf16CodeUnits: result,count: length).lowercased() == character.lowercased() { return key }
        }
        throw DialError("“\(character)” is unavailable on this keyboard layout.")
    }
    static func character(_ char: String,_ flags: CGEventFlags,_ pid: pid_t = 0) throws { try key(keyCode(for: char),flags: flags,target: pid) }
    static func ax<T>(_ node: AXUIElement,_ attr: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node,attr as CFString,&value) == .success else { return nil }
        return value as? T
    }
    static func appElement(_ target: Target) throws -> AXUIElement {
        guard AXIsProcessTrusted(),target.pid > 0 else { throw DialError("Allow Accessibility and focus an app window.") }
        let app = AXUIElementCreateApplication(target.pid)
        AXUIElementSetMessagingTimeout(app,0.25)
        return app
    }
    static func window(_ target: Target) throws -> AXUIElement {
        let root = try appElement(target)
        guard let win: AXUIElement = ax(root,kAXFocusedWindowAttribute) else { throw DialError("No focused window.") }
        return win
    }
    static func setAX(_ node: AXUIElement,_ key: String,_ value: CFTypeRef) throws {
        guard AXUIElementSetAttributeValue(node,key as CFString,value) == .success else { throw DialError("This app didn’t accept the window or control change.") }
    }
    static func frame(_ win: AXUIElement) -> CGRect? {
        guard let p: AXValue = ax(win,kAXPositionAttribute), let s: AXValue = ax(win,kAXSizeAttribute) else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p,.cgPoint,&point),AXValueGetValue(s,.cgSize,&size) else { return nil }
        return CGRect(origin: point,size: size)
    }
    static func openMenu(bundle: String,path: [String]) throws {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first, !path.isEmpty,
              let menu: AXUIElement = ax(try appElement(Target(app: app)),kAXMenuBarAttribute) else { throw DialError("Open the app whose menu you selected.") }
        var node = menu
        for title in path {
            var children: [AXUIElement] = ax(node,kAXChildrenAttribute) ?? []
            if children.count == 1, let role: String = ax(children[0],kAXRoleAttribute),role == kAXMenuRole { children = ax(children[0],kAXChildrenAttribute) ?? [] }
            guard let match = children.first(where: { (ax($0,kAXTitleAttribute) as String?) == title }) else { throw DialError("Menu item “\(title)” is unavailable.") }
            node = match
        }
        guard AXUIElementPerformAction(node,kAXPressAction as CFString) == .success else { throw DialError("The menu item is disabled.") }
    }
    static func slider(at point: CGPoint, value: Int? = nil, matching label: String? = nil) throws -> Int {
        guard AXIsProcessTrusted() else { throw DialError("Allow Accessibility to adjust a slider.") }
        var element: AXUIElement?
        AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(),Float(point.x),Float(NSScreen.screens[0].frame.maxY-point.y),&element)
        guard let node = element, let min: NSNumber = ax(node,kAXMinValueAttribute),let max: NSNumber = ax(node,kAXMaxValueAttribute),
              let current: NSNumber = ax(node,kAXValueAttribute),max.doubleValue > min.doubleValue else { throw DialError("Open the ring over an adjustable slider.") }
        if let label {
            let labels = [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute].compactMap { ax(node, $0) as String? }
            guard labels.contains(where: { $0.localizedCaseInsensitiveContains(label) })
            else { throw DialError("Open the ring over a playback speed slider.") }
        }
        let range = max.doubleValue-min.doubleValue
        if let value { try setAX(node,kAXValueAttribute,NSNumber(value: min.doubleValue + range * Double(value)/100)); return value }
        return Int(((current.doubleValue-min.doubleValue)/range*100).rounded())
    }
    static func confirm(_ title: String) -> Bool {
        let a = NSAlert(); a.messageText = title; a.alertStyle = .warning
        a.addButton(withTitle:"Cancel"); a.addButton(withTitle:"Continue")
        return a.runModal() == .alertSecondButtonReturn
    }
}

final class Shade {
    private var panels: [NSPanel] = []
    private var observer: NSObjectProtocol?
    private(set) var room = 0, subZero = 0
    var display: NSScreen?
    private func clear() { panels.forEach { $0.orderOut(nil) }; panels.removeAll() }
    func set(room: Int? = nil, subZero: Int? = nil, screen: NSScreen? = nil) {
        if let room { self.room = room }; if let subZero { self.subZero = subZero; display = screen }
        if self.room > 0 && observer == nil {
            observer = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,object: nil,queue: .main) { [weak self] _ in self?.render() }
        } else if self.room == 0,let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer); self.observer = nil }
        render()
    }
    func render() {
        clear()
        for s in NSScreen.screens {
            for (value,front) in [(room,false),(s == display ? subZero : 0,true)] where value > 0 {
                let panel = NSPanel(contentRect: s.frame,styleMask: [.borderless,.nonactivatingPanel],backing: .buffered,defer: false)
                panel.isOpaque = false; panel.hasShadow = false; panel.ignoresMouseEvents = true
                panel.backgroundColor = .black.withAlphaComponent(CGFloat(value)/100)
                panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
                panel.level = front ? .init(rawValue: NSWindow.Level.popUpMenu.rawValue-1) : .normal
                if !front, let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
                   let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]],
                   let number = list.first(where: { ($0[kCGWindowOwnerPID as String] as? Int32) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 })?[kCGWindowNumber as String] as? Int {
                    panel.order(.below,relativeTo: number)
                } else if front { panel.orderFrontRegardless() } else { panel.orderBack(nil) }
                panels.append(panel)
            }
        }
    }
}

enum Brightness {
    private static let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",RTLD_LAZY)
    static func level(_ screen: NSScreen,_ setting: Int? = nil) throws -> Int {
        guard let lib, let id = screen.deviceDescription[.init("NSScreenNumber")] as? UInt32 else { throw DialError("No adjustable display.") }
        if let setting,let p = dlsym(lib,"DisplayServicesSetBrightness") {
            typealias Write = @convention(c) (UInt32,Float) -> Int32
            if unsafeBitCast(p,to: Write.self)(id,Float(max(0,setting))/100) == 0 { return setting }
        } else if setting == nil,let p = dlsym(lib,"DisplayServicesGetBrightness") {
            typealias Read = @convention(c) (UInt32,UnsafeMutablePointer<Float>) -> Int32
            var v: Float = 0; if unsafeBitCast(p,to: Read.self)(id,&v) == 0 { return Int((v*100).rounded()) }
        }
        throw DialError("This display has no adjustable hardware brightness.")
    }
}
