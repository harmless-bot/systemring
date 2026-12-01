import Foundation

enum RingFiles {
    static let maxBytes = 8 * 1024 * 1024

    static func data(_ url: URL) throws -> Data {
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true, (values.fileSize ?? maxBytes + 1) <= maxBytes else {
            throw DialError("Choose a ring or backup file under 8 MB.")
        }
        return try Data(contentsOf: url)
    }

    static func decode(_ data: Data) throws -> Ring {
        guard data.count <= maxBytes else { throw DialError("This file is too large.") }
        var ring = try JSONDecoder().decode(Ring.self, from: data)
        try ring.validate()
        ring.id = UUID().uuidString
        ring.enabled = false
        return ring
    }
}
