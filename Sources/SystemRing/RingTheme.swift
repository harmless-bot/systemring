import SwiftUI

enum ThemeCollection: String, CaseIterable, Identifiable {
    case classics = "Originals"
    case weather = "Atmosphere"
    case minerals = "Minerals"
    case optical = "Optics"
    case crafted = "Crafted"

    var id: Self { self }
}

struct ThemeMotion {
    var stretch: Double = 1
    var damping: Double = 1
    var recoil: Double = 1
    var tempo: Double = 1
    var duration: Double = 0.58
}

struct ThemeColors {
    let base: UInt32
    let shade: UInt32
    let light: UInt32
    let accent: UInt32

    init(_ base: UInt32, _ shade: UInt32, _ light: UInt32, _ accent: UInt32) {
        self.base = base; self.shade = shade; self.light = light; self.accent = accent
    }

    var pigment: Color { Self.color(base) }
    var shadow: Color { Self.color(shade) }
    var highlight: Color { Self.color(light) }
    var signal: Color { Self.color(accent) }

    static func color(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 255) / 255,
              green: Double((hex >> 8) & 255) / 255,
              blue: Double(hex & 255) / 255)
    }
}

struct ThemeDesign {
    let collection: ThemeCollection
    let detail: String
    let response: String
    let colors: ThemeColors
    let motion: ThemeMotion
    let refraction: Double
    let dispersion: Double

    init(_ collection: ThemeCollection, _ detail: String, _ response: String,
         _ colors: ThemeColors, _ motion: ThemeMotion = ThemeMotion(),
         refraction: Double = 1, dispersion: Double = 1) {
        self.collection = collection
        self.detail = detail
        self.response = response
        self.colors = colors
        self.motion = motion
        self.refraction = refraction
        self.dispersion = dispersion
    }
}

enum RingTheme: String, CaseIterable, Identifiable {
    case liquid = "Liquid", classic = "Classic"
    case aurora = "Aurora", ember = "Ember", ocean = "Ocean", storm = "Storm", cosmos = "Cosmos"
    case eclipse = "Eclipse", prism = "Prism", holographic = "Holographic", neon = "Neon", mercury = "Mercury"
    case marble = "Marble", jade = "Jade", roseQuartz = "Rose Quartz", obsidian = "Obsidian", dune = "Dune"
    case copper = "Copper", carbon = "Carbon", ink = "Ink", blueprint = "Blueprint", forest = "Forest"

    var id: Self { self }
    var hasCustomSurface: Bool { self != .liquid && self != .classic }

    var design: ThemeDesign { Self.designs[self]! }

