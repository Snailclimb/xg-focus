// Run from the repository root with swift scripts/render-icons.swift.
import AppKit

struct IconCatalog: Decodable {
    struct Slot: Decodable {
        let filename: String
        let size: String
        let scale: String
    }
    let images: [Slot]
}

let source = URL(fileURLWithPath: "assets/brand/xg-focus-app.svg")
let catalog = URL(fileURLWithPath: "XGFocusApp/Resources/Assets.xcassets/AppIcon.appiconset")
let manifest = try Data(contentsOf: catalog.appendingPathComponent("Contents.json"))
let slots = try JSONDecoder().decode(IconCatalog.self, from: manifest).images
guard let icon = NSImage(contentsOf: source), icon.size.width == icon.size.height else {
    fatalError("Expected a square SVG in \(source.path)")
}

// Rasterize from the master at every resolution, never from another icon slot.
func render(_ pixels: Int) -> Data {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
        fatalError("Cannot allocate \(pixels)px icon")
    }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    icon.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    guard let data = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Cannot encode \(pixels)px icon")
    }
    return data
}

for slot in slots {
    let dimensions = slot.size.split(separator: "x")
    guard dimensions.count == 2, dimensions[0] == dimensions[1],
          let points = Int(dimensions[0]), let scale = Int(slot.scale.dropLast()) else {
        fatalError("Unexpected dimensions for \(slot.filename)")
    }
    let png = render(points * scale)
    try png.write(to: catalog.appendingPathComponent(slot.filename), options: .atomic)
    print("\(slot.filename)  \(points * scale)px")
}
