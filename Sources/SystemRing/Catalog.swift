import Foundation

struct KnobRange {
    var bounds: ClosedRange<Int>
    var unit: String
    var stops: [Int]
    var step = 1
}

enum Catalog {
    static let knobs: [String: KnobRange] = [
        "volume": .init(bounds: 0...100, unit: "%", stops: [0,25,50,100]),
        "micGain": .init(bounds: 0...100, unit: "%", stops: [0,25,50,100]),
        "brightness": .init(bounds: -80...100, unit: "%", stops: [-40,25,50,100]),
        "dimmer": .init(bounds: 0...90, unit: "%", stops: [0,30,60,90]),
        "timer": .init(bounds: 0...240, unit: "m", stops: [5,15,25,45]),
        "tabs": .init(bounds: -999...999, unit: "", stops: []),
        "undo": .init(bounds: -999...999, unit: "", stops: []),
        "zoom": .init(bounds: -999...999, unit: "", stops: []),
        "scrub": .init(bounds: -999...999, unit: "s", stops: [], step: 5),
        "brush": .init(bounds: 1...999, unit: "", stops: []),
        "awakeDial": .init(bounds: 0...120, unit: "m", stops: [0,15,30,60], step: 15),
        "warmth": .init(bounds: 0...100, unit: "%", stops: [0,25,50,100]),
        "backlight": .init(bounds: 0...100, unit: "%", stops: [0,25,50,100]),
        "speed": .init(bounds: 50...300, unit: "%", stops: [50,100,150,200], step: 25),
        "windowScale": .init(bounds: 30...100, unit: "%", stops: [60,80,100], step: 5),
        "slider": .init(bounds: 0...100, unit: "%", stops: []),
        "windows": .init(bounds: -999...999, unit: "", stops: [])
    ]

