import AppKit

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: Background.swift <output.png>\n".utf8))
    exit(64)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let canvasSize = NSSize(width: 660, height: 420)
let image = NSImage(size: canvasSize)

image.lockFocus()
guard let context = NSGraphicsContext.current?.cgContext else {
    FileHandle.standardError.write(Data("error: unable to create drawing context\n".utf8))
    exit(1)
}

let colorSpace = CGColorSpaceCreateDeviceRGB()
let colors = [
    NSColor(calibratedRed: 0.976, green: 0.949, blue: 0.910, alpha: 1).cgColor,
    NSColor(calibratedRed: 0.925, green: 0.851, blue: 0.757, alpha: 1).cgColor,
] as CFArray
let locations: [CGFloat] = [0, 1]
if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) {
    context.drawLinearGradient(
        gradient,
        start: CGPoint(x: 0, y: canvasSize.height),
        end: CGPoint(x: canvasSize.width, y: 0),
        options: []
    )
}

let glowRect = NSRect(x: 190, y: 76, width: 280, height: 280)
let glow = NSBezierPath(ovalIn: glowRect)
NSColor(calibratedRed: 0.91, green: 0.63, blue: 0.30, alpha: 0.11).setFill()
glow.fill()

let title = "Install Lasso" as NSString
let subtitle = "Drag Lasso to Applications" as NSString
let titleStyle: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 28, weight: .semibold),
    .foregroundColor: NSColor(calibratedWhite: 0.10, alpha: 1),
]
let subtitleStyle: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 15, weight: .medium),
    .foregroundColor: NSColor(calibratedWhite: 0.30, alpha: 1),
]

func centeredOrigin(for text: NSString, attributes: [NSAttributedString.Key: Any], y: CGFloat) -> NSPoint {
    let size = text.size(withAttributes: attributes)
    return NSPoint(x: (canvasSize.width - size.width) / 2, y: y)
}

title.draw(at: centeredOrigin(for: title, attributes: titleStyle, y: 344), withAttributes: titleStyle)
subtitle.draw(
    at: centeredOrigin(for: subtitle, attributes: subtitleStyle, y: 316),
    withAttributes: subtitleStyle
)

let arrowColor = NSColor(calibratedRed: 0.56, green: 0.37, blue: 0.17, alpha: 0.62)
arrowColor.setStroke()
let arrow = NSBezierPath()
arrow.lineWidth = 2.5
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
arrow.move(to: NSPoint(x: 278, y: 205))
arrow.line(to: NSPoint(x: 382, y: 205))
arrow.move(to: NSPoint(x: 372, y: 215))
arrow.line(to: NSPoint(x: 382, y: 205))
arrow.line(to: NSPoint(x: 372, y: 195))
arrow.stroke()

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    FileHandle.standardError.write(Data("error: unable to encode DMG background\n".utf8))
    exit(1)
}

do {
    try png.write(to: outputURL, options: .atomic)
} catch {
    FileHandle.standardError.write(Data("error: unable to write DMG background: \(error)\n".utf8))
    exit(1)
}
