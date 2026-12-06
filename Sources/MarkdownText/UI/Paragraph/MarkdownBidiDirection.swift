// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.
import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Unicode bidi classes rather than the application language or Unicode block.
/// A digit, emoji, whitespace or punctuation is not a strong direction.
enum MarkdownBidiDirection {
  private static let strong = try? NSRegularExpression(pattern: #"[\p{Bidi_Class=L}\p{Bidi_Class=R}\p{Bidi_Class=AL}]"#)
  private static let right = try? NSRegularExpression(pattern: #"[\p{Bidi_Class=R}\p{Bidi_Class=AL}]"#)
  private static let left = try? NSRegularExpression(pattern: #"\p{Bidi_Class=L}"#)

  static func firstStrong(in text: String, range: NSRange? = nil) -> NSWritingDirection? {
    let search = range ?? NSRange(location: 0, length: (text as NSString).length)
    guard let match = strong?.firstMatch(in: text, range: search) else { return nil }
    return right?.firstMatch(in: text, range: match.range) != nil ? .rightToLeft : .leftToRight
  }

  static func containsBothStrongDirections(_ text: String) -> Bool {
    let range = NSRange(location: 0, length: (text as NSString).length)
    return left?.firstMatch(in: text, range: range) != nil &&
      right?.firstMatch(in: text, range: range) != nil
  }
}
