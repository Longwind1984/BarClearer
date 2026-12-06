#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

/// Deterministic macOS AppIcon generator for BarClearer ("Obsidian Veil" visual identity).
/// Masks `Resources/AppIconSource.png` into Apple's macOS HIG squircle geometry (9.8% margin,
/// 22.37% corner radius) with a brushed-titanium specular inner bevel and ambient drop shadow,
/// exports 16..1024px `.iconset` -> `Resources/AppIcon.icns`, and refreshes `docs/assets/app-icon.png`.

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let projectRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let resourcesDir = projectRoot.appendingPathComponent("Resources", isDirectory: true)
let sourceArtworkURL = resourcesDir.appendingPathComponent("AppIconSource.png")
let iconsetDir = resourcesDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
let icnsPath = resourcesDir.appendingPathComponent("AppIcon.icns")
let docsIconPath = projectRoot.appendingPathComponent("docs/assets/app-icon.png")

let sourceCGImage: CGImage? = {
    guard let img = NSImage(contentsOf: sourceArtworkURL) else { return nil }
    return img.cgImage(forProposedRect: nil, context: nil, hints: nil)
}()

func drawIcon(pixelSize: Int) -> CGImage {
    let s = CGFloat(pixelSize)
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create CGContext for size \(pixelSize)")
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // Exact Apple macOS HIG squircle geometry (9.8% margin, 22.37% corner radius).
    let margin = s * 0.098
    let tileRect = CGRect(x: margin, y: margin, width: s - margin * 2, height: s - margin * 2)
    let cornerRadius = tileRect.width * 0.2237
    let tilePath = CGPath(roundedRect: tileRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Ambient drop shadow beneath the tile.
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.018),
        blur: s * 0.036,
        color: CGColor(srgbRed: 0.01, green: 0.02, blue: 0.05, alpha: 0.45)
    )
    ctx.addPath(tilePath)
    ctx.setFillColor(CGColor(srgbRed: 0.055, green: 0.063, blue: 0.082, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle and composite the Obsidian Veil artwork (or procedural fallback).
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    if let sourceCGImage {
        ctx.draw(sourceCGImage, in: tileRect)
    } else {
        let fallbackColors: [CGColor] = [
            CGColor(srgbRed: 0.13, green: 0.15, blue: 0.19, alpha: 1.0),
            CGColor(srgbRed: 0.04, green: 0.05, blue: 0.07, alpha: 1.0),
        ]
        let grad = CGGradient(colorsSpace: colorSpace, colors: fallbackColors as CFArray, locations: [0.0, 1.0])!
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: tileRect.midX, y: tileRect.maxY),
            end: CGPoint(x: tileRect.midX, y: tileRect.minY),
            options: []
        )
    }

    // Crisp brushed-titanium inner specular rim.
    ctx.addPath(tilePath)
    ctx.setStrokeColor(CGColor(srgbRed: 0.91, green: 0.95, blue: 1.0, alpha: 0.17))
    ctx.setLineWidth(max(1.0, s * 0.0042))
    ctx.strokePath()
    ctx.restoreGState()

    guard let cgImage = ctx.makeImage() else {
        fatalError("Failed to render CGImage for size \(pixelSize)")
    }
    return cgImage
}

func savePNG(_ cgImage: CGImage, to url: URL) throws {
    let rep = NSBitmapImageRep(cgImage: cgImage)
    rep.size = NSSize(width: cgImage.width, height: cgImage.height)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "GenerateIcon", code: 1, userInfo: [NSLocalizedDescriptionKey: "PNG encoding failed"])
    }
    try data.write(to: url, options: .atomic)
}

let fm = FileManager.default
try? fm.removeItem(at: iconsetDir)
try fm.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

let specs: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for spec in specs {
    let image = drawIcon(pixelSize: spec.px)
    try savePNG(image, to: iconsetDir.appendingPathComponent(spec.name))
}

// Keep docs/assets/app-icon.png (512px) synchronized when docs/assets exists.
if fm.fileExists(atPath: docsIconPath.deletingLastPathComponent().path) {
    try savePNG(drawIcon(pixelSize: 512), to: docsIconPath)
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetDir.path, "-o", icnsPath.path]
try process.run()
process.waitUntilExit()

guard process.terminationStatus == 0 else {
    fatalError("iconutil failed with exit code \(process.terminationStatus)")
}

try? fm.removeItem(at: iconsetDir)
print("Generated \(icnsPath.path)")
