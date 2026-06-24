import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assetsDir = root.appendingPathComponent("Apps/TodoCalendarApp/Assets.xcassets/AppIcon.appiconset")
let resourcesDir = root.appendingPathComponent("Resources")
let buildIconset = root.appendingPathComponent("Build/AppIcon.iconset")
let masterURL = assetsDir.appendingPathComponent("Icon-1024.png")

try FileManager.default.createDirectory(at: assetsDir, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: resourcesDir, withIntermediateDirectories: true)
try? FileManager.default.removeItem(at: buildIconset)
try FileManager.default.createDirectory(at: buildIconset, withIntermediateDirectories: true)

func color(_ hex: String) -> NSColor {
    var value: UInt64 = 0
    Scanner(string: hex).scanHexInt64(&value)
    return NSColor(
        calibratedRed: CGFloat((value >> 16) & 0xff) / 255,
        green: CGFloat((value >> 8) & 0xff) / 255,
        blue: CGFloat(value & 0xff) / 255,
        alpha: 1
    )
}

func roundedRect(_ rect: CGRect, radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
}

func drawShadowedPath(_ path: NSBezierPath, fill: NSColor, shadowColor: NSColor, blur: CGFloat, offset: CGSize) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = shadowColor
    shadow.shadowBlurRadius = blur
    shadow.shadowOffset = offset
    shadow.set()
    fill.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
}

func drawLine(from start: CGPoint, to end: CGPoint, color: NSColor, width: CGFloat, cap: CGLineCap = .round) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    context.saveGState()
    context.setStrokeColor(color.cgColor)
    context.setLineWidth(width)
    context.setLineCap(cap)
    context.move(to: start)
    context.addLine(to: end)
    context.strokePath()
    context.restoreGState()
}

func drawCheck(center: CGPoint, size: CGFloat, color: NSColor) {
    let path = NSBezierPath()
    path.move(to: CGPoint(x: center.x - size * 0.36, y: center.y - size * 0.02))
    path.line(to: CGPoint(x: center.x - size * 0.10, y: center.y - size * 0.28))
    path.line(to: CGPoint(x: center.x + size * 0.40, y: center.y + size * 0.30))
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    path.lineWidth = size * 0.12
    color.setStroke()
    path.stroke()
}

func writePNG(_ image: NSImage, to url: URL) throws {
    guard
        let tiff = image.tiffRepresentation,
        let bitmap = NSBitmapImageRep(data: tiff),
        let png = bitmap.representation(using: .png, properties: [:])
    else {
        throw NSError(domain: "IconGenerator", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unable to encode PNG"])
    }
    try png.write(to: url)
}

func resized(_ image: NSImage, size: Int) -> NSImage {
    let targetSize = NSSize(width: size, height: size)
    let output = NSImage(size: targetSize)
    output.lockFocus()
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(in: CGRect(origin: .zero, size: targetSize), from: .zero, operation: .copy, fraction: 1)
    output.unlockFocus()
    return output
}

let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))

image.lockFocus()
NSGraphicsContext.current?.imageInterpolation = .high

let canvas = CGRect(x: 0, y: 0, width: size, height: size)
let background = roundedRect(canvas.insetBy(dx: 32, dy: 32), radius: 224)
let bgGradient = NSGradient(colors: [
    color("0B3D5C"),
    color("166C75"),
    color("F2B85C")
])!
bgGradient.draw(in: background, angle: 35)

NSColor(calibratedWhite: 1, alpha: 0.16).setFill()
roundedRect(CGRect(x: 76, y: 608, width: 520, height: 300), radius: 150).fill()

NSColor(calibratedWhite: 1, alpha: 0.08).setFill()
roundedRect(CGRect(x: 578, y: 122, width: 310, height: 704), radius: 155).fill()

let card = roundedRect(CGRect(x: 160, y: 176, width: 704, height: 672), radius: 92)
drawShadowedPath(
    card,
    fill: color("FFFDF5"),
    shadowColor: NSColor(calibratedRed: 0.02, green: 0.05, blue: 0.08, alpha: 0.30),
    blur: 48,
    offset: CGSize(width: 0, height: -22)
)

let header = roundedRect(CGRect(x: 160, y: 664, width: 704, height: 184), radius: 92)
NSGraphicsContext.saveGraphicsState()
card.addClip()
let headerGradient = NSGradient(colors: [color("FFCF6B"), color("FF9D4A")])!
headerGradient.draw(in: header, angle: 0)
NSGraphicsContext.restoreGraphicsState()

for x in [322.0, 702.0] {
    drawShadowedPath(
        roundedRect(CGRect(x: x - 38, y: 780, width: 76, height: 134), radius: 38),
        fill: color("EBF3F0"),
        shadowColor: NSColor(calibratedWhite: 0, alpha: 0.16),
        blur: 12,
        offset: CGSize(width: 0, height: -5)
    )
    drawShadowedPath(
        roundedRect(CGRect(x: x - 25, y: 820, width: 50, height: 124), radius: 25),
        fill: color("365960"),
        shadowColor: NSColor(calibratedWhite: 0, alpha: 0.12),
        blur: 8,
        offset: CGSize(width: 0, height: -3)
    )
}

let lineColor = color("5F6C68")
let rows: [(CGFloat, String, String)] = [
    (548, "E55245", "2FB49C"),
    (442, "2FB49C", "FFB84D"),
    (336, "F4A344", "3F66B5")
]

