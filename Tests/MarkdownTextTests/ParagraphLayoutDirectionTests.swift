// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.

#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
@testable import SwiftStreamingMarkdown

@MainActor
final class ParagraphLayoutDirectionTests: XCTestCase {
  private var config: MarkdownRenderConfig {
    .default.withTextSelectionConfig(value: .init(isEnabled: false, continuousSelection: true))
  }

  func testRTLInterfaceKeepsMixedListTextAndSelectionIdentity() async throws {
    let markdown = "מקורות מאומתים:\n\n1. **YIVO** — “Founded in 1815”\n2. מקור בעברית 😀\n\nסיכום"
    let document = await MarkdownParserImpl().parse(text: markdown, config: config)
    guard case .paragraph(let id, let original)? = document.selectionRenderables?.first else {
      return XCTFail("Expected the existing continuous native paragraph")
    }
    let rtl = MarkdownParagraphLayout.interface.applying(to: original, direction: .rightToLeft)
    let ltr = MarkdownParagraphLayout.interface.applying(to: original, direction: .leftToRight)
    XCTAssertEqual(rtl.string, original.string)
    XCTAssertEqual(ltr.string, original.string)
    for phrase in ["מקורות", "YIVO", "מקור בעברית", "סיכום"] {
      let offset = (original.string as NSString).range(of: phrase).location
      let originalStyle = original.attribute(.paragraphStyle, at: offset, effectiveRange: nil) as? NSParagraphStyle
      let rtlStyle = try XCTUnwrap(rtl.attribute(.paragraphStyle, at: offset, effectiveRange: nil) as? NSParagraphStyle)
      let ltrStyle = try XCTUnwrap(ltr.attribute(.paragraphStyle, at: offset, effectiveRange: nil) as? NSParagraphStyle)
      XCTAssertEqual(rtlStyle.alignment, .right)
      XCTAssertEqual(rtlStyle.baseWritingDirection, .rightToLeft)
      XCTAssertEqual(ltrStyle.alignment, .left)
      XCTAssertEqual(ltrStyle.baseWritingDirection, .leftToRight)
      XCTAssertEqual(rtlStyle.headIndent, originalStyle?.headIndent ?? 0)
      XCTAssertEqual(rtlStyle.firstLineHeadIndent, originalStyle?.firstLineHeadIndent ?? 0)
      XCTAssertEqual(rtlStyle.paragraphSpacing, originalStyle?.paragraphSpacing ?? 0)
    }
    let selectionRange = (original.string as NSString).range(of: "YIVO")
    let before = MarkdownTextSelection(attributedText: original, selectedRange: selectionRange, sourceBlockID: id)
    let after = MarkdownTextSelection(attributedText: rtl, selectedRange: selectionRange, sourceBlockID: id)
    XCTAssertEqual(after.text, before.text)
    XCTAssertEqual(after.range, before.range)
    XCTAssertEqual(after.sourceBlockID, before.sourceBlockID)
    XCTAssertTrue(MarkdownParagraphLayout.natural.applying(to: original, direction: .rightToLeft).isEqual(to: original))
  }

  func testLinksCitationsAndExplicitAlignmentSurviveParagraphLayout() throws {
    let link = try XCTUnwrap(URL(string: "https://example.com/source"))
    let original = NSMutableAttributedString(string: "English quote", attributes: [.link: link])
    let citationURL = "https://example.com?citationMarker=9F742443&citationTitle=Example&citationA11yValue=Example"
    let citation = try XCTUnwrap(CitationCoder.default.decode(linkDestination: citationURL))
    let attachment = try XCTUnwrap(InlineCitationAttachment(citationData: citation, citationConfig: .default))
    original.append(NSMutableAttributedString(attachment: attachment))
    let rtl = MarkdownParagraphLayout.interface.applying(to: original, direction: .rightToLeft)
    XCTAssertEqual(rtl.string, original.string)
    XCTAssertEqual(rtl.attribute(.link, at: 0, effectiveRange: nil) as? URL, link)
    XCTAssertTrue(rtl.attribute(.attachment, at: rtl.length - 1, effectiveRange: nil) as? InlineCitationAttachment === attachment)
    let explicit = NSMutableParagraphStyle()
    explicit.alignment = .center
    original.addAttribute(.paragraphStyle, value: explicit, range: NSRange(location: 0, length: original.length))
    let centered = MarkdownParagraphLayout.interface.applying(to: original, direction: .rightToLeft)
    XCTAssertEqual((centered.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.alignment, .center)
  }

  func testRichBlocksKeepTheirRendererAndSpacingKeepsDirectionAndListIndent() async throws {
    let document = await MarkdownParserImpl().parse(text: "Before\n\n```swift\nlet value = 42\n```\n\nAfter", config: config)
    guard case .paragraph(_, let original)? = document.selectionRenderables?.first else {
      return XCTFail("Expected continuous document")
    }
    let rtl = MarkdownParagraphLayout.interface.applying(to: original, direction: .rightToLeft)
    let offset = (original.string as NSString).range(of: "\u{FFFC}").location
    let originalAttachment = try XCTUnwrap(original.attribute(.attachment, at: offset, effectiveRange: nil) as? MarkdownRichBlockAttachment)
    XCTAssertTrue(rtl.attribute(.attachment, at: offset, effectiveRange: nil) as? MarkdownRichBlockAttachment === originalAttachment)
    XCTAssertEqual(rtl.attribute(.paragraphStyle, at: offset, effectiveRange: nil) as? NSParagraphStyle,
                   original.attribute(.paragraphStyle, at: offset, effectiveRange: nil) as? NSParagraphStyle)
    XCTAssertEqual(MarkdownTextSelection(attributedText: rtl, selectedRange: NSRange(location: 0, length: rtl.length)).text,
                   "Before\nlet value = 42\nAfter")

    let list = NSMutableAttributedString(string: "1.  English quote")
    let style = NSMutableParagraphStyle()
    style.headIndent = 24
    style.firstLineHeadIndent = 8
    list.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: list.length))
    let view = ParagraphUIView()
    view.setParagraphContents(MarkdownParagraphLayout.interface.applying(to: list, direction: .rightToLeft),
                              lineSpacing: 9, animatedByWord: false, usesCustomLayout: true)
    let applied = try XCTUnwrap(view.attributedText.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
    XCTAssertEqual(applied.alignment, .right)
    XCTAssertEqual(applied.baseWritingDirection, .rightToLeft)
    XCTAssertEqual(applied.headIndent, 24)
    XCTAssertEqual(applied.firstLineHeadIndent, 8)
    XCTAssertEqual(applied.lineSpacing, 9)
  }

