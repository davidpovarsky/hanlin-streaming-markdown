// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.

import SwiftUI

/// Renders an explicitly supplied embedded document part. The identifier comes
/// from MarkdownDocumentPart, never from model-authored Markdown syntax.
/// The public callback lets hosts return different view types for different parts.
public typealias MarkdownEmbeddedBlockRenderer = @MainActor @Sendable (String) -> AnyView? // swiftlint:disable:this no_anyview

extension EnvironmentValues {
  @Entry var markdownEmbeddedBlockRenderer: MarkdownEmbeddedBlockRenderer?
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
  // The environment key paths share the public renderers’ erased return type.
  // swiftlint:disable:next no_anyview
  typealias Renderer = @MainActor @Sendable (Value) -> AnyView?

  @MainActor
  private final class Lifetime {
    let renderer: Renderer
    init(_ renderer: @escaping Renderer) { self.renderer = renderer }
  }

  private let keyPath: WritableKeyPath<EnvironmentValues, Renderer?>
  private let lifetime: Lifetime?

  init(keyPath: WritableKeyPath<EnvironmentValues, Renderer?>, renderer: Renderer?) {
    self.keyPath = keyPath
    if let renderer { lifetime = Lifetime(renderer) } else { lifetime = nil }
  }

  private var forwardingRenderer: Renderer? {
    guard let lifetime else { return nil }
    return { [weak lifetime] value in lifetime?.renderer(value) }
  }

  func body(content: Content) -> some View {
    // A nil registration still masks an inherited renderer. Each modifier owns
    // only its registration, so retiring one parent cannot revoke a live sibling.
    content.environment(keyPath, forwardingRenderer)
  }
}
