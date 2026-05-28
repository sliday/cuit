#!/usr/bin/env swift
// Generates the OG/social card (1200x630) and the favicon set for cuit.app.
//
// Output (writes to ./Resources/web-out by default, or arg #1):
//   og.png                1200x630  — Open Graph + Twitter card
//   favicon.ico           multi-size 16/32/48
//   favicon-16x16.png
//   favicon-32x32.png
//   favicon-48x48.png
//   apple-touch-icon.png  180x180
//   icon-192.png          192x192   — PWA manifest
//   icon-512.png          512x512   — PWA manifest
//   safari-pinned-tab.svg monochrome mask icon

import Foundation
import AppKit

let outDir = CommandLine.arguments.dropFirst().first ?? "./Resources/web-out"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

// MARK: - Shared helpers

func renderBitmap(width: Int, height: Int, _ body: (CGContext) -> Void) -> CGImage? {
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil, width: width, height: height,
        bitsPerComponent: 8, bytesPerRow: 0,
        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    body(ctx)
    return ctx.makeImage()
}

func writePNG(_ image: CGImage, to path: String) {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else { return }
    try? data.write(to: URL(fileURLWithPath: path))
    print("wrote", path)
}

// Draws the cuit purple-ring glyph centered at `center` with `radius` (outer).
func drawCuitGlyph(_ ctx: CGContext, center: CGPoint, radius: CGFloat, dim: CGFloat) {
    // Outer purple halo
    let haloColors = [
        CGColor(red: 0.55, green: 0.20, blue: 1.0, alpha: 0.55),
        CGColor(red: 0.55, green: 0.20, blue: 1.0, alpha: 0.0)
    ] as CFArray
    let haloGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: haloColors, locations: [0, 1])!
    ctx.drawRadialGradient(haloGrad,
                           startCenter: center, startRadius: radius * 0.4,
                           endCenter: center, endRadius: radius * 1.6,
                           options: [])

    let ringWidth = radius * 0.20
    ctx.setStrokeColor(red: 0.69, green: 0.42, blue: 1.0, alpha: 0.95)
    ctx.setLineWidth(ringWidth)
    ctx.setShadow(offset: .zero, blur: dim * 0.04,
                  color: CGColor(red: 0.55, green: 0.20, blue: 1.0, alpha: 0.9))
    ctx.beginPath()
    ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()

    ctx.setShadow(offset: .zero, blur: dim * 0.012,
                  color: CGColor(red: 0.9, green: 0.7, blue: 1.0, alpha: 0.9))
    ctx.setStrokeColor(red: 0.95, green: 0.85, blue: 1.0, alpha: 0.9)
    ctx.setLineWidth(ringWidth * 0.35)
    ctx.beginPath()
    ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()

    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    ctx.beginPath()
    ctx.addArc(center: center, radius: radius - ringWidth * 0.5,
               startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.clip()
    let voidColors = [
        CGColor(red: 0.02, green: 0.0, blue: 0.05, alpha: 1.0),
        CGColor(red: 0.06, green: 0.03, blue: 0.16, alpha: 1.0)
    ] as CFArray
    let voidGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: voidColors, locations: [0, 1])!
    ctx.drawRadialGradient(voidGrad,
                           startCenter: center, startRadius: 0,
                           endCenter: center, endRadius: radius,
                           options: [])
    ctx.restoreGState()

    var rng = SystemRandomNumberGenerator()
    let particles = max(40, Int(dim / 6))
    ctx.setShadow(offset: .zero, blur: dim * 0.006,
                  color: CGColor(red: 0.85, green: 0.7, blue: 1.0, alpha: 0.9))
    for _ in 0..<particles {
        let a = CGFloat.random(in: 0..<(.pi * 2), using: &rng)
        let rOff = CGFloat.random(in: -0.05...0.08, using: &rng)
        let r = radius + dim * rOff
        let x = center.x + cos(a) * r
        let y = center.y + sin(a) * r
        let sz = CGFloat.random(in: dim * 0.0035...dim * 0.012, using: &rng)
        let alpha = CGFloat.random(in: 0.3...0.95, using: &rng)
        ctx.setFillColor(red: 0.95, green: 0.85, blue: 1.0, alpha: alpha)
        ctx.fillEllipse(in: CGRect(x: x - sz/2, y: y - sz/2, width: sz, height: sz))
    }
}

