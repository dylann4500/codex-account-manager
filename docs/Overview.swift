import AppKit

let b = NSBitmapImageRep(
  bitmapDataPlanes: nil, pixelsWide: 2160, pixelsHigh: 900, bitsPerSample: 8, samplesPerPixel: 4,
  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let ctx = NSGraphicsContext(bitmapImageRep: b)!
NSGraphicsContext.current = ctx
ctx.cgContext.scaleBy(x: 2, y: 2)
func c(_ i: Int) -> NSColor {
  NSColor(
    srgbRed: CGFloat(i >> 16) / 255, green: CGFloat(i >> 8 & 255) / 255,
    blue: CGFloat(i & 255) / 255, alpha: 1)
}
func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: Int) {
  c(color).setFill()
  NSBezierPath(
    roundedRect: NSRect(x: x, y: 450 - y - h, width: w, height: h), xRadius: r, yRadius: r
  ).fill()
}
func t(
  _ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: Int,
  _ weight: NSFont.Weight = .regular
) {
  let font = NSFont.systemFont(ofSize: size, weight: weight)
  (s as NSString).draw(
    at: NSPoint(x: x, y: 450 - y - font.ascender + font.descender),
    withAttributes: [.font: font, .foregroundColor: c(color)])
}
let sky = 0x0963D6
NSGradient(starting: c(0xF3F9FF), ending: c(0x8ECAFF))!.draw(
  in: NSRect(x: 0, y: 0, width: 1080, height: 450), angle: 12)
for j in 0...6 {
  let r = CGFloat(j * 35 + 200)
  c(0xC3E4FF).setStroke()
  NSBezierPath(ovalIn: NSRect(x: 895 - r, y: 115 - r, width: 2 * r, height: 2 * r)).stroke()
}
NSImage(contentsOfFile: "icon.png")!.draw(in: NSRect(x: 47, y: 345, width: 64, height: 64))
t("Codex Account Manager", 121, 60, 22, 0x10356B, .semibold)
t("Switch accounts.", 52, 127, 53, 0x0B2551, .bold)
t("Keep the chat.", 52, 188, 53, sky, .bold)
t("Pick up the same local thread in the next profile.", 55, 272, 20, 0x244873)
var x: CGFloat = 55
for (label, w) in [("Control", 91), ("Option", 84), ("Command", 116), ("]", 46)] {
  box(x, 332, CGFloat(w), 48, 10, 0xA2C6EF)
  box(x, 330, CGFloat(w), 47, 10, 0xFFFFFF)
  let width = (label as NSString).size(withAttributes: [
    .font: NSFont.systemFont(ofSize: 18, weight: .medium)
  ]).width
  t(label, x + (CGFloat(w) - width) / 2, 342, 18, 0x10356B, .medium)
  x += CGFloat(w + 9)
}
box(632, 42, 394, 388, 22, 0x77B4F2)
box(626, 32, 394, 388, 22, 0xF9FCFF)
let ink = 0x112D55
t("Codex Account Manager", 650, 51, 16, 0x405E81, .semibold)
for (i, s) in ["Main  ·  Open", "Studio", "Personal"].enumerated() {
  let y = CGFloat(87 + i * 39)
  box(649, y, 25, 25, 13, i == 0 ? 0x1169DA : 0xDDEEFF)
  t(String(i + 1), 657, y + 2, 15, i == 0 ? 0xFFFFFF : ink, .semibold)
  t(s, 687, y, 18, ink, .medium)
}
box(645, 205, 356, 1, 0, 0xCFE3F8)
box(638, 217, 370, 39, 9, 0x1068D9)
t("Next Profile  →  Studio", 651, 225, 18, 0xFFFFFF, .medium)
t("⌘N", 956, 225, 18, 0xFFFFFF)
t("Quit & Continue in Next Profile", 651, 264, 15, 0x456288)
t("⌃⌥⌘]", 924, 263, 16, 0x456288)
for (i, s) in ["Resume Latest in Main", "Recent Chats in Main", "Projects in Main"].enumerated() {
  let y = CGFloat(299 + i * 36)
  t(s, 651, y, 18, ink)
  if i > 0 { t("›", 978, y - 5, 23, ink, .medium) }
}
try b.representation(using: .png, properties: [:])!.write(
  to: URL(fileURLWithPath: "docs/overview.png"))
