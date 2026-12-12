//
//  Copyright (c) Microsoft Corporation. All rights reserved.
//  Licensed under the MIT License. See LICENSE in the project root for license information.
//

import Foundation
import RegexBuilder
import Markdown

/// Pre-process the inline and block latex in markdown.
/// This is a less heavy-weight approach than forking commonmark-gfm and swift-markdown to support parsing latex nodes.
protocol LaTexPreProcessor {
  func process(input: String, matchingRules: [MarkdownParseOption.LatexMatching]) -> String
}

extension LaTexPreProcessor {
  func process(input: String) -> String {
    return process(input: input, matchingRules: MarkdownParseOption.LatexMatching.allCases)
  }
}

final class LaTexPreProcessorImpl: LaTexPreProcessor {

  static let latexRef = Reference(Substring.self)
  static let latexOpenIndentation = Reference(Substring.self)

  static let dollarBlockMath = Regex {
    Anchor.startOfLine
    Capture(as: latexOpenIndentation) {
      ZeroOrMore(.horizontalWhitespace)
    }
    "$$"
    Capture(as: latexRef) {
      OneOrMore(.any, .reluctant)
    }
    ZeroOrMore(.horizontalWhitespace)
    "$$"
    ZeroOrMore(.horizontalWhitespace)
    Anchor.endOfLine
  }

  static let slashBracketMath = Regex {
    Anchor.startOfLine
    Capture(as: latexOpenIndentation) {
      ZeroOrMore(.horizontalWhitespace)
    }
    "\\["
    Capture(as: latexRef) {
      OneOrMore(.any, .reluctant)
    }
    ZeroOrMore(.horizontalWhitespace)
    "\\]"
    ZeroOrMore(.horizontalWhitespace)
    Anchor.endOfLine
  }

  static let inlineParenthesisMath = Regex {
    "\\("
    Capture(as: latexRef) {
      OneOrMore(.any, .reluctant)
    }
    "\\)"
  }

  static let boxedLatex = Regex {
    Capture {
      "\\boxed"
    }
  }

  static let dfracLatex = Regex {
    Capture {
      "\\dfrac"
    }
  }

  static let tfracLatex = Regex {
    Capture {
      "\\tfrac"
    }
  }

  static let bracketSize = Regex {
    Capture {
      ChoiceOf {
        "\\bigl"
        "\\biggl"
        "\\Bigl"
        "\\Biggl"
        "\\bigr"
        "\\biggr"
        "\\Bigr"
        "\\Biggr"
        "\\big"
      }
    }
  }

  static let primeLatex = Regex {
    Capture {
      "'"
    }
  }

  static let vectorLatex = Regex {
    Capture {
      "\\overrightarrow"
    }
  }

  static let rightArrowLatex = Regex {
    Capture {
      "\\implies"
    }
  }

  static let harpoonsLatex = Regex {
    Capture {
      "\\rightleftharpoons"
    }
  }

  static let dotsLatex = Regex {
    Capture {
      "\\dots"
    }
  }

  // Private parse markers distinguish generated math from user-authored code.
  // A process-local token cannot coerce a literal `\\(...\\)` example into math.
  private static let mathToken = "hanlin-math-" + UUID().uuidString.lowercased()
  static let customCodeType = mathToken
  static let inlineCodePrefix = "<" + mathToken + ">"
  static let inlineCodeSuffix = "</" + mathToken + ">"
  static let newline = "\n"

  init() {}

