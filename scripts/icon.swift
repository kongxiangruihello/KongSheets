import AppKit
let data = try Data(contentsOf: URL(fileURLWithPath: "scripts/Icon.png"))
guard let image = NSBitmapImageRep(data: data),
      image.pixelsWide == 1024, image.pixelsHigh == 1024, image.hasAlpha,
      let corner = image.colorAt(x: 0, y: 0), corner.alphaComponent < 0.05,
      let blue = image.colorAt(x: 512, y: 140)?.usingColorSpace(.sRGB),
      blue.alphaComponent > 0.95, blue.blueComponent > blue.greenComponent else {
    fatalError("Invalid KongSheets app icon")
}
try data.write(to: URL(fileURLWithPath: "icon.png"))
print("Verified blue 1024px icon with transparent corners")
