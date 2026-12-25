#!/usr/bin/env swift
// Generate the app's AppIcon.icns: a pen nib and one stroke of highlighter on paper.
// Usage: swift app/scripts/make_icon.swift [output.icns]
import AppKit
import CoreGraphics
import Foundation

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "app/Resources/AppIcon.icns"

func color(_ hex: UInt32, alpha: CGFloat = 1.0) -> CGColor {
    CGColor(
        colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
        components: [
            CGFloat((hex >> 16) & 0xFF) / 255.0,
            CGFloat((hex >> 8) & 0xFF) / 255.0,
            CGFloat(hex & 0xFF) / 255.0,
            alpha,
        ]
    )!
}

func drawIcon(size px: Int) -> NSBitmapImageRep {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: s, height: s)

    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!

    // Flip to top-left origin so the nib's coordinates match SwiftUI directly.
    ctx.translateBy(x: 0, y: s)
    ctx.scaleBy(x: 1, y: -1)

    // Standard macOS Big Sur+ icon inset (~9.7% margin, continuous-feel rounded rect).
    let inset = s * (100.0 / 1024.0)
    let box = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let radius = box.width * 0.225
    let squircle = CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Soft shadow under a sheet of paper.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.018), blur: s * 0.032, color: color(0x000000, alpha: 0.28))
    ctx.addPath(squircle)
    ctx.setFillColor(color(0xFFFFFF))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let paper = CGGradient(colorsSpace: cs, colors: [color(0xFFFFFF), color(0xEEF2FF)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(paper, start: CGPoint(x: box.midX, y: box.minY), end: CGPoint(x: box.midX, y: box.maxY), options: [])
    ctx.addPath(squircle)
    ctx.setStrokeColor(color(0x15171C, alpha: 0.10))
    ctx.setLineWidth(max(1.0, s * 0.006))
    ctx.strokePath()

    // The mark in a 28 box, writing at its top-left tip (same curves as NibShape).
    let side = box.width * 0.70, k = side / 28.0
    let origin = CGPoint(x: box.midX - side * 0.47, y: box.midY - side * 0.44)
    let r = CGFloat(0.5).squareRoot()
    func q(_ along: CGFloat, _ out: CGFloat) -> CGPoint {
        CGPoint(x: origin.x + (3 + (along + out) * r) * k, y: origin.y + (3 + (along - out) * r) * k)
    }

    // One stroke of highlighter, the line it has just drawn.
    ctx.saveGState()
    ctx.setStrokeColor(color(0xFFE14D))
    ctx.setLineWidth(box.width * 0.13)
    ctx.setLineCap(.round)
    let tip = q(0, 0)
    ctx.move(to: CGPoint(x: tip.x + box.width * 0.03, y: tip.y + box.width * 0.015))
    ctx.addLine(to: CGPoint(x: box.maxX - box.width * 0.17, y: tip.y + box.width * 0.015))
    ctx.strokePath()
    ctx.restoreGState()

    let nib = CGMutablePath()
    nib.move(to: q(0, 0))
    nib.addCurve(to: q(16, 8.6), control1: q(6, 1.4), control2: q(12, 5.6))
    nib.addCurve(to: q(23.6, 5.4), control1: q(18.8, 10.6), control2: q(22, 8.4))
    nib.addCurve(to: q(23.6, -5.4), control1: q(25.4, 2), control2: q(25.4, -2))
    nib.addCurve(to: q(16, -8.6), control1: q(22, -8.4), control2: q(18.8, -10.6))
    nib.addCurve(to: q(0, 0), control1: q(12, -5.6), control2: q(6, -1.4))
    nib.closeSubpath()
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03, color: color(0x1D39C4, alpha: 0.35))
    ctx.addPath(nib)
    ctx.setFillColor(color(0x2F54EB))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(nib)
    ctx.clip()
    let inkGrad = CGGradient(colorsSpace: cs, colors: [color(0x5C7CFA), color(0x2F54EB), color(0x1D39C4)] as CFArray, locations: [0, 0.5, 1])!
    ctx.drawLinearGradient(inkGrad, start: q(4, 6), end: q(26, -4), options: [])
    ctx.restoreGState()

    // Slit and breather hole.
    ctx.setStrokeColor(color(0xFFFFFF))
    ctx.setLineWidth(1 * k)
    ctx.setLineCap(.round)
    ctx.move(to: q(1.5, 0))
    ctx.addLine(to: q(14, 0))
    ctx.strokePath()
    let hole = q(14, 0)
    ctx.setFillColor(color(0xFFFFFF))
    ctx.fillEllipse(in: CGRect(x: hole.x - 1.9 * k, y: hole.y - 1.9 * k, width: 3.8 * k, height: 3.8 * k))

    ctx.restoreGState()  // unclip squircle
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let fm = FileManager.default
let tmpDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Freefall-\(ProcessInfo.processInfo.processIdentifier).iconset")
try? fm.removeItem(at: tmpDir)
try fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)

// iconset names: icon_<pt>x<pt>.png and the 2x variant with an "@2x" suffix.
let specs: [(String, Int)] = [16, 32, 128, 256, 512].flatMap { pt in
    [1, 2].map { scale in ("icon_\(pt)x\(pt)\(scale == 2 ? "@" + "2x" : "").png", pt * scale) }
}

for (name, px) in specs {
    let rep = drawIcon(size: px)
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: tmpDir.appendingPathComponent(name))
}

let outURL = URL(fileURLWithPath: outPath)
try fm.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", tmpDir.path, "-o", outURL.path]
try proc.run()
proc.waitUntilExit()
guard proc.terminationStatus == 0 else {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(1)
}

// Keep a 512px preview copy only if FREEFALL_ICON_PREVIEW is set.
if let preview = ProcessInfo.processInfo.environment["FREEFALL_ICON_PREVIEW"], !preview.isEmpty {
    try? fm.removeItem(atPath: preview)
    try fm.copyItem(at: tmpDir.appendingPathComponent("icon_512x512.png"), to: URL(fileURLWithPath: preview))
}

try? fm.removeItem(at: tmpDir)
print("wrote \(outURL.path)")
