// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.
import Foundation
import SwiftUI

/// Opt-in, in-memory retention for one immutable message/part identity.
/// Cache entries never contain a view, controller or action callback. Source
/// text and styling remain part of the key; a revision never borrows a stale
/// rendering. NSCache is pressure-evictable and has explicit count/cost limits.
final class MarkdownRetainedCache<Key: Hashable, Value> {
  private final class KeyBox: NSObject {
    let value: Key
    init(_ value: Key) { self.value = value }
    override var hash: Int { value.hashValue }
    // swiftlint:disable:next no_any
    override func isEqual(_ object: Any?) -> Bool {
      (object as? KeyBox)?.value == value
    }
  }
  private final class ValueBox: NSObject {
    let value: Value
    init(_ value: Value) { self.value = value }
  }
  private let storage = NSCache<KeyBox, ValueBox>()

  init(count: Int, cost: Int) {
    storage.countLimit = count
    storage.totalCostLimit = cost
  }
  func value(for key: Key) -> Value? { storage.object(forKey: KeyBox(key))?.value }
  func store(_ value: Value, for key: Key, cost: Int) {
    storage.setObject(ValueBox(value), forKey: KeyBox(key), cost: max(1, cost))
  }
}

struct MarkdownParseKey: Hashable {
  let text: String
  let config: MarkdownRenderConfig
  let documentParts: [MarkdownDocumentPart]?
  let retentionID: String?

  var estimatedCost: Int {
    let partBytes = (documentParts ?? []).reduce(0) { result, part in
      switch part.content {
      case .markdown(let value), .embedded(let value): return result + value.utf8.count
      }
    }
    return min(16 * 1024 * 1024, (text.utf8.count + partBytes) * 8 + 1024)
  }
}

struct MarkdownHighlightKey: Hashable {
  let scope: String
  let code: String
  let language: String
  let theme: CodeBlockConfig.Theme
  let dark: Bool
}

struct MarkdownImageRetentionKey: Hashable {
  let scope: String
  let url: URL
}

enum MarkdownRenderRetention {
  // The canonical parser owns immutable attachment descriptors; ParagraphUIView
  // creates its own native attachment copies. No native host is cached here.
  static let documents = MarkdownRetainedCache<MarkdownParseKey, RenderableDocument>(
    count: 48, cost: 32 * 1024 * 1024)
  static let highlights = MarkdownRetainedCache<MarkdownHighlightKey, AttributedString>(
    count: 96, cost: 12 * 1024 * 1024)
  // AsyncImage retains its own networking/authorization behavior. Keep a small
  // number of already rendered Image values, scoped to the admitting document.
  static let images = MarkdownRetainedCache<MarkdownImageRetentionKey, Image>(
    count: 12, cost: 24 * 1024 * 1024)
}

extension EnvironmentValues {
  @Entry var markdownRenderRetentionID: String?
}