    // Palette, detail, and physical response stay together so every preview and overlay
    // draws the same material. The stored names of the original themes stay compatible.
    private static let designs: [Self: ThemeDesign] = [
        .liquid: .init(.classics, "Clear glass with a soft, continuous rim.", "The surface stretches toward the pointer and fans into liquid droplets.", .init(0x142942, 0x09141f, 0x9bcaff, 0x33c2ff)),
        .classic: .init(.classics, "Matte charcoal with crisp dividing lines.", "The rim stays round as the selected slice lights up.", .init(0x28292c, 0x0d1013, 0xd4d7de, 0x80cfff), refraction: 0, dispersion: 0),
        .aurora: .init(.weather, "Three luminous curtains cross deep polar glass beneath pinprick stars.", "The curtains follow the pointer and flare as droplets unfold.", .init(0x14394f, 0x111331, 0x6b75ff, 0x77ffd8), .init(stretch: 1.13, damping: 0.91, recoil: 0.93, tempo: 0.64, duration: 0.72), refraction: 1.16, dispersion: 1.25),
        .ember: .init(.weather, "Blackened lacquer split by hot fissures and scattered sparks.", "Pressing sends a ripple of heat and lifts cinders off the edge.", .init(0x5a211a, 0x1a0a0f, 0xff6234, 0xffb45a), .init(stretch: 0.95, damping: 0.94, recoil: 1.25, tempo: 1.23, duration: 0.63), refraction: 1.06),
        .ocean: .init(.weather, "Deep water glass with wave fronts, foam, and tiny air bubbles.", "A push makes a broad wave that breaks into bubbles around the rim.", .init(0x165475, 0x06253c, 0x68d7f7, 0xa6fcff), .init(stretch: 1.25, damping: 0.86, recoil: 1.12, tempo: 0.79, duration: 0.76), refraction: 1.28, dispersion: 1.11),
        .storm: .init(.weather, "Graphite cloud bands, diagonal rain, and branching lightning.", "Clicks light up a fork and briefly sharpen the rain.", .init(0x2b3858, 0x0c1429, 0x9aa4fb, 0xdae0ff), .init(stretch: 0.85, damping: 1.15, recoil: 1.4, tempo: 1.49, duration: 0.43), refraction: 0.93, dispersion: 0.66),
        .cosmos: .init(.weather, "Violet nebulae behind stars and nested orbital tracks.", "Aiming shifts the orbital center. A click sends a comet outward.", .init(0x302357, 0x100a2f, 0xc192fd, 0xe3b9ff), .init(stretch: 1.06, damping: 0.91, recoil: 1.04, tempo: 0.49, duration: 0.86), refraction: 1.09, dispersion: 1.13),
        .eclipse: .init(.optical, "Smoked black glass with a fine amber corona and sun rays.", "The corona rotates to the focused edge and releases thin arcs on a click.", .init(0x2a231e, 0x100e18, 0xe0a54a, 0xffda91), .init(stretch: 0.88, damping: 1.08, recoil: 0.9, tempo: 0.62, duration: 0.66), refraction: 0.91, dispersion: 0.62),
        .prism: .init(.optical, "Optical glass with cut facets, an RGB bevel, and split light.", "The spectrum follows the deformation and throws a short burst of shards.", .init(0x30435f, 0x202338, 0xc1ebff, 0xf9ddff), .init(stretch: 1.03, damping: 1.04, recoil: 1.12, tempo: 1.09, duration: 0.54), refraction: 1.30, dispersion: 1.85),
        .holographic: .init(.optical, "Iridescent foil with overlapping diffraction waves and microdots.", "Tilting the ring changes the foil bands and sends a scan through the surface.", .init(0x35367a, 0x151834, 0xe4a9ff, 0x9bffef), .init(stretch: 1.17, damping: 0.98, recoil: 0.94, tempo: 1.19, duration: 0.68), refraction: 1.21, dispersion: 1.72),
        .neon: .init(.optical, "Twin edge tubes around smoked glass, with a dotted inner track.", "The active tube ramps up, then a chase runs around the edge.", .init(0x261647, 0x100c25, 0xe65cff, 0x85fffa), .init(stretch: 0.99, damping: 1.11, recoil: 1.24, tempo: 1.39, duration: 0.52), refraction: 0.99, dispersion: 1.25),
        .mercury: .init(.optical, "Mirrored liquid metal with a sharp light band and rounded beads.", "The reflection rolls across the metal as the rim stretches and snaps back.", .init(0x495875, 0x212433, 0xe7f3ff, 0xd6efff), .init(stretch: 1.30, damping: 0.83, recoil: 1.28, tempo: 1.03, duration: 0.69), refraction: 1.32, dispersion: 0.90),
        .marble: .init(.minerals, "Pale blue mineral glass with fine ink veins and brass inlay.", "The stone feels weighted, and narrow reflections glide over the seams.", .init(0x586c91, 0x202c4a, 0xd2e4f4, 0xffdaab), .init(stretch: 0.72, damping: 1.22, recoil: 0.76, tempo: 0.46, duration: 0.55), refraction: 0.84, dispersion: 0.62),
        .jade: .init(.minerals, "Clouded green stone with fine veins and a carved inner band.", "A soft green highlight gathers where you press and dissolves slowly.", .init(0x1c5f54, 0x0d2d2a, 0x98d3a5, 0xc7ffbd), .init(stretch: 0.93, damping: 1.17, recoil: 0.82, tempo: 0.61, duration: 0.83), refraction: 1.03, dispersion: 0.80),
        .roseQuartz: .init(.minerals, "Peach quartz with triangular faces and milky inclusions.", "Facets catch the light in sequence as the glass bends.", .init(0x694457, 0x362138, 0xffb3be, 0xffe0bb), .init(stretch: 0.92, damping: 1.04, recoil: 0.92, tempo: 0.88, duration: 0.64), refraction: 1.11, dispersion: 1.20),
        .obsidian: .init(.minerals, "Polished volcanic glass with violet hairline fractures.", "A firm press puts a clean violet focus on the fracture nearest the pointer.", .init(0x292439, 0x0c0c16, 0x8a69c9, 0xe2c4ff), .init(stretch: 0.80, damping: 1.24, recoil: 1.03, tempo: 0.92, duration: 0.49), refraction: 0.95, dispersion: 0.58),
        .dune: .init(.minerals, "Dusk sandstone with contour ridges and a windblown surface.", "A push moves a band of light over the ridges and brushes up a few grains.", .init(0x775337, 0x392538, 0xffb965, 0xffe0a9), .init(stretch: 0.94, damping: 1.10, recoil: 0.88, tempo: 0.57, duration: 0.77), refraction: 0.92, dispersion: 0.77),
        .copper: .init(.crafted, "Spun copper with concentric tool marks, rivets, and a machined lip.", "The brushed highlight slides with the pointer and the rim settles firmly.", .init(0x794737, 0x332024, 0xf4a46e, 0xffd6a7), .init(stretch: 0.82, damping: 1.21, recoil: 0.99, tempo: 0.94, duration: 0.53), refraction: 0.86, dispersion: 0.72),
        .carbon: .init(.crafted, "Graphite twill under lacquer with vermilion index marks.", "The rim has a short, firm rebound and the indexing lights follow your aim.", .init(0x232b37, 0x0b1017, 0x8d9eaa, 0xff795f), .init(stretch: 0.70, damping: 1.24, recoil: 1.20, tempo: 1.29, duration: 0.40), refraction: 0.80, dispersion: 0.51),
        .ink: .init(.crafted, "Indigo pigment on a pale wash, with pooling edges and paper grain.", "Clicks send a fine wash outward and the rim recoils like a drop.", .init(0x354f74, 0x192e50, 0x8aafd3, 0xecf3ec), .init(stretch: 1.23, damping: 0.85, recoil: 1.13, tempo: 0.73, duration: 0.82), refraction: 1.12, dispersion: 0.86),
        .blueprint: .init(.crafted, "A cyan drafting grid with bearings, registration crosses, and index numbers.", "Aiming lights its bearing and a brief scan confirms a click.", .init(0x153f75, 0x08254b, 0x74bcf2, 0xc1f5ff), .init(stretch: 0.76, damping: 1.20, recoil: 1.02, tempo: 1.16, duration: 0.48), refraction: 0.88, dispersion: 0.71),
        .forest: .init(.crafted, "Deep pine glass with growth rings, veins, and pollen in the light.", "The growth rings shift in parallax and pollen drifts off the selected edge.", .init(0x204b32, 0x0f251c, 0xa8bd77, 0xe4f3a3), .init(stretch: 1.10, damping: 1.03, recoil: 0.89, tempo: 0.66, duration: 0.75), refraction: 1.02, dispersion: 0.79)
    ]
}
