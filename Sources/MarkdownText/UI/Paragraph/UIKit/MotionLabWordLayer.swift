#if canImport(UIKit)
import UIKit
import Accelerate
import CoreText

/// A transient, noninteractive raster of a native attributed word. The real
/// UITextView retains its document, native selection, accessibility and layout.
/// Only the new glyph's presentation is offset; no baseline metrics are edited.
/// Two cached blur levels blend into the sharp image as the original 0.4 s
/// reveal settles. Links, attachments and uncertain geometry use native fade.
final class MotionLabWordLayer {
  private let root = CALayer()
  private let sharp = CALayer()
  private let blur = CALayer()
  private let middle = CALayer()
  private let pad: CGFloat = 6

  /// TextKit has already resolved the visual run. In a tiny standalone word
  /// raster, paragraph indents, right alignment and line spacing are invalid.
  /// Keep character attributes and the resolved run direction, not host RTL.
  static func isolatedWord(_ text: NSAttributedString, direction: NSWritingDirection) -> NSAttributedString {
    let result = NSMutableAttributedString(attributedString: text)
    let style = NSMutableParagraphStyle()
    style.alignment = .left
    style.baseWritingDirection = direction
    style.lineBreakMode = .byClipping
    result.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: result.length))
    return result
  }

  init?(text: NSAttributedString, rect: CGRect, direction: NSWritingDirection, scale: CGFloat, host: CALayer) {
    guard rect.width > 0, rect.height > 0, rect.width <= 600, rect.height <= 100,
          !rect.isNull, !rect.isInfinite else { return nil }
    guard direction != .natural, !MarkdownBidiDirection.containsBothStrongDirections(text.string) else { return nil }
    let isolated = Self.isolatedWord(text, direction: direction)
    let line = CTLineCreateWithAttributedString(isolated)
    var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
    let advance = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
    // Do not draw a detached approximation if native layout uses a different
    // ligature, wrapped run, or shaping width. The native fade remains exact.
    guard advance.isFinite, advance > 0, abs(advance - rect.width) <= max(2, rect.width * 0.04),
          ascent + descent <= rect.height + 2 else { return nil }
    let size = CGSize(width: rect.width + pad * 2, height: rect.height + pad * 2)
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    format.opaque = false
    let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
      let cg = renderer.cgContext
      cg.translateBy(x: 0, y: size.height)
      cg.scaleBy(x: 1, y: -1)
      cg.textMatrix = .identity
      // Physical x comes from TextKit's selection rect. Never mirror the
      // rectangle or apply the parent paragraph's alignment again.
      let x = pad + (direction == .rightToLeft ? rect.width - advance : 0)
      let baseline = pad + (rect.height - ascent - descent) / 2 + descent
      cg.textPosition = CGPoint(x: x, y: baseline)
      CTLineDraw(line, cg)
    }
    guard let cg = image.cgImage else { return nil }
    // Small glyph rasters do not need a GPU/CIContext. Its first use can
    // take longer than the reveal itself, particularly on a cold launch.
    guard let strong = Self.blurred(cg, radius: 3 * scale),
          let weak = Self.blurred(cg, radius: 1.5 * scale) else { return nil }
    for (layer, contents) in [(blur, strong), (middle, weak), (sharp, cg)] {
      layer.contents = contents
      layer.contentsScale = scale
      layer.frame = CGRect(origin: .zero, size: size)
      root.addSublayer(layer)
    }
    root.frame = rect.insetBy(dx: -pad, dy: -pad)
    root.opacity = 0
    host.addSublayer(root)
  }

  /// Three separable box passes approximate the original Gaussian on
  /// premultiplied RGBA. The native CPU convolution has no shader warm-up.
  private static func blurred(_ image: CGImage, radius: CGFloat) -> CGImage? {
    let width = image.width, height = image.height
    guard width > 0, height > 0, width <= 2400, height <= 480 else { return nil }
    var first = vImage_Buffer(), second = vImage_Buffer()
    guard vImageBuffer_Init(&first, vImagePixelCount(height), vImagePixelCount(width), 32, vImage_Flags(kvImageNoFlags)) == kvImageNoError else { return nil }
    defer { free(first.data) }
    guard vImageBuffer_Init(&second, vImagePixelCount(height), vImagePixelCount(width), 32, vImage_Flags(kvImageNoFlags)) == kvImageNoError else { return nil }
    defer { free(second.data) }
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let info = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
    guard let context = CGContext(data: first.data, width: width, height: height,
      bitsPerComponent: 8, bytesPerRow: first.rowBytes, space: colorSpace, bitmapInfo: info) else { return nil }
    let rect = CGRect(x: 0, y: 0, width: width, height: height)
    context.clear(rect)
    context.draw(image, in: rect)
    let kernel = UInt32(max(3, 2 * Int(radius.rounded()) + 1))
    for _ in 0..<3 {
      guard vImageBoxConvolve_ARGB8888(&first, &second, nil, 0, 0, kernel, kernel,
        nil, vImage_Flags(kvImageEdgeExtend)) == kvImageNoError else { return nil }
      swap(&first, &second)
    }
    // Copy bytes before freeing the scratch buffers.
    let data = Data(bytes: first.data, count: first.rowBytes * height)
    guard let provider = CGDataProvider(data: data as CFData) else { return nil }
    return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
      bytesPerRow: first.rowBytes, space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: info),
      provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
  }

  func update(rect: CGRect, progress: Double) {
    let p = CGFloat(progress)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    root.frame.origin = CGPoint(x: rect.minX - pad, y: rect.minY - pad + (1 - p) * 9)
    root.opacity = Float(p)
    blur.opacity = Float(max(0, 1 - p * 2))
    middle.opacity = Float(1 - abs(2 * p - 1))
    sharp.opacity = Float(max(0, p * 2 - 1))
    CATransaction.commit()
  }

  func remove() { root.removeFromSuperlayer() }
}
#endif
