#!/usr/bin/env swift

import AppKit

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: generate-icon.swift <output.png>\n", stderr)
    exit(2)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let pixelSize = 1024
guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pixelSize,
    pixelsHigh: pixelSize,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("Could not create icon bitmap.\n", stderr)
    exit(1)
}

guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
    fputs("Could not create icon graphics context.\n", stderr)
    exit(1)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
context.imageInterpolation = .high

NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize).fill()

let tileRect = NSRect(x: 62, y: 62, width: 900, height: 900)
let tilePath = NSBezierPath(roundedRect: tileRect, xRadius: 205, yRadius: 205)
NSColor(calibratedRed: 0.105, green: 0.122, blue: 0.145, alpha: 1).setFill()
tilePath.fill()

let glowPath = NSBezierPath(ovalIn: NSRect(x: 470, y: 520, width: 420, height: 420))
NSColor(calibratedRed: 0.12, green: 0.69, blue: 0.76, alpha: 0.18).setFill()
glowPath.fill()

let boardRect = NSRect(x: 222, y: 164, width: 580, height: 654)
let boardPath = NSBezierPath(roundedRect: boardRect, xRadius: 70, yRadius: 70)
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.30)
shadow.shadowBlurRadius = 32
shadow.shadowOffset = NSSize(width: 0, height: -18)
shadow.set()
NSColor(calibratedWhite: 0.97, alpha: 1).setFill()
boardPath.fill()
NSShadow().set()

let clipRect = NSRect(x: 346, y: 722, width: 332, height: 142)
let clipPath = NSBezierPath(roundedRect: clipRect, xRadius: 54, yRadius: 54)
NSColor(calibratedRed: 0.12, green: 0.72, blue: 0.79, alpha: 1).setFill()
clipPath.fill()

let clipInset = NSBezierPath(roundedRect: NSRect(x: 429, y: 771, width: 166, height: 42), xRadius: 21, yRadius: 21)
NSColor(calibratedRed: 0.105, green: 0.122, blue: 0.145, alpha: 0.86).setFill()
clipInset.fill()

let lineColor = NSColor(calibratedRed: 0.22, green: 0.27, blue: 0.32, alpha: 1)
let accentColor = NSColor(calibratedRed: 0.96, green: 0.38, blue: 0.32, alpha: 1)
let lines = [
    NSRect(x: 322, y: 568, width: 380, height: 42),
    NSRect(x: 322, y: 442, width: 300, height: 42),
    NSRect(x: 322, y: 316, width: 340, height: 42)
]

for (index, rect) in lines.enumerated() {
    let path = NSBezierPath(roundedRect: rect, xRadius: 21, yRadius: 21)
    (index == 1 ? accentColor : lineColor).setFill()
    path.fill()
}

NSGraphicsContext.restoreGraphicsState()

guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
    fputs("Could not encode icon PNG.\n", stderr)
    exit(1)
}

do {
    try FileManager.default.createDirectory(
        at: outputURL.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try pngData.write(to: outputURL, options: .atomic)
} catch {
    fputs("Could not write icon: \(error.localizedDescription)\n", stderr)
    exit(1)
}

