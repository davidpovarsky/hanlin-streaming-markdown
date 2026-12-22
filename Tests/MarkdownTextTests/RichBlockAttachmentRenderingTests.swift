#if canImport(UIKit)
import XCTest
import SwiftUI
import UIKit
@testable import SwiftStreamingMarkdown

/// Exercises TextKit's real provider lookup and viewport insertion, not just the
/// attributed-string selection map. A document icon is not a successful render.
@MainActor
final class RichBlockAttachmentRenderingTests: XCTestCase {
  private let source = """
  Before the rich blocks.

  ---

  | Place | Travel |
  | --- | --- |
  | Acre | Train |

  After the rich blocks.
  """

  private var config: MarkdownRenderConfig {
    .default.withTextSelectionConfig(value: .init(isEnabled: false, continuousSelection: true))
  }

  func testProviderLookupUsesRichRenderer() throws {
    let view = ParagraphUIView(frame: CGRect(x: 0, y: 0, width: 360, height: 600), textContainer: nil)
    view.setAttachmentEnvironment(EnvironmentValues())
    let layout = try XCTUnwrap(view.textLayoutManager, "The native selection document requires TextKit 2")
    let content = try XCTUnwrap(layout.textContentManager)
    let canonical = MarkdownRichBlockAttachment(block: .thematicBreak(id: "divider"), selectionText: "")
    let attachment = canonical.owned(by: view)
    let provider = try XCTUnwrap(attachment.viewProvider(for: view, location: content.documentRange.location,
                                                       textContainer: view.textContainer))
    XCTAssertTrue(provider is MarkdownRichBlockViewProvider,
                  "UIKit must resolve the rich-block provider, not its generic file-icon fallback; got \(type(of: provider))")
    // File metadata is not the contract of this in-memory provider. Its
    // attachment and layout manager must belong to this exact native document.
    XCTAssertTrue(provider.textAttachment === attachment,
                  "The rich provider must reference the exact owned attachment")
    XCTAssertTrue(provider.textLayoutManager === layout,
                  "The rich provider must reference the native document's layout manager")
    XCTAssertTrue(attachment.allowsTextAttachmentView)
    XCTAssertNotNil(view.textLayoutManager, "Provider lookup must not fall back to TextKit 1")

    // Exercise Foundation's attribute replacement/uniquing with the same
    // canonical document mounted independently in two native text views.
    let contents = NSMutableAttributedString(attachment: canonical)
    view.setParagraphContents(contents, animatedByWord: false)
    let sibling = ParagraphUIView(frame: view.frame, textContainer: nil)
    sibling.setAttachmentEnvironment(EnvironmentValues())
    sibling.setParagraphContents(contents, animatedByWord: false)
    let first = try XCTUnwrap(view.textStorage.attribute(.attachment, at: 0,
      effectiveRange: nil) as? MarkdownRichBlockAttachment)
    let second = try XCTUnwrap(sibling.textStorage.attribute(.attachment, at: 0,
      effectiveRange: nil) as? MarkdownRichBlockAttachment)
    XCTAssertTrue(first.owner === view, "Stored attachment must retain its own text view's environment")
    XCTAssertTrue(second.owner === sibling, "Equal document content must not reuse another text view's owner")
    XCTAssertFalse(first === second, "Independent native documents need independent attachment ownership")
    XCTAssertTrue(view.paragraphContents.attribute(.attachment, at: 0, effectiveRange: nil) as? MarkdownRichBlockAttachment === canonical,
                  "Streaming tail planning must retain canonical attributes, not mounted copies")
    XCTAssertNil(canonical.owner, "Mounting must not mutate the parser's canonical attachment")
  }

  func testNativeDocumentDisplaysDividerAndTableAcrossWidths() async throws {
    let document = await MarkdownParserImpl().parse(text: source, config: config)
    guard case .paragraph(_, let contents)? = document.selectionRenderables?.first else {
      return XCTFail("The real parser must produce a continuous native document")
    }
    let window = try makeWindow(size: CGSize(width: 700, height: 900))
    let controller = UIViewController()
    controller.view.backgroundColor = .systemBackground
    window.rootViewController = controller
    let view = ParagraphUIView(frame: CGRect(x: 20, y: 20, width: 640, height: 800), textContainer: nil)
    var environment = EnvironmentValues()
    environment.markdownConfig = config
    view.setAttachmentEnvironment(environment)
    // The first measurement occurs before a native view is inserted in a window.
    view.setParagraphContents(NSMutableAttributedString(attributedString: contents), animatedByWord: false)
    _ = view.sizeThatFits(CGSize(width: 640, height: CGFloat.greatestFiniteMagnitude))
    controller.view.addSubview(view)
    window.makeKeyAndVisible()
    defer {
      view.setAttachmentEnvironment(nil)
      window.isHidden = true
    }

    for width in [CGFloat(640), 320] {
      view.frame.size.width = width
      await settleLayout(view)
      let hosts = richHosts(in: view)
      XCTAssertEqual(hosts.count, 2, "Both divider and table must mount their original rich renderer")
      XCTAssertNotNil(view.textLayoutManager)
      let geometry = hosts.map { "bounds=\($0.bounds), children=\($0.subviews.count)" }.joined(separator: "; ")
      XCTAssertTrue(hosts.allSatisfy { !$0.subviews.isEmpty && $0.bounds.width > width * 0.8 },
                    "Rich attachments must have their hosted content and fill the native line; \(geometry)")
      XCTAssertTrue(hosts.contains { $0.bounds.height > 30 }, "The table must occupy its real content height; \(geometry)")
      XCTAssertTrue(view.text.contains("Before the rich blocks.") && view.text.contains("After the rich blocks."))
      let image = UIGraphicsImageRenderer(bounds: controller.view.bounds).image { _ in
        controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
      }
      let evidence = XCTAttachment(image: image)
      evidence.name = "rich-blocks-width-\(Int(width))"
      evidence.lifetime = .keepAlways
      add(evidence)
    }
  }

  func testAppendingTextPreservesSelectionAcrossRichBlocks() async throws {
    let parser = MarkdownParserImpl()
    let document = await parser.parse(text: source, config: config)
    let appended = await parser.parse(text: source + " More streamed content.", config: config)
    guard case .paragraph(_, let contents)? = document.selectionRenderables?.first,
          case .paragraph(_, let updated)? = appended.selectionRenderables?.first else {
      return XCTFail("Expected actual continuous selection documents")
    }
    let window = try makeWindow(size: CGSize(width: 500, height: 900))
    let controller = UIViewController()
    window.rootViewController = controller
    let view = ParagraphUIView(frame: CGRect(x: 20, y: 20, width: 460, height: 800), textContainer: nil)
    var environment = EnvironmentValues()
    environment.markdownConfig = config
    view.setAttachmentEnvironment(environment)
    view.setParagraphContents(NSMutableAttributedString(attributedString: contents), animatedByWord: false)
    controller.view.addSubview(view)
    window.makeKeyAndVisible()
    defer {
      view.setAttachmentEnvironment(nil)
      window.isHidden = true
    }
    await settleLayout(view)
    XCTAssertTrue(view.becomeFirstResponder())
    let selection = NSRange(location: 0, length: contents.length)
    view.selectedRange = selection
    let quote = MarkdownTextSelection(attributedText: view.textStorage, selectedRange: selection)
    XCTAssertTrue(quote.text.contains("Acre"))
    XCTAssertTrue(quote.text.contains("After the rich blocks."))
    view.setParagraphContents(NSMutableAttributedString(attributedString: updated), animatedByWord: false)
    await settleLayout(view)
    XCTAssertEqual(view.selectedRange, selection)
    XCTAssertEqual(richHosts(in: view).count, 2)
    XCTAssertNotNil(view.textLayoutManager)
  }


