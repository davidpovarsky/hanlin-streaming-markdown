#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
@testable import SwiftStreamingMarkdown

@MainActor
final class MotionLabLiveRevealTests: XCTestCase {
  private func pauseMainThreadForColdFrame() {
    // Intentionally withhold the first display frame for longer than the
    // whole 400ms reveal. The animation must not age before presentation.
    Thread.sleep(forTimeInterval: 0.50)
  }

  private func settleLayout(_ view: ParagraphUIView) {
    view.superview?.layoutIfNeeded()
    if let layout = view.textLayoutManager, let manager = layout.textContentManager {
      layout.ensureLayout(for: manager.documentRange)
    }
    view.layoutIfNeeded()
  }

  private func snapshot(_ view: ParagraphUIView) -> UIImage {
    settleLayout(view)
    return UIGraphicsImageRenderer(bounds: view.bounds).image { view.layer.render(in: $0.cgContext) }
  }

  func testColdFrameAndRealWordRevealInBothDirections() async throws {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 650, height: 700))
    let controller = UIViewController()
    window.rootViewController = controller
    window.overrideUserInterfaceStyle = .light
    window.makeKeyAndVisible()
    defer { window.isHidden = true; window.rootViewController = nil }

    let view = ParagraphUIView(frame: CGRect(x: 10, y: 10, width: 620, height: 100), textContainer: nil)
    view.backgroundColor = .white
    controller.view.addSubview(view)

    let cases: [(String, String, String, LayoutDirection)] = [
      ("Hebrew / RTL", "שלום עולם ", "ברוכים הבאים", .rightToLeft),
      ("English / RTL interface", "Hello world ", "welcome aboard", .rightToLeft),
      ("Mixed / RTL interface", "עברית ", "English words", .rightToLeft),
      ("Hebrew / LTR interface", "היום יום ", "ראשון בבוקר", .leftToRight),
      ("Arabic / LTR interface", "مرحبا ", "بالعالم اليوم", .leftToRight)
    ]
    var frames: [(String, UIImage)] = []
    for (title, prefix, tail, direction) in cases {
      func styled(_ value: String) -> NSMutableAttributedString {
        MarkdownParagraphLayout.contentDirection.applying(to: NSMutableAttributedString(
          string: value, attributes: [.font: UIFont.systemFont(ofSize: 28), .foregroundColor: UIColor.black]), direction: direction)
      }
      view.configureWordAnimation(style: .motionLab, enabled: false)
      view.setParagraphContents(styled(prefix), animatedByWord: false)
      settleLayout(view)
      view.configureWordAnimation(style: .motionLab, enabled: true)
      view.setParagraphContents(styled(prefix + tail), animatedByWord: true)
      XCTAssertEqual(view.motionLabFrameState.count, 2, title)
      XCTAssertTrue(view.motionLabFrameState.allSatisfy { $0.start == nil && !$0.hasOverlay }, title)
      XCTAssertTrue(view.motionLabFrameState.allSatisfy { $0.range.location >= (prefix as NSString).length }, title)

      pauseMainThreadForColdFrame()
      let resumedAt = CACurrentMediaTime()
      XCTAssertTrue(view.motionLabFrameState.allSatisfy { $0.start == nil }, "The blocked display must not consume the reveal")
      let startDeadline = resumedAt + 2
      while view.motionLabFrameState.first?.start == nil && CACurrentMediaTime() < startDeadline {
        try await Task.sleep(for: .milliseconds(8))
      }
      let first = try XCTUnwrap(view.motionLabFrameState.first, title)
      let firstStart = try XCTUnwrap(first.start, title)
      XCTAssertGreaterThanOrEqual(firstStart, resumedAt, title)
      XCTAssertTrue(first.hasOverlay, "Actual raster blur/rise must be used for the first word: " + title)
      XCTAssertEqual((view.textStorage.attribute(.foregroundColor, at: first.range.location, effectiveRange: nil) as? UIColor)?.cgColor.alpha, 0, title)

      try await Task.sleep(for: .milliseconds(140))
      let middle = view.motionLabFrameState
      XCTAssertTrue(middle.contains { $0.hasOverlay && $0.start != nil }, "No instant snap to final text: " + title)
      if middle.count == 2, let secondStart = middle[1].start {
        XCTAssertGreaterThan(secondStart, firstStart, "Logical word order must be preserved")
      }
      frames.append((title + " · mid reveal", snapshot(view)))

      let finishDeadline = CACurrentMediaTime() + 2
      while !view.motionLabFrameState.isEmpty && CACurrentMediaTime() < finishDeadline {
        try await Task.sleep(for: .milliseconds(15))
      }
      XCTAssertTrue(view.motionLabFrameState.isEmpty, title)
      XCTAssertEqual(view.attributedText.string, prefix + tail, title)
      let final = styled(prefix + tail)
      XCTAssertEqual(view.textStorage.attribute(.foregroundColor, at: first.range.location, effectiveRange: nil) as? UIColor,
                     final.attribute(.foregroundColor, at: first.range.location, effectiveRange: nil) as? UIColor, title)
      frames.append((title + " · final", snapshot(view)))
    }
    let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
    let result = UIGraphicsImageRenderer(size: CGSize(width: 650, height: CGFloat(frames.count * 100)), format: f).image { context in
      UIColor.white.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 650, height: CGFloat(frames.count * 100)))
      for (index, entry) in frames.enumerated() {
        let y = CGFloat(index * 100)
        (entry.0 as NSString).draw(at: CGPoint(x: 10, y: y + 1), withAttributes: [.font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.systemBlue])
        entry.1.draw(in: CGRect(x: 10, y: y + 18, width: 620, height: 82))
      }
    }
    let a = XCTAttachment(image: result); a.name = "bidi-live-frame-regression"; a.lifetime = .keepAlways; add(a)
  }

  func testRapidAppendKeepsLogicalOrderAndRestoresEveryGlyph() async throws {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 650, height: 700))
    let controller = UIViewController()
    window.rootViewController = controller
    window.makeKeyAndVisible()
    defer { window.isHidden = true; window.rootViewController = nil }
    let view = ParagraphUIView(frame: CGRect(x: 10, y: 10, width: 620, height: 500), textContainer: nil)
    controller.view.addSubview(view)
    for direction in [LayoutDirection.rightToLeft, .leftToRight] {
      let words = direction == .rightToLeft
        ? ["שלום", "עולם", "ברוכים", "הבאים", "היום", "יום", "ראשון", "בבוקר"]
        : ["Hello", "world", "welcome", "aboard", "today", "is", "Sunday", "morning"]
      func styled(_ source: String) -> NSMutableAttributedString {
        MarkdownParagraphLayout.contentDirection.applying(to: NSMutableAttributedString(string: source,
          attributes: [.font: UIFont.systemFont(ofSize: 20), .foregroundColor: UIColor.label]), direction: direction)
      }
      view.configureWordAnimation(style: .motionLab, enabled: false)
      var source = words[0]
      view.setParagraphContents(styled(source), animatedByWord: false)
      settleLayout(view)
      view.configureWordAnimation(style: .motionLab, enabled: true)
      for word in words.dropFirst() {
        let prior = source
        source += " " + word
        view.setParagraphContents(styled(source), animatedByWord: true)
        let active = view.motionLabFrameState
        XCTAssertTrue(active.contains { $0.range.location >= (prior as NSString).length })
        XCTAssertEqual(active.map { $0.range.location }, active.map { $0.range.location }.sorted())
        let started = active.compactMap { $0.start }
        XCTAssertEqual(started, started.sorted())
        try await Task.sleep(for: .milliseconds(30))
      }
      let deadline = CACurrentMediaTime() + 2
      while !view.motionLabFrameState.isEmpty && CACurrentMediaTime() < deadline {
        try await Task.sleep(for: .milliseconds(20))
      }
      XCTAssertTrue(view.motionLabFrameState.isEmpty)
      XCTAssertEqual(view.attributedText.string, source)
      XCTAssertEqual(view.textStorage.attribute(.foregroundColor, at: view.textStorage.length - 1, effectiveRange: nil) as? UIColor, UIColor.label)
    }
  }
}
#endif
