import AppKit
let folder = URL(fileURLWithPath:CommandLine.arguments[1])
for (name,size) in [("icon_16x16",16),("icon_16x16@2x",32),("icon_32x32",32),("icon_32x32@2x",64),("icon_128x128",128),("icon_128x128@2x",256),("icon_256x256",256),("icon_256x256@2x",512),("icon_512x512",512),("icon_512x512@2x",1024)] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
    let c = NSGraphicsContext.current!.cgContext
    c.scaleBy(x:CGFloat(size)/100,y:CGFloat(size)/100)
    let base = NSBezierPath(roundedRect:NSRect(x:5,y:5,width:90,height:90),xRadius:22,yRadius:22)
    NSGradient(starting:NSColor(srgbRed:0.06,green:0.16,blue:0.25,alpha:1),ending:NSColor(srgbRed:0.08,green:0.11,blue:0.15,alpha:1))!.draw(in:base,angle:-60)
    c.translateBy(x:50,y:50)
    for i in 0..<8 {
        let a = Double(i)*Double.pi/4+Double.pi/2, width = Double.pi/4
        c.setLineWidth(12.0); c.setLineCap(.butt)
        c.setStrokeColor(i == 0 ? NSColor(srgbRed:0.23,green:0.78,blue:0.99,alpha:1).cgColor : NSColor(white:0.85,alpha:0.75-Double(i%4)*0.13).cgColor)
        c.addArc(center:.zero,radius:27,startAngle:a-width*0.44,endAngle:a+width*0.44,clockwise:false); c.strokePath()
    }
    c.setFillColor(NSColor(srgbRed:0.35,green:0.85,blue:1,alpha:1).cgColor); c.fillEllipse(in:CGRect(x:-3.8,y:7,width:7.6,height:7.6))
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name+".png"))
}
