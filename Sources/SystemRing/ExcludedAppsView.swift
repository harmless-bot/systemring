import SwiftUI
import UniformTypeIdentifiers

struct ExcludedAppsView: View {
    @ObservedObject var store: DialStore

    var body: some View {
        Section("Excluded apps") {
            ForEach(store.prefs.excludedApplications ?? [], id: \.self) { identifier in
                HStack {
                    Text(name(for: identifier))
                    Spacer()
                    Button {
                        store.update { $0.preferences.excludedApplications?.removeAll { $0 == identifier } }
                    } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove \(name(for: identifier))")
                }
            }
            Button("Add App…", action: chooseApp)
            Text("Hold triggers and Edge Sliders pause while an excluded app has focus.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func name(for identifier: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier)?
            .deletingPathExtension().lastPathComponent ?? identifier
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        let identifiers = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
        store.update { library in
            var existing = library.preferences.excludedApplications ?? []
            for identifier in identifiers where !existing.contains(identifier) { existing.append(identifier) }
            library.preferences.excludedApplications = existing
        }
    }
}
