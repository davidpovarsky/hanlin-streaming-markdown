// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.

import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Chooses paragraph flow without rewriting text or its selection offsets.
public enum MarkdownParagraphLayout: Equatable, Sendable {
  /// Infer each paragraph's direction from its text, as in the original renderer.
  case natural
  /// Follow the host's RTL/LTR interface for prose, headings and list paragraphs.
  /// Explicit paragraph alignment and rich block renderers remain intact.
  case interface
  /// Follow the first strong bidi character of each paragraph independently.
  /// Neutral-only paragraphs fall back to the interface. Explicit styles and
  /// rich blocks are preserved. This is opt-in for ML-231, not a change to
  /// the original Hanlin layout contract.
  case contentDirection
}

private struct MarkdownParagraphLayoutKey: EnvironmentKey {
  static let defaultValue = MarkdownParagraphLayout.natural
}

extension EnvironmentValues {
  var markdownParagraphLayout: MarkdownParagraphLayout {
    get { self[MarkdownParagraphLayoutKey.self] }
    set { self[MarkdownParagraphLayoutKey.self] = newValue }
  }
}

public extension View {
  func markdownParagraphLayout(_ layout: MarkdownParagraphLayout) -> some View {
    environment(\.markdownParagraphLayout, layout)
  }
}

extension MarkdownParagraphLayout {
  func applying(to contents: NSMutableAttributedString, direction: LayoutDirection) -> NSMutableAttributedString {
    guard self != .natural, contents.length > 0 else { return contents }
    let result = NSMutableAttributedString(attributedString: contents)
    let text = result.string as NSString
    var offset = 0
    while offset < result.length {
      let range = text.paragraphRange(for: NSRange(location: offset, length: 0))
      defer { offset = NSMaxRange(range) }
      #if canImport(UIKit)
      var containsRichBlock = false
      result.enumerateAttribute(.attachment, in: range) { value, _, stop in
        if value is MarkdownRichBlockAttachment {
          containsRichBlock = true
          stop.pointee = true
        }
      }
      // A table, code block, quote or image owns its native layout internally.
      if containsRichBlock { continue }
      #endif
      let contentDirection = self == .contentDirection
        ? MarkdownBidiDirection.firstStrong(in: result.string, range: range) : nil
      let resolved: NSWritingDirection = contentDirection ??
        (direction == .rightToLeft ? .rightToLeft : .leftToRight)
      result.enumerateAttribute(.paragraphStyle, in: range) { value, span, _ in
        let style = (value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle
          ?? NSMutableParagraphStyle()
        if style.alignment == .natural {
          let flow = self == .contentDirection && style.baseWritingDirection != .natural
            ? style.baseWritingDirection : resolved
          style.alignment = flow == .rightToLeft ? .right : .left
          style.baseWritingDirection = flow
        }
        result.addAttribute(.paragraphStyle, value: style, range: span)
      }
      if resolved == .rightToLeft {
        Self.embedLeftToRightQuotations(in: result, original: contents, range: range)
      }
    }
    return result
  }

  private static let balancedQuotations = try? NSRegularExpression(
    pattern: #"“[^“”\r\n\u2028\u2029]*”|"[^"\r\n\u2028\u2029]*""#)
  private static let leftToRightCharacter = try? NSRegularExpression(pattern: #"\p{Bidi_Class=L}"#)
  private static let protectedDirection = try? NSRegularExpression(
    pattern: #"[\p{Bidi_Class=R}\p{Bidi_Class=AL}\p{Bidi_Control}]"#)

  private static func embedLeftToRightQuotations(in contents: NSMutableAttributedString,
                                               original: NSAttributedString, range: NSRange) {
    guard let balancedQuotations, let leftToRightCharacter, let protectedDirection else { return }
    let text = contents.string
    for quotation in balancedQuotations.matches(in: text, range: range) {
      // Include both neutral quotation marks in the LTR embedding. Attribute-only
      // direction keeps the original UTF-16 positions, links and selection map.
      // Leave bilingual quotes and explicitly directed content to their author.
      guard leftToRightCharacter.firstMatch(in: text, range: quotation.range) != nil,
            protectedDirection.firstMatch(in: text, range: quotation.range) == nil else { continue }
      var canEmbed = true
      original.enumerateAttributes(in: quotation.range) { attributes, _, stop in
        let style = attributes[.paragraphStyle] as? NSParagraphStyle
        if attributes[.writingDirection] != nil || attributes[.attachment] != nil
          || (style?.alignment ?? .natural) != .natural {
          canEmbed = false
          stop.pointee = true
        }
      }
      guard canEmbed else { continue }
      contents.addAttribute(.writingDirection,
        value: [NSNumber(value: NSWritingDirection.leftToRight.rawValue | NSWritingDirectionFormatType.embedding.rawValue)],
        range: quotation.range)
    }
  }
}
