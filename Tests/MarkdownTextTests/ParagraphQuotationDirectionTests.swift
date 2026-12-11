// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.

#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
@testable import SwiftStreamingMarkdown

@MainActor
final class ParagraphQuotationDirectionTests: XCTestCase {
  private var config: MarkdownRenderConfig {
    .default.withTextSelectionConfig(value: .init(isEnabled: false, continuousSelection: true))
  }

  func testNativeQuotedRunKeepsClosingPunctuationAfterEnglishAcrossWidths() async throws {
    let sentence = "The Mir yeshiva was founded in 1815 by a wealthy householder, Shemu’el Tiktinski"
    let citationURL = "https://example.com/reference?citationMarker=9F742443&citationTitle=Reference&citationA11yValue=Reference"
    for (name, opening, closing) in [("curly", "“", "”"), ("straight", "\"", "\"")] {
      let quotation = opening + sentence + closing
      // Escape literal ASCII delimiters through the parser's default smart quotes.
      // The rendered range below still requires the actual expected quotation.
      let markdownOpening = name == "straight" ? "\\" + opening : opening
      let markdownClosing = name == "straight" ? "\\" + closing : closing
      let source = """
      מקורות מאומתים 👋🏽:

      1. **YIVO Encyclopedia** — \(markdownOpening)The Mir yeshiva was founded in 1815 by a wealthy householder, [Shemu’el Tiktinski](https://example.com/person)\(markdownClosing) [9F742443](\(citationURL))

      סיכום מאומת בעברית.
      """
      let document = await MarkdownParserImpl().parse(text: source, config: config)
      guard case .paragraph(let sourceID, let original)? = document.selectionRenderables?.first else {
        return XCTFail("The actual parser must produce the continuous native document")
      }
      let originalText = original.string as NSString
      let quotationRange = originalText.range(of: quotation)
      let nameRange = originalText.range(of: "Shemu’el Tiktinski")
      let citationRange = originalText.range(of: "\u{FFFC}")
      let parsedFixture = XCTAttachment(string: "kind=\(name)\nexpectedQuote=\(quotation)\nrendered=\(original.string)\nrenderedUTF16=\(Array(original.string.utf16))\nquotationRange=\(quotationRange)\nnameRange=\(nameRange)\ncitationRange=\(citationRange)")
      parsedFixture.name = "quoted-native-\(name)-parsed-fixture"
      parsedFixture.lifetime = .keepAlways
      add(parsedFixture)
      guard quotationRange.location != NSNotFound, nameRange.location != NSNotFound,
            citationRange.location != NSNotFound else {
        return XCTFail("The original quoted text, linked name and inline citation must exist")
      }
      let citation = try XCTUnwrap(original.attribute(.attachment, at: citationRange.location,
        effectiveRange: nil) as? InlineCitationAttachment)
      let originalLink = try XCTUnwrap(original.attribute(.link, at: nameRange.location, effectiveRange: nil) as? URL)
      let before = MarkdownTextSelection(attributedText: original, selectedRange: quotationRange, sourceBlockID: sourceID)
      let styled = MarkdownParagraphLayout.interface.applying(to: original, direction: .rightToLeft)
      let after = MarkdownTextSelection(attributedText: styled, selectedRange: quotationRange, sourceBlockID: sourceID)
      XCTAssertEqual(Array(styled.string.utf16), Array(original.string.utf16))
      XCTAssertEqual(styled.length, original.length)
      XCTAssertEqual(after.text, before.text)
      XCTAssertEqual(after.range, before.range)
      XCTAssertEqual(after.sourceBlockID, before.sourceBlockID)
      XCTAssertEqual(after.renderedText, before.renderedText)
      XCTAssertEqual(styled.attribute(.link, at: nameRange.location, effectiveRange: nil) as? URL,
                     originalLink)
      XCTAssertEqual((styled.string as NSString).range(of: "\u{FFFC}"), citationRange)
      XCTAssertTrue(styled.attribute(.attachment, at: citationRange.location,
        effectiveRange: nil) as? InlineCitationAttachment === citation)
      let style = try XCTUnwrap(styled.attribute(.paragraphStyle, at: quotationRange.location,
        effectiveRange: nil) as? NSParagraphStyle)
      XCTAssertEqual(style.baseWritingDirection, .rightToLeft)
      XCTAssertEqual(style.alignment, .right)

      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 740, height: 640))
      window.overrideUserInterfaceStyle = .light
      let controller = UIViewController()
      window.rootViewController = controller
      let view = ParagraphUIView(frame: CGRect(x: 20, y: 20, width: 360, height: 560), textContainer: nil)
      view.backgroundColor = .systemBackground
      var environment = EnvironmentValues()
      environment.markdownConfig = config
      environment.layoutDirection = .rightToLeft
      view.setAttachmentEnvironment(environment)
      view.sourceBlockID = sourceID
      controller.view.addSubview(view)
      window.makeKeyAndVisible()
      defer {
        view.setAttachmentEnvironment(nil)
        window.isHidden = true
        window.rootViewController = nil
      }
      for width: CGFloat in [360, 700] {
        view.frame.size.width = width
        view.setParagraphContents(styled, animatedByWord: false)
        let layout = try XCTUnwrap(view.textLayoutManager, "Use the production TextKit 2 configuration")
        let content = try XCTUnwrap(layout.textContentManager)
        controller.view.layoutIfNeeded()
        layout.ensureLayout(for: content.documentRange)
        view.layoutIfNeeded()
        await Task.yield()
        let openingRect = try characterRect(at: quotationRange.location, in: view)
        let firstLetterRect = try characterRect(at: quotationRange.location + 1, in: view)
        let lastLetterRect = try characterRect(at: NSMaxRange(nameRange) - 1, in: view)
        let closingRect = try characterRect(at: NSMaxRange(quotationRange) - 1, in: view)
        let geometry = XCTAttachment(string: "kind=\(name)\nwidth=\(width)\nquotationRange=\(quotationRange)\nopening=\(openingRect)\nfirstLetter=\(firstLetterRect)\nlastLetter=\(lastLetterRect)\nclosing=\(closingRect)\ncitationRange=\(citationRange)\ntextKit2=\(view.textLayoutManager != nil)")
        geometry.name = "quoted-native-\(name)-\(Int(width))-geometry"
        geometry.lifetime = .keepAlways
        add(geometry)
        let image = UIGraphicsImageRenderer(bounds: view.bounds).image { context in
          view.layer.render(in: context.cgContext)
        }
        let screenshot = XCTAttachment(image: image)
        screenshot.name = "quoted-native-\(name)-\(Int(width))"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        XCTAssertEqual(closingRect.midY, lastLetterRect.midY, accuracy: 1,
                       "Closing quotation mark must remain on the final English line")
        XCTAssertGreaterThanOrEqual(closingRect.minX, lastLetterRect.maxX - 1,
          "Closing quote glyph must follow the final English letter in native TextKit 2 layout")
        XCTAssertLessThanOrEqual(openingRect.maxX, firstLetterRect.minX + 1,
                                 "Opening quote glyph must precede the first English letter")
        XCTAssertGreaterThan(closingRect.midY, openingRect.midY, "Exercise an actual wrapped quotation")
        XCTAssertNotNil(view.textLayoutManager, "UITextInput geometry must not switch to legacy TextKit")
        XCTAssertEqual(Array(view.textStorage.string.utf16), Array(original.string.utf16))

        XCTAssertTrue(view.becomeFirstResponder())
        view.selectedRange = quotationRange
        let streamed = NSMutableAttributedString(attributedString: original)
        streamed.append(NSAttributedString(string: "\n\nעוד טקסט מאוחר."))
        view.setParagraphContents(MarkdownParagraphLayout.interface.applying(to: streamed, direction: .rightToLeft),
                                  animatedByWord: false)
        XCTAssertEqual(view.selectedRange, quotationRange, "A completed quoted prefix keeps its native selection as the tail streams")
        let selected = MarkdownTextSelection(attributedText: view.textStorage,
          selectedRange: view.selectedRange, sourceBlockID: sourceID)
        XCTAssertEqual(selected.text, before.text)
        XCTAssertEqual(selected.range, before.range)
        XCTAssertEqual(selected.sourceBlockID, before.sourceBlockID)
        view.resignFirstResponder()
      }
    }
  }

  func testQuotationEmbeddingRespectsOriginalDirectionAndBoundaries() throws {
    let prefix = "עברית 👋🏽 "
    let location = (prefix as NSString).length
    let cases = [
      ("“English text”", true), ("\"English text\"", true), ("“😀 1815 — English text”", true),
      ("“עברית English”", false), ("“English עברית”", false), ("“12345”", false),
      ("“English text", false), ("“English\ntext”", false), ("“\u{2066}English\u{2069}”", false)
    ]
    for (text, shouldEmbed) in cases {
      let original = NSMutableAttributedString(string: prefix + text)
      let styled = MarkdownParagraphLayout.interface.applying(to: original, direction: .rightToLeft)
      XCTAssertEqual(Array(styled.string.utf16), Array(original.string.utf16))
      let direction = (styled.attribute(.writingDirection, at: location, effectiveRange: nil) as? [NSNumber])?.map(\.intValue)
      if shouldEmbed {
        XCTAssertEqual(direction, [NSWritingDirection.leftToRight.rawValue | NSWritingDirectionFormatType.embedding.rawValue])
      } else {
        XCTAssertNil(direction, "Preserve incomplete, bilingual and explicitly directed quotations")
      }
      XCTAssertTrue(MarkdownParagraphLayout.natural.applying(to: original, direction: .rightToLeft).isEqual(to: original))
      XCTAssertNil(MarkdownParagraphLayout.interface.applying(to: original, direction: .leftToRight)
        .attribute(.writingDirection, at: location, effectiveRange: nil))
    }

    let explicit = NSMutableAttributedString(string: prefix + "“English text”")
    let authored = [NSNumber(value: NSWritingDirection.rightToLeft.rawValue | NSWritingDirectionFormatType.embedding.rawValue)]
    explicit.addAttribute(.writingDirection, value: authored, range: NSRange(location: location + 1, length: 1))
    let respected = MarkdownParagraphLayout.interface.applying(to: explicit, direction: .rightToLeft)
    XCTAssertNil(respected.attribute(.writingDirection, at: location, effectiveRange: nil))
    XCTAssertEqual(respected.attribute(.writingDirection, at: location + 1, effectiveRange: nil) as? [NSNumber], authored)

    let embedded = NSMutableAttributedString(string: prefix + "“English \u{FFFC} text”")
    let attachmentRange = (embedded.string as NSString).range(of: "\u{FFFC}")
    let attachment = NSTextAttachment()
    embedded.addAttribute(.attachment, value: attachment, range: attachmentRange)
    let preserved = MarkdownParagraphLayout.interface.applying(to: embedded, direction: .rightToLeft)
    XCTAssertNil(preserved.attribute(.writingDirection, at: location, effectiveRange: nil))
    XCTAssertTrue(preserved.attribute(.attachment, at: attachmentRange.location, effectiveRange: nil) as? NSTextAttachment === attachment)
    XCTAssertEqual(Array(preserved.string.utf16), Array(embedded.string.utf16))

    for (alignment, direction) in [(NSTextAlignment.center, NSWritingDirection.natural),
                                   (.right, .natural), (.right, .rightToLeft)] {
      let explicitParagraph = NSMutableAttributedString(string: prefix + "“English text”")
      let paragraph = NSMutableParagraphStyle()
      paragraph.alignment = alignment
      paragraph.baseWritingDirection = direction
      explicitParagraph.addAttribute(.paragraphStyle, value: paragraph,
        range: NSRange(location: 0, length: explicitParagraph.length))
      XCTAssertTrue(MarkdownParagraphLayout.interface.applying(to: explicitParagraph,
        direction: .rightToLeft).isEqual(to: explicitParagraph))
    }
  }

  private func characterRect(at offset: Int, in view: ParagraphUIView) throws -> CGRect {
    let start = try XCTUnwrap(view.position(from: view.beginningOfDocument, offset: offset))
    let end = try XCTUnwrap(view.position(from: start, offset: 1))
    let range = try XCTUnwrap(view.textRange(from: start, to: end))
    let rect = view.firstRect(for: range)
    XCTAssertFalse(rect.isEmpty || rect.isNull || rect.isInfinite)
    XCTAssertTrue([rect.minX, rect.minY, rect.width, rect.height].allSatisfy(\.isFinite))
    return rect
  }
}
#endif
