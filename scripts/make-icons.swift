// Génère l'icône d'app et l'icône de la barre des menus à partir de logoApp.png.
// Usage : swift scripts/make-icons.swift   (depuis la racine du projet)
import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assets = root.appendingPathComponent("Sources/Assets.xcassets")

guard let logo = NSImage(contentsOf: root.appendingPathComponent("logoApp.png")),
      let logoCG = logo.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fatalError("logoApp.png introuvable ou illisible")
}

func context(_ size: Int) -> CGContext {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    return ctx
}

func writePNG(_ image: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: image)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

func writeJSON(_ object: Any, to url: URL) {
    let data = try! JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    try! data.write(to: url)
}

let fm = FileManager.default
try? fm.removeItem(at: assets)
try! fm.createDirectory(at: assets, withIntermediateDirectories: true)
writeJSON(["info": ["author": "xcode", "version": 1]], to: assets.appendingPathComponent("Contents.json"))

// MARK: - Icône d'app
// Grille macOS : le dessin occupe 824 px sur une toile de 1024 px (marge de 100 px).

let appIcon = assets.appendingPathComponent("AppIcon.appiconset")
try! fm.createDirectory(at: appIcon, withIntermediateDirectories: true)

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let ctx = context(pixels)
        let body = CGFloat(pixels) * 824 / 1024
        let margin = (CGFloat(pixels) - body) / 2
        ctx.draw(logoCG, in: CGRect(x: margin, y: margin, width: body, height: body))
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        writePNG(ctx.makeImage()!, to: appIcon.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
writeJSON(["images": images, "info": ["author": "xcode", "version": 1]],
          to: appIcon.appendingPathComponent("Contents.json"))

// MARK: - Icône de la barre des menus (template)
// Une seule couleur : le contour de la touche et le « T » deviennent opaques, la face blanche transparente.
// macOS la colore ensuite en noir ou blanc selon la barre. Toile de 18 pt, dessin de 16 pt.

let source = context(logoCG.width)
source.draw(logoCG, in: CGRect(x: 0, y: 0, width: logoCG.width, height: logoCG.height))
let pixels = source.data!.bindMemory(to: UInt8.self, capacity: logoCG.width * logoCG.height * 4)
for i in 0..<(logoCG.width * logoCG.height) {
    let p = pixels + i * 4
    let alpha = Double(p[3]) / 255
    // Couleurs prémultipliées : on revient à la couleur réelle pour mesurer la luminosité
    let luminance = alpha > 0 ? (0.299 * Double(p[0]) + 0.587 * Double(p[1]) + 0.114 * Double(p[2])) / alpha : 255
    let opaque = alpha > 0.5 && luminance < 245
    p[0] = 0; p[1] = 0; p[2] = 0
    p[3] = opaque ? UInt8(alpha * 255) : 0
}
let template = source.makeImage()!

let menuIcon = assets.appendingPathComponent("MenuBarIcon.imageset")
try! fm.createDirectory(at: menuIcon, withIntermediateDirectories: true)
var menuImages: [[String: String]] = []
for scale in [1, 2] {
    let canvas = 18 * scale
    let ctx = context(canvas)
    let glyph = CGFloat(16 * scale)
    let margin = (CGFloat(canvas) - glyph) / 2
    ctx.draw(template, in: CGRect(x: margin, y: margin, width: glyph, height: glyph))
    let name = "menubar\(scale == 2 ? "@2x" : "").png"
    writePNG(ctx.makeImage()!, to: menuIcon.appendingPathComponent(name))
    menuImages.append(["idiom": "mac", "scale": "\(scale)x", "filename": name])
}
writeJSON(["images": menuImages, "info": ["author": "xcode", "version": 1],
           "properties": ["template-rendering-intent": "template"]],
          to: menuIcon.appendingPathComponent("Contents.json"))

print("OK : \(assets.path)")
