// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.

import SwiftUI

/// Renders an explicitly supplied embedded document part. The identifier comes
/// from MarkdownDocumentPart, never from model-authored Markdown syntax.
public typealias MarkdownEmbeddedBlockRenderer = @MainActor @Sendable (String) -> AnyView?

extension EnvironmentValues {
  @Entry var markdownEmbeddedBlockRenderer: MarkdownEmbeddedBlockRenderer? = nil
  @Entry var markdownIsRichAttachment = false
}

public extension View {
  func markdownEmbeddedBlockRenderer(_ renderer: MarkdownEmbeddedBlockRenderer?) -> some View {
    modifier(MarkdownRendererModifier(keyPath: \.markdownEmbeddedBlockRenderer, renderer: renderer))
  }
}

/// Own the callback at its original SwiftUI modifier, before its first insertion
/// into EnvironmentValues. A retained UIKit descendant can preserve environment
/// copies (including overridden values) after the modifier's parent has retired.
@MainActor
struct MarkdownRendererModifier<Value>: ViewModifier {
  typealias Renderer = @MainActor @Sendable (Value) -> AnyView?

  /// One per mounted modifier, and it lives as long as that modifier. Creating one
  /// per evaluation ended the earlier one at once, so a view that still held the
  /// earlier environment got nil, which means "draw the default block".
  @MainActor
  private final class Lifetime {
    var renderer: Renderer?
    private(set) var revision: UInt64 = 0
    private(set) var calledRevision: UInt64 = 0

    func register(_ renderer: Renderer?) -> UInt64 {
      self.renderer = renderer
      revision &+= 1
      return revision
    }

    func render(_ value: Value, from revision: UInt64) -> AnyView? {
      calledRevision = revision
      return renderer?(value)
    }
  }

  private let keyPath: WritableKeyPath<EnvironmentValues, Renderer?>
  private let renderer: Renderer?
  @State private var lifetime = Lifetime()

  init(keyPath: WritableKeyPath<EnvironmentValues, Renderer?>, renderer: Renderer?) {
    self.keyPath = keyPath
    self.renderer = renderer
  }

  private var forwardingRenderer: Renderer? {
    let revision = lifetime.register(renderer)
    guard renderer != nil else { return nil }
    // The revision makes every registration a different value, so that SwiftUI
    // passes a changed renderer on to the views below.
    return { [weak lifetime] value in lifetime?.render(value, from: revision) }
  }

  func body(content: Content) -> some View {
    // A nil registration still masks an inherited renderer. Each modifier owns
    // only its registration, so retiring one parent cannot revoke a live sibling.
    content.environment(keyPath, forwardingRenderer)
  }
}