    // Stable identifiers are saved in local rings and resolve through the same dispatch table in every context.
    static let sections: [(String, [(String, String, String)])] = [
        ("Knobs", [
            ("volume","Volume","speaker.wave.2"),("micGain","Mic Gain","microphone"),("brightness","Brightness","sun.max"),
            ("dimmer","Room Dimmer","lightbulb"),("timer","Wind-Up Timer","timer"),("tabs","Tab Rolodex","square.on.square"),
            ("undo","Undo / Redo","arrow.uturn.backward"),("zoom","Zoom","magnifyingglass"),("scrub","Video Scrub","goforward.5"),
            ("brush","Brush Size","paintbrush.pointed"),("awakeDial","Keep Awake Timer","cup.and.saucer"),("warmth","Screen Warmth","sun.haze"),
            ("backlight","Keyboard Backlight","light.max"),("speed","Playback Speed","speedometer"),("windowScale","Window Scale","rectangle.expand.vertical"),
            ("slider","Dial Any Slider","slider.horizontal.3"),("windows","Window Switcher","macwindow.on.rectangle")]),
        ("Appearance", [("darkMode","Dark Mode","moon"),("dock","Dock Hiding","dock.rectangle"),("menuBar","Menu Bar Hiding","menubar.rectangle"),
             ("desktopIcons","Hide Desktop Icons","desktopcomputer")]),
        ("Display", [("nightShift","Night Shift","moon.stars"),("trueTone","True Tone","sun.horizon"),("color","Pick Color","eyedropper")]),
        ("Sound & Power", [("micMute","Mic mute","mic.slash"),("mute","Mute Sound","speaker.slash"),("panicMute","Panic Mute","speaker.slash.fill"),
            ("nextOutput","Next Sound Output","hifispeaker.2"),("lock","Lock Screen","lock"),("awake","Keep Awake","cup.and.saucer"),
            ("sleep","Sleep","powersleep"),("displaySleep","Sleep Displays","display"),("screenSaver","Screen Saver","sparkles.rectangle.stack"),
            ("restart","Restart","restart"),("shutDown","Shut Down","power")]),
        ("Windows", [("mission","Mission Control","rectangle.3.group"),("expose","App Exposé","macwindow.on.rectangle"),("desktop","Show Desktop","desktopcomputer"),
            ("hideOthers","Hide Others","eye.slash"),("unhide","Unhide All Apps","eye"),("previousApp","Previous App","arrow.uturn.left"),
            ("minimize","Minimize","minus.square"),("fullScreen","Full Screen","arrow.up.left.and.arrow.down.right"),
            ("snapLeft","Left Half","rectangle.lefthalf.filled"),("snapRight","Right Half","rectangle.righthalf.filled"),
            ("snapTop","Top Half","rectangle.tophalf.filled"),("snapBottom","Bottom Half","rectangle.bottomhalf.filled"),
            ("maximize","Maximize","arrow.up.left.and.down.right.magnifyingglass"),("center","Center Window","rectangle.center.inset.filled"),
            ("nextDisplay","Move Window to Next Display","display.2"),
            ("restoreWindow","Restore Window Position","arrow.uturn.backward.square"),
            ("quit","Quit App","xmark.app"),("quitAll","Quit All Apps","xmark.square.stack"),("forceQuit","Force Quit…","exclamationmark.octagon")]),
        ("Files & Finder", [("hidden","Hidden Files","eye.slash"),("copyPath","Copy File Path","point.topleft.down.to.point.bottomright.curvepath"),
            ("copyName","Copy File Name","character.cursor.ibeam"),("reveal","Reveal in Finder","folder.badge.magnifyingglass"),("terminal","Terminal Here","terminal"),
            ("grabText","Grab Text","text.viewfinder"),("plainPaste","Paste as Plain Text","text.clipboard"),("emptyClipboard","Empty Clipboard","clipboard"),
            ("eject","Eject External Drives","eject"),("trash","Empty Trash","trash")]),
        ("Convert", ["JPG","PNG","PDF","HEIC","MP4","GIF","M4A","WAV","AVIF"].map { ("convert" + $0, $0, "document") }),
        ("Browser", [("newTab","New Tab","plus.square.on.square"),("closeTab","Close Tab","xmark.square"),("reopenTab","Reopen Tab","arrow.counterclockwise"),
            ("reload","Reload Page","arrow.clockwise"),("address","Address Bar","text.magnifyingglass"),("back","Back","chevron.left"),("forward","Forward","chevron.right")]),
        ("Media", [("play","Play / Pause","playpause"),("next","Next","forward.end"),("previous","Previous","backward.end"),("player","Show Player","music.note")]),
        ("Focus", [("focusSession","Start 25-Minute Focus","timer"),
            ("shortBreak","Start 5-Minute Break","cup.and.saucer"),
            ("screenshot","Screenshot","camera.viewfinder"),("screenClip","Screenshot to Clipboard","clipboard"),("notification","Notification Center","bell"),
            ("clean","Clean Mode","sparkles"),("captureWindow","Capture Window","macwindow"),("captureArea","Capture Area","crop"),("captureDisplay","Capture Display","display")]),
        ("Connections", [("wifi","Wi-Fi","wifi"),("airdrop","AirDrop","airplayaudio")]),
        ("Editor", [("run","Run","play"),("build","Build","hammer")])
    ]
    static let names = Dictionary(uniqueKeysWithValues: sections.flatMap(\.1).map { ($0.0, ($0.1, $0.2)) })
    static func tool(_ id: String) -> Slice {
        let entry = names[id]!
        return Slice(kind: .tool, title: entry.0, symbol: entry.1, command: id)
    }
    static func windowGroup() -> Slice { .group("Snap Window", "rectangle.split.2x1", ["snapLeft","snapRight","snapTop","snapBottom","maximize","center"].map(tool)) }
    static func rings() -> [Ring] {
        let capture = Slice.group("Capture", "viewfinder.circle", ["captureDisplay","captureArea","captureWindow","screenClip"].map(tool))
        let everyday = Ring(id: "everyday", name: "Everyday", slots: [tool("volume"),tool("brightness"),tool("dimmer"),tool("timer"),tool("micMute"),capture,tool("darkMode"),tool("lock")], enabled: true, family: "everyday")
        func preset(_ id: String,_ name: String,_ apps: [String],_ ids: [String],_ center: String) -> Ring {
            Ring(id: id,name: name,slots: ids.map { $0 == "snap" ? windowGroup() : tool($0) },center: tool(center),apps: apps,family: id)
        }
        return [everyday,
            preset("browser","Browser",[],["tabs","newTab","closeTab","reopenTab","zoom","snap","scrub","volume"],"tabs"),
            preset("media","Media",[],["play","next","volume","player","scrub","mute","brightness","previous"],"volume"),
            preset("design","Design",[],["undo","zoom","brush","volume","screenshot","snap","hideOthers","darkMode"],"brush"),
            preset("code","Code & Docs",[],["undo","zoom","run","build","volume","snap","darkMode","screenshot"],"zoom"),
            preset("convert","Convert",["com.apple.finder"],["JPG","PNG","PDF","HEIC","MP4","GIF","M4A","WAV"].map { "convert" + $0 },"volume")]
    }
}
