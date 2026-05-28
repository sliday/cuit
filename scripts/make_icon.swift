#!/usr/bin/env swift
import Foundation
import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins

let sizes = [16, 32, 64, 128, 256, 512, 1024]
let outDir = CommandLine.arguments.dropFirst().first ?? "./Resources/icon-out"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

@discardableResult
func renderIcon(size: Int, to url: URL) -> Bool {
    let dim = CGFloat(size)
    let scale: CGFloat = 1
    guard let context = CGContext(
        data: nil,
        width: Int(dim * scale),
        height: Int(dim * scale),
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return false }

    context.scaleBy(x: scale, y: scale)

    // Rounded square base (Squircle-ish), iOS-style continuous corner
    let cornerRadius = dim * 0.2237
    let baseRect = CGRect(x: 0, y: 0, width: dim, height: dim)
    let basePath = CGPath(roundedRect: baseRect,
                          cornerWidth: cornerRadius,
                          cornerHeight: cornerRadius,
                          transform: nil)
    context.saveGState()
    context.addPath(basePath)
    context.clip()

    // Background gradient: deep black to charcoal
    let bgColors = [
        CGColor(red: 0.04, green: 0.04, blue: 0.06, alpha: 1.0),
        CGColor(red: 0.10, green: 0.06, blue: 0.18, alpha: 1.0)
    ] as CFArray
    let bgGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                            colors: bgColors, locations: [0, 1])!
    context.drawLinearGradient(bgGrad,
                               start: CGPoint(x: 0, y: dim),
                               end: CGPoint(x: dim, y: 0),
                               options: [])

    let center = CGPoint(x: dim / 2, y: dim / 2)

    // Outer purple glow halo
    let haloColors = [
        CGColor(red: 0.55, green: 0.20, blue: 1.0, alpha: 0.55),
        CGColor(red: 0.55, green: 0.20, blue: 1.0, alpha: 0.0)
    ] as CFArray
    let haloGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: haloColors, locations: [0, 1])!
    context.drawRadialGradient(haloGrad,
                               startCenter: center, startRadius: dim * 0.18,
                               endCenter: center, endRadius: dim * 0.55,
                               options: [])

    // Glowing ring (outer)
    let ringOuter = dim * 0.34
    let ringWidth = dim * 0.07
    context.setStrokeColor(red: 0.69, green: 0.42, blue: 1.0, alpha: 0.95)
    context.setLineWidth(ringWidth)
    context.setShadow(
        offset: .zero,
        blur: dim * 0.10,
        color: CGColor(red: 0.55, green: 0.20, blue: 1.0, alpha: 0.9)
    )
    context.beginPath()
    context.addArc(center: center, radius: ringOuter,
                   startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.strokePath()

    // Inner brighter ring
    context.setShadow(offset: .zero, blur: dim * 0.04,
                      color: CGColor(red: 0.9, green: 0.7, blue: 1.0, alpha: 0.9))
    context.setStrokeColor(red: 0.95, green: 0.85, blue: 1.0, alpha: 0.9)
    context.setLineWidth(ringWidth * 0.35)
    context.beginPath()
    context.addArc(center: center, radius: ringOuter,
                   startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.strokePath()

    // Inner dark void
    let voidColors = [
        CGColor(red: 0.02, green: 0.0, blue: 0.05, alpha: 1.0),
        CGColor(red: 0.08, green: 0.04, blue: 0.20, alpha: 1.0)
    ] as CFArray
    let voidGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: voidColors, locations: [0, 1])!
    context.saveGState()
    context.setShadow(offset: .zero, blur: 0, color: nil)
    let innerR = ringOuter - ringWidth * 0.5
    context.beginPath()
    context.addArc(center: center, radius: innerR,
                   startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.clip()
    context.drawRadialGradient(voidGrad,
                               startCenter: center, startRadius: 0,
                               endCenter: center, endRadius: innerR,
                               options: [])
    context.restoreGState()

    // Sparkle particles around the ring
    context.setShadow(offset: .zero, blur: dim * 0.02,
                      color: CGColor(red: 0.85, green: 0.7, blue: 1.0, alpha: 0.9))
    var rng = SystemRandomNumberGenerator()
    let particleCount = max(40, size / 6)
    for _ in 0..<particleCount {
        let angle = CGFloat.random(in: 0..<(.pi * 2), using: &rng)
        let radiusJitter = CGFloat.random(in: -0.05...0.08, using: &rng)
        let r = ringOuter + (dim * radiusJitter)
        let x = center.x + cos(angle) * r
        let y = center.y + sin(angle) * r
        let sz = CGFloat.random(in: dim * 0.005...dim * 0.018, using: &rng)
        let alpha = CGFloat.random(in: 0.3...0.95, using: &rng)
        context.setFillColor(red: 0.95, green: 0.85, blue: 1.0, alpha: alpha)
        context.fillEllipse(in: CGRect(x: x - sz/2, y: y - sz/2, width: sz, height: sz))
    }

    context.restoreGState()

    guard let cg = context.makeImage() else { return false }
    let rep = NSBitmapImageRep(cgImage: cg)
    guard let data = rep.representation(using: .png, properties: [:]) else { return false }
    try? data.write(to: url)
    print("wrote", url.path, size, "x", size)
    return true
}

for s in sizes {
    let url = URL(fileURLWithPath: outDir).appendingPathComponent("icon_\(s).png")
    _ = renderIcon(size: s, to: url)
}
