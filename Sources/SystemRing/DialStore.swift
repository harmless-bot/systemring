import Foundation
import Combine

enum BuildIdentity {
    static let dataDirectory = "SystemRing"
    static let practiceOnly = CommandLine.arguments.contains("--practice-only")

    static func resource(_ name: String, extension ext: String) -> URL? {
        if let resource = Bundle.main.url(forResource: name, withExtension: ext) {
            return resource
        }
        guard Bundle.main.bundleIdentifier != "studio.systemring.mac" else { return nil }
        // SwiftPM places resources next to the executable or test bundle.
        let bundleURL = Bundle.main.bundleURL.appendingPathComponent("SystemRing_SystemRing.bundle")
        let sibling = Bundle.main.bundleURL.deletingLastPathComponent()
            .appendingPathComponent("SystemRing_SystemRing.bundle")
        return (Bundle(url: bundleURL) ?? Bundle(url: sibling))?.url(forResource: name, withExtension: ext)
    }
}

final class DialStore: ObservableObject {
    @Published private(set) var library: Library
    @Published var issue: String?
    let file: URL
    private(set) var needsRecovery = false
    init(file: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(BuildIdentity.dataDirectory, isDirectory: true)
        .appendingPathComponent("Library.json")) {
        self.file = file
        library = Library()
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            let state = try JSONDecoder().decode(Library.self, from: Data(contentsOf: file))
            try state.validate()
            library = state
        } catch {
            needsRecovery = true
            issue = "Couldn’t read the library. Import a backup to recover it. \(error.localizedDescription)"
        }
    }
    var prefs: DialPreferences { library.preferences }
    static func json<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }
    @discardableResult func update(_ mutate: (inout Library) -> Void) -> Bool {
        do {
            guard !needsRecovery else { throw DialError("Recover the library from a backup first.") }
            var next = library
            mutate(&next)
            try replace(with: next)
            return true
        } catch { issue = error.localizedDescription; return false }
    }
    func replace(with next: Library) throws {
        try next.validate()
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if needsRecovery {
            let original = file.deletingLastPathComponent().appendingPathComponent("Unreadable-\(UUID().uuidString).json")
            try FileManager.default.copyItem(at: file, to: original)
        }
        try Self.json(next).write(to: file, options: .atomic)
        library = next
        needsRecovery = false
    }
    func ring(for bundle: String?) -> Ring {
        library.rings.reversed().first { $0.enabled && $0.apps.contains(bundle ?? "") }
        ?? library.rings.first { $0.id == prefs.defaultRing }
        ?? library.rings[0]
    }
    func ringChoices(startingWith ring: Ring, includeInactive: Bool = false) -> [Ring] {
        [ring] + library.rings.filter {
            $0.id != ring.id && (includeInactive || $0.enabled || $0.family == "custom" || $0.id == prefs.defaultRing)
        }
    }
    func save(_ ring: Ring) {
        update { state in
            if let i = state.rings.firstIndex(where: { $0.id == ring.id }) { state.rings[i] = ring }
            else { state.rings.append(ring) }
        }
    }
}

enum Artwork {
    static func url(_ name: String) -> URL? {
        BuildIdentity.resource(name, extension: "jpg")
    }
}
