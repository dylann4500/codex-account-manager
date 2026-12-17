import AppKit

// Draw the icon at each output size to keep the menu utility dependency-free.
for points in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let side = points * scale
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    let ratio = CGFloat(side) / 1024
    context.cgContext.scaleBy(x: ratio, y: ratio)
    let rect = NSRect(x: 60, y: 60, width: 904, height: 904)
    let tile = NSBezierPath(roundedRect: rect, xRadius: 205, yRadius: 205)
    let a = NSColor(srgbRed: 0.035, green: 0.28, blue: 0.85, alpha: 1)
    let b = NSColor(srgbRed: 0.26, green: 0.73, blue: 1.0, alpha: 1)
    NSGradient(starting: a, ending: b)!.draw(in: tile, angle: 75)
    for i in 0...1 {
      let path = NSBezierPath()
      path.move(to: NSPoint(x: 265, y: 500))
      path.curve(
        to: NSPoint(x: 512, y: 738), controlPoint1: NSPoint(x: 265, y: 645),
        controlPoint2: NSPoint(x: 380, y: 738))
      path.line(to: NSPoint(x: 735, y: 738))
      path.move(to: NSPoint(x: 620, y: 850))
      path.line(to: NSPoint(x: 735, y: 738))
      path.line(to: NSPoint(x: 620, y: 626))
      path.lineWidth = 88
      path.lineCapStyle = .round
      path.lineJoinStyle = .round
      (i == 0 ? NSColor(srgbRed: 0.035, green: 0.14, blue: 0.38, alpha: 1) : .white).setStroke()
      path.stroke()
      context.cgContext.translateBy(x: 1024, y: 1024)
      context.cgContext.rotate(by: .pi)
    }
    context.flushGraphics()
    let suffix = scale == 1 ? "" : "@2x"
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: "build/App.iconset/icon_\(points)x\(points)\(suffix).png"))
  }
}
