import AppKit
import CoreGraphics
import Foundation

func drawAppIcon(size: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    guard let ctx = NSGraphicsContext.current?.cgContext else {
        image.unlockFocus()
        return image
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS icon safe-area inset (~10% padding around squircle)
    let inset = size * 0.098
    let rect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius = rect.width * 0.2237
    let squirclePath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Drop shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.02),
        blur: size * 0.04,
        color: NSColor.black.withAlphaComponent(0.35).cgColor
    )
    ctx.addPath(squirclePath)
    ctx.setFillColor(NSColor(calibratedRed: 0.09, green: 0.12, blue: 0.19, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle for glass background & highlights
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()

    // Deep translucent glass gradient background
    let bgColors = [
        NSColor(calibratedRed: 0.14, green: 0.19, blue: 0.30, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.07, green: 0.10, blue: 0.17, alpha: 1.0).cgColor
    ] as CFArray
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: size * 0.5, y: size),
            end: CGPoint(x: size * 0.5, y: 0),
            options: []
        )
    }

    // Subtle top-left glass specular sheen
    let sheenColors = [
        NSColor(calibratedRed: 0.45, green: 0.78, blue: 1.0, alpha: 0.24).cgColor,
        NSColor(calibratedRed: 0.45, green: 0.78, blue: 1.0, alpha: 0.0).cgColor
    ] as CFArray
    if let sheenGradient = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            sheenGradient,
            startCenter: CGPoint(x: rect.minX + rect.width * 0.25, y: rect.maxY - rect.height * 0.15),
            startRadius: 0,
            endCenter: CGPoint(x: rect.minX + rect.width * 0.25, y: rect.maxY - rect.height * 0.15),
            endRadius: rect.width * 0.75,
            options: []
        )
    }

    // Inner glass ring track
    let center = CGPoint(x: size * 0.5, y: size * 0.48)
    let ringRadius = rect.width * 0.285
    let lineWidth = rect.width * 0.072

    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.12).cgColor)
    ctx.setLineWidth(lineWidth)
    ctx.addArc(center: center, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()

    // Luminous progress arc (270 degrees clockwise from top)
    let startAngle = CGFloat.pi / 2.0
    let endAngle = startAngle - CGFloat.pi * 1.5

    let arcPath = CGMutablePath()
    arcPath.addArc(center: center, radius: ringRadius, startAngle: startAngle, endAngle: endAngle, clockwise: true)

    let strokedArc = arcPath.copy(
        strokingWithWidth: lineWidth,
        lineCap: .round,
        lineJoin: .round,
        miterLimit: 10
    )

    ctx.saveGState()
    ctx.setShadow(
        offset: .zero,
        blur: size * 0.035,
        color: NSColor(calibratedRed: 0.36, green: 0.75, blue: 1.0, alpha: 0.55).cgColor
    )
    ctx.addPath(strokedArc)
    ctx.clip()

    let arcColors = [
        NSColor(calibratedRed: 0.34, green: 0.86, blue: 0.96, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.36, green: 0.56, blue: 1.0, alpha: 1.0).cgColor
    ] as CFArray
    if let arcGradient = CGGradient(colorsSpace: colorSpace, colors: arcColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            arcGradient,
            start: CGPoint(x: rect.minX, y: rect.maxY),
            end: CGPoint(x: rect.maxX, y: rect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    // Minimalist clock hand / focus dot inside the ring
    let handLength = ringRadius * 0.48
    let handPath = CGMutablePath()
    handPath.move(to: center)
    handPath.addLine(to: CGPoint(x: center.x + handLength * 0.55, y: center.y + handLength * 0.82))
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.92).cgColor)
    ctx.setLineWidth(lineWidth * 0.55)
    ctx.setLineCap(.round)
    ctx.addPath(handPath)
    ctx.strokePath()

    // Center glass dot
    let dotRadius = lineWidth * 0.55
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.95).cgColor)
    ctx.fillEllipse(in: CGRect(
        x: center.x - dotRadius,
        y: center.y - dotRadius,
        width: dotRadius * 2,
        height: dotRadius * 2
    ))

    // Subtle Pomodoro leaf / top stem accent above the ring
    let leafWidth = rect.width * 0.14
    let leafHeight = rect.width * 0.075
    let leafCenter = CGPoint(x: center.x + leafWidth * 0.2, y: center.y + ringRadius + lineWidth * 1.15)
    let leafPath = CGMutablePath()
    leafPath.move(to: CGPoint(x: leafCenter.x - leafWidth * 0.5, y: leafCenter.y - leafHeight * 0.2))
    leafPath.addQuadCurve(
        to: CGPoint(x: leafCenter.x + leafWidth * 0.5, y: leafCenter.y + leafHeight * 0.35),
        control: CGPoint(x: leafCenter.x - leafWidth * 0.05, y: leafCenter.y + leafHeight * 0.95)
    )
    leafPath.addQuadCurve(
        to: CGPoint(x: leafCenter.x - leafWidth * 0.5, y: leafCenter.y - leafHeight * 0.2),
        control: CGPoint(x: leafCenter.x + leafWidth * 0.1, y: leafCenter.y - leafHeight * 0.55)
    )
    ctx.setFillColor(NSColor(calibratedRed: 0.34, green: 0.88, blue: 0.65, alpha: 0.92).cgColor)
    ctx.addPath(leafPath)
    ctx.fillPath()

    ctx.restoreGState()

    // Subtle glass rim border
    ctx.addPath(squirclePath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.24).cgColor)
    ctx.setLineWidth(size * 0.006)
    ctx.strokePath()

    image.unlockFocus()
    return image
}

let outputPath = CommandLine.arguments[1]
let iconImage = drawAppIcon(size: 1024)
guard let tiffData = iconImage.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiffData),
      let pngData = bitmap.representation(using: .png, properties: [:]) else {
    fputs("Failed to render PNG icon\n", stderr)
    exit(1)
}
try pngData.write(to: URL(fileURLWithPath: outputPath))
print("Generated \(outputPath)")
