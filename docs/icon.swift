import AppKit
// Draws the app icon: swiftc -parse-as-library Shared/Mark.swift docs/icon.swift -o /tmp/icon && /tmp/icon <output folder>
func draw(_ c: CGContext, _ S: CGFloat, small: Bool) {
  c.scaleBy(x: S/1024, y: S/1024)
  let sp = CGColorSpace(name: CGColorSpace.sRGB)!
  func col(_ h: Int, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: sp, components: [CGFloat(h>>16&255)/255, CGFloat(h>>8&255)/255, CGFloat(h&255)/255, a])! }
  let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
  c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -10*S/1024), blur: 24*S/1024, color: col(0,0.28)); c.addPath(tile); c.setFillColor(col(0xFFCF1A)); c.fillPath(); c.restoreGState()
  c.saveGState(); c.addPath(tile); c.clip()
  c.drawLinearGradient(CGGradient(colorsSpace: sp, colors: [col(0xFFDC45), col(0xFFC400)] as CFArray, locations: [0,1])!, start: CGPoint(x:512,y:924), end: CGPoint(x:512,y:100), options: [])
  c.restoreGState()
  let H: CGFloat = small ? 500 : 440
  c.translateBy(x: 512 - H * Mark.aspect / 2, y: 512 - H / 2)
  c.setFillColor(col(0x17171A)); c.addPath(Mark.letter(H)); c.fillPath()
  c.setShadow(offset: CGSize(width: 0, height: -8*S/1024), blur: 18*S/1024, color: col(0x7A5200, 0.35))
  c.setFillColor(col(0xFFFFFF)); c.addPath(Mark.row(H)); c.fillPath()
}

@main enum Icon {
  static func main() {
    let out = CommandLine.arguments[1]
    for (p, s) in [(16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)] {
      let n = p*s
      let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      draw(c, CGFloat(n), small: n <= 32)
      try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/Dextra-\(p)@\(s)x.png"))
    }
  }
}