  func testAsyncEmbeddedStateSurvivesProviderReplacementAndDocumentRelayout() async throws {
    continueAfterFailure = false
    let parser = MarkdownDocumentParser()
    let parts: [MarkdownDocumentPart] = [
      .init(id: "stateful"),
      .init(id: "tail", sourcePrefix: "tail:", markdown: "After the embedded field.")
    ]
    let document = await parser.parse(parts: parts, config: config)
    guard case .paragraph(_, let contents)? = document.selectionRenderables?.first else {
      return XCTFail("Expected the original continuous native document")
    }
    let window = try makeWindow(size: CGSize(width: 700, height: 900))
    let controller = UIViewController()
    window.rootViewController = controller
    let view = ParagraphUIView(frame: CGRect(x: 20, y: 20, width: 640, height: 420), textContainer: nil)
    let sibling = ParagraphUIView(frame: CGRect(x: 20, y: 480, width: 640, height: 360), textContainer: nil)
    let probe = AttachmentStateProbe()
    var environment = EnvironmentValues()
    environment.markdownConfig = config
    environment.markdownEmbeddedBlockRenderer = { _ in AnyView(StatefulAttachmentField(probe: probe)) }
    view.setAttachmentEnvironment(environment)
    view.setParagraphContents(NSMutableAttributedString(attributedString: contents), animatedByWord: false)
    controller.view.addSubview(view)
    window.makeKeyAndVisible()
    defer {
      view.setAttachmentEnvironment(nil)
      sibling.setAttachmentEnvironment(nil)
      window.isHidden = true
    }
    await settleLayout(view)

    let field = try XCTUnwrap(probe.field)
    let draft = "Unsubmitted native draft — טיוטה"
    // Keep this value in the real control only. An external model restoring it
    // after remount would hide the lifetime regression being exercised here.
    field.text = draft
    let host = try XCTUnwrap(richHosts(in: view).first)
    XCTAssertEqual(probe.mountCount, 1)
    XCTAssertEqual(richHosts(in: view).count, 1)
    let layout = try XCTUnwrap(view.textLayoutManager)
    let content = try XCTUnwrap(layout.textContentManager)
    let attachment = try XCTUnwrap(view.textStorage.attribute(.attachment, at: 0,
      effectiveRange: nil) as? MarkdownRichBlockAttachment)
    XCTAssertTrue(attachment.owner === view)

    // Ask the same public TextKit attachment for another provider, as viewport
    // layout may do. Reading its view lets the framework call loadView; the test
    // never invokes that framework entry point directly.
    let replacement = try XCTUnwrap(attachment.viewProvider(for: view,
      location: content.documentRange.location, textContainer: view.textContainer))
    let replacementHost = try XCTUnwrap(replacement.view as? MarkdownRichBlockHostView)
    XCTAssertTrue(replacementHost === host,
                  "Replacing TextKit's provider must retain the original stateful hosted view")
    XCTAssertTrue(probe.field === field)
    XCTAssertEqual(field.text, draft)
    XCTAssertEqual(probe.mountCount, 1)

    for (width, height) in [(CGFloat(320), CGFloat(148)), (640, 92)] {
      await Task.yield()
      probe.height = height
      view.frame.size.width = width
      layout.invalidateLayout(for: content.documentRange)
      await settleLayout(view)
      XCTAssertTrue(probe.field === field, "Geometry changes must not replace an edited native control")
      XCTAssertEqual(field.text, draft)
      XCTAssertEqual(probe.mountCount, 1)
      XCTAssertEqual(richHosts(in: view).count, 1)
      XCTAssertGreaterThanOrEqual(host.bounds.height, height,
                                  "Asynchronous content must receive its measured height")
      XCTAssertGreaterThan(host.bounds.width, width * 0.8)
    }

    XCTAssertTrue(view.becomeFirstResponder())
    let selection = (view.text as NSString).range(of: "After")
    XCTAssertNotEqual(selection.location, NSNotFound)
    view.selectedRange = selection
    let appended = await parser.parse(parts: [
      parts[0], .init(id: "tail", sourcePrefix: "tail:", markdown: "After the embedded field. More streamed text.")
    ], config: config)
    guard case .paragraph(_, let updated)? = appended.selectionRenderables?.first else {
      return XCTFail("Expected the original appended continuous document")
    }
    view.setParagraphContents(NSMutableAttributedString(attributedString: updated), animatedByWord: false)
    await settleLayout(view)
    XCTAssertEqual(view.selectedRange, selection)
    XCTAssertTrue(probe.field === field)
    XCTAssertEqual(field.text, draft)
    XCTAssertEqual(probe.mountCount, 1)

    let siblingProbe = AttachmentStateProbe()
    var siblingEnvironment = environment
    siblingEnvironment.markdownEmbeddedBlockRenderer = { _ in
      AnyView(StatefulAttachmentField(probe: siblingProbe))
    }
    sibling.setAttachmentEnvironment(siblingEnvironment)
    sibling.setParagraphContents(NSMutableAttributedString(attributedString: contents), animatedByWord: false)
    controller.view.addSubview(sibling)
    await settleLayout(sibling)
    let siblingField = try XCTUnwrap(siblingProbe.field)
    XCTAssertFalse(siblingField === field, "Independent documents must never share a mounted control")
    XCTAssertEqual(siblingField.text, "Initial value")
    XCTAssertEqual(siblingProbe.mountCount, 1)
    XCTAssertEqual(field.text, draft)
    XCTAssertTrue(richHosts(in: view).first === host)
    XCTAssertFalse(richHosts(in: sibling).first === host)
  }