  func process(input: String, matchingRules: [MarkdownParseOption.LatexMatching]) -> String {
    let rules = Set(matchingRules)
    // CommonMark determines literal code ranges before math preprocessing.
    // Hide them temporarily so examples and unfinished streamed fences stay literal.
    let bytes = Array(input.utf8)
    var lineStarts = [0]
    for (index, byte) in bytes.enumerated() where byte == 10 { lineStarts.append(index + 1) }
    var protected: [(Range<Int>, String)] = []
    func visit(_ node: Markup) {
      if node is CodeBlock || node is InlineCode, let range = node.range {
        let start = lineStarts[range.lowerBound.line - 1] + range.lowerBound.column - 1
        let end = lineStarts[range.upperBound.line - 1] + range.upperBound.column - 1
        if start >= 0 && end >= start && end <= bytes.count {
          // Decode the byte slice with replacement if a source boundary splits a UTF-8 scalar.
          // swiftlint:disable:next optional_data_string_conversion
          protected.append((start..<end, String(decoding: bytes[start..<end], as: UTF8.self)))
        }
        return
      }
      for child in node.children { visit(child) }
    }
    visit(Document(parsing: input))
    var masked = bytes
    var replacements: [(String, String)] = []
    for (range, original) in protected.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
      let token = "HANLITERAL" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
      let marker = token + String(repeating: "\n", count: original.filter { $0 == "\n" }.count)
      masked.replaceSubrange(range, with: marker.utf8)
      replacements.append((marker, original))
    }
    // Keep replacement characters for invalid UTF-8 when decoding the masked buffer.
    // swiftlint:disable:next optional_data_string_conversion
    let block = processBlockMath(input: String(decoding: masked, as: UTF8.self), rules: rules)
    var result = processInlineMath(input: block, rules: rules)
    for (marker, original) in replacements { result = result.replacingOccurrences(of: marker, with: original) }
    return result
  }

  /// This replace block math with a special code block node. By treating it as a code block it will avoid over escaping characters within latex.
  func processBlockMath(input: String, rules: Set<MarkdownParseOption.LatexMatching>) -> String {
    var result = input
    if rules.contains(.blockDollar) {
      result.replace(Self.dollarBlockMath, with: { match in
        let indentation = match[Self.latexOpenIndentation]
        let latex = match[Self.latexRef]
        return Self.buildCodeBlock(indentation: indentation, latex: latex)
      })
    }

    if rules.contains(.blockSlashBracket) {
      result.replace(Self.slashBracketMath, with: { match in
        let indentation = match[Self.latexOpenIndentation]
        let latex = match[Self.latexRef]
        return Self.buildCodeBlock(indentation: indentation, latex: latex)
      })
    }
    return result
  }

  /// This wraps inline math as inline code to avoid over-unescaping issue
  func processInlineMath(input: String, rules: Set<MarkdownParseOption.LatexMatching>) -> String {
    var patterns: [String] = []
    if rules.contains(.inlineSlashBracket) { patterns.append(#"\\\((.+?)\\\)"#) }
    if rules.contains(.inlineDollar) {
      patterns.append(#"(?<!\$)\$(?![\s$])((?:\\[^\r\n]|[^\\\r\n$])*?(?:\\[^\s\r\n]|[^\s\\$]))\$(?![\d$])"#)
    }
    guard !patterns.isEmpty, let expression = try? NSRegularExpression(pattern: patterns.joined(separator: "|")) else { return input }
    let inputRange = NSRange(input.startIndex..., in: input)
    var searchRange = inputRange
    var matches: [NSTextCheckingResult] = []
    while searchRange.length > 0,
          let match = expression.firstMatch(in: input, options: [.withTransparentBounds], range: searchRange) {
      guard let range = Range(match.range, in: input) else { break }
      let preceding = input[..<range.lowerBound].reversed().prefix { $0 == "\\" }.count
      // Reject only the escaped opener, not the entire candidate. Its closing
      // delimiter can be the opening delimiter of the next genuine formula.
      let next: Int
      if preceding.isMultiple(of: 2) {
        matches.append(match)
        next = NSMaxRange(match.range)
      } else {
        next = match.range.location + 1
      }
      searchRange = NSRange(location: next, length: NSMaxRange(inputRange) - next)
    }
    var result = input
    for match in matches.reversed() {
      guard let range = Range(match.range, in: result) else { continue }
      guard let capture = (1..<match.numberOfRanges).first(where: { match.range(at: $0).location != NSNotFound }),
            let body = Range(match.range(at: capture), in: result) else { continue }
      let latex = String(result[body]).filteringUnsupportedSyntaxes()
      let longestRun = latex.matches(of: Regex { OneOrMore("`") }).map { $0.output.count }.max() ?? 0
      let fence = String(repeating: "`", count: longestRun + 1)
      result.replaceSubrange(range, with: "\(fence)\(Self.inlineCodePrefix)\(latex)\(Self.inlineCodeSuffix)\(fence)")
    }
    return result
  }

  // MARK: - Convenience overloads (default to every supported rule)

  func processBlockMath(input: String) -> String {
    return processBlockMath(input: input, rules: Set(MarkdownParseOption.LatexMatching.allCases))
  }

  func processInlineMath(input: String) -> String {
    return processInlineMath(input: input, rules: Set(MarkdownParseOption.LatexMatching.allCases))
  }

  private static func buildCodeBlock(indentation: Substring, latex: Substring) -> String {
    let processedLatex = latex.trimmingCharacters(in: .newlines).filteringUnsupportedSyntaxes()
    let nextLineIntendation = latex.hasPrefix(Self.newline) ? "" : indentation
    return "\(indentation)```\(Self.customCodeType)\(Self.newline)\(nextLineIntendation)\(processedLatex)\(Self.newline)\(indentation)```"
  }
}

extension String {

  func filteringUnsupportedSyntaxes() -> String {
    return self
      .strippingBoxedLatex()
      .replacingfrac()
      .replacingPrime()
      .replacingVector()
      .replacingImplies()
      .replacingHarpoons()
      .replacingDots()
      .strippingBracketSizeCommands()
  }

  /// This strips "\boxed" string from a given latex. This is because our rendering engine does not support \boxed{...} yet.
  func strippingBoxedLatex() -> String {
    return self.replacing(LaTexPreProcessorImpl.boxedLatex, with: "")
  }

  /// Replacing `dfrac` and `tfac` which is unsupported into simple `frac`
  func replacingfrac() -> String {
    return self
      .replacing(LaTexPreProcessorImpl.dfracLatex, with: "\\frac")
      .replacing(LaTexPreProcessorImpl.tfracLatex, with: "\\frac")
  }

  /// Replacing `'` which is unsupported into `^prime`
  func replacingPrime() -> String {
    return self.replacing(LaTexPreProcessorImpl.primeLatex, with: "^\\prime")
  }

  /// Replacing `overrightarrow` which is unsupported into `vec`
  func replacingVector() -> String {
    return self.replacing(LaTexPreProcessorImpl.vectorLatex, with: "\\vec")
  }

  /// Replacing `implies` which is unsupported into `Rightarrow`
  func replacingImplies() -> String {
    return self.replacing(LaTexPreProcessorImpl.rightArrowLatex, with: "\\Rightarrow")
  }

  /// Replacing `harpoons` which is unsupported into `Leftrightarrow`
  func replacingHarpoons() -> String {
    return self.replacing(LaTexPreProcessorImpl.harpoonsLatex, with: "\\Leftrightarrow")
  }

  /// Replacing `dots` which is unsupported into `ldots`
  func replacingDots() -> String {
    return self.replacing(LaTexPreProcessorImpl.dotsLatex, with: "\\ldots")
  }

  /// Stripping commands to specify bracket sizes(`\Biggl` etc) which is unsupported
  func strippingBracketSizeCommands() -> String {
    return self.replacing(LaTexPreProcessorImpl.bracketSize, with: "")
  }
}
