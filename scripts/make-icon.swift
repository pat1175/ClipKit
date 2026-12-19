#!/usr/bin/env swift
// Generates ClipKit's Icon Composer document: a paperclip layer on a dark background.
// macOS 26+ renders .icon documents with the system mask and Liquid Glass; legacy PNG icons get a white plate.
// Usage: swift scripts/make-icon.swift
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "ClipKit/AppIcon.icon")
let pixels = 1024

func renderPaperclip() -> Data {
    let size = CGFloat(pixels)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let config = NSImage.SymbolConfiguration(pointSize: size * 0.56, weight: .regular)
    let symbol = NSImage(systemSymbolName: "paperclip", accessibilityDescription: nil)!.withSymbolConfiguration(config)!
    let symbolSize = symbol.size
    let rect = NSRect(x: (size - symbolSize.width) / 2, y: (size - symbolSize.height) / 2,
                      width: symbolSize.width, height: symbolSize.height)
    let tinted = NSImage(size: symbolSize, flipped: false) { bounds in
        NSGradient(starting: NSColor(white: 0.97, alpha: 1), ending: NSColor(white: 0.68, alpha: 1))!
            .draw(in: bounds, angle: -60)
        symbol.draw(in: bounds, from: .zero, operation: .destinationIn, fraction: 1)
        return true
    }
    tinted.draw(in: rect)

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let assets = output.appendingPathComponent("Assets")
try? FileManager.default.removeItem(at: output)
try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
try renderPaperclip().write(to: assets.appendingPathComponent("paperclip.png"))

let document: [String: Any] = [
    "fill": ["solid": "extended-srgb:0.07000,0.07000,0.07000,1.00000"],
    "groups": [[
        "layers": [["image-name": "paperclip.png", "name": "paperclip"]],
        "shadow": ["kind": "neutral", "opacity": 0.5],
        "translucency": ["enabled": false, "value": 0.5],
    ]],
    "supported-platforms": ["squares": ["macOS"]],
]
try JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys])
    .write(to: output.appendingPathComponent("icon.json"))
print("Wrote \(output.path)")
