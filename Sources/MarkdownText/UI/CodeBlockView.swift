//
//  Copyright (c) Microsoft Corporation. All rights reserved.
//  Licensed under the MIT License. See LICENSE in the project root for license information.
//

import Foundation
import HighlightSwift
import SwiftUI

struct CodeBlockView: View {

  @Environment(\.markdownConfig) private var config: MarkdownRenderConfig
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.markdownIsRichAttachment) private var isRichAttachment
  @Environment(\.markdownRenderRetentionID) private var retentionID

  let language: String
  let code: String
  let onCodeCopied: (() -> Void)?

  @State var copied: Bool = false
  @State var attributedString: AttributedString?
  @State private var renderedKey: MarkdownHighlightKey?
  @State private var fallbackScope = UUID().uuidString
  @State private var requestedCode: String?

  /// How long the code must stay unchanged before it is coloured again.
  private static let settlingTime: UInt64 = 400_000_000

  init(language: String, code: String, onCodeCopied: (() -> Void)? = nil) {
    self.language = language
    self.code = code
    self.onCodeCopied = onCodeCopied
  }

  private var highlightKey: MarkdownHighlightKey {
    .init(scope: retentionID ?? fallbackScope, code: code, language: language,
          theme: config.codeBlockConfig.theme, dark: colorScheme == .dark)
  }

  private var displayedCode: AttributedString {
    let key = highlightKey
    if renderedKey == key, let attributedString { return attributedString }
    return MarkdownRenderRetention.highlights.value(for: key) ?? AttributedString(code)
  }

  @MainActor private func updateAttributedString() async {
    let key = highlightKey
    if renderedKey == key, attributedString != nil { return }
    if let cached = MarkdownRenderRetention.highlights.value(for: key) {
      renderedKey = key
      attributedString = cached
      return
    }
    // Code that is still being written changes several times a second, and each result
    // would be thrown away. Colour it once it stops changing.
    let isChanging = requestedCode != nil && requestedCode != key.code
    requestedCode = key.code
    if isChanging {
      do { try await Task.sleep(nanoseconds: Self.settlingTime) } catch { return }
    }
    let colors = key.theme.highlightColors(for: key.dark ? .dark : .light)
    guard let value = await HighlightTaskManager.highlight(code: key.code, colors: colors),
          !Task.isCancelled, highlightKey == key else { return }
    if key.code.utf8.count <= 512 * 1024 {
      MarkdownRenderRetention.highlights.store(value, for: key, cost: key.code.utf8.count * 12 + 512)
    }
    var transaction = Transaction(animation: nil)
    transaction.disablesAnimations = true
    withTransaction(transaction) {
      renderedKey = key
      attributedString = value
    }
  }

  private var backgroundColor: Color? {
    config.codeBlockConfig.backgroundColor
  }

  private var foregroundColor: Color {
    config.codeBlockConfig.foregroundColor ?? Color.Static.Stone.Stone350
  }

  @ViewBuilder
  var codeblock: some View {
    ScrollView(.horizontal) {
      HStack(alignment: .top) {
        if #available(iOS 16.1, *) {  // Minimum version for HighlightSwift
          Text(displayedCode)
            .font(config.codeBlockConfig.codeTextFonts)
            .modifier(CodeTextSelection(enabled: !isRichAttachment))
            .fixedSize(horizontal: true, vertical: false)
            .transition(.opacity)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          Text(code)
            .font(config.codeBlockConfig.codeTextFonts)
            .modifier(CodeTextSelection(enabled: !isRichAttachment))
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(Color.Theme.Component.CodeBlock.Foreground.FunctionParameter)
            .transition(.opacity)
        }
      }

    }.transaction { transaction in
      // The horizontal scrollView resizing animation was causing the code block to animate
      // all janky.
      transaction.animation = nil
    }
    .padding(16)
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(alignment: .top) {
        Text(language)
          .font(config.codeBlockConfig.chromeTextFonts)
          .foregroundStyle(foregroundColor)
        Spacer()
        HStack(alignment: .firstTextBaseline, spacing: 6.0) {
          Image("copyIcon14", bundle: .module)
            .renderingMode(.template)
            .foregroundStyle(foregroundColor)
          Text(copied ? String.codeCopiedLabel : String.codeCopyLabel)
            .accessibilityAddTraits(.isButton)
            .font(config.codeBlockConfig.chromeTextFonts)
            .foregroundStyle(foregroundColor)
            .onTapGesture {
              copied = true
              #if canImport(UIKit)
              UIPasteboard.general.string = code
              #elseif canImport(AppKit)
              NSPasteboard.general.clearContents()
              NSPasteboard.general.setString(code, forType: .string)
              #endif
              if let onCodeCopied {
                onCodeCopied()
              }
            }
        }
      }.frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
          backgroundColor
            .clipShape(.rect(
              topLeadingRadius: 20,
              bottomLeadingRadius: 0,
              bottomTrailingRadius: 0,
              topTrailingRadius: 20
            ))
        )
      codeblock
        .fixedSize(horizontal: false, vertical: true)
        .scrollIndicators(.automatic)
        .if(backgroundColor != nil, content: { view in
          let color = backgroundColor ?? Color.clear
          return view.background(color
            .clipShape(.rect(
              topLeadingRadius: 0,
              bottomLeadingRadius: 20,
              bottomTrailingRadius: 20,
              topTrailingRadius: 0
            ))
          )
        })
    }
    .environment(\.layoutDirection, .leftToRight)
    .multilineTextAlignment(.leading)
    .onChange(of: copied, perform: { isCopied in
      if isCopied {
        Task {
          try await Task.sleep(seconds: 3)
          copied = false
        }
      }
    })
    .task(id: highlightKey) {
      await updateAttributedString()
    }
  }
}

#if DEBUG

#Preview {
  return LazyVStack {
    Spacer()
    CodeBlockView(language: "Python", code: "import random\n\ndef generate_and_add_numbers(num_numbers):\n    # Generate a list of random numbers random_numbers\n    random_numbers = [random.randint(1, 100) for _ in range(num_numbers)]\n\n\n    # Add the numbers together\n    sum_of_numbers = sum(random_numbers)\n\n    return random_numbers, sum_of_numbers\n\n# Example: Generate 5 random numbers and add them together\nnum_numbers = 5\nrandom_numbers, sum_of_numbers = generate_and_add_numbers(num_numbers)\nprint(f\"Generated numbers: {random_numbers}\")\nprint(f\"Sum of numbers: {sum_of_numbers}\")")
    Spacer()
  }.padding(24)
}

#endif


private struct CodeTextSelection: ViewModifier {
  let enabled: Bool
  @ViewBuilder func body(content: Content) -> some View {
    if enabled { content.textSelection(.enabled) }
    else { content.textSelection(.disabled) }
  }
}
