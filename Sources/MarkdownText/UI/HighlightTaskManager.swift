//
//  Copyright (c) Microsoft Corporation. All rights reserved.
//  Licensed under the MIT License. See LICENSE in the project root for license information.
//

import Foundation
import HighlightSwift
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

actor HighlightTaskManager: ObservableObject {
  /// Shared Highlight instance to avoid creating multiple JSContext/HLJS instances.
  /// Each Highlight() creates its own JSContext and evaluates highlight.min.js (~600KB).
  /// When multiple CodeBlockViews render concurrently, N separate JSContexts cause
  /// JavaScriptCore OOM crashes (COPILOT-IOS-3F9C, 3F7Z, 3FSQ).
  private static let sharedHighlight = Highlight()

  func highlight(code: String, colors: HighlightColors) async -> AttributedString? {
    guard !Task.isCancelled else { return nil }
    let value: AttributedString? = await withCheckedContinuation { continuation in
      enqueueCode(code, colors: colors) { continuation.resume(returning: $0) }
    }
    guard let value, !Task.isCancelled else { return nil }
    return Self.layoutPreservingHighlight(value, source: code)
  }

  /// HighlightSwift may trim whitespace and HTML import may supply layout
  /// attributes. Carry only token colors onto the original source, keeping
  /// every character and the exact host font/line metrics.
  static func layoutPreservingHighlight(_ value: AttributedString, source: String) -> AttributedString {
    let highlighted = NSAttributedString(value)
    let sourceRange = (source as NSString).range(of: highlighted.string)
    guard highlighted.length > 0, sourceRange.location != NSNotFound else { return AttributedString(source) }
    let rendered = NSMutableAttributedString(string: source)
    highlighted.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: highlighted.length)) { color, range, _ in
      if let color {
        rendered.addAttribute(.foregroundColor, value: color,
          range: NSRange(location: sourceRange.location + range.location, length: range.length))
      }
    }
    #if canImport(UIKit)
    return (try? AttributedString(rendered, including: \.uiKit)) ?? AttributedString(source)
    #elseif canImport(AppKit)
    return (try? AttributedString(rendered, including: \.appKit)) ?? AttributedString(source)
    #else
    return AttributedString(source)
    #endif
  }

  private var latestCode: String?
  private var latestColors: HighlightColors?
  private var latestCompletion: (@Sendable (AttributedString?) -> Void)?
  private var isProcessing = false

  func enqueueCode(_ code: String, colors: HighlightColors, completion: @escaping @Sendable (AttributedString?) -> Void) {
    // A superseded request must release its waiter without publishing a result for that key.
    latestCompletion?(nil)
    latestCode = code
    latestColors = colors
    latestCompletion = completion

    if !isProcessing {
      Task {
        await processQueue()
      }
    }
  }

  private func processQueue() async {
    guard !isProcessing else { return }

    isProcessing = true

    while let codeToProcess = latestCode, let colors = latestColors, let completion = latestCompletion {
      latestCode = nil
      latestCompletion = nil

      let result = try? await Self.sharedHighlight.attributedText(codeToProcess, colors: colors)
      await MainActor.run {
        completion(result)
      }
    }

    isProcessing = false
  }
}
