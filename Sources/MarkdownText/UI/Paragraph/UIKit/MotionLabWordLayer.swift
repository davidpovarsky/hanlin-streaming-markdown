// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.
// Includes work by Tommy Purcell. See ML231-LICENSE.txt for the original MIT notice.

#if canImport(UIKit)
import UIKit
import CoreImage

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

  init?(text: NSAttributedString, rect: CGRect, scale: CGFloat, host: CALayer) {
    guard rect.width > 0, rect.height > 0, rect.width <= 600, rect.height <= 100,
          !rect.isNull, !rect.isInfinite else { return nil }
    let size = CGSize(width: rect.width + pad * 2, height: rect.height + pad * 2)
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    format.opaque = false
    let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
      text.draw(with: CGRect(x: pad, y: pad, width: rect.width, height: rect.height),
                options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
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
