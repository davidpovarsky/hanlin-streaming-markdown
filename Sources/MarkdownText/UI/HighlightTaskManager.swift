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

  static func highlight(code: String, colors: HighlightColors) async -> AttributedString? {
    // The HTML import behind this call runs the main run loop while it waits, and the
    // screen updates inside it. Two at once nest, so take turns, and skip a block that
    // changed or left the screen before its turn.
    await turn.enter()
    guard !Task.isCancelled else {
      await turn.leave()
      return nil
    }
    let value = try? await sharedHighlight.attributedText(code, colors: colors)
    await turn.leave()
    return value.map { layoutPreservingHighlight($0, source: code) }
  }

  private static let turn = Turn()

  /// Admits one caller at a time, in order of arrival.
  actor Turn {
    private var isTaken = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func enter() async {
      if !isTaken {
        isTaken = true
        return
      }
      await withCheckedContinuation { waiting.append($0) }
    }

    func leave() {
      if waiting.isEmpty { isTaken = false } else { waiting.removeFirst().resume() }
    }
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
  private var isProcessing = false

  func enqueueCode(_ code: String, colors: HighlightColors, completion: @escaping (AttributedString) -> Void) {
    latestCode = code
    latestColors = colors

    if !isProcessing {
      Task {
        await processQueue(completion: completion)
      }
    }
  }

  private func processQueue(completion: @escaping (AttributedString) -> Void) async {
    guard !isProcessing else { return }

    isProcessing = true

    while let codeToProcess = latestCode, let colors = latestColors {
      latestCode = nil

      if let result = try? await Self.sharedHighlight.attributedText(codeToProcess, colors: colors) {
        await MainActor.run {
          completion(result)
        }
      }
    }

    isProcessing = false
  }
}
