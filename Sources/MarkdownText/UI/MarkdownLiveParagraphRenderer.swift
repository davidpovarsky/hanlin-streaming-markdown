// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.
import SwiftUI
import Foundation

/// An optional presentation hook for already-parsed paragraphs during a live
/// response. No replacement parser or modification to the selectable document.
/// The public callback preserves the erased view type used by existing hosts.
public typealias MarkdownLiveParagraphRenderer = @MainActor @Sendable (NSAttributedString) -> AnyView? // swiftlint:disable:this no_anyview

extension EnvironmentValues {
  @Entry var markdownLiveParagraphRenderer: MarkdownLiveParagraphRenderer?
}

public extension EnvironmentValues {
  /// Existing parser-assigned block identity, for optional live renderers.
  var markdownLiveParagraphIdentity: String? { markdownSelectionBlockID }
}

public extension View {
  func markdownLiveParagraphRenderer(_ renderer: MarkdownLiveParagraphRenderer?) -> some View {
    modifier(MarkdownRendererModifier(keyPath: \.markdownLiveParagraphRenderer, renderer: renderer))
  }
}