  /// Measuring a growing answer must not take its finished blocks off the screen:
  /// that restarts their tasks and draws all text again. The mounted measurement
  /// must also give the height that a new text view gives.
  func testStreamedTextKeepsFinishedBlocksInTheWindow() async throws {
    let parts = [MarkdownDocumentPart(id: "finished")]
    func contents(_ text: String) async throws -> NSMutableAttributedString {
      let document = await MarkdownDocumentParser().parse(
        parts: parts + [.init(id: "tail", sourcePrefix: "tail:", markdown: text)], config: config)
      guard case .paragraph(_, let value)? = document.selectionRenderables?.first else {
        XCTFail("Expected a continuous native document")
        throw CancellationError()
      }
      return NSMutableAttributedString(attributedString: value)
    }
    let window = try makeWindow(size: CGSize(width: 700, height: 1200))
    let controller = UIViewController()
    window.rootViewController = controller
    let probe = WindowProbe()
    var environment = EnvironmentValues()
    environment.markdownConfig = config
    environment.markdownEmbeddedBlockRenderer = { _ in AnyView(WindowProbeField(probe: probe).frame(height: 60)) }
    let view = ParagraphUIView(frame: CGRect(x: 20, y: 20, width: 640, height: 100), textContainer: nil)
    view.setAttachmentEnvironment(environment)
    var text = "The answer"
    view.setParagraphContents(try await contents(text), animatedByWord: false)
    controller.view.addSubview(view)
    window.makeKeyAndVisible()
    defer {
      view.setAttachmentEnvironment(nil)
      window.isHidden = true
    }
    let unlimited = CGSize(width: 640, height: CGFloat.greatestFiniteMagnitude)
    view.frame.size.height = view.sizeThatFits(unlimited).height.rounded(.up)
    await settleLayout(view)
    let host = try XCTUnwrap(richHosts(in: view).first)
    let moves = probe.windowChanges
    XCTAssertGreaterThan(moves, 0)

    for _ in 0..<8 {
      text += " continues with enough words to wrap over the width of this view.\n\nAnother paragraph"
      let next = try await contents(text)
      view.setParagraphContents(next, animatedByWord: false)
      let height = view.sizeThatFits(unlimited).height.rounded(.up)
      let fresh = ParagraphUIView(frame: CGRect(x: 0, y: 0, width: 640, height: 100), textContainer: nil)
      var freshEnvironment = environment
      freshEnvironment.markdownEmbeddedBlockRenderer = { _ in AnyView(Color.clear.frame(height: 60)) }
      fresh.setAttachmentEnvironment(freshEnvironment)
      fresh.setParagraphContents(next, animatedByWord: false)
      // A smaller width than the mounted one always takes UITextView's own measurement.
      fresh.frame.size.width = 100
      XCTAssertEqual(height, fresh.sizeThatFits(unlimited).height.rounded(.up), accuracy: 1)
      fresh.setAttachmentEnvironment(nil)
      view.frame.size.height = height
      await settleLayout(view)
    }
    XCTAssertTrue(richHosts(in: view).first === host)
    XCTAssertEqual(probe.windowChanges, moves, "Finished blocks must stay in the window while text is added")
  }

  /// A growing block, and a block that text now follows, keep the view and its state.
  func testGrowingAndFollowedBlocksKeepTheirView() async throws {
    let steps = [
      "```swift\nlet a = 1\n```",
      "```swift\nlet a = 1\nlet b = 2\n```",
      "```swift\nlet a = 1\nlet b = 2\n```\n\nText after the code."
    ]
    let view = ParagraphUIView(frame: CGRect(x: 0, y: 0, width: 640, height: 400), textContainer: nil)
    var environment = EnvironmentValues()
    environment.markdownConfig = config
    view.setAttachmentEnvironment(environment)
    defer { view.setAttachmentEnvironment(nil) }
    let layout = try XCTUnwrap(view.textLayoutManager)
    let location = try XCTUnwrap(layout.textContentManager).documentRange.location
    var hosts: [UIView] = []
    for step in steps {
      let document = await MarkdownParserImpl().parse(text: step, config: config)
      guard case .paragraph(_, let contents)? = document.selectionRenderables?.first else {
        return XCTFail("Expected a continuous native document")
      }
      view.setParagraphContents(NSMutableAttributedString(attributedString: contents), animatedByWord: false)
      let attachment = try XCTUnwrap(view.textStorage.attribute(.attachment, at: 0,
        effectiveRange: nil) as? MarkdownRichBlockAttachment)
      XCTAssertEqual(attachment.block, document.renderables.first)
      let provider = try XCTUnwrap(attachment.viewProvider(for: view, location: location,
                                                           textContainer: view.textContainer))
      hosts.append(try XCTUnwrap(provider.view))
    }
    XCTAssertTrue(hosts[1] === hosts[0], "Code that grows must keep its view")
    XCTAssertTrue(hosts[2] === hosts[0], "Text after a block must not replace the block's view")

    // A text view that left its document must not pass block state to the next one.
    view.setAttachmentEnvironment(nil)
    view.setAttachmentEnvironment(environment)
    let other = await MarkdownParserImpl().parse(text: "```swift\nprint(3)\n```", config: config)
    guard case .paragraph(_, let contents)? = other.selectionRenderables?.first else {
      return XCTFail("Expected a continuous native document")
    }
    view.setParagraphContents(NSMutableAttributedString(attributedString: contents), animatedByWord: false)
    let attachment = try XCTUnwrap(view.textStorage.attribute(.attachment, at: 0,
      effectiveRange: nil) as? MarkdownRichBlockAttachment)
    let provider = try XCTUnwrap(attachment.viewProvider(for: view, location: location,
                                                         textContainer: view.textContainer))
    XCTAssertFalse(provider.view === hosts[0])
  }

  /// TextKit can release a view provider while its block stays on screen. The block
  /// must still get the current renderer: the previous one stops answering, and a
  /// diagram would then fall back to plain code.
  func testShownBlockGetsNewRendererWithoutAProvider() async throws {
    let document = await MarkdownParserImpl().parse(text: "```mermaid\nA-->B\n```", config: config)
    guard case .paragraph(_, let contents)? = document.selectionRenderables?.first else {
      return XCTFail("Expected a continuous native document")
    }
    func environment(_ calls: AttachmentRendererCalls) -> EnvironmentValues {
      var values = EnvironmentValues()
      values.markdownConfig = config
      values.markdownCodeBlockRenderer = { block in
        calls.codeBlocks.append(block)
        return AnyView(Color.clear.frame(height: 60))
      }
      return values
    }
    let first = AttachmentRendererCalls()
    let second = AttachmentRendererCalls()
    let view = ParagraphUIView(frame: CGRect(x: 0, y: 0, width: 640, height: 400), textContainer: nil)
    view.setAttachmentEnvironment(environment(first))
    defer { view.setAttachmentEnvironment(nil) }
    view.setParagraphContents(NSMutableAttributedString(attributedString: contents), animatedByWord: false)
    let attachment = try XCTUnwrap(view.textStorage.attribute(.attachment, at: 0,
      effectiveRange: nil) as? MarkdownRichBlockAttachment)
    let location = try XCTUnwrap(view.textLayoutManager?.textContentManager).documentRange.location
    var host: MarkdownRichBlockHostView?
    weak var released: NSTextAttachmentViewProvider?
    autoreleasepool {
      let provider = attachment.viewProvider(for: view, location: location, textContainer: view.textContainer)
      released = provider
      host = provider?.view as? MarkdownRichBlockHostView
      _ = host?.fittingSize(width: 640)
    }
    XCTAssertNotNil(host)
    XCTAssertNil(released, "This case needs a block without a provider")
    XCTAssertFalse(first.codeBlocks.isEmpty)
    view.setAttachmentEnvironment(environment(second))
    _ = host?.fittingSize(width: 320)
    XCTAssertFalse(second.codeBlocks.isEmpty, "The shown block kept a renderer that no longer answers")
  }

