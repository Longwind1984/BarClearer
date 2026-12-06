#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

/// Deterministic CoreGraphics icon generator for BarClearer.
/// Renders a macOS continuous rounded-square (9.8% margin, 22.5% corner radius),
/// smoked deep slate-indigo gradient with top ambient sheen, and a centered frosted-glass
/// menu bar capsule containing 3 fading ghost dots on the left and 2 luminous white dots on the right.

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let projectRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let resourcesDir = projectRoot.appendingPathComponent("Resources", isDirectory: true)
let iconsetDir = resourcesDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
let icnsPath = resourcesDir.appendingPathComponent("AppIcon.icns")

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

    // 1. Continuous macOS rounded-square geometry (9.8% margin, 22.5% corner radius).
    let margin = s * 0.098
    let tileRect = CGRect(x: margin, y: margin, width: s - margin * 2, height: s - margin * 2)
    let cornerRadius = tileRect.width * 0.225
    let tilePath = CGPath(roundedRect: tileRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Subtle soft drop shadow beneath tile
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.018),
        blur: s * 0.036,
        color: CGColor(srgbRed: 0.02, green: 0.03, blue: 0.07, alpha: 0.42)
    )
    ctx.addPath(tilePath)
    ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.10, blue: 0.18, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // 2. Clip to tile & paint smoked deep slate-indigo vertical gradient.
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    let bgColors: [CGColor] = [
        CGColor(srgbRed: 0.15, green: 0.18, blue: 0.29, alpha: 1.0), // Top slate-indigo
        CGColor(srgbRed: 0.09, green: 0.11, blue: 0.20, alpha: 1.0), // Mid deep slate
        CGColor(srgbRed: 0.05, green: 0.07, blue: 0.13, alpha: 1.0), // Bottom obsidian-indigo
    ]
    let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors as CFArray, locations: [0.0, 0.55, 1.0])!
    ctx.drawLinearGradient(
        bgGradient,
        start: CGPoint(x: tileRect.midX, y: tileRect.maxY),
        end: CGPoint(x: tileRect.midX, y: tileRect.minY),
        options: []
    )

    // Top ambient sheen (soft radial highlight from upper center)
    let sheenColors: [CGColor] = [
        CGColor(srgbRed: 0.56, green: 0.67, blue: 0.96, alpha: 0.26),
        CGColor(srgbRed: 0.36, green: 0.46, blue: 0.78, alpha: 0.08),
        CGColor(srgbRed: 0.20, green: 0.25, blue: 0.45, alpha: 0.0),
    ]
    let sheenGradient = CGGradient(colorsSpace: colorSpace, colors: sheenColors as CFArray, locations: [0.0, 0.48, 1.0])!
    ctx.drawRadialGradient(
        sheenGradient,
        startCenter: CGPoint(x: tileRect.midX, y: tileRect.maxY - tileRect.height * 0.08),
        startRadius: 0,
        endCenter: CGPoint(x: tileRect.midX, y: tileRect.maxY - tileRect.height * 0.12),
        endRadius: tileRect.width * 0.66,
        options: []
    )

    // Subtle bottom-right ambient indigo depth glow
    let lowGlowColors: [CGColor] = [
        CGColor(srgbRed: 0.34, green: 0.48, blue: 0.92, alpha: 0.16),
        CGColor(srgbRed: 0.12, green: 0.16, blue: 0.32, alpha: 0.0),
    ]
    let lowGlow = CGGradient(colorsSpace: colorSpace, colors: lowGlowColors as CFArray, locations: [0.0, 1.0])!
    ctx.drawRadialGradient(
        lowGlow,
        startCenter: CGPoint(x: tileRect.maxX - tileRect.width * 0.22, y: tileRect.minY + tileRect.height * 0.25),
        startRadius: 0,
        endCenter: CGPoint(x: tileRect.maxX - tileRect.width * 0.22, y: tileRect.minY + tileRect.height * 0.25),
        endRadius: tileRect.width * 0.48,
        options: []
    )

    // 3. Centered frosted glass menu bar capsule
    let capsuleW = tileRect.width * 0.74
    let capsuleH = tileRect.height * 0.245
    let capsuleRect = CGRect(
        x: tileRect.midX - capsuleW / 2.0,
        y: tileRect.midY - capsuleH / 2.0,
        width: capsuleW,
        height: capsuleH
    )
    let capsuleRadius = capsuleH / 2.0
    let capsulePath = CGPath(roundedRect: capsuleRect, cornerWidth: capsuleRadius, cornerHeight: capsuleRadius, transform: nil)

    // Capsule shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.012),
        blur: s * 0.028,
        color: CGColor(srgbRed: 0.0, green: 0.0, blue: 0.04, alpha: 0.48)
    )
    ctx.addPath(capsulePath)
    ctx.setFillColor(CGColor(srgbRed: 0.80, green: 0.87, blue: 1.0, alpha: 0.11))
    ctx.fillPath()
    ctx.restoreGState()

    // Frosted glass fill gradient inside capsule
    ctx.saveGState()
    ctx.addPath(capsulePath)
    ctx.clip()
    let glassColors: [CGColor] = [
        CGColor(srgbRed: 0.90, green: 0.94, blue: 1.0, alpha: 0.24),
        CGColor(srgbRed: 0.68, green: 0.76, blue: 0.94, alpha: 0.11),
        CGColor(srgbRed: 0.85, green: 0.90, blue: 1.0, alpha: 0.16),
    ]
    let glassGradient = CGGradient(colorsSpace: colorSpace, colors: glassColors as CFArray, locations: [0.0, 0.52, 1.0])!
    ctx.drawLinearGradient(
        glassGradient,
        start: CGPoint(x: capsuleRect.midX, y: capsuleRect.maxY),
        end: CGPoint(x: capsuleRect.midX, y: capsuleRect.minY),
        options: []
    )

    // Upper hairline reflection inside glass capsule
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.14))
    ctx.fill(CGRect(x: capsuleRect.minX, y: capsuleRect.maxY - capsuleH * 0.22, width: capsuleW, height: capsuleH * 0.22))
    ctx.restoreGState()

    // Crisp specular glass border
    ctx.addPath(capsulePath)
    ctx.setStrokeColor(CGColor(srgbRed: 0.92, green: 0.95, blue: 1.0, alpha: 0.36))
    ctx.setLineWidth(max(1.0, s * 0.0045))
    ctx.strokePath()

    // 4. Five menu-bar dots inside capsule:
    //    Left 3: fading ghost dots (collapsed/hidden items)
    //    Right 2: luminous crisp white dots (always-visible whitelisted items)
    let dotY = capsuleRect.midY
    let dotXs: [CGFloat] = [0.155, 0.320, 0.485, 0.665, 0.840].map { capsuleRect.minX + capsuleW * $0 }
    let ghostAlphas: [CGFloat] = [0.17, 0.28, 0.42]
    let ghostRadii: [CGFloat] = [0.041, 0.043, 0.045].map { tileRect.width * $0 }

    for i in 0..<3 {
        let r = ghostRadii[i]
        let rect = CGRect(x: dotXs[i] - r, y: dotY - r, width: r * 2, height: r * 2)
        ctx.setFillColor(CGColor(srgbRed: 0.82, green: 0.88, blue: 1.0, alpha: ghostAlphas[i]))
        ctx.fillEllipse(in: rect)
    }

    let brightRadius = tileRect.width * 0.049
    for i in 3..<5 {
        let cx = dotXs[i]
        // Luminous soft halo
        let haloColors: [CGColor] = [
            CGColor(srgbRed: 0.86, green: 0.93, blue: 1.0, alpha: 0.48),
            CGColor(srgbRed: 0.68, green: 0.82, blue: 1.0, alpha: 0.0),
        ]
        let halo = CGGradient(colorsSpace: colorSpace, colors: haloColors as CFArray, locations: [0.0, 1.0])!
        ctx.drawRadialGradient(
            halo,
            startCenter: CGPoint(x: cx, y: dotY),
            startRadius: brightRadius * 0.4,
            endCenter: CGPoint(x: cx, y: dotY),
            endRadius: brightRadius * 2.4,
            options: []
        )

        // Solid luminous white dot
        let rect = CGRect(x: cx - brightRadius, y: dotY - brightRadius, width: brightRadius * 2, height: brightRadius * 2)
        ctx.setFillColor(CGColor(srgbRed: 0.98, green: 0.99, blue: 1.0, alpha: 0.98))
        ctx.fillEllipse(in: rect)
    }

    // Subtle inner specular rim on outer tile
    ctx.addPath(tilePath)
    ctx.setStrokeColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.14))
    ctx.setLineWidth(max(1.0, s * 0.004))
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
