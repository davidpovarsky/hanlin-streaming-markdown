//
//  Copyright (c) Microsoft Corporation. All rights reserved.
//  Licensed under the MIT License. See LICENSE in the project root for license information.
//

import Foundation
import SwiftUI
import Equatable

/// This is a view that is able to both parse and render markdown with default configuration.
/// Use this view instead of `DocumentView` if you don't want to perform the parsing yourself.
@Equatable
public struct MarkdownView: View {

  private let text: String
  private let config: MarkdownRenderConfig
  private let documentParts: [MarkdownDocumentPart]?
  private let retentionID: String?
  private let retainsCompletedDocument: Bool
  @StateObject var controller: MarkdownViewController

  /// Create a `MarkdownView`.
  /// - Parameters:
  ///   - text: The raw Markdown source to parse and render.
  ///   - config: Render configuration. Defaults to `.default`.
  ///   - listener: Optional listener that receives render and interaction events.
  public init(
    text: String,
    config: MarkdownRenderConfig = .default,
    listener: MarkdownListener? = nil
  ) {
    self.init(text: text, config: config, listener: listener, documentParts: nil,
      retentionID: nil, retainsCompletedDocument: true)
  }

  public init(
    text: String,
    config: MarkdownRenderConfig = .default,
    listener: MarkdownListener? = nil,
    documentParts: [MarkdownDocumentPart]? = nil,
    retentionID: String? = nil,
    retainsCompletedDocument: Bool = true
  ) {
    self.text = text
    self.documentParts = documentParts
    self.config = config
    self.retentionID = retentionID
    self.retainsCompletedDocument = retainsCompletedDocument
    let key = MarkdownParseKey(text: text, config: config, documentParts: documentParts, retentionID: retentionID)
    _controller = StateObject(wrappedValue: MarkdownViewController(config: config, listener: listener,
      initialKey: key, retainsCompletedDocument: retainsCompletedDocument))
  }

  public var body: some View {
    Group {
      if let renderable = controller.renderable {
        DocumentView(renderableDocument: renderable, config: config, listener: controller.listener)
      } else {
        DocumentView(renderableDocument: .empty, config: config, listener: controller.listener)
      }
    }
    .environment(\.markdownRenderRetentionID, retentionID)
    .task(id: ParseRequest(key: parseKey, retain: retainsCompletedDocument)) {
      await controller.parse(key: parseKey, retain: retainsCompletedDocument)
    }
  }

  private var parseKey: MarkdownParseKey {
    MarkdownParseKey(text: text, config: config, documentParts: documentParts, retentionID: retentionID)
  }

  private struct ParseRequest: Hashable {
    let key: MarkdownParseKey
    let retain: Bool
  }
}

final class MarkdownViewController: ObservableObject {

  @Published var renderable: RenderableDocument?

  private let config: MarkdownRenderConfig
  private let parser = MarkdownParserImpl()
  private let documentParser = MarkdownDocumentParser()

  let listener: MarkdownListener?
  private var lastKey: MarkdownParseKey?

  init(config: MarkdownRenderConfig = .default, listener: MarkdownListener? = nil,
       initialKey: MarkdownParseKey? = nil, retainsCompletedDocument: Bool = false) {
    self.config = config
    self.listener = listener
    if retainsCompletedDocument, let key = initialKey, key.retentionID != nil,
       let cached = MarkdownRenderRetention.documents.value(for: key) {
      renderable = cached
      lastKey = key
    }
  }

  @MainActor func parse(key: MarkdownParseKey, retain: Bool) async {
    if lastKey == key, let renderable {
      if retain, key.retentionID != nil, key.estimatedCost < 16 * 1024 * 1024 {
        MarkdownRenderRetention.documents.store(renderable, for: key, cost: key.estimatedCost)
      }
      return
    }
    if retain, key.retentionID != nil, let cached = MarkdownRenderRetention.documents.value(for: key) {
      guard !Task.isCancelled else { return }
      lastKey = key
      renderable = cached
      return
    }
    let result: RenderableDocument
    if let parts = key.documentParts {
      result = await documentParser.parse(parts: parts, config: key.config)
    } else {
      result = await parser.parse(text: key.text, config: key.config)
    }
    guard !Task.isCancelled else { return }
    lastKey = key
    if retain, key.retentionID != nil, key.estimatedCost < 16 * 1024 * 1024 {
      MarkdownRenderRetention.documents.store(result, for: key, cost: key.estimatedCost)
    }
    if renderable != result { renderable = result }
  }

  func parse(text: String) async {
    let renderable = await parser.parse(text: text, config: config)
    await MainActor.run {
      self.renderable = renderable
    }
  }

  // Parse an explicitly configured document without enabling retention.
  @MainActor func parse(text: String, config: MarkdownRenderConfig, documentParts: [MarkdownDocumentPart]? = nil) async {
    await parse(key: .init(text: text, config: config, documentParts: documentParts, retentionID: nil), retain: false)
  }
}
