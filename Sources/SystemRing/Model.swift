import AppKit

struct DialError: LocalizedError, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Chord: Codable, Equatable {
    var keyCode: UInt16
    var modifiers: UInt64
    var flags: CGEventFlags { CGEventFlags(rawValue: modifiers) }
}

enum SliceKind: String, Codable, CaseIterable {
    case tool, group, customKnob, keys, app, link, folder, shortcut, menu, scene, smart, empty
}

struct Slice: Codable, Equatable, Identifiable {
    var id = UUID()
    var kind: SliceKind
    var title: String
    var symbol: String
    var command = ""
    var argument = ""
    var children: [Slice] = []
    var decrease: Chord?
    var increase: Chord?
    var press: Chord?
    var level: Int?
    var detents: Int?
    var quickLevels: [Int]?
    var isKnob: Bool { kind == .customKnob || (kind == .tool && (Catalog.knobs[command] != nil || command.hasPrefix("appVolume/"))) }
    var isGroup: Bool { kind == .group || kind == .smart }
    var availableStops: [Int] { quickLevels ?? Catalog.knobs[command]?.stops ?? [] }
    var bounds: ClosedRange<Int> {
        Catalog.knobs[command]?.bounds ?? (command.hasPrefix("appVolume/") ? 0...100 : -999...999)
    }
    static func group(_ title: String, _ symbol: String, _ items: [Slice]) -> Slice {
        Slice(kind: .group, title: title, symbol: symbol, children: items)
    }
    func fresh() -> Slice {
        var s = self
        s.id = UUID()
        s.children = children.map { $0.fresh() }
        return s
    }
}

struct Ring: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var slots: [Slice]
    var center: Slice = Catalog.tool("volume")
    var apps: [String] = []
    var enabled = false
    var ownLook = false
    var family = "custom"
    func validate() throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, slots.count == 8, center.isKnob else {
            throw DialError("A ring needs a name, eight slices and a center knob.")
        }
        var ids = Set<UUID>()
        func check(_ s: Slice, depth: Int) throws {
            guard depth <= 2, ids.insert(s.id).inserted else { throw DialError("A slice is nested too deeply or has a duplicate ID.") }
            if s.kind == .group && (s.children.isEmpty || s.children.count > 8 || s.children.contains(where: { $0.isGroup })) {
                throw DialError("A group holds one to eight tools.")
            }
            if s.kind == .scene && (s.children.isEmpty || s.children.count > 4 || s.children.contains(where: { $0.isGroup || $0.kind == .scene })) {
                throw DialError("A scene holds one to four actions or exact knob levels.")
            }
            if s.kind == .tool && Catalog.names[s.command] == nil { throw DialError("Unknown tool “\(s.command)”.") }
            if let levels = s.quickLevels {
                guard s.isKnob, levels.count <= 8, Set(levels).count == levels.count,
                      levels.allSatisfy(s.bounds.contains) else {
                    throw DialError("“\(s.title)” needs up to eight distinct quick levels within its range.")
                }
            }
            for child in s.children { try check(child, depth: depth + 1) }
        }
        try check(center, depth: 0)
        for s in slots { try check(s, depth: 0) }
    }
}

enum RingTransition: String, Codable, CaseIterable { case bloom = "Bloom", rise = "Rise", unfold = "Unfold", snap = "Snap" }

struct DialPreferences: Codable, Equatable {
    var enabled = true
    var trigger = "fn"
    var mouseButton = -1
    var modifierScroll = true
    var cornerThumb = false
    var corner = "Bottom left"
    var edges = false
    var leftEdge = "brightness"
    var rightEdge = "volume"
    var toggle = Chord(keyCode: 49, modifiers: CGEventFlags([.maskControl, .maskAlternate]).rawValue)
    var theme = "Liquid"
    var selectedTheme: RingTheme { RingTheme(rawValue: theme) ?? .liquid }
    var style = "Segmented glass"
    var material = "Glass"
    var openMotion: RingTransition?
    var closeMotion: RingTransition?
    var accent = "Theme"
    var size = 0.62
    static let sizeRange = 0.5...1.4
    var ringScale: Double { min(Self.sizeRange.upperBound, max(Self.sizeRange.lowerBound, size)) }
    var sound = "Watch crown"
    var haptics = true
    var sensitivity = 15.0
    var recentClips = false
    var labels = false
    var defaultRing = "everyday"
    var excludedApplications: [String]?
    func excludes(_ bundle: String?) -> Bool {
        guard let bundle else { return false }
        return excludedApplications?.contains(bundle) == true
    }
}

struct Library: Codable, Equatable {
    var version = 1
    var preferences = DialPreferences()
    var rings = Catalog.rings()
    func validate() throws {
        guard version == 1, rings.contains(where: { $0.id == "everyday" }),
              Set(rings.map(\.id)).count == rings.count else { throw DialError("This library has an unsupported version or invalid ring IDs.") }
        for ring in rings { try ring.validate() }
    }
}
