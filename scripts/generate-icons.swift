import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct Segment: Decodable { let op: String; let points: [Double] }
struct Shape: Decodable { let stroke: String; let width: Double; let opacity: Double; let segments: [Segment] }
struct Background: Decodable { let top: String; let bottom: String; let padding: Double; let radius: Double }
struct Brand: Decodable {
    let name: String; let github: String; let bundleIdentifier: String
    let appSize: Double; let background: Background; let appPaths: [Shape]
    let menuSize: Double; let menuPaths: [Shape]
}
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let directory = root.appendingPathComponent("Resources/Brand", isDirectory: true)
let brand = try JSONDecoder().decode(Brand.self, from: Data(contentsOf: directory.appendingPathComponent("brand-spec.json")))
func color(_ hex: String, _ alpha: Double = 1) -> CGColor {
    let value = UInt32(hex.dropFirst(), radix: 16)!
    return CGColor(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255,
                   blue: Double(value & 255) / 255, alpha: alpha)
}
func path(_ shape: Shape) -> CGPath {
    let result = CGMutablePath()
    for segment in shape.segments {
        let p = segment.points
        switch segment.op {
        case "M": result.move(to: CGPoint(x: p[0], y: p[1]))
        case "L": result.addLine(to: CGPoint(x: p[0], y: p[1]))
        case "C": result.addCurve(to: CGPoint(x: p[4], y: p[5]), control1: CGPoint(x: p[0], y: p[1]), control2: CGPoint(x: p[2], y: p[3]))
        default: result.closeSubpath()
        }
    }
    return result
}
func svgPath(_ shape: Shape, stroke: String? = nil) -> String {
    let data = shape.segments.map { $0.op + " " + $0.points.map { String(format: "%g", $0) }.joined(separator: " ") }.joined(separator: " ")
    return "<path d=\"\(data)\" fill=\"none\" stroke=\"\(stroke ?? shape.stroke)\" stroke-width=\"\(shape.width)\" opacity=\"\(shape.opacity)\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>"
}
func svg(size: Double, paths: [Shape], background: Bool, logo: Bool = false) -> String {
    var body = ""
    if background {
        let bg = brand.background
        body += "<defs><linearGradient id=\"ocean\" x1=\"0\" y1=\"0\" x2=\"0\" y2=\"1\"><stop stop-color=\"\(bg.top)\"/><stop offset=\"1\" stop-color=\"\(bg.bottom)\"/></linearGradient></defs>"
        body += "<rect x=\"\(bg.padding)\" y=\"\(bg.padding)\" width=\"\(size - 2 * bg.padding)\" height=\"\(size - 2 * bg.padding)\" rx=\"\(bg.radius)\" fill=\"url(#ocean)\"/>"
    }
    body += paths.enumerated().map { svgPath($0.element, stroke: logo && $0.offset == 0 ? "#183B5D" : nil) }.joined()
    return "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(Int(size))\" height=\"\(Int(size))\" viewBox=\"0 0 \(Int(size)) \(Int(size))\"><title>undercurrent</title>\(body)</svg>\n"
}
func draw(_ context: CGContext, size: Double, menu: Bool) {
    if !menu {
        let bg = brand.background
        context.saveGState()
        context.addPath(CGPath(roundedRect: CGRect(x: bg.padding, y: bg.padding,
            width: size - 2 * bg.padding, height: size - 2 * bg.padding), cornerWidth: bg.radius, cornerHeight: bg.radius, transform: nil))
        context.clip()
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [color(bg.top), color(bg.bottom)] as CFArray, locations: [0, 1])!
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: bg.padding), end: CGPoint(x: 0, y: size - bg.padding), options: [])
        context.restoreGState()
    }
    for shape in menu ? brand.menuPaths : brand.appPaths {
        context.addPath(path(shape))
        context.setStrokeColor(color(shape.stroke, shape.opacity))
        context.setLineWidth(shape.width)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.strokePath()
    }
}
func png(_ url: URL, pixels: Int, menu: Bool = false) throws {
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: 0, y: Double(pixels))
    context.scaleBy(x: Double(pixels) / (menu ? brand.menuSize : brand.appSize), y: -Double(pixels) / (menu ? brand.menuSize : brand.appSize))
    draw(context, size: menu ? brand.menuSize : brand.appSize, menu: menu)
    let output = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(output, context.makeImage()!, nil)
    guard CGImageDestinationFinalize(output) else { throw NSError(domain: "undercurrent.icons", code: 1) }
}
try svg(size: brand.appSize, paths: brand.appPaths, background: true).write(to: directory.appendingPathComponent("AppIcon.svg"), atomically: true, encoding: .utf8)
try svg(size: brand.appSize, paths: brand.appPaths, background: false, logo: true).write(to: directory.appendingPathComponent("Logo.svg"), atomically: true, encoding: .utf8)
try svg(size: brand.menuSize, paths: brand.menuPaths, background: false).write(to: directory.appendingPathComponent("MenuBarIcon.svg"), atomically: true, encoding: .utf8)
try png(directory.appendingPathComponent("AppIcon.png"), pixels: 1024)
try png(directory.appendingPathComponent("MenuBarIconTemplate.png"), pixels: 18, menu: true)
try png(directory.appendingPathComponent("MenuBarIconTemplate@2x.png"), pixels: 36, menu: true)
let iconset = directory.appendingPathComponent("AppIcon.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try png(iconset.appendingPathComponent("icon_\(size)x\(size).png"), pixels: size)
    try png(iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"), pixels: size * 2)
}
var media = CGRect(x: 0, y: 0, width: brand.menuSize, height: brand.menuSize)
let consumer = CGDataConsumer(url: directory.appendingPathComponent("MenuBarIconTemplate.pdf") as CFURL)!
let pdf = CGContext(consumer: consumer, mediaBox: &media, nil)!
pdf.beginPDFPage(nil)
pdf.translateBy(x: 0, y: brand.menuSize)
pdf.scaleBy(x: 1, y: -1)
draw(pdf, size: brand.menuSize, menu: true)
pdf.endPDFPage()
pdf.closePDF()
print("Generated SVG, 1024px PNG, iconset, and vector menu-bar PDF")