func drawString(_ ctx: CGContext, text: String, at point: CGPoint,
                font: NSFont, color: NSColor, attrs extra: [NSAttributedString.Key: Any] = [:]) {
    var attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color
    ]
    for (k, v) in extra { attrs[k] = v }
    let attributed = NSAttributedString(string: text, attributes: attrs)
    let line = CTLineCreateWithAttributedString(attributed)
    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.translateBy(x: point.x, y: point.y)
    ctx.scaleBy(x: 1, y: 1)
    ctx.textPosition = .zero
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

// MARK: - OG image (1200x630)

let ogW = 1200, ogH = 630
if let img = renderBitmap(width: ogW, height: ogH, { ctx in
    let W = CGFloat(ogW), H = CGFloat(ogH)

    let bgColors = [
        CGColor(red: 0.04, green: 0.04, blue: 0.06, alpha: 1.0),
        CGColor(red: 0.09, green: 0.05, blue: 0.16, alpha: 1.0)
    ] as CFArray
    let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                        colors: bgColors, locations: [0, 1])!
    ctx.drawLinearGradient(bg,
                           start: CGPoint(x: 0, y: H),
                           end: CGPoint(x: W, y: 0),
                           options: [])

    // Glyph on the left
    drawCuitGlyph(ctx, center: CGPoint(x: W * 0.22, y: H * 0.5),
                  radius: 130, dim: W)

    // Wordmark
    let titleFont = NSFont.systemFont(ofSize: 88, weight: .bold)
    drawString(ctx, text: "cuit",
               at: CGPoint(x: W * 0.42, y: H * 0.62),
               font: titleFont, color: .white)

    let subFont = NSFont.systemFont(ofSize: 36, weight: .medium)
    drawString(ctx, text: "Close Unused Apps Automatically.",
               at: CGPoint(x: W * 0.42, y: H * 0.50),
               font: subFont,
               color: NSColor(red: 0.69, green: 0.42, blue: 1.0, alpha: 1.0))

    let tagFont = NSFont.systemFont(ofSize: 22, weight: .regular)
    drawString(ctx, text: "Native macOS menu-bar utility · Free · MIT",
               at: CGPoint(x: W * 0.42, y: H * 0.40),
               font: tagFont,
               color: NSColor(white: 0.62, alpha: 1.0))

    let urlFont = NSFont.monospacedSystemFont(ofSize: 20, weight: .regular)
    drawString(ctx, text: "cuit.app",
               at: CGPoint(x: W * 0.42, y: H * 0.26),
               font: urlFont,
               color: NSColor(white: 0.45, alpha: 1.0))
}) {
    writePNG(img, to: "\(outDir)/og.png")
}

// MARK: - Favicons (PWA + Apple)

let faviconSizes: [(Int, String)] = [
    (16,  "favicon-16x16.png"),
    (32,  "favicon-32x32.png"),
    (48,  "favicon-48x48.png"),
    (180, "apple-touch-icon.png"),
    (192, "icon-192.png"),
    (512, "icon-512.png")
]
for (size, name) in faviconSizes {
    if let img = renderBitmap(width: size, height: size, { ctx in
        let dim = CGFloat(size)
        // Black squircle background
        let corner = dim * 0.22
        ctx.saveGState()
        let path = CGPath(roundedRect: CGRect(x: 0, y: 0, width: dim, height: dim),
                          cornerWidth: corner, cornerHeight: corner, transform: nil)
        ctx.addPath(path)
        ctx.clip()
        ctx.setFillColor(red: 0.05, green: 0.04, blue: 0.10, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: dim, height: dim))
        drawCuitGlyph(ctx, center: CGPoint(x: dim / 2, y: dim / 2),
                      radius: dim * 0.32, dim: dim)
        ctx.restoreGState()
    }) {
        writePNG(img, to: "\(outDir)/\(name)")
    }
}

// MARK: - Safari mask icon (monochrome SVG)
let mask = """
<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16">
  <circle cx="8" cy="8" r="5" fill="none" stroke="#000" stroke-width="1.5"/>
</svg>
"""
try? mask.write(toFile: "\(outDir)/safari-pinned-tab.svg",
                atomically: true, encoding: .utf8)
print("wrote \(outDir)/safari-pinned-tab.svg")
