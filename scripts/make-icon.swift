#!/usr/bin/env swift
// Renders ClipKit's app icon (paperclip on a dark squircle) into the asset catalog.
// Usage: swift scripts/make-icon.swift
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first
    ?? "ClipKit/Assets.xcassets/AppIcon.appiconset")

func render(pixels: Int) -> Data {
    let size = CGFloat(pixels)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    // Full-bleed square: since macOS 26 the system applies the rounded mask itself and puts
    // icons with transparent margins on a white plate.
    let body = NSRect(x: 0, y: 0, width: size, height: size)
    NSGradient(starting: NSColor(white: 0.16, alpha: 1), ending: NSColor(white: 0.04, alpha: 1))!
        .draw(in: body, angle: -90)

    let config = NSImage.SymbolConfiguration(pointSize: body.width * 0.42, weight: .regular)
    if let symbol = NSImage(systemSymbolName: "paperclip", accessibilityDescription: nil)?
        .withSymbolConfiguration(config) {
        let symbolSize = symbol.size
        let rect = NSRect(
            x: body.midX - symbolSize.width / 2, y: body.midY - symbolSize.height / 2,
            width: symbolSize.width, height: symbolSize.height)
        let tinted = NSImage(size: symbolSize, flipped: false) { bounds in
            symbol.draw(in: bounds)
            NSGradient(starting: NSColor(white: 0.97, alpha: 1), ending: NSColor(white: 0.62, alpha: 1))!
                .draw(in: bounds, angle: -60)
            symbol.draw(in: bounds, from: .zero, operation: .destinationIn, fraction: 1)
            return true
        }
        tinted.draw(in: rect)
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try render(pixels: points * scale).write(to: output.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: output.appendingPathComponent("Contents.json"))
print("Wrote \(images.count) icons to \(output.path)")
