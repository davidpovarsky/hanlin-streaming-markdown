import Foundation
import XCTest
@testable import SwiftStreamingMarkdown

final class MarkdownRenderRetentionTests: XCTestCase {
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

  func testHighlightingRunsOneAtATime() async {
    actor Counter {
      var running = 0, highest = 0, finished = 0
      func start() { running += 1; highest = max(highest, running) }
      func stop() { running -= 1; finished += 1 }
    }
    let turn = HighlightTaskManager.Turn(), counter = Counter()
    await withTaskGroup(of: Void.self) { group in
      for _ in 0..<8 {
        group.addTask {
          await turn.enter()
          await counter.start()
          try? await Task.sleep(nanoseconds: 2_000_000)
          await counter.stop()
          await turn.leave()
        }
      }
    }
    let highest = await counter.highest, finished = await counter.finished
    XCTAssertEqual(highest, 1)
    XCTAssertEqual(finished, 8)
  }

  func testHighlightPreservesAllOriginalCharacters() {
    let source = "\n  let example = 1\n\n"
    let result = HighlightTaskManager.layoutPreservingHighlight(AttributedString("let example = 1"), source: source)
    XCTAssertEqual(String(result.characters), source)
    XCTAssertEqual(String(HighlightTaskManager.layoutPreservingHighlight(AttributedString("unexpected"), source: source).characters), source)
  }
}
