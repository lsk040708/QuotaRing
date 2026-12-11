import AppKit
let folder = ".build/QuotaRing.iconset"
try FileManager.default.createDirectory(atPath:folder,withIntermediateDirectories:true)
for side in [16,32,128,256,512] {
    for scale in [1,2] {
        let n = side * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        let context = NSGraphicsContext(bitmapImageRep:bitmap)!
        NSGraphicsContext.current = context
        let c = context.cgContext
        c.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
        let shape = NSBezierPath(roundedRect:NSRect(x:82,y:82,width:860,height:860),xRadius:202,yRadius:202)
        NSGradient(starting:NSColor(srgbRed:0.19,green:0.25,blue:0.32,alpha:1),ending:NSColor(srgbRed:0.045,green:0.06,blue:0.10,alpha:1))!.draw(in:shape,angle:-70)
        c.setLineCap(.round)
        for (idx,color) in [NSColor.systemGreen,NSColor.systemCyan,NSColor.systemOrange].enumerated() {
            let rad = CGFloat(307 - 108*idx)
            c.setLineWidth(78)
            c.setStrokeColor(color.withAlphaComponent(0.16).cgColor)
            c.strokeEllipse(in:CGRect(x:512-rad,y:512-rad,width:rad*2,height:rad*2))
            c.setStrokeColor(color.cgColor)
            c.addArc(center:CGPoint(x:512,y:512),radius:rad,startAngle:.pi/2,endAngle:.pi/2 - CGFloat([1.67,1.31,0.83][idx]) * .pi,clockwise:true)
            c.strokePath()
        }
        NSGraphicsContext.current = nil
        try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:folder+"/icon_\(side)x\(side)"+(scale == 2 ? "@2x" : "")+".png"))
    }
}
func length(_ n:Int) -> Data {
    var big = UInt32(n).bigEndian
    return withUnsafeBytes(of:&big) { Data($0) }
}
var blocks = Data()
for (type,key) in [("icp4","16x16"),("ic11","16x16@2x"),("icp5","32x32"),("ic12","32x32@2x"),("ic07","128x128"),("ic13","128x128@2x"),("ic08","256x256"),("ic14","256x256@2x"),("ic09","512x512"),("ic10","512x512@2x")] {
    let png = try Data(contentsOf:URL(fileURLWithPath:folder+"/icon_"+key+".png"))
    blocks += Data(type.utf8) + length(png.count+8) + png
}
try (Data("icns".utf8)+length(8+blocks.count)+blocks).write(to:URL(fileURLWithPath:".build/QuotaRing.icns"))
