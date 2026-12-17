import AppKit
let folder=URL(fileURLWithPath:CommandLine.arguments[1]);try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
func png(_ pixels:Int)->Data {
    let image=NSImage(size:NSSize(width:pixels,height:pixels)); image.lockFocus()
    let s=CGFloat(pixels)/1024
    let transform=NSAffineTransform();transform.scale(by:s);transform.concat()
    let shape=NSBezierPath(roundedRect:NSRect(x:48,y:48,width:928,height:928),xRadius:208,yRadius:208)
    NSGradient(starting:NSColor(calibratedRed:0.10,green:0.28,blue:0.89,alpha:1),ending:NSColor(calibratedRed:0.12,green:0.72,blue:0.84,alpha:1))!.draw(in:shape,angle:45)
    NSColor.white.setFill();NSBezierPath(roundedRect:NSRect(x:232,y:245,width:560,height:415),xRadius:42,yRadius:42).fill()
    NSColor.white.withAlphaComponent(0.92).setFill();NSBezierPath(roundedRect:NSRect(x:200,y:675,width:624,height:110),xRadius:28,yRadius:28).fill()
    NSColor(calibratedRed:0.13,green:0.46,blue:0.85,alpha:1).setStroke()
    let arrows=NSBezierPath();arrows.lineWidth=34;arrows.lineCapStyle = .round;arrows.lineJoinStyle = .round
    arrows.move(to:NSPoint(x:348,y:495));arrows.line(to:NSPoint(x:675,y:495));arrows.move(to:NSPoint(x:603,y:567));arrows.line(to:NSPoint(x:675,y:495));arrows.line(to:NSPoint(x:603,y:423))
    arrows.move(to:NSPoint(x:675,y:360));arrows.line(to:NSPoint(x:348,y:360));arrows.move(to:NSPoint(x:420,y:432));arrows.line(to:NSPoint(x:348,y:360));arrows.line(to:NSPoint(x:420,y:288));arrows.stroke()
    image.unlockFocus()
    return NSBitmapImageRep(data:image.tiffRepresentation!)!.representation(using:.png,properties:[:])!
}
for size in [16,32,128,256,512] {
    try png(size).write(to:folder.appendingPathComponent("icon_\(size)x\(size).png"))
    try png(size*2).write(to:folder.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
