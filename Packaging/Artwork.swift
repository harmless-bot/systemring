import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

struct Scene {
    let width: Int
    let height: Int
    let context: CGContext

    init(_ width: Int, _ height: Int) {
        self.width = width
        self.height = height
        context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                            bytesPerRow: 0, space: colorSpace,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: CGFloat(width), y: -CGFloat(height))
    }

    func gradient(_ colors: [UInt32], from start: CGPoint, to end: CGPoint) {
        let gradient = CGGradient(colorsSpace: colorSpace, colors: colors.map { color($0) } as CFArray, locations: nil)!
        context.drawLinearGradient(gradient, start: start, end: end,
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    func glow(_ x: CGFloat, _ y: CGFloat, _ spread: CGFloat, _ hex: UInt32, opacity: CGFloat) {
        let gradient = CGGradient(colorsSpace: colorSpace,
                                  colors: [color(hex, alpha: opacity), color(hex, alpha: 0)] as CFArray, locations: nil)!
        let center = CGPoint(x: x, y: y)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                  endCenter: center, endRadius: spread, options: [])
    }

    func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ hex: UInt32, opacity: CGFloat = 1) {
        context.setFillColor(color(hex, alpha: opacity))
        context.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    func polygon(_ points: [CGPoint], _ hex: UInt32, opacity: CGFloat = 1) {
        guard let first = points.first else { return }
        context.beginPath()
        context.move(to: first)
        context.addLines(between: points)
        context.closePath()
        context.setFillColor(color(hex, alpha: opacity))
        context.fillPath()
    }

    func trace(_ points: [CGPoint], _ hex: UInt32, width: CGFloat, opacity: CGFloat) {
        context.beginPath()
        context.addLines(between: points)
        context.setLineWidth(width)
        context.setStrokeColor(color(hex, alpha: opacity))
        context.strokePath()
    }

    func image() -> CGImage { context.makeImage()! }
}

func sample(_ index: Int, _ salt: Int) -> CGFloat {
    var bits = UInt32(truncatingIfNeeded: index &* 65537 &+ salt &* 3343)
    bits = (bits ^ (bits >> 16)) &* 0x45d9f3b
    bits = (bits ^ (bits >> 16)) &* 0x45d9f3b
    return CGFloat((bits ^ (bits >> 16)) & 65535) / 65535
}

func ridge(_ coordinates: [(CGFloat, CGFloat)], salt: Int, roughness: CGFloat) -> [CGPoint] {
    var points: [CGPoint] = []
    for index in 0..<(coordinates.count - 1) {
        let (x, y) = coordinates[index]
        let (nextX, nextY) = coordinates[index + 1]
        for step in 0..<9 {
            let fraction = CGFloat(step) / 9
            let noise = (sample(index * 9 + step, salt) - 0.5) * sin(fraction * .pi) * roughness
            points.append(CGPoint(x: x + (nextX - x) * fraction, y: y + (nextY - y) * fraction + noise))
        }
    }
    if let (x, y) = coordinates.last { points.append(CGPoint(x: x, y: y)) }
    return points
}

