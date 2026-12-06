#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
@testable import SwiftStreamingMarkdown

@MainActor
final class MotionLabBidiTests: XCTestCase {
  func testContentDirectionIndependentlyOfInterface() throws {
    let source = " 123 ✨ English first.\n42 שלום עולם!\nمرحبا بالعالم\n123 ✨\nEnglish שלום\nעברית English"
    let original = NSMutableAttributedString(string: source, attributes: [.font: UIFont.systemFont(ofSize: 20)])
    let expected: [(String, NSWritingDirection)] = [
      ("English first", .leftToRight), ("שלום עולם", .rightToLeft),
      ("مرحبا بالعالم", .rightToLeft), ("English שלום", .leftToRight),
      ("עברית English", .rightToLeft)
    ]
    for interface in [LayoutDirection.leftToRight, .rightToLeft] {
      let result = MarkdownParagraphLayout.contentDirection.applying(to: original, direction: interface)
      XCTAssertEqual(result.string, source)
      for (phrase, direction) in expected {
        let r = (source as NSString).range(of: phrase)
        let style = try XCTUnwrap(result.attribute(.paragraphStyle, at: r.location, effectiveRange: nil) as? NSParagraphStyle)
        XCTAssertEqual(style.baseWritingDirection, direction, phrase)
        XCTAssertEqual(style.alignment, direction == .rightToLeft ? .right : .left)
      }
      let neutral = (source as NSString).range(of: "123 ✨\n")
      let style = try XCTUnwrap(result.attribute(.paragraphStyle, at: neutral.location, effectiveRange: nil) as? NSParagraphStyle)
      XCTAssertEqual(style.baseWritingDirection, interface == .rightToLeft ? .rightToLeft : .leftToRight)
    }
  }

  func testOriginalModeAndExplicitStyleArePreserved() throws {
    let text = NSMutableAttributedString(string: "English")
    let rtl = MarkdownParagraphLayout.interface.applying(to: text, direction: .rightToLeft)
    XCTAssertEqual((rtl.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.baseWritingDirection, .rightToLeft)
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    style.baseWritingDirection = .rightToLeft
    style.headIndent = 24
    text.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: text.length))
    let result = MarkdownParagraphLayout.contentDirection.applying(to: text, direction: .leftToRight)
    XCTAssertEqual(result, text)
  }

  func testIsolatedWordUsesRunDirectionNotParentAlignment() throws {
    let style = NSMutableParagraphStyle()
    style.alignment = .right
    style.baseWritingDirection = .rightToLeft
    style.headIndent = 30
    style.firstLineHeadIndent = 22
    style.lineSpacing = 15
    let font = UIFont.systemFont(ofSize: 20, weight: .semibold)
    let word = NSAttributedString(string: "English", attributes: [.font: font, .foregroundColor: UIColor.label, .paragraphStyle: style])
    let isolated = MotionLabWordLayer.isolatedWord(word, direction: .leftToRight)
    let p = try XCTUnwrap(isolated.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
    XCTAssertEqual(p.baseWritingDirection, .leftToRight)
    XCTAssertEqual(p.alignment, .left)
    XCTAssertEqual(p.headIndent, 0)
    XCTAssertEqual(p.firstLineHeadIndent, 0)
    XCTAssertEqual(p.lineSpacing, 0)
    XCTAssertEqual(isolated.attribute(.font, at: 0, effectiveRange: nil) as? UIFont, font)
    XCTAssertEqual(isolated.string, word.string)
  }

  func testActualTextKitGeometryAndOverlayInBothDirections() throws {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 650, height: 500))
    let controller = UIViewController()
    window.rootViewController = controller
    let view = ParagraphUIView(frame: CGRect(x: 20, y: 20, width: 600, height: 420), textContainer: nil)
    controller.view.addSubview(view)
    window.makeKeyAndVisible()
    defer { window.isHidden = true; window.rootViewController = nil }

    let cases: [(String, String, String, NSWritingDirection)] = [
      ("English words next", "English", "words", .leftToRight),
      ("שלום עולם היום", "שלום", "עולם", .rightToLeft),
      ("مرحبا بالعالم اليوم", "مرحبا", "بالعالم", .rightToLeft),
      ("עברית English words סוף", "English", "words", .leftToRight),
      ("English שלום עולם end", "שלום", "עולם", .rightToLeft)
    ]
    for interface in [LayoutDirection.leftToRight, .rightToLeft] {
      for (source, first, second, direction) in cases {
        let original = NSMutableAttributedString(string: source, attributes: [.font: UIFont.systemFont(ofSize: 22), .foregroundColor: UIColor.label])
        let styled = MarkdownParagraphLayout.contentDirection.applying(to: original, direction: interface)
        view.setParagraphContents(styled, animatedByWord: false)
        controller.view.layoutIfNeeded()
        if let layout = view.textLayoutManager, let manager = layout.textContentManager {
          layout.ensureLayout(for: manager.documentRange)
        }
        view.layoutIfNeeded()
        let aRange = (source as NSString).range(of: first)
        let bRange = (source as NSString).range(of: second)
        let a = try XCTUnwrap(view.motionLabGeometry(for: aRange), source)
        let b = try XCTUnwrap(view.motionLabGeometry(for: bRange), source)
        XCTAssertEqual(a.direction, direction)
        XCTAssertEqual(b.direction, direction)
        if direction == .leftToRight {
          XCTAssertLessThan(a.rect.midX, b.rect.midX, source)
        } else {
          XCTAssertGreaterThan(a.rect.midX, b.rect.midX, source)
        }
        let host = CALayer()
        let layer = try XCTUnwrap(MotionLabWordLayer(text: styled.attributedSubstring(from: aRange), rect: a.rect,
          direction: a.direction, scale: 2, host: host), source)
        layer.update(rect: a.rect, progress: 0.5)
        let root = try XCTUnwrap(host.sublayers?.first)
        XCTAssertEqual(root.frame.minX + 6, a.rect.minX, accuracy: 0.1)
        XCTAssertEqual(root.frame.minY + 6, a.rect.minY + 4.5, accuracy: 0.1)
        XCTAssertEqual(root.opacity, 0.5, accuracy: 0.001)
        layer.remove()
        XCTAssertTrue(host.sublayers?.isEmpty ?? true)
      }
    }
  }
}
#endif
