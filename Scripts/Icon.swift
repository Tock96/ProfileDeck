import CoreGraphics
import Foundation
import ImageIO

// Two staggered cards, drawn at every physical resolution.
func render(_ size: Int) -> Data {
  let c = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  c.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
  func rgb(_ hex: Int) -> CGColor {
    CGColor(
      red: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
      blue: CGFloat(hex & 255) / 255, alpha: 1)
  }
  func tile(_ rect: CGRect, _ r: CGFloat, _ a: Int, _ b: Int, _ angle: CGFloat) {
    c.saveGState()
    c.translateBy(x: rect.midX, y: rect.midY)
    c.rotate(by: angle)
    let bounds = CGRect(
      x: -rect.width / 2, y: -rect.height / 2, width: rect.width, height: rect.height)
    let path = CGPath(roundedRect: bounds, cornerWidth: r, cornerHeight: r, transform: nil)
    c.saveGState()
    c.setShadow(
      offset: CGSize(width: 0, height: -13), blur: 26, color: CGColor(gray: 0, alpha: 0.23))
    c.addPath(path)
    c.setFillColor(rgb(b))
    c.fillPath()
    c.restoreGState()
    c.addPath(path)
    c.clip()
    let grad = CGGradient(
      colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [rgb(a), rgb(b)] as CFArray,
      locations: [0, 1])!
    c.drawLinearGradient(
      grad, start: CGPoint(x: bounds.minX, y: bounds.maxY),
      end: CGPoint(x: bounds.maxX, y: bounds.minY), options: [])
    c.addPath(path)
    c.setStrokeColor(CGColor(gray: 1, alpha: 0.32))
    c.setLineWidth(9)
    c.strokePath()
    c.restoreGState()
  }
  tile(CGRect(x: 100, y: 100, width: 824, height: 824), 190, 0x293051, 0x0B0C21, 0)
  tile(CGRect(x: 243, y: 356, width: 448, height: 371), 89, 0xB1A4FF, 0x6045FF, 0.22)
  tile(CGRect(x: 323, y: 274, width: 448, height: 371), 89, 0xACFFF0, 0x1DCDC4, -0.16)
  c.translateBy(x: 547, y: 459)
  c.rotate(by: -0.16)
  c.setFillColor(rgb(0x17263B))
  c.fillEllipse(in: CGRect(x: -32, y: 9, width: 64, height: 64))
  c.move(to: CGPoint(x: -74, y: -57))
  c.addCurve(
    to: CGPoint(x: 74, y: -57), control1: CGPoint(x: -74, y: 19), control2: CGPoint(x: 74, y: 19))
  c.closePath()
  c.fillPath()
  let out = NSMutableData()
  let dest = CGImageDestinationCreateWithData(out, "public.png" as CFString, 1, nil)!
  CGImageDestinationAddImage(dest, c.makeImage()!, nil)
  precondition(CGImageDestinationFinalize(dest))
  return out as Data
}
func number(_ value: Int) -> Data {
  var v = UInt32(value).bigEndian
  return withUnsafeBytes(of: &v) { Data($0) }
}
var blocks = Data()
for (type, n) in [
  ("icp4", 16), ("ic11", 32), ("icp5", 32), ("ic12", 64), ("ic07", 128), ("ic13", 256),
  ("ic08", 256), ("ic14", 512), ("ic09", 512), ("ic10", 1024),
] {
  let bytes = render(n)
  blocks += Data(type.utf8) + number(bytes.count + 8) + bytes
  if n == 256 { try bytes.write(to: URL(fileURLWithPath: "build/preview.png")) }
}
try (Data("icns".utf8) + number(blocks.count + 8) + blocks).write(
  to: URL(fileURLWithPath: CommandLine.arguments[1]))
