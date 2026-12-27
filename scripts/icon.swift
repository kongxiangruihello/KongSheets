import AppKit
let img=NSImage(size:NSSize(width:1024,height:1024))
img.lockFocus()
let bg=NSBezierPath(roundedRect:NSRect(x:62,y:62,width:900,height:900),xRadius:206,yRadius:206)
NSGradient(starting:NSColor(srgbRed:0.02,green:0.28,blue:0.24,alpha:1),ending:NSColor(srgbRed:0.25,green:0.72,blue:0.52,alpha:1))!.draw(in:bg,angle:65)
NSColor.white.setFill()
NSBezierPath(roundedRect:NSRect(x:200,y:200,width:624,height:624),xRadius:70,yRadius:70).fill()
NSColor(srgbRed:0.83,green:0.91,blue:0.86,alpha:1).setFill()
for p in [CGFloat(346),512,678] {
    NSRect(x:p-4,y:250,width:8,height:524).fill()
    NSRect(x:250,y:p-4,width:524,height:8).fill()
}
for (i,h) in [CGFloat(178),316,460].enumerated(){
    NSColor(srgbRed:0.06,green:0.41+CGFloat(i)*0.12,blue:0.34,alpha:1).setFill()
    NSBezierPath(roundedRect:NSRect(x:284+CGFloat(i)*166,y:290,width:122,height:h),xRadius:18,yRadius:18).fill()
}
img.unlockFocus()
try NSBitmapImageRep(data:img.tiffRepresentation!)!.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"icon.png"))
