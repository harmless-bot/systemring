import SwiftUI

struct ThemeGallery: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @AppStorage("calmMotion") private var calmMotion = false
    @ObservedObject private var store: DialStore
    @StateObject private var wheel: WheelSession
    @State private var selected: RingTheme
    @State private var collection: ThemeCollection?
    @State private var search = ""
    @State private var sample: Task<Void, Never>?
    @State private var saveError: String?

    init(state: StudioState, store: DialStore) {
        self.store = store
        _selected = State(initialValue: store.prefs.selectedTheme)
        var experiment = store.prefs
        experiment.accent = "Theme"
        _wheel = StateObject(wrappedValue: WheelSession(state.ring, experiment, engine: state.engine, practice: true))
    }

    private var visibleThemes: [RingTheme] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return RingTheme.allCases.filter { theme in
            (collection == nil || theme.design.collection == collection) &&
            (query.isEmpty || theme.rawValue.localizedCaseInsensitiveContains(query)
                || theme.design.detail.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                Text("Ring Themes").font(.title2.bold())
                Spacer()
                TextField("Find a theme", text: $search).textFieldStyle(.roundedBorder).frame(width: 206)
                Picker("Collection", selection: $collection) {
                    Text("All Collections").tag(nil as ThemeCollection?)
                    ForEach(ThemeCollection.allCases) { Text($0.rawValue).tag(Optional($0)) }
                }.labelsHidden().frame(width: 140)
            }
            HStack(alignment: .top, spacing: 18) {
                ScrollView {
                    if visibleThemes.isEmpty {
                        ContentUnavailableView.search(text: search)
                            .frame(maxWidth: .infinity, minHeight: 300)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 8)], spacing: 8) {
                            ForEach(visibleThemes) { option in
                                tile(option)
                            }
                        }.padding(3)
                    }
                }.frame(minWidth: 382, maxWidth: .infinity, maxHeight: .infinity)
                preview.frame(width: 340)
            }.frame(maxHeight: .infinity)
            Divider()
            HStack {
                if let saveError {
                    Text(saveError).font(.callout).foregroundStyle(.red).lineLimit(2)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Use \(selected.rawValue)") {
                    if store.update({ library in
                        library.preferences.theme = selected.rawValue
                        library.preferences.accent = "Theme"
                    }) { dismiss() }
                    else { saveError = store.issue ?? "The theme could not be saved." }
                }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 830, height: 590)
        .onChange(of: selected) { _, replacement in
            sample?.cancel()
            wheel.prefs.theme = replacement.rawValue
            wheel.resetSimulation()
            wheel.appear(quiet: reducedMotion || calmMotion)
        }
        .onDisappear { sample?.cancel() }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 11) {
            ZStack {
                GeometryReader { box in
                    MountainStage(dark: wheel.practiceDarkMode)
                    let side = min(310, box.size.width, box.size.height)
                    WheelView(session: wheel, stage: StageGlass(surface: .mountain, size: box.size))
                        .frame(width: side, height: side)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }.frame(height: 300).clipShape(RoundedRectangle(cornerRadius: 11))
             .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.primary.opacity(0.13), lineWidth: 1).allowsHitTesting(false))
            HStack(alignment: .firstTextBaseline) {
                Text(selected.rawValue).font(.system(size: 23, weight: .semibold))
                Spacer()
                Button("Play Motion", action: playMotion)
            }
            Text(selected.design.detail).font(.callout)
            Text(selected.design.response).font(.callout).foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }

    private func tile(_ theme: RingTheme) -> some View {
        let active = selected == theme
        return Button { selected = theme } label: {
            VStack(spacing: 3) {
                ThemeThumbnail(theme: theme)
                    .frame(width: 64, height: 64)
                Text(theme.rawValue).font(.callout.weight(active ? .semibold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.78)
            }.frame(maxWidth: .infinity, minHeight: 88).padding(.vertical, 4)
             .background(active ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 9))
             .overlay(RoundedRectangle(cornerRadius: 9)
                .strokeBorder(active ? Color.accentColor.opacity(0.81) : Color.primary.opacity(0.08), lineWidth: 1)
                .allowsHitTesting(false))
             .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(theme.design.detail)
    }

    private func playMotion() {
        sample?.cancel()
        wheel.resetSimulation()
        wheel.appear(quiet: reducedMotion || calmMotion)
        let geometry = WheelGeometry(side: 1)
        sample = Task { @MainActor in
            if reducedMotion || calmMotion {
                wheel.hover(geometry.point(0, 0.79), side: 1)
                wheel.expand(0)
                return
            }
            for step in 0...24 {
                guard !Task.isCancelled else { return }
                let progress = Double(step) / 24
                let angle = .pi * 1.05 + progress * .pi * 0.90
                let reach = 0.52 + 0.86 * sin(progress * .pi / 2)
                wheel.hover(geometry.point(angle, reach), side: 1)
                try? await Task.sleep(for: .milliseconds(19))
            }
            guard !Task.isCancelled else { return }
            wheel.hover(geometry.point(0, 0.78), side: 1)
            wheel.expand(0)
        }
    }
}

struct ThemeThumbnail: View {
    let theme: RingTheme

    var body: some View {
        Canvas { context, size in
            let width = min(size.width, size.height)
            let geometry = WheelGeometry(side: width)
            var paint = context
            paint.translateBy(x: (size.width - width) / 2, y: (size.height - width) / 2)
            paint.translateBy(x: width / 2, y: width / 2)
            paint.scaleBy(x: 1.46, y: 1.46)
            paint.translateBy(x: -width / 2, y: -width / 2)
            let layout = GlassLayout(geometry: geometry, body: LiquidBody(), plates: false)
            let circle = Path(ellipseIn: layout.disc(layout.center, layout.r))
            let colors = theme.design.colors
            paint.fill(circle, with: .color(colors.pigment))
            ThemePaint(theme: theme, layout: layout, thumbnail: true).draw(in: &paint, mask: circle, fanSlot: nil, fanCount: 0)
            paint.stroke(circle, with: .linearGradient(
                Gradient(colors: [colors.highlight.opacity(0.77), colors.shadow.opacity(0.76)]),
                startPoint: layout.point(-0.74, 1.1), endPoint: layout.point(2.3, 1.1)), lineWidth: 0.7)
            paint.fill(Path(ellipseIn: layout.disc(layout.center, layout.r * 0.37)), with: .color(colors.shadow))
            for angle in stride(from: 0.0, to: Double.pi * 2, by: .pi / 4) {
                let center = layout.point(angle, 0.68)
                paint.fill(Path(ellipseIn: layout.disc(center, layout.r * 0.039)), with: .color(.white.opacity(0.88)))
            }
        }.accessibilityHidden(true)
    }
}
