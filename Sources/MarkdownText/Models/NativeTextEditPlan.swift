// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.

import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// An inline attachment that every parse of the growing answer creates again.
/// This is not `isEqual`: attributed strings share equal values, and one attachment
/// object must not end up at two places in the text.
protocol ParsedTextAttachment: NSTextAttachment {
  func looksSame(as other: NSTextAttachment) -> Bool
}

/// Keep TextKit's unchanged prefix intact while a streamed tail grows or its
/// speculative Markdown styling changes. Ranges always respect graphemes.
struct NativeTextEditPlan {
  let replacedRange: NSRange
  let replacementRange: NSRange
  let unchangedTextPrefixLength: Int

  init(old: NSAttributedString, new: NSAttributedString) {
    let oldText = old.string as NSString
    let newText = new.string as NSString
    var textPrefix = 0
    for (left, right) in zip(old.string.utf16, new.string.utf16) {
      guard left == right else { break }
      textPrefix += 1
    }
    func boundary(_ index: Int) -> Int {
      var result = index
      for text in [oldText, newText] where index < text.length {
        result = min(result, text.rangeOfComposedCharacterSequence(at: index).location)
        // NSString treats CR and LF separately on some Foundation platforms;
        // together they are one line-break grapheme and must be edited together.
        if index > 0, text.character(at: index - 1) == 13, text.character(at: index) == 10 {
          result = min(result, index - 1)
        }
      }
      return result
    }
    textPrefix = boundary(textPrefix)
    unchangedTextPrefixLength = textPrefix
    var unchanged = 0
    while unchanged < textPrefix {
      var oldRun = NSRange()
      var newRun = NSRange()
      let oldAttributes = old.attributes(at: unchanged, effectiveRange: &oldRun)
      let newAttributes = new.attributes(at: unchanged, effectiveRange: &newRun)
      guard Self.matches(oldAttributes, newAttributes) else { break }
      unchanged = min(textPrefix, NSMaxRange(oldRun), NSMaxRange(newRun))
    }
    unchanged = boundary(unchanged)
    replacedRange = NSRange(location: unchanged, length: old.length - unchanged)
    replacementRange = NSRange(location: unchanged, length: new.length - unchanged)
  }

  /// Without the attachment rule, all text after the first citation or formula would be
  /// replaced and laid out again on every streamed update.
  private static func matches(_ old: [NSAttributedString.Key: Any], _ new: [NSAttributedString.Key: Any]) -> Bool {
    var old = old
    var new = new
    if let left = old[.attachment] as? any ParsedTextAttachment, let right = new[.attachment] as? NSTextAttachment,
       left.looksSame(as: right) {
      old[.attachment] = nil
      new[.attachment] = nil
    }
    return NSDictionary(dictionary: old).isEqual(NSDictionary(dictionary: new))
  }

  func preserves(_ selection: NSRange) -> Bool {
    selection.location != NSNotFound && selection.location >= 0 && selection.length > 0
      && selection.location <= unchangedTextPrefixLength
      && selection.length <= unchangedTextPrefixLength - selection.location
  }
}