func alpine() -> CGImage {
    let scene = Scene(1440, 960)
    let horizon: CGFloat = 0.64
    scene.gradient([0x0a1940, 0x47698a, 0xdd9a85], from: .zero, to: CGPoint(x: 0.15, y: horizon))
    scene.glow(0.74, 0.24, 0.23, 0xe9ac9f, opacity: 0.39)
    for i in 0..<144 {
        scene.disc(sample(i, 10), sample(i, 29) * 0.38, 0.0003 + sample(i, 31) * 0.0011,
                   0xe9f9ff, opacity: 0.13 + 0.53 * sample(i, 4))
    }
    scene.disc(0.74, 0.235, 0.024, 0xffddc4)
    let ranges: [[(CGFloat, CGFloat)]] = [
        [(0, 0.48), (0.15, 0.37), (0.24, 0.42), (0.37, 0.28), (0.44, 0.34), (0.48, 0.32), (0.58, 0.50),
         (0.67, 0.42), (0.76, 0.465), (0.85, 0.36), (1, 0.52)],
        [(0, 0.44), (0.09, 0.43), (0.19, 0.235), (0.22, 0.27), (0.30, 0.43), (0.47, 0.57), (0.62, 0.60),
         (0.77, 0.57), (0.90, 0.40), (0.95, 0.36), (1, 0.40)],
        [(0, 0.47), (0.09, 0.51), (0.19, 0.60), (0.34, 0.63), (0.55, 0.635), (0.73, 0.615),
         (0.84, 0.57), (0.95, 0.48), (1, 0.44)]
    ]
    let tones: [UInt32] = [0x647d9a, 0x334969, 0x1a304c]
    for (index, range) in ranges.enumerated() {
        let top = ridge(range, salt: index + 18, roughness: 0.052 - CGFloat(index) * 0.013)
        let reflection = top.map { CGPoint(x: $0.x, y: horizon + (horizon - $0.y) * 0.67) }
        scene.polygon(reflection + [CGPoint(x: 1, y: horizon), CGPoint(x: 0, y: horizon)], tones[index], opacity: 0.55)
        scene.polygon(top + [CGPoint(x: 1, y: horizon), CGPoint(x: 0, y: horizon)], tones[index])
    }
    scene.polygon([CGPoint(x: 0.095, y: 0.411), CGPoint(x: 0.19, y: 0.235), CGPoint(x: 0.23, y: 0.302),
                   CGPoint(x: 0.191, y: 0.285), CGPoint(x: 0.165, y: 0.33), CGPoint(x: 0.152, y: 0.317)], 0xc2d1e0, opacity: 0.78)
    scene.polygon([CGPoint(x: 0.298, y: 0.357), CGPoint(x: 0.37, y: 0.28), CGPoint(x: 0.428, y: 0.33),
                   CGPoint(x: 0.376, y: 0.307), CGPoint(x: 0.346, y: 0.335)], 0xe2dbda, opacity: 0.55)
    scene.glow(0.74, 0.735, 0.19, 0xd6a098, opacity: 0.25)
    for i in 0..<440 {
        let x = sample(i, 43), y = horizon + sample(i, 19) * (1 - horizon)
        let length = 0.012 + sample(i, 33) * 0.15
        scene.trace([CGPoint(x: x, y: y), CGPoint(x: x + length, y: y)],
                    i.isMultiple(of: 4) ? 0xf5c4a5 : 0xabc8db,
                    width: 0.00035 + (y - horizon) * 0.0019, opacity: 0.04 + sample(i, 51) * 0.13)
    }
    return scene.image()
}

func tide() -> CGImage {
    let scene = Scene(1000, 1000)
    scene.gradient([0x143c53, 0x0b6374, 0x071e34], from: .zero, to: CGPoint(x: 1, y: 0.86))
    scene.glow(0.26, 0.24, 0.42, 0x84e6d1, opacity: 0.75)
    scene.glow(0.78, 0.75, 0.59, 0x1586ae, opacity: 0.56)
    for i in 0..<85 {
        let offset = CGFloat(i) / 75
        let points = (0...72).map { step -> CGPoint in
            let x = CGFloat(step) / 72
            let wave = sin(x * 6.5 + offset * 5) * 0.071 + sin(x * 13 - offset * 8) * 0.026
            return CGPoint(x: x, y: offset + (x - 0.5) * 0.30 + wave)
        }
        scene.trace(points, i.isMultiple(of: 6) ? 0xd6f5d4 : 0x87dfec,
                    width: i.isMultiple(of: 6) ? 0.0030 : 0.0011, opacity: 0.09 + sample(i, 28) * 0.20)
    }
    for i in 0..<210 {
        scene.disc(sample(i, 19), sample(i, 28), 0.0005 + sample(i, 7) * 0.0020,
                   0xc9f8f3, opacity: 0.04 + sample(i, 6) * 0.25)
    }
    return scene.image()
}

func save(_ image: CGImage, _ name: String, in folder: URL) throws {
    let url = folder.appendingPathComponent("\(name).jpg")
    let buffer = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(buffer, UTType.jpeg.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.90] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    let bytes = [UInt8](buffer as Data)
    var offset = 2
    var jpeg = Data(bytes.prefix(offset))
    // Keep image data and color profiles. Drop EXIF/XMP, IPTC, and comments.
    while offset + 3 < bytes.count, bytes[offset] == 0xff {
        let marker = bytes[offset + 1]
        if marker == 0xda {
            jpeg.append(contentsOf: bytes[offset...])
            try jpeg.write(to: url, options: .atomic)
            return
        }
        let length = Int(bytes[offset + 2]) * 256 + Int(bytes[offset + 3])
        let end = offset + 2 + length
        guard length >= 2, end <= bytes.count else { break }
        if marker != 0xe1, marker != 0xed, marker != 0xfe {
            jpeg.append(contentsOf: bytes[offset..<end])
        }
        offset = end
    }
    throw CocoaError(.fileWriteUnknown)
}

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let renderer = CIContext(options: [.useSoftwareRenderer: true])
for (name, image) in [("Alpine", alpine()), ("Tide", tide())] {
    try save(image, name, in: output)
    let original = CIImage(cgImage: image)
    let frost = original.clampedToExtent().applyingGaussianBlur(sigma: 12).cropped(to: original.extent)
    guard let frosted = renderer.createCGImage(frost, from: original.extent) else {
        throw CocoaError(.fileWriteUnknown)
    }
    try save(frosted, name + "-frost", in: output)
}
