struct RecentApps {
    private(set) var identifiers: [String] = []

    mutating func record(_ identifier: String) {
        identifiers.removeAll { $0 == identifier }
        identifiers.insert(identifier, at: 0)
        if identifiers.count > 16 { identifiers.removeLast() }
    }
}
