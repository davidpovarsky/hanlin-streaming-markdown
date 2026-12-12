// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.

import Foundation
import XCTest
@testable import SwiftStreamingMarkdown

final class MarkdownRenderRetentionTests: XCTestCase {
  @MainActor func testOriginalInitializerAndParserEntryPointsRemainAvailable() async {
    let makeView: (String, MarkdownRenderConfig, MarkdownListener?) -> MarkdownView = MarkdownView.init
    _ = makeView("# Original", .default, nil)

    let controller = MarkdownViewController(config: .default, listener: nil)
    await controller.parse(text: "# Original")
    XCTAssertNotNil(controller.renderable)
  }

  @MainActor func testCompletedDocumentWarmControllerRestoresImmediatelyAndRevisionIsIsolated() async throws {
    let id = UUID().uuidString
    let first = MarkdownParseKey(text: "# Stable\n\nA completed response.", config: .default,
                                documentParts: nil, retentionID: id)
    let source = MarkdownViewController()
    await source.parse(key: first, retain: true)
    let expected = try XCTUnwrap(source.renderable)
    let warm = MarkdownViewController(initialKey: first, retainsCompletedDocument: true)
    XCTAssertEqual(warm.renderable, expected)
    let changed = MarkdownParseKey(text: "Different response", config: .default,
                                   documentParts: nil, retentionID: id)
    XCTAssertNil(MarkdownViewController(initialKey: changed, retainsCompletedDocument: true).renderable)
    let other = MarkdownParseKey(text: first.text, config: first.config, documentParts: nil,
                                 retentionID: UUID().uuidString)
    XCTAssertNil(MarkdownViewController(initialKey: other, retainsCompletedDocument: true).renderable)
    await warm.parse(key: changed, retain: true)
    XCTAssertNotEqual(warm.renderable, expected)
  }

  @MainActor func testLiveDeltasAreNotRetainedUntilComplete() async {
    let key = MarkdownParseKey(text: "Partial", config: .default, documentParts: nil,
                               retentionID: UUID().uuidString)
    let controller = MarkdownViewController()
    await controller.parse(key: key, retain: false)
    XCTAssertNil(MarkdownRenderRetention.documents.value(for: key))
    await controller.parse(key: key, retain: true)
    XCTAssertNotNil(MarkdownRenderRetention.documents.value(for: key))
  }

  func testHighlightPreservesAllOriginalCharacters() {
    let source = "\n  let example = 1\n\n"
    let result = HighlightTaskManager.layoutPreservingHighlight(AttributedString("let example = 1"), source: source)
    XCTAssertEqual(String(result.characters), source)
    XCTAssertEqual(String(HighlightTaskManager.layoutPreservingHighlight(AttributedString("unexpected"), source: source).characters), source)
  }

  func testPendingHighlightsCoalesceAndReturnToTheMatchingRequest() async {
    let superseded = expectation(description: "The superseded request finishes without a result")
    let newest = expectation(description: "The newest request receives its own code")

    func submitBoth(to manager: isolated HighlightTaskManager) {
      let colors = MarkdownRenderConfig.default.codeBlockConfig.theme.highlightColors(for: .light)
      manager.enqueueCode("let old = 1", colors: colors) { result in
        XCTAssertNil(result)
        superseded.fulfill()
      }
      manager.enqueueCode("let newest = 2", colors: colors) { result in
        XCTAssertEqual(result.map { String($0.characters) }, "let newest = 2")
        newest.fulfill()
      }
    }

    await submitBoth(to: HighlightTaskManager())
    await fulfillment(of: [superseded, newest], timeout: 15)
  }
}