for (index, row) in rows.enumerated() {
    let y = row.0
    drawShadowedPath(
        roundedRect(CGRect(x: 238, y: y - 22, width: 44, height: 44), radius: 22),
        fill: color(row.1),
        shadowColor: NSColor(calibratedWhite: 0, alpha: 0.10),
        blur: 5,
        offset: CGSize(width: 0, height: -2)
    )
    drawLine(from: CGPoint(x: 328, y: y), to: CGPoint(x: 620, y: y), color: lineColor.withAlphaComponent(0.78), width: 28)
    if index == 0 {
        drawCheck(center: CGPoint(x: 260, y: y + 1), size: 54, color: .white)
    }
}

let pinOuter = NSBezierPath()
pinOuter.move(to: CGPoint(x: 728, y: 230))
pinOuter.curve(to: CGPoint(x: 826, y: 372), controlPoint1: CGPoint(x: 764, y: 282), controlPoint2: CGPoint(x: 826, y: 322))
pinOuter.curve(to: CGPoint(x: 728, y: 492), controlPoint1: CGPoint(x: 826, y: 438), controlPoint2: CGPoint(x: 782, y: 492))
pinOuter.curve(to: CGPoint(x: 630, y: 372), controlPoint1: CGPoint(x: 674, y: 492), controlPoint2: CGPoint(x: 630, y: 438))
pinOuter.curve(to: CGPoint(x: 728, y: 230), controlPoint1: CGPoint(x: 630, y: 322), controlPoint2: CGPoint(x: 692, y: 282))
pinOuter.close()
drawShadowedPath(
    pinOuter,
    fill: color("3565B8"),
    shadowColor: NSColor(calibratedRed: 0.02, green: 0.08, blue: 0.17, alpha: 0.28),
    blur: 24,
    offset: CGSize(width: 0, height: -10)
)

drawShadowedPath(
    roundedRect(CGRect(x: 684, y: 380, width: 88, height: 88), radius: 44),
    fill: color("F4FAFB"),
    shadowColor: NSColor(calibratedWhite: 0, alpha: 0.05),
    blur: 4,
    offset: .zero
)

let micPath = NSBezierPath()
micPath.appendOval(in: CGRect(x: 360, y: 258, width: 88, height: 142))
drawShadowedPath(
    micPath,
    fill: color("2B6B7A"),
    shadowColor: NSColor(calibratedWhite: 0, alpha: 0.16),
    blur: 14,
    offset: CGSize(width: 0, height: -5)
)
drawLine(from: CGPoint(x: 324, y: 334), to: CGPoint(x: 324, y: 362), color: color("2B6B7A"), width: 24)
drawLine(from: CGPoint(x: 484, y: 334), to: CGPoint(x: 484, y: 362), color: color("2B6B7A"), width: 24)
let micArc = NSBezierPath()
micArc.appendArc(withCenter: CGPoint(x: 404, y: 360), radius: 88, startAngle: 200, endAngle: 340, clockwise: false)
micArc.lineWidth = 25
color("2B6B7A").setStroke()
micArc.stroke()
drawLine(from: CGPoint(x: 404, y: 246), to: CGPoint(x: 404, y: 284), color: color("2B6B7A"), width: 24)
drawLine(from: CGPoint(x: 358, y: 236), to: CGPoint(x: 450, y: 236), color: color("2B6B7A"), width: 25)

NSColor(calibratedWhite: 1, alpha: 0.16).setFill()
roundedRect(CGRect(x: 96, y: 604, width: 380, height: 300), radius: 150).fill()

image.unlockFocus()

try writePNG(image, to: masterURL)

let assetOutputs: [(String, Int)] = [
    ("Icon-16.png", 16),
    ("Icon-16@2x.png", 32),
    ("Icon-32.png", 32),
    ("Icon-32@2x.png", 64),
    ("Icon-128.png", 128),
    ("Icon-128@2x.png", 256),
    ("Icon-256.png", 256),
    ("Icon-256@2x.png", 512),
    ("Icon-512.png", 512),
    ("Icon-512@2x.png", 1024)
]

for (filename, iconSize) in assetOutputs {
    try writePNG(resized(image, size: iconSize), to: assetsDir.appendingPathComponent(filename))
}

let iconsetOutputs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, iconSize) in iconsetOutputs {
    try writePNG(resized(image, size: iconSize), to: buildIconset.appendingPathComponent(filename))
}

let contents = """
{
  "images" : [
    { "filename" : "Icon-1024.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" },
    { "filename" : "Icon-16.png", "idiom" : "mac", "scale" : "1x", "size" : "16x16" },
    { "filename" : "Icon-16@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "16x16" },
    { "filename" : "Icon-32.png", "idiom" : "mac", "scale" : "1x", "size" : "32x32" },
    { "filename" : "Icon-32@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "32x32" },
    { "filename" : "Icon-128.png", "idiom" : "mac", "scale" : "1x", "size" : "128x128" },
    { "filename" : "Icon-128@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "128x128" },
    { "filename" : "Icon-256.png", "idiom" : "mac", "scale" : "1x", "size" : "256x256" },
    { "filename" : "Icon-256@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "256x256" },
    { "filename" : "Icon-512.png", "idiom" : "mac", "scale" : "1x", "size" : "512x512" },
    { "filename" : "Icon-512@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "512x512" }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
"""
try contents.write(to: assetsDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", buildIconset.path, "-o", resourcesDir.appendingPathComponent("AppIcon.icns").path]
try process.run()
process.waitUntilExit()

if process.terminationStatus != 0 {
    throw NSError(domain: "IconGenerator", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey: "iconutil failed"])
}

print("Generated app icons at \(assetsDir.path) and \(resourcesDir.appendingPathComponent("AppIcon.icns").path)")
