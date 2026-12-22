//
//  Copyright (c) Microsoft Corporation. All rights reserved.
//  Licensed under the MIT License. See LICENSE in the project root for license information.
//

import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
import UniformTypeIdentifiers

final class InlineCitationAttachment: NSTextAttachment, ParsedTextAttachment {
  /// The decoded citation data - available immediately without JSON parsing
  private(set) var citationData: InlineAttachmentData?

  /// Styling resolved from the active `CitationConfig`. Exposed so the live
  /// label provider can mirror the same look as the precomputed preview image.
  let font: MDFont
  let textColor: MDColor
  let backgroundColor: MDColor

  /// Everything the parser gives this attachment, compared by value.
  private struct Appearance: Equatable {
    let citation: InlineAttachmentData
    let font: MDFont
    let textColor: Color
    let backgroundColor: Color
    let icon: Data?
    let iconOnTrailingEdge: Bool
  }
  private let appearance: Appearance?

  // MARK: - Precomputed preview images

  private var lightPreviewImage: MDImage?
  private var darkPreviewImage: MDImage?
  private var assignedImage: MDImage?

  // MARK: - Shared Layout

  static let textInsets = MDEdgeInsets(top: 2, left: 4, bottom: 2, right: 4)
  static let cornerRadius: CGFloat = 6

  #if canImport(UIKit)
  override var image: UIImage? {
    get {
      if let assignedImage { return assignedImage }
      let app = AppAppearance.$current.read({ $0 })
      switch app {
      case .dark: return darkPreviewImage
      case .light: return lightPreviewImage
      }
    }
    set { assignedImage = newValue }
  }
  #elseif canImport(AppKit)
  override var image: NSImage? {
    get {
      if let assignedImage { return assignedImage }
      let app = AppAppearance.$current.read({ $0 })
      switch app {
      case .dark: return darkPreviewImage
      case .light: return lightPreviewImage
      }
    }
    set { assignedImage = newValue }
  }
  #endif

  /// Called during markdown parsing (background queue). Rasterizes both
  /// light/dark previews here so the getter never does work on the main thread.
  init(payload: Data, citationConfig: MarkdownRenderConfig.CitationConfig) {
    let decoded = try? JSONDecoder().decode(InlineAttachmentData.self, from: payload)
    let citationData = (decoded?.type == .citation) ? decoded : nil
    self.citationData = citationData

    self.font = citationConfig.font
    self.textColor = MDColor(citationConfig.textColor)
    self.backgroundColor = MDColor(citationConfig.backgroundColor)
    let icon = citationData.flatMap { citationConfig.iconsByCitationURL[$0.url.absoluteString] }
    self.appearance = citationData.map {
      Appearance(citation: $0, font: citationConfig.font, textColor: citationConfig.textColor,
                 backgroundColor: citationConfig.backgroundColor, icon: icon,
                 iconOnTrailingEdge: citationConfig.iconOnTrailingEdge)
    }

    if let title = citationData?.title {
      self.lightPreviewImage = Self.renderCitationImage(
        title: title, font: self.font,
        textColor: self.textColor, backgroundColor: self.backgroundColor,
        appearance: .light, iconData: icon, iconOnTrailingEdge: citationConfig.iconOnTrailingEdge
      )
      self.darkPreviewImage = Self.renderCitationImage(
        title: title, font: self.font,
        textColor: self.textColor, backgroundColor: self.backgroundColor,
        appearance: .dark, iconData: icon, iconOnTrailingEdge: citationConfig.iconOnTrailingEdge
      )
    } else {
      self.lightPreviewImage = nil
      self.darkPreviewImage = nil
    }

    super.init(data: payload, ofType: UTType.url.identifier)
  }

  /// Create citation attachment directly from data struct
  convenience init?(citationData: InlineAttachmentData, citationConfig: MarkdownRenderConfig.CitationConfig) {
    guard citationData.type == .citation,
          let payload = try? JSONEncoder().encode(citationData) else {
      return nil
    }
    self.init(payload: payload, citationConfig: citationConfig)
  }

  required init?(coder: NSCoder) {
    return nil
  }

  func looksSame(as other: NSTextAttachment) -> Bool {
    guard let other = other as? InlineCitationAttachment, let appearance,
          assignedImage == nil, other.assignedImage == nil else { return false }
    return appearance == other.appearance
  }

  // MARK: - Preview Image Rendering

  private static func renderCitationImage(
    title: String, font: MDFont,
    textColor: MDColor, backgroundColor: MDColor,
    appearance: AppAppearance, iconData: Data?, iconOnTrailingEdge: Bool
  ) -> MDImage {
    // Resolve colors for the target appearance
    #if canImport(UIKit)
    let traitCollection = UITraitCollection(userInterfaceStyle: appearance.platformType)
    let resolvedTextColor = textColor.resolvedColor(with: traitCollection)
    let resolvedBackgroundColor = backgroundColor.resolvedColor(with: traitCollection)
    #elseif canImport(AppKit)
    var resolvedTextColor = textColor
    var resolvedBackgroundColor = backgroundColor
    appearance.platformType?.performAsCurrentDrawingAppearance {
      resolvedTextColor = textColor.usingColorSpace(.sRGB) ?? textColor
      resolvedBackgroundColor = backgroundColor.usingColorSpace(.sRGB) ?? backgroundColor
    }
    #endif

    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: resolvedTextColor]
    let textSize = (title as NSString).size(withAttributes: attributes)
    let icon = iconData.flatMap { MDImage(data: $0) }
    let iconSide: CGFloat = icon == nil ? 0 : max(12, min(20, font.pointSize + 2))
    let iconSpace: CGFloat = icon == nil ? 0 : iconSide + 4
    let contentHeight = max(ceil(textSize.height), iconSide)
    let totalSize = CGSize(
      width: ceil(textSize.width) + textInsets.left + textInsets.right + iconSpace,
      height: contentHeight + textInsets.top + textInsets.bottom
    )

    // Render the citation pill image
    #if canImport(UIKit)
    let renderer = UIGraphicsImageRenderer(size: totalSize)
    return renderer.image { _ in
      let rect = CGRect(origin: .zero, size: totalSize)
      let path = UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius)
      resolvedBackgroundColor.setFill()
      path.fill()

      let textRect = CGRect(x: textInsets.left + (iconOnTrailingEdge ? 0 : iconSpace), y: textInsets.top,
                            width: ceil(textSize.width), height: ceil(textSize.height))
      (title as NSString).draw(in: textRect, withAttributes: attributes)
      icon?.draw(in: CGRect(x: iconOnTrailingEdge ? totalSize.width - textInsets.right - iconSide : textInsets.left,
                           y: textInsets.top + (contentHeight - iconSide) / 2, width: iconSide, height: iconSide))
    }
    #elseif canImport(AppKit)
    return NSImage(size: totalSize, flipped: false) { rect in
      let path = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
      resolvedBackgroundColor.setFill()
      path.fill()

      let textRect = CGRect(x: Self.textInsets.left + (iconOnTrailingEdge ? 0 : iconSpace), y: Self.textInsets.bottom,
                            width: ceil(textSize.width), height: ceil(textSize.height))
      (title as NSString).draw(in: textRect, withAttributes: attributes)
      icon?.draw(in: CGRect(x: iconOnTrailingEdge ? totalSize.width - Self.textInsets.right - iconSide : Self.textInsets.left,
                           y: Self.textInsets.bottom + (contentHeight - iconSide) / 2, width: iconSide, height: iconSide))
      return true
    }
    #endif
  }
}