  func testStandardParagraphRestoresUpstreamLayoutAfterCustomUse() throws {
    let sourceStyle = NSMutableParagraphStyle()
    sourceStyle.alignment = .right
    sourceStyle.headIndent = 24
    let contents = NSMutableAttributedString(string: "A paragraph", attributes: [.paragraphStyle: sourceStyle])
    let view = ParagraphUIView()

    for usesCustomLayout in [false, true, false] {
      view.setParagraphContents(contents, lineSpacing: 9, animatedByWord: false, usesCustomLayout: usesCustomLayout)
      let applied = try XCTUnwrap(view.attributedText.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
      XCTAssertEqual(applied.alignment, usesCustomLayout ? .right : .left)
      XCTAssertEqual(applied.headIndent, usesCustomLayout ? 24 : 0)
      XCTAssertEqual(applied.lineSpacing, 9)
      XCTAssertEqual(view.textContainer.heightTracksTextView, !usesCustomLayout)
      XCTAssertEqual(view.adjustsFontForContentSizeCategory, usesCustomLayout)
    }
  }

  func testMountedParagraphReactsToInterfaceDirectionWithoutReplacingSelectionSurface() async throws {
    let state = ParagraphDirectionState()
    let host = UIHostingController(rootView: ParagraphDirectionHost(state: state))
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
    window.rootViewController = host
    window.makeKeyAndVisible()
    defer { window.isHidden = true; window.rootViewController = nil }
    host.view.layoutIfNeeded()
    for _ in 0..<50 where paragraph(in: host.view) == nil {
      try await Task.sleep(for: .milliseconds(10))
      host.view.layoutIfNeeded()
    }
    let original = try XCTUnwrap(paragraph(in: host.view))
    XCTAssertEqual(alignment(in: original), .right)
    let text = original.attributedText.string
    state.direction = .leftToRight
    for _ in 0..<50 where alignment(in: original) != .left {
      try await Task.sleep(for: .milliseconds(10))
      host.view.layoutIfNeeded()
    }
    XCTAssertTrue(paragraph(in: host.view) === original)
    XCTAssertEqual(alignment(in: original), .left)
    XCTAssertEqual(original.attributedText.string, text)
  }

  private func alignment(in view: ParagraphUIView) -> NSTextAlignment? {
    guard view.attributedText.length > 0 else { return nil }
    return (view.attributedText.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.alignment
  }

  private func paragraph(in view: UIView) -> ParagraphUIView? {
    if let paragraph = view as? ParagraphUIView { return paragraph }
    return view.subviews.lazy.compactMap { self.paragraph(in: $0) }.first
  }
}

@MainActor
private final class ParagraphDirectionState: ObservableObject {
  @Published var direction = LayoutDirection.rightToLeft
}

@MainActor
private struct ParagraphDirectionHost: View {
  @ObservedObject var state: ParagraphDirectionState
  var body: some View {
    ParagraphView(contents: NSMutableAttributedString(string: "1. English quote — שלום"), lineSpacing: 5)
      .markdownParagraphLayout(.interface)
      .environment(\.layoutDirection, state.direction)
  }
}
#endif