  @MainActor
  private final class CapturedRenderers {
    var values: [MarkdownCodeBlockRenderer] = []
    var answeredBy: [Int] = []
  }

  private struct RendererCapture: View {
    @Environment(\.markdownCodeBlockRenderer) private var renderer
    let captured: CapturedRenderers

    var body: some View {
      if let renderer { let _ = captured.values.append(renderer) }
      Color.clear.frame(height: 60)
    }
  }

  private var closedDiagram: MarkdownCodeBlock {
    MarkdownCodeBlock(id: "1", language: "mermaid", code: "A-->B", isFenceClosed: true)
  }

  /// SwiftUI can draw a block from an earlier environment after a newer one arrived.
  /// An earlier renderer that answers nil means "draw plain code", which is how
  /// finished diagrams became code. It must use the current renderer until removal.
  func testEarlierHostRendererAnswersUntilTheBlockIsCleared() async throws {
    let captured = CapturedRenderers()
    func environment(_ pass: Int) -> EnvironmentValues {
      var values = EnvironmentValues()
      values.markdownConfig = config
      values.markdownCodeBlockRenderer = { _ in
        captured.answeredBy.append(pass)
        return AnyView(RendererCapture(captured: captured))
      }
      return values
    }
    let block = MarkdownRenderable.codeBlock(id: "1", language: "mermaid", code: "A-->B")
    let host = MarkdownRichBlockHostView()
    host.update(block: block, environment: environment(1))
    _ = host.fittingSize(width: 640)
    let earlier = try XCTUnwrap(captured.values.first)
    host.update(block: block, environment: environment(2))
    captured.answeredBy = []
    XCTAssertNotNil(earlier(closedDiagram), "An earlier renderer asked for plain code")
    XCTAssertEqual(captured.answeredBy, [2])
    host.clear()
    XCTAssertNil(earlier(closedDiagram), "A removed block kept its message's renderer")
  }

