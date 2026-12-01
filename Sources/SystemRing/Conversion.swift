import AppKit
import AVFoundation
import ImageIO
import UniformTypeIdentifiers
import Vision

enum Conversion {
    static func bitmap(_ url: URL, white: Bool = false) throws -> CGImage {
        let limit = 4096
        var image: CGImage?
        if UTType(filenameExtension:url.pathExtension)?.conforms(to:.pdf) == true, let doc = CGPDFDocument(url as CFURL),let page = doc.page(at: 1) {
            let box = page.getBoxRect(.cropBox)
            let rotated = abs(page.rotationAngle) % 180 != 0
            let w = rotated ? box.height : box.width, h = rotated ? box.width : box.height
            guard w.isFinite, h.isFinite, w > 0, h > 0 else { throw DialError("Invalid PDF page size.") }
            let scale = min(2,CGFloat(limit)/max(w,h))
            let width = max(1,Int(w*scale)), height = max(1,Int(h*scale))
            guard let ctx = context(width,height) else { throw DialError("Couldn’t render this PDF.") }
            let rect = CGRect(x: 0,y: 0,width: width,height: height)
            ctx.setFillColor(CGColor(gray: 1,alpha: 1)); ctx.fill(rect)
            ctx.concatenate(page.getDrawingTransform(.cropBox,rect: rect,rotate: 0,preserveAspectRatio: true))
            ctx.drawPDFPage(page); image = ctx.makeImage()
        } else if let source = CGImageSourceCreateWithURL(url as CFURL,nil) {
            let props = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [String:Any]
            let width = props?[kCGImagePropertyPixelWidth as String] as? Int ?? 0
            let height = props?[kCGImagePropertyPixelHeight as String] as? Int ?? 0
            // Apply EXIF orientation and bound decoding of very large user-selected images.
            let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,
                                         kCGImageSourceThumbnailMaxPixelSize:max(1,min(max(width,height),8192))]
            image = CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary)
        }
        guard let image else { throw DialError("Choose an image or a PDF.") }
        guard white, let ctx = context(image.width,image.height) else { return image }
        let rect = CGRect(x: 0,y: 0,width: image.width,height: image.height)
        ctx.setFillColor(CGColor(gray: 1,alpha: 1)); ctx.fill(rect); ctx.draw(image,in: rect)
        return ctx.makeImage() ?? image
    }
    private static func context(_ w: Int,_ h: Int) -> CGContext? {
        CGContext(data: nil,width: w,height: h,bitsPerComponent: 8,bytesPerRow: 0,space: CGColorSpaceCreateDeviceRGB(),bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
    static func run(_ url: URL, format: String) async throws -> URL {
        try Task.checkCancellation()
        let folder = url.deletingLastPathComponent()
        let stage = folder.appendingPathComponent(".systemring-\(UUID().uuidString)").appendingPathExtension(format.lowercased())
        defer { try? FileManager.default.removeItem(at: stage) }
        switch format {
        case "MP4","M4A":
            let asset = AVURLAsset(url: url), type: AVFileType = format == "MP4" ? .mp4 : .m4a
            guard let exporter = AVAssetExportSession(asset: asset,presetName: format == "MP4" ? AVAssetExportPresetHighestQuality : AVAssetExportPresetAppleM4A),
                  exporter.supportedFileTypes.contains(type) else { throw DialError("This file can’t be exported as \(format).") }
            try await exporter.export(to: stage,as: type)
        case "WAV": try await wave(url,stage)
        case "GIF" where UTType(filenameExtension:url.pathExtension)?.conforms(to:.movie) == true: try await gif(url,stage)
        case "PDF":
            let image = try bitmap(url)
            var rect = CGRect(x: 0,y: 0,width: image.width,height: image.height)
            guard let pdf = CGContext(stage as CFURL,mediaBox: &rect,nil) else { throw DialError("Couldn’t create the PDF.") }
            pdf.beginPDFPage(nil); pdf.draw(image,in: rect); pdf.endPDFPage(); pdf.closePDF()
        default:
            let types = ["JPG":UTType.jpeg.identifier,"PNG":UTType.png.identifier,"HEIC":UTType.heic.identifier,"GIF":UTType.gif.identifier,"AVIF":"public.avif"]
            guard let type = types[format],(CGImageDestinationCopyTypeIdentifiers() as? [String])?.contains(type) == true,
                  let out = CGImageDestinationCreateWithURL(stage as CFURL,type as CFString,1,nil) else { throw DialError("This macOS encoder can’t write \(format).") }
            CGImageDestinationAddImage(out,try bitmap(url,white: format == "JPG"),[kCGImageDestinationLossyCompressionQuality:0.93] as CFDictionary)
            guard CGImageDestinationFinalize(out) else { throw DialError("Couldn’t finish encoding \(format).") }
        }
        try Task.checkCancellation()
        let base = url.deletingPathExtension().lastPathComponent
        var index = 2
        while true {
            let out = folder.appendingPathComponent("\(base) \(index)").appendingPathExtension(format.lowercased())
            do { try FileManager.default.moveItem(at: stage,to: out); return out }
            catch let e as NSError where e.domain == NSCocoaErrorDomain && e.code == NSFileWriteFileExistsError { index += 1 }
        }
    }
    private static func gif(_ url: URL,_ out: URL) async throws {
        let asset = AVURLAsset(url: url), generator = AVAssetImageGenerator(asset: asset)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite,duration > 0 else { throw DialError("Select a video with a finite duration.") }
        let count = max(1,Int(ceil(min(20,duration)*12)))
        generator.appliesPreferredTrackTransform = true; generator.maximumSize = CGSize(width:480,height:480)
        generator.requestedTimeToleranceAfter = CMTime(value: 1,timescale: 24); generator.requestedTimeToleranceBefore = generator.requestedTimeToleranceAfter
        guard let dst = CGImageDestinationCreateWithURL(out as CFURL,UTType.gif.identifier as CFString,count,nil) else { throw DialError("Couldn’t open the GIF encoder.") }
        CGImageDestinationSetProperties(dst,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        for n in 0..<count {
            try Task.checkCancellation()
            let image = try await generator.image(at: CMTime(value:Int64(n),timescale:12)).image
            CGImageDestinationAddImage(dst,image,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:1.0/12]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(dst) else { throw DialError("Couldn’t finish the GIF.") }
    }
    private static func wave(_ url: URL,_ out: URL) async throws {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw DialError("There is no audio track in this file.") }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track,outputSettings:[AVFormatIDKey:kAudioFormatLinearPCM,AVLinearPCMBitDepthKey:16,AVLinearPCMIsFloatKey:false,AVLinearPCMIsBigEndianKey:false,AVLinearPCMIsNonInterleaved:false])
        guard reader.canAdd(output) else { throw DialError("This audio track can’t be decoded.") }
        reader.add(output)
        let writer = try AVAssetWriter(outputURL: out,fileType: .wav)
        let input = AVAssetWriterInput(mediaType: .audio,outputSettings:[AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:44100,AVNumberOfChannelsKey:2,AVLinearPCMBitDepthKey:16,AVLinearPCMIsFloatKey:false,AVLinearPCMIsBigEndianKey:false,AVLinearPCMIsNonInterleaved:false])
        guard writer.canAdd(input) else { throw DialError("The WAV encoder is unavailable.") }
        writer.add(input)
        defer {
            if reader.status == .reading { reader.cancelReading() }
            if writer.status == .writing { writer.cancelWriting() }
        }
        guard writer.startWriting(),reader.startReading() else { throw writer.error ?? reader.error ?? DialError("Couldn’t start decoding audio.") }
        writer.startSession(atSourceTime:.zero)
        while reader.status == .reading {
            try Task.checkCancellation()
            if writer.status != .writing { reader.cancelReading(); throw writer.error ?? DialError("WAV export stopped.") }
            if !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000); continue }
            guard let buffer = output.copyNextSampleBuffer() else { break }
            guard input.append(buffer) else { reader.cancelReading(); throw writer.error ?? DialError("WAV encoding failed.") }
        }
        guard reader.status != .failed else { writer.cancelWriting(); throw reader.error ?? DialError("Audio decoding failed.") }
        input.markAsFinished(); await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? DialError("WAV export failed.") }
    }
    static func text(_ url: URL) throws -> String {
        let request = VNRecognizeTextRequest()
        try VNImageRequestHandler(cgImage: bitmap(url)).perform([request])
        let result = request.results?.compactMap { $0.topCandidates(1).first?.string }.joined(separator:"\n") ?? ""
        guard !result.isEmpty else { throw DialError("No text was found in the selection.") }
        return result
    }
}
