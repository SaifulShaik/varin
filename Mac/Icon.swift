import AppKit
let dir = ".swift-cache/Pinch.iconset"
try FileManager.default.createDirectory(atPath:dir,withIntermediateDirectories:true)
for size in [16,32,128,256,512] {
 for scale in 1...2 {
    let n = size*scale
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
    let k = CGFloat(n)/1024
    NSGraphicsContext.current!.cgContext.scaleBy(x:k,y:k)
    let path = NSBezierPath(roundedRect:NSRect(x:52,y:52,width:920,height:920),xRadius:208,yRadius:208)
    NSGradient(starting:NSColor(calibratedRed:0.43,green:0.32,blue:0.88,alpha:1),ending:NSColor(calibratedRed:0.06,green:0.06,blue:0.13,alpha:1))!.draw(in:path,angle:65)
    let symbol = NSImage(systemSymbolName:"hand.raised.fill",accessibilityDescription:nil)!
    NSGraphicsContext.current!.cgContext.beginTransparencyLayer(auxiliaryInfo:nil)
    symbol.draw(in:NSRect(x:254,y:184,width:516,height:656))
    NSColor(calibratedRed:0.42,green:0.97,blue:0.8,alpha:1).setFill()
    NSRect(x:254,y:184,width:516,height:656).fill(using:.sourceAtop)
    NSGraphicsContext.current!.cgContext.endTransparencyLayer()
    NSGraphicsContext.current = nil
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"\(dir)/icon_\(size)x\(size)\(scale==2 ? "@2x":"").png"))
 }
}
func block(_ name:String,_ data:Data)->Data {
    var n = UInt32(data.count+8).bigEndian
    return Data(name.utf8)+Data(bytes:&n,count:4)+data
}
var body = Data()
for (tag,size) in [("icp4",16),("icp5",32),("icp6",64),("ic07",128),("ic08",256),("ic09",512),("ic10",1024)] {
    let base = size == 64 || size == 1024 ? size/2 : size
    let name = "icon_\(base)x\(base)\(base == size ? "" : "@2x").png"
    body += block(tag,try Data(contentsOf:URL(fileURLWithPath:dir+"/"+name)))
}
try block("icns",body).write(to:URL(fileURLWithPath:"Pinch.app/Contents/Resources/Pinch.icns"))