  func testEarlierModifierRendererAnswersUntilItsViewIsRemoved() async throws {
    let captured = CapturedRenderers()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 640, height: 400))
    let controller = UIHostingController(rootView: AnyView(EmptyView()))
    window.rootViewController = controller
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    func show(_ view: AnyView) async throws {
      controller.rootView = view
      for _ in 0..<4 {
        controller.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(25))
      }
    }
    func message(_ pass: Int) -> AnyView {
      AnyView(RendererCapture(captured: captured).markdownCodeBlockRenderer { _ in
        captured.answeredBy.append(pass)
        return AnyView(EmptyView())
      })
    }
    try await show(message(1))
    let earlier = try XCTUnwrap(captured.values.first)
    let evaluations = captured.values.count
    try await show(message(2))
    XCTAssertGreaterThan(captured.values.count, evaluations, "A new renderer did not reach the views below")
    XCTAssertNotNil(earlier(closedDiagram), "An earlier renderer asked for plain code")
    XCTAssertEqual(captured.answeredBy, [2])
    try await show(AnyView(EmptyView()))
    XCTAssertNil(earlier(closedDiagram), "A removed message kept its renderer")
  }

  /// The whole path of an answer: it grows, its fence closes, and the message is
  /// evaluated again with a new renderer closure after the answer ends.
  func testDiagramStaysADiagramAfterTheAnswerEnds() async throws {
    // Without a window scene SwiftUI does not mount its content inside a running app.
    let window = (try? makeWindow(size: CGSize(width: 700, height: 1200)))
      ?? UIWindow(frame: CGRect(x: 0, y: 0, width: 700, height: 1200))
    let host = UIHostingController(rootView: AnyView(EmptyView()))
    window.rootViewController = host
    window.makeKeyAndVisible()
    defer {
      host.rootView = AnyView(EmptyView())
      window.isHidden = true
    }
    let probe = WindowProbe()
    func show(_ text: String, ended: Bool, pass: Int) async throws {
      host.rootView = AnyView(
        MarkdownView(text: text, config: config, retentionID: "diagram-end", retainsCompletedDocument: ended)
          .markdownCodeBlockRenderer { block in
            guard block.isFenceClosed == true else { return nil }
            return AnyView(WindowProbeField(probe: probe).frame(height: 60 + CGFloat(pass % 2)))
          }
          .frame(width: 640))
      for _ in 0..<6 {
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(25))
      }
    }
    func diagrams(in view: UIView) -> Int {
      (view is WindowProbeView ? 1 : 0) + view.subviews.reduce(0) { $0 + diagrams(in: $1) }
    }
    let steps = ["Intro", "Intro\n\n```mermaid\nA-->B", "Intro\n\n```mermaid\nA-->B\n```",
                 "Intro\n\n```mermaid\nA-->B\n```\n\nAfter the diagram."]
    for (pass, step) in steps.enumerated() { try await show(step, ended: false, pass: pass) }
    XCTAssertEqual(diagrams(in: host.view), 1, "The diagram did not appear while the answer was written")
    for pass in 0..<6 {
      try await show(steps[3], ended: true, pass: pass)
      XCTAssertEqual(diagrams(in: host.view), 1, "The diagram turned into code on pass \(pass)")
    }
  }

  @MainActor
  private final class WindowProbe {
    var windowChanges = 0
  }

  private final class WindowProbeView: UIView {
    var onWindowChange: (() -> Void)?
    override func didMoveToWindow() {
      super.didMoveToWindow()
      onWindowChange?()
    }
  }

  @MainActor
  private struct WindowProbeField: UIViewRepresentable {
    let probe: WindowProbe

    func makeUIView(context: Context) -> WindowProbeView {
      let view = WindowProbeView()
      view.onWindowChange = { [probe] in probe.windowChanges += 1 }
      return view
    }

    func updateUIView(_ view: WindowProbeView, context: Context) {}
  }

  @MainActor
  private final class AttachmentStateProbe: ObservableObject {
    @Published var height: CGFloat = 44
    weak var field: UITextField?
    var mountCount = 0
  }

  @MainActor
  private struct StatefulAttachmentField: View {
    @ObservedObject var probe: AttachmentStateProbe

    var body: some View {
      RetainedNativeField(probe: probe).frame(height: probe.height)
    }
  }

  @MainActor
  private struct RetainedNativeField: UIViewRepresentable {
    let probe: AttachmentStateProbe

    func makeUIView(context: Context) -> UITextField {
      let field = UITextField()
      field.text = "Initial value"
      probe.field = field
      probe.mountCount += 1
      return field
    }

    func updateUIView(_ view: UITextField, context: Context) {}
  }


  /// Raw EnvironmentValues copies retain their value history (diagnostic E).
  /// Exercise action retirement through the original public modifier entry while
  /// the same paragraph/document stays mounted; it must retain its other values.
  func testRemovingPublicRendererReleasesActionsInMountedParagraph() async throws {
    continueAfterFailure = false
    let document = await MarkdownDocumentParser().parse(parts: [.init(id: "action")], config: config)
    guard case .paragraph(_, let contents)? = document.selectionRenderables?.first else {
      return XCTFail("Expected the original continuous native document")
    }
    let window = try makeWindow(size: CGSize(width: 700, height: 900))
    let controller = UIHostingController(rootView: AnyView(EmptyView()))
    let probe = AttachmentActionProbe()
    let log = AttachmentActionLog()
    weak var environmentOwner: AttachmentActionOwner?
    installPublicActionRenderer(in: controller, contents: contents, enabled: true,
                                log: log, probe: probe) { environmentOwner = $0 }
    window.rootViewController = controller
    window.makeKeyAndVisible()
    defer {
      controller.rootView = AnyView(EmptyView())
      window.isHidden = true
    }
    for _ in 0..<8 {
      controller.view.layoutIfNeeded()
      try await Task.sleep(for: .milliseconds(25))
    }
    let view = try XCTUnwrap(paragraphViews(in: controller.view).first)
    await settleLayout(view)
    let attachment = try XCTUnwrap(view.textStorage.attribute(.attachment, at: 0,
      effectiveRange: nil) as? MarkdownRichBlockAttachment)
    let host = try XCTUnwrap(richHosts(in: view).first)
    let button = try XCTUnwrap(probe.button)
    XCTAssertTrue(attachment.owner === view)
    XCTAssertTrue(button.isDescendant(of: host))
    XCTAssertNotNil(environmentOwner)
    button.sendActions(for: .touchUpInside)
    XCTAssertEqual(log.calls, 1)

    // Change only the original public renderer slot. Keep the concrete paragraph,
    // owned attachment, host and native button as identity/stale-action witnesses.
    installPublicActionRenderer(in: controller, contents: contents, enabled: false,
                                log: log, probe: probe) { _ in
      XCTFail("Removing the renderer must not allocate another action owner")
    }
    for _ in 0..<8 {
      controller.view.layoutIfNeeded()
      try await Task.sleep(for: .milliseconds(25))
    }
    let mountedParagraphs = paragraphViews(in: controller.view)
    XCTAssertEqual(mountedParagraphs.count, 1)
    XCTAssertTrue(mountedParagraphs.first === view, "Removing a renderer must keep the original paragraph mounted")
    XCTAssertNotNil(view.window)
    XCTAssertTrue(view.textStorage.attribute(.attachment, at: 0,
      effectiveRange: nil) as? MarkdownRichBlockAttachment === attachment)
    XCTAssertTrue(attachment.owner === view)
    XCTAssertNotNil(view.attachmentEnvironment, "The live paragraph still needs its locale, theme and client values")
    XCTAssertNil(view.attachmentEnvironment?.markdownEmbeddedBlockRenderer)
    XCTAssertEqual(view.attachmentEnvironment?.locale.identifier, "he_IL")
    XCTAssertEqual(view.attachmentEnvironment?.publicRendererWitness, "still-mounted")
    XCTAssertFalse(button.isDescendant(of: host), "Removing the renderer must detach its original native content")
    XCTAssertNil(button.window)
    XCTAssertNil(environmentOwner, "The old renderer/action environment must not remain retained")
    button.sendActions(for: .touchUpInside)
    XCTAssertEqual(log.calls, 1, "A retired native control must not dispatch into the old environment")

    // Requery only after the release/detachment assertions. TextKit may retire an
    // empty viewport provider, but its original per-document host must be reused.
    let layout = try XCTUnwrap(view.textLayoutManager)
    let content = try XCTUnwrap(layout.textContentManager)
    let provider = try XCTUnwrap(attachment.viewProvider(for: view,
      location: content.documentRange.location, textContainer: view.textContainer))
    XCTAssertTrue(provider.view === host, "The same document attachment must retain its original host")
  }

  func testRetiringLastProviderClearsRetainedContentAndMeasurements() async throws {
    continueAfterFailure = false
    let document = await MarkdownDocumentParser().parse(parts: [.init(id: "action")], config: config)
    guard case .paragraph(_, let contents)? = document.selectionRenderables?.first else {
      return XCTFail("Expected the original continuous native document")
    }
    let view = ParagraphUIView(frame: CGRect(x: 0, y: 0, width: 640, height: 200), textContainer: nil)
    var environment = EnvironmentValues()
    environment.markdownConfig = config
    // This internal teardown fixture owns no action environment. Public action
    // ownership and stale dispatch are covered by the mounted-slot case above.
    environment.markdownEmbeddedBlockRenderer = { _ in
      AnyView(Text("Retained native content").frame(height: 80))
    }
    view.setAttachmentEnvironment(environment)
    view.setParagraphContents(NSMutableAttributedString(attributedString: contents), animatedByWord: false)
    let layout = try XCTUnwrap(view.textLayoutManager)
    let content = try XCTUnwrap(layout.textContentManager)
    let attachment = try XCTUnwrap(view.textStorage.attribute(.attachment, at: 0,
      effectiveRange: nil) as? MarkdownRichBlockAttachment)
    weak var transientProvider: NSTextAttachmentViewProvider?
    let host = try autoreleasepool {
      let provider = try XCTUnwrap(attachment.viewProvider(for: view,
        location: content.documentRange.location, textContainer: view.textContainer))
      transientProvider = provider
      return try XCTUnwrap(provider.view as? MarkdownRichBlockHostView)
    }
    XCTAssertNil(transientProvider, "The teardown witness requires the temporary provider to retire")
    XCTAssertTrue(attachment.owner === view)

    let window = try makeWindow(size: CGSize(width: 700, height: 900))
    let controller = UIViewController()
    window.rootViewController = controller
    host.frame = CGRect(x: 20, y: 20, width: 640, height: 80)
    controller.view.addSubview(host)
    window.makeKeyAndVisible()
    defer {
      view.setAttachmentEnvironment(nil)
      window.isHidden = true
    }
    for _ in 0..<8 {
      controller.view.layoutIfNeeded()
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTAssertFalse(host.subviews.isEmpty)
    XCTAssertGreaterThan(host.fittingSize(width: 640).height, 1)

    // No provider remains to relay teardown. Walk the original document storage
    // and clear its retained native content and previous content measurement.
    view.setAttachmentEnvironment(nil)
    XCTAssertTrue(host.subviews.isEmpty, "Document teardown must release retained native content")
    XCTAssertEqual(host.fittingSize(width: 640), CGSize(width: 640, height: 1),
                   "A cleared attachment must not retain its previous content measurement")
    XCTAssertTrue(view.textStorage.attribute(.attachment, at: 0,
      effectiveRange: nil) as? MarkdownRichBlockAttachment === attachment)
    XCTAssertTrue(attachment.owner === view)
    XCTAssertNil(view.attachmentEnvironment)
    XCTAssertNil(transientProvider)
  }

  // Allocate the owner synchronously at the real public modifier entry. Both
  // branches keep the same view shape; nil changes only that renderer's slot.
  private func installPublicActionRenderer(in controller: UIHostingController<AnyView>,
                                           contents: NSMutableAttributedString, enabled: Bool,
                                           log: AttachmentActionLog, probe: AttachmentActionProbe,
                                           witness: (AttachmentActionOwner) -> Void) {
    let renderer: MarkdownEmbeddedBlockRenderer?
    if enabled {
      let owner = AttachmentActionOwner(log: log)
      witness(owner)
      renderer = { id in
        guard id == "action" else { return nil }
        return AnyView(RetainedActionButton(owner: owner, probe: probe))
      }
    } else {
      renderer = nil
    }
    controller.rootView = AnyView(
      ParagraphView(contents: contents)
        .environment(\.markdownConfig, config)
        .environment(\.locale, Locale(identifier: "he_IL"))
        .environment(\.publicRendererWitness, "still-mounted")
        .markdownEmbeddedBlockRenderer(renderer)
        .frame(width: 640, height: 240, alignment: .topLeading)
    )
  }

  @MainActor
  private final class AttachmentActionLog {
    var calls = 0
  }

  @MainActor
  private final class AttachmentActionOwner {
    let log: AttachmentActionLog
    init(log: AttachmentActionLog) { self.log = log }
    func dispatch() { log.calls += 1 }
  }

  @MainActor
  private final class AttachmentActionProbe {
    weak var button: UIButton?
  }

  @MainActor
  private struct RetainedActionButton: UIViewRepresentable {
    weak var owner: AttachmentActionOwner?
    let probe: AttachmentActionProbe

    func makeUIView(context: Context) -> UIButton {
      let button = UIButton(type: .system)
      button.setTitle("Original embedded action", for: .normal)
      button.addAction(UIAction { [weak owner] _ in owner?.dispatch() }, for: .touchUpInside)
      probe.button = button
      return button
    }

    func updateUIView(_ view: UIButton, context: Context) {}
  }

  func testNestedRendererCallbacksRetireWithHostConfiguration() async throws {
    continueAfterFailure = false
    let window = try makeWindow(size: CGSize(width: 700, height: 900))
    let controller = UIViewController()
    window.rootViewController = controller
    let host = MarkdownRichBlockHostView(frame: CGRect(x: 20, y: 20, width: 640, height: 80))
    let probe = AttachmentRendererEnvironmentProbe()
    let originalCalls = AttachmentRendererCalls()
    installNestedRenderers(in: host, probe: probe, calls: originalCalls)
    controller.view.addSubview(host)
    window.makeKeyAndVisible()
    defer {
      host.clear()
      window.isHidden = true
    }
    for _ in 0..<8 {
      controller.view.layoutIfNeeded()
      try await Task.sleep(for: .milliseconds(25))
    }

    // These are the callbacks actually inherited by the mounted native child.
    // Keep that child and both callbacks alive through configuration retirement.
    let native = try XCTUnwrap(probe.native)
    let originalEmbedded = try XCTUnwrap(probe.embedded)
    let originalCode = try XCTUnwrap(probe.code)
    let code = MarkdownCodeBlock(id: "nested-code", language: "nested", code: "Actual payload", isFenceClosed: true)
    let fallbackCode = MarkdownCodeBlock(id: "fallback-code", language: "unsupported", code: "Fallback")
    XCTAssertNotNil(originalEmbedded("nested"))
    XCTAssertNotNil(originalCode(code))
    XCTAssertNil(originalEmbedded("fallback"), "The original embedded fallback must remain nil")
    XCTAssertNil(originalCode(fallbackCode), "Unsupported code must retain the original nil fallback")
    XCTAssertEqual(originalCalls.embeddedIDs, ["nested", "fallback"])
    XCTAssertEqual(originalCalls.codeBlocks, [code, fallbackCode])

    let replacementCalls = AttachmentRendererCalls()
    installNestedRenderers(in: host, probe: probe, calls: replacementCalls)
    // An old configuration never invokes its retired renderer. While the block is shown it
    // reaches the current one: nil here means "draw the default", which showed diagrams as code.
    XCTAssertNil(originalEmbedded("late"), "The current renderer has no view for this part")
    XCTAssertNotNil(originalCode(code))
    XCTAssertEqual(originalCalls.embeddedIDs, ["nested", "fallback"])
    XCTAssertEqual(originalCalls.codeBlocks, [code, fallbackCode])
    XCTAssertEqual(replacementCalls.embeddedIDs, ["late"])
    XCTAssertEqual(replacementCalls.codeBlocks, [code])
    replacementCalls.embeddedIDs = []
    replacementCalls.codeBlocks = []
    for _ in 0..<8 {
      controller.view.layoutIfNeeded()
      try await Task.sleep(for: .milliseconds(25))
    }

    XCTAssertTrue(probe.native === native, "Refreshing renderers must preserve the mounted native child")
    let currentEmbedded = try XCTUnwrap(probe.embedded)
    let currentCode = try XCTUnwrap(probe.code)
    XCTAssertNotNil(currentEmbedded("nested"))
    XCTAssertNotNil(currentCode(code))
    XCTAssertEqual(replacementCalls.embeddedIDs, ["nested"])
    XCTAssertEqual(replacementCalls.codeBlocks, [code])

    host.clear()
    XCTAssertTrue(host.subviews.isEmpty)
    XCTAssertNil(currentEmbedded("late"), "A retained native child's callback must retire with its host")
    XCTAssertNil(currentCode(code))
    XCTAssertNil(originalEmbedded("late"))
    XCTAssertNil(originalCode(code))
    XCTAssertEqual(replacementCalls.embeddedIDs, ["nested"])
    XCTAssertEqual(replacementCalls.codeBlocks, [code])
    XCTAssertTrue(probe.native === native)
  }

  private func installNestedRenderers(in host: MarkdownRichBlockHostView,
                                      probe: AttachmentRendererEnvironmentProbe,
                                      calls: AttachmentRendererCalls) {
    var environment = EnvironmentValues()
    environment.markdownConfig = config
    environment.markdownEmbeddedBlockRenderer = { id in
      if id == "outer" { return AnyView(NativeRendererEnvironmentProbe(probe: probe)) }
      calls.embeddedIDs.append(id)
      return id == "nested" ? AnyView(Text("Nested embedded content")) : nil
    }
    environment.markdownCodeBlockRenderer = { block in
      calls.codeBlocks.append(block)
      return block.language == "nested" ? AnyView(Text(block.code)) : nil
    }
    host.update(block: .embedded(id: "outer", selectionText: ""), environment: environment)
  }

  @MainActor
  private final class AttachmentRendererCalls {
    var embeddedIDs: [String] = []
    var codeBlocks: [MarkdownCodeBlock] = []
  }

  @MainActor
  private final class AttachmentRendererEnvironmentProbe {
    weak var native: UIView?
    var embedded: MarkdownEmbeddedBlockRenderer?
    var code: MarkdownCodeBlockRenderer?
  }

  @MainActor
  private struct NativeRendererEnvironmentProbe: UIViewRepresentable {
    let probe: AttachmentRendererEnvironmentProbe

    func makeUIView(context: Context) -> UIView {
      let view = UIView()
      probe.native = view
      capture(context.environment)
      return view
    }

    func updateUIView(_ view: UIView, context: Context) {
      capture(context.environment)
    }

    private func capture(_ environment: EnvironmentValues) {
      probe.embedded = environment.markdownEmbeddedBlockRenderer
      probe.code = environment.markdownCodeBlockRenderer
    }
  }


  func testPublicRendererModifiersRetireRetainedNativeActionEnvironment() async throws {
    continueAfterFailure = false
    let parts: [MarkdownDocumentPart] = [
      .init(id: "public-action"),
      .init(id: "public-code", sourcePrefix: "public-code:",
            markdown: "\n\n```action\nOriginal code action\n```\n")
    ]
    let document = await MarkdownDocumentParser().parse(parts: parts, config: config)
    guard case .paragraph(_, let contents)? = document.selectionRenderables?.first else {
      return XCTFail("Expected the original continuous native document")
    }
    let window = try makeWindow(size: CGSize(width: 700, height: 900))
    let controller = UIHostingController(rootView: AnyView(EmptyView()))
    let embeddedProbe = AttachmentActionProbe()
    let codeProbe = AttachmentActionProbe()
    let embeddedLog = AttachmentActionLog()
    let codeLog = AttachmentActionLog()
    weak var embeddedOwner: AttachmentActionOwner?
    weak var codeOwner: AttachmentActionOwner?
    installPublicActionRenderers(in: controller, contents: contents,
      embeddedProbe: embeddedProbe, codeProbe: codeProbe,
      embeddedLog: embeddedLog, codeLog: codeLog) { embedded, code in
        embeddedOwner = embedded
        codeOwner = code
      }
    window.rootViewController = controller
    window.makeKeyAndVisible()
    defer {
      controller.rootView = AnyView(EmptyView())
      window.isHidden = true
    }
    for _ in 0..<8 {
      controller.view.layoutIfNeeded()
      try await Task.sleep(for: .milliseconds(25))
    }

    let view = try XCTUnwrap(paragraphViews(in: controller.view).first,
      "The public modifiers must feed the original mounted ParagraphView")
    await settleLayout(view)
    let hosts = richHosts(in: view)
    XCTAssertEqual(hosts.count, 2, "Both original embedded and code renderers must mount")
    var attachments: [MarkdownRichBlockAttachment] = []
    view.textStorage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: view.textStorage.length)) {
      value, _, _ in
      if let attachment = value as? MarkdownRichBlockAttachment { attachments.append(attachment) }
    }
    XCTAssertEqual(attachments.count, 2)
    XCTAssertTrue(attachments.allSatisfy { $0.owner === view })
    let embeddedButton = try XCTUnwrap(embeddedProbe.button)
    let codeButton = try XCTUnwrap(codeProbe.button)
    XCTAssertNotNil(embeddedOwner)
    XCTAssertNotNil(codeOwner)
    embeddedButton.sendActions(for: .touchUpInside)
    codeButton.sendActions(for: .touchUpInside)
    XCTAssertEqual(embeddedLog.calls, 1)
    XCTAssertEqual(codeLog.calls, 1)

    // Retire the actual public modifier parent. Keep the original paragraph,
    // owned attachments, hosts and native controls alive as stale-call witnesses.
    controller.rootView = AnyView(EmptyView())
    for _ in 0..<8 {
      controller.view.layoutIfNeeded()
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTAssertNil(view.attachmentEnvironment, "Original ParagraphView dismantling must clear its environment")
    XCTAssertTrue(hosts.allSatisfy { $0.subviews.isEmpty },
      "Document teardown must release retained native content")
    XCTAssertNil(embeddedOwner, "The retired public embedded renderer must release its action environment")
    XCTAssertNil(codeOwner, "The retired public code renderer must release its action environment")
    embeddedButton.sendActions(for: .touchUpInside)
    codeButton.sendActions(for: .touchUpInside)
    XCTAssertEqual(embeddedLog.calls, 1, "A retired embedded control must not dispatch into the old environment")
    XCTAssertEqual(codeLog.calls, 1, "A retired code control must not dispatch into the old environment")
    XCTAssertTrue(attachments.allSatisfy { $0.owner === view })
  }

  // Allocate owners synchronously at the real public modifier entry. The
  // native representables and UIActions themselves keep these owners weak.
  private func installPublicActionRenderers(in controller: UIHostingController<AnyView>,
                                           contents: NSMutableAttributedString,
                                           embeddedProbe: AttachmentActionProbe,
                                           codeProbe: AttachmentActionProbe,
                                           embeddedLog: AttachmentActionLog,
                                           codeLog: AttachmentActionLog,
                                           witness: (AttachmentActionOwner, AttachmentActionOwner) -> Void) {
    let embeddedOwner = AttachmentActionOwner(log: embeddedLog)
    let codeOwner = AttachmentActionOwner(log: codeLog)
    witness(embeddedOwner, codeOwner)
    controller.rootView = AnyView(
      ParagraphView(contents: contents)
        .environment(\.markdownConfig, config)
        .markdownEmbeddedBlockRenderer { id in
          guard id == "public-action" else { return nil }
          return AnyView(RetainedActionButton(owner: embeddedOwner, probe: embeddedProbe))
        }
        .markdownCodeBlockRenderer { block in
          guard block.language == "action" else { return nil }
          return AnyView(RetainedActionButton(owner: codeOwner, probe: codeProbe))
        }
        .frame(width: 640, height: 240, alignment: .topLeading)
    )
  }

  private func paragraphViews(in view: UIView) -> [ParagraphUIView] {
    (view as? ParagraphUIView).map { [$0] } ?? view.subviews.flatMap { paragraphViews(in: $0) }
  }


  func testPublicRendererModifierUpdatesStayLocalToMountedParent() async throws {
    continueAfterFailure = false
    let window = try makeWindow(size: CGSize(width: 700, height: 900))
    let container = UIViewController()
    let first = UIHostingController(rootView: AnyView(EmptyView()))
    let sibling = UIHostingController(rootView: AnyView(EmptyView()))
    let firstProbe = PublicRendererEnvironmentProbe()
    let siblingProbe = PublicRendererEnvironmentProbe()
    let originalCalls = AttachmentRendererCalls()
    let siblingCalls = AttachmentRendererCalls()
    installPublicRendererCallbacks(in: first, probe: firstProbe, calls: originalCalls, witness: "original")
    installPublicRendererCallbacks(in: sibling, probe: siblingProbe, calls: siblingCalls, witness: "sibling")
    window.rootViewController = container
    for (index, controller) in [first, sibling].enumerated() {
      container.addChild(controller)
      controller.view.frame = CGRect(x: 20, y: 20 + index * 200, width: 640, height: 160)
      container.view.addSubview(controller.view)
      controller.didMove(toParent: container)
    }
    window.makeKeyAndVisible()
    defer {
      first.rootView = AnyView(EmptyView())
      sibling.rootView = AnyView(EmptyView())
      window.isHidden = true
    }
    for _ in 0..<8 {
      container.view.layoutIfNeeded()
      try await Task.sleep(for: .milliseconds(25))
    }
    let firstNative = try XCTUnwrap(firstProbe.native)
    let siblingNative = try XCTUnwrap(siblingProbe.native)
    let originalEmbedded = try XCTUnwrap(firstProbe.embedded)
    let originalCode = try XCTUnwrap(firstProbe.code)
    let siblingEmbedded = try XCTUnwrap(siblingProbe.embedded)
    let siblingCode = try XCTUnwrap(siblingProbe.code)
    let code = MarkdownCodeBlock(id: "public-code", language: "live", code: "Original payload", isFenceClosed: true)
    XCTAssertEqual(firstProbe.witness, "original")
    XCTAssertEqual(siblingProbe.witness, "sibling")
    XCTAssertNotNil(originalEmbedded("live"))
    XCTAssertNotNil(originalCode(code))
    XCTAssertNotNil(siblingEmbedded("live"))
    XCTAssertNotNil(siblingCode(code))
    XCTAssertEqual(originalCalls.embeddedIDs, ["live"])
    XCTAssertEqual(originalCalls.codeBlocks, [code])

    let replacementCalls = AttachmentRendererCalls()
    installPublicRendererCallbacks(in: first, probe: firstProbe, calls: replacementCalls, witness: "replacement")
    for _ in 0..<8 {
      container.view.layoutIfNeeded()
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTAssertTrue(firstProbe.native === firstNative, "Modifier updates must preserve the original native child")
    XCTAssertTrue(siblingProbe.native === siblingNative)
    XCTAssertEqual(firstProbe.witness, "replacement", "Arbitrary client environment must continue to propagate")
    XCTAssertEqual(siblingProbe.witness, "sibling")
    // The retired renderer is never invoked; a view that still holds it gets the current one.
    _ = originalEmbedded("retired")
    XCTAssertNotNil(originalCode(code))
    XCTAssertEqual(originalCalls.embeddedIDs, ["live"])
    XCTAssertEqual(originalCalls.codeBlocks, [code])
    XCTAssertEqual(replacementCalls.embeddedIDs, ["retired"])
    XCTAssertEqual(replacementCalls.codeBlocks, [code])
    replacementCalls.embeddedIDs = []
    replacementCalls.codeBlocks = []
    let replacementEmbedded = try XCTUnwrap(firstProbe.embedded)
    let replacementCode = try XCTUnwrap(firstProbe.code)
    XCTAssertNotNil(replacementEmbedded("live"))
    XCTAssertNotNil(replacementCode(code))

    // The inner nil modifier must mask a still-installed outer renderer.
    installPublicRendererCallbacks(in: first, probe: firstProbe, calls: replacementCalls,
                                   witness: "masked", maskEmbedded: true)
    for _ in 0..<8 {
      container.view.layoutIfNeeded()
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTAssertTrue(firstProbe.native === firstNative)
    XCTAssertNil(firstProbe.embedded)
    XCTAssertNil(replacementEmbedded("retired"), "Nil must also mask for a view with an old configuration")
    let maskedCode = try XCTUnwrap(firstProbe.code)
    XCTAssertNotNil(maskedCode(code))
    XCTAssertEqual(replacementCalls.embeddedIDs, ["live"], "Nil must not expose the outer renderer")
    XCTAssertEqual(replacementCalls.codeBlocks, [code, code])

    first.rootView = AnyView(EmptyView())
    for _ in 0..<8 {
      container.view.layoutIfNeeded()
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTAssertNil(maskedCode(code))
    XCTAssertNotNil(siblingEmbedded("live"), "Retiring one parent must leave its mounted sibling live")
    XCTAssertNotNil(siblingCode(code))
    XCTAssertTrue(siblingProbe.native === siblingNative)
    XCTAssertEqual(siblingCalls.embeddedIDs, ["live", "live"])
    XCTAssertEqual(siblingCalls.codeBlocks, [code, code])
    XCTAssertEqual(replacementCalls.codeBlocks, [code, code])
  }

  private func installPublicRendererCallbacks(in controller: UIHostingController<AnyView>,
                                              probe: PublicRendererEnvironmentProbe,
                                              calls: AttachmentRendererCalls,
                                              witness: String,
                                              maskEmbedded: Bool = false) {
    let embedded: MarkdownEmbeddedBlockRenderer?
    if maskEmbedded {
      embedded = nil
    } else {
      embedded = { id in
        calls.embeddedIDs.append(id)
        return id == "live" ? AnyView(Text("Live embedded renderer")) : nil
      }
    }
    controller.rootView = AnyView(
      PublicRendererNativeProbe(probe: probe)
        .markdownEmbeddedBlockRenderer(embedded)
        .markdownEmbeddedBlockRenderer { id in
          calls.embeddedIDs.append("unexpected-ancestor-\(id)")
          return AnyView(Text("Ancestor must be masked"))
        }
        .markdownCodeBlockRenderer { block in
          calls.codeBlocks.append(block)
          return block.language == "live" ? AnyView(Text(block.code)) : nil
        }
        .environment(\.publicRendererWitness, witness)
        .frame(width: 640, height: 100)
    )
  }

  @MainActor
  private final class PublicRendererEnvironmentProbe {
    weak var native: UIView?
    var embedded: MarkdownEmbeddedBlockRenderer?
    var code: MarkdownCodeBlockRenderer?
    var witness = ""
  }

  @MainActor
  private struct PublicRendererNativeProbe: UIViewRepresentable {
    let probe: PublicRendererEnvironmentProbe

    func makeUIView(context: Context) -> UIView {
      let view = UIView()
      probe.native = view
      capture(context.environment)
      return view
    }

    func updateUIView(_ view: UIView, context: Context) { capture(context.environment) }

    private func capture(_ environment: EnvironmentValues) {
      probe.embedded = environment.markdownEmbeddedBlockRenderer
      probe.code = environment.markdownCodeBlockRenderer
      probe.witness = environment.publicRendererWitness
    }
  }

  private func makeWindow(size: CGSize) throws -> UIWindow {
    guard let scene = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene })
      .first(where: { $0.activationState == .foregroundActive }) else {
      throw XCTSkip("Mounted rich-block rendering requires an app host with a foreground UIWindowScene; the focused native probe rejects skips.")
    }
    let window = UIWindow(windowScene: scene)
    window.overrideUserInterfaceStyle = .light
    window.frame = CGRect(origin: .zero, size: size)
    return window
  }

  private func richHosts(in view: UIView) -> [MarkdownRichBlockHostView] {
    (view as? MarkdownRichBlockHostView).map { [$0] } ?? view.subviews.flatMap { richHosts(in: $0) }
  }

  private func settleLayout(_ view: ParagraphUIView) async {
    for _ in 0..<8 {
      view.setNeedsLayout()
      if let manager = view.textLayoutManager, let content = manager.textContentManager {
        manager.ensureLayout(for: content.documentRange)
      }
      view.layoutIfNeeded()
      try? await Task.sleep(for: .milliseconds(25))
    }
  }
}
private struct PublicRendererWitnessKey: EnvironmentKey {
  static let defaultValue = ""
}

private extension EnvironmentValues {
  var publicRendererWitness: String {
    get { self[PublicRendererWitnessKey.self] }
    set { self[PublicRendererWitnessKey.self] = newValue }
  }
}

#endif
