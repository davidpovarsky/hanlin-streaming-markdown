//
//  Copyright (c) Microsoft Corporation. All rights reserved.
//  Licensed under the MIT License. See LICENSE in the project root for license information.
//

import Foundation
import SwiftUI

struct BlockView: View {

  @Environment(\.markdownConfig) var config: MarkdownRenderConfig

  let renderables: [MarkdownRenderable]

  init(renderables: [MarkdownRenderable]) {
    self.renderables = renderables
  }

  var body: some View {
    VStack(alignment: .leading, spacing: config.blockSpacing) {
      ForEach(renderables) { renderable in
        SingleBlockView(renderable: renderable)
      }
    }
  }
}

struct SingleBlockView: View {

  @Environment(\.markdownConfig) var config: MarkdownRenderConfig
  @Environment(\.markdownCodeBlockRenderer) var codeBlockRenderer: MarkdownCodeBlockRenderer?
  @Environment(\.markdownCodeBlockFenceClosure) var fenceClosure: [String: Bool]
  @Environment(\.markdownEmbeddedBlockRenderer) var embeddedRenderer
  @Environment(\.markdownLiveParagraphRenderer) private var liveParagraphRenderer

  let renderable: MarkdownRenderable

  init(renderable: MarkdownRenderable) {
    self.renderable = renderable
  }

  var body: some View {
    Group {
      switch renderable {
      case .heading(_, _, let contents):
        ParagraphView(contents: contents)
          .transition(.opacity)
          .accessibilityAddTraits(.isHeader)
      case .paragraph(let id, let contents):
        if let live = liveParagraphRenderer?(NSAttributedString(attributedString: contents)) {
          live.fixedSize(horizontal: false, vertical: true).transition(.identity)
        } else {
          ParagraphView(contents: contents, lineSpacing: id.hasPrefix("hanlin-continuous:") ? nil : config.paragraphStyle.textFonts.bodyLineSpacing)
            .fixedSize(horizontal: false, vertical: true)
            .transition(.opacity)
        }
      case .latex(_, let latexString):
        ScrollView(.horizontal) {
          HStack(spacing: 0) {
            BlockMathView(latex: latexString, color: config.paragraphStyle.textColor)
            Spacer()
          }
        }.scrollIndicators(.hidden)
      case .orderedList(_, let items):
        OrderedListView(items: items)
      case .unorderedList(_, let items, let nestedLevel):
        UnorderedListView(items: items, nestedLevel: nestedLevel)
      case .codeBlock(let id, let language, let code):
        if let custom = codeBlockRenderer?(MarkdownCodeBlock(id: id, language: language, code: code, isFenceClosed: fenceClosure[id])) {
          custom
        } else {
          CodeBlockView(language: language ?? "", code: code)
        }
      case .thematicBreak:
        ThematicBreakView()
      case .table(_, let headers, let rows, let rawMarkdown):
        TableView(headings: headers,
                  rows: rows,
                  rawMarkdown: rawMarkdown)
      case .blockQuote(_, let item):
        BlockQuoteView(item: item)
      case .image(let id, let data):
        BlockImageView(data: data)
          .id(id)
      case .embedded(let id, _):
        if let content = embeddedRenderer?(id) { content }
      }
    }
    .environment(\.markdownSelectionBlockID, renderable.id)
  }
}
