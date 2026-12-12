// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.

import SwiftUI

/// Opt-in presentation style; the canonical attributed document and selection
/// model are unchanged. Other consumers keep the original animation.
public enum MarkdownWordAnimationStyle: Sendable, Equatable {
  case standard
  case motionLab
}

private struct MarkdownWordAnimationStyleKey: EnvironmentKey {
  static let defaultValue: MarkdownWordAnimationStyle = .standard
}

extension EnvironmentValues {
  var markdownWordAnimationStyle: MarkdownWordAnimationStyle {
    get { self[MarkdownWordAnimationStyleKey.self] }
    set { self[MarkdownWordAnimationStyleKey.self] = newValue }
  }
}

public extension View {
  func markdownWordAnimationStyle(_ style: MarkdownWordAnimationStyle) -> some View {
    environment(\.markdownWordAnimationStyle, style)
  }
}

/// The original ML-231 quintic timing curve (Tommy Purcell Motion Lab,
/// MIT, revision 66f36378724c093793b7534e2c01aea272f5dc22).
func motionLabWordProgress(_ value: Double) -> Double {
  let t = min(max(0, value), 1)
  return t * t * t * (t * (t * 6 - 15) + 10)
}
