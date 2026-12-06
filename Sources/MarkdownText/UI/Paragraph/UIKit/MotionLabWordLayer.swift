#if canImport(UIKit)
import UIKit
import CoreImage
import CoreText

/// A transient, noninteractive raster of a native attributed word. The real
/// UITextView retains its document, native selection, accessibility and layout.
/// Only the new glyph's presentation is offset; no baseline metrics are edited.
/// Two cached blur levels blend into the sharp image as the original 0.4 s
/// reveal settles. Links, attachments and uncertain geometry use native fade.
final class MotionLabWordLayer {
  private static let context = CIContext(options: [.cacheIntermediates: false])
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
    let ci = CIImage(cgImage: cg)
    func blurred(_ radius: CGFloat) -> CGImage? {
      let filtered = ci.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius * scale])
      return Self.context.createCGImage(filtered, from: ci.extent)
    }
    guard let strong = blurred(3), let weak = blurred(1.5) else { return nil }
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
