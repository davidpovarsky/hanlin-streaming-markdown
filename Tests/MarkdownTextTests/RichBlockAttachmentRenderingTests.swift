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

  @MainActor
  private final class AttachmentStateProbe: ObservableObject {
    @Published var height: CGFloat = 44 {
      didSet {
        #if DEBUG
        print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.height=\(height)")
        #endif
      }
    }
    weak var field: UITextField?
    var mountCount = 0
  }

  @MainActor
  private struct StatefulAttachmentField: View {
    @ObservedObject var probe: AttachmentStateProbe

    var body: some View {
      #if DEBUG
      let _ = print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.body.height=\(probe.height)")
      #endif
      RetainedNativeField(probe: probe).frame(height: probe.height)
        #if DEBUG
        .onAppear { print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.field.appear") }
        .onDisappear { print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.field.disappear") }
        #endif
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

    func updateUIView(_ view: UITextField, context: Context) {
      #if DEBUG
      print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.field.update height=\(probe.height) bounds=\(view.bounds.size)")
      #endif
    }

    static func dismantleUIView(_ view: UITextField, coordinator: ()) {
      #if DEBUG
      print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.field.dismantle")
      #endif
    }
  }


  func testRetiringLastProviderClearsRetainedEnvironmentAndActions() async throws {
    continueAfterFailure = false
    let document = await MarkdownDocumentParser().parse(parts: [.init(id: "action")], config: config)
    guard case .paragraph(_, let contents)? = document.selectionRenderables?.first else {
      return XCTFail("Expected the original continuous native document")
    }
    let view = ParagraphUIView(frame: CGRect(x: 0, y: 0, width: 640, height: 200), textContainer: nil)
    let probe = AttachmentActionProbe()
    let log = AttachmentActionLog()
    weak var environmentOwner: AttachmentActionOwner?
    installActionEnvironment(in: view, log: log, probe: probe) { owner in
      environmentOwner = owner
    }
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
    let button = try XCTUnwrap(probe.button)
    XCTAssertNotNil(environmentOwner)
    button.sendActions(for: .touchUpInside)
    XCTAssertEqual(log.calls, 1)

    // The owned attachment and original host remain alive, but no provider is
    // left to relay teardown. The document must revoke its environment itself.
    view.setAttachmentEnvironment(nil)
    XCTAssertTrue(host.subviews.isEmpty, "Document teardown must release retained native content")
    for _ in 0..<8 where environmentOwner != nil {
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTAssertNil(environmentOwner, "The old renderer/action environment must not remain retained")
    button.sendActions(for: .touchUpInside)
    XCTAssertEqual(log.calls, 1, "A retired native control must not dispatch into the old environment")
    XCTAssertTrue(attachment.owner === view)
    XCTAssertNil(view.attachmentEnvironment)
  }

  // Allocate in a synchronous frame so the async test cannot keep local strong
  // references to the owner or EnvironmentValues after the view releases them.
  private func installActionEnvironment(in view: ParagraphUIView, log: AttachmentActionLog,
                                        probe: AttachmentActionProbe,
                                        witness: (AttachmentActionOwner) -> Void) {
    let owner = AttachmentActionOwner(log: log)
    witness(owner)
    var environment = EnvironmentValues()
    environment.markdownConfig = config
    environment.markdownEmbeddedBlockRenderer = { _ in
      AnyView(RetainedActionButton(owner: owner, probe: probe))
    }
    view.setAttachmentEnvironment(environment)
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
    deinit {
      #if DEBUG
      print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.actionOwner.deinit")
      #endif
    }
  }

  @MainActor
  private final class AttachmentActionProbe {
    weak var button: UIButton?
  }

  @MainActor
  private struct RetainedActionButton: UIViewRepresentable {
    let owner: AttachmentActionOwner
    let probe: AttachmentActionProbe

    func makeUIView(context: Context) -> UIButton {
      let button = UIButton(type: .system)
      button.setTitle("Original embedded action", for: .normal)
      button.addAction(UIAction { [weak owner] _ in owner?.dispatch() }, for: .touchUpInside)
      probe.button = button
      return button
    }

    func updateUIView(_ view: UIButton, context: Context) {
      #if DEBUG
      print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.button.update bounds=\(view.bounds.size)")
      #endif
    }

    static func dismantleUIView(_ view: UIButton, coordinator: ()) {
      #if DEBUG
      print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.button.dismantle")
      #endif
    }
  }


  #if DEBUG
  // A diagnostic-only causal witness. The existing regression cases above keep
  // their assertions, timeouts, and strong-owner representable unchanged.
  func testDiagnosticRetainedRendererEnvironmentOwnership() async throws {
    continueAfterFailure = false
    let document = await MarkdownDocumentParser().parse(parts: [.init(id: "action")], config: config)
    guard case .paragraph(_, let contents)? = document.selectionRenderables?.first else {
      return XCTFail("Expected the original continuous native document")
    }
    let view = ParagraphUIView(frame: CGRect(x: 0, y: 0, width: 640, height: 200), textContainer: nil)
    let probe = AttachmentActionProbe()
    let log = AttachmentActionLog()
    weak var environmentOwner: AttachmentActionOwner?
    weak var rendererLifetime: DiagnosticRendererLifetime?
    installTracedRendererEnvironment(in: view, log: log, probe: probe) { owner, lifetime in
      environmentOwner = owner
      rendererLifetime = lifetime
    }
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
    XCTAssertNil(transientProvider, "The causal witness requires the temporary provider to retire")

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
    // Only this synchronous holder receives a strong native button. No native
    // button local or returned closure enters the async test frame.
    let holder = try DiagnosticNativeButtonHolder(probe: probe)
    defer { holder.release() }
    holder.sendAction()
    print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.environmentCausal.beforeClear ownerAlive=\(environmentOwner != nil) rendererAlive=\(rendererLifetime != nil) buttonAlive=\(probe.button != nil) calls=\(log.calls)")
    view.setAttachmentEnvironment(nil)
    for _ in 0..<8 { try await Task.sleep(for: .milliseconds(25)) }
    print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.environmentCausal.heldAfterClear ownerAlive=\(environmentOwner != nil) rendererAlive=\(rendererLifetime != nil) buttonAlive=\(probe.button != nil) retiredContentAlive=\(host.diagnosticRetiredContentIsAlive) calls=\(log.calls)")
    holder.sendAction()
    print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.environmentCausal.staleAction calls=\(log.calls)")
    holder.release()
    for _ in 0..<8 { try await Task.sleep(for: .milliseconds(25)) }
    print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.environmentCausal.afterButtonRelease ownerAlive=\(environmentOwner != nil) rendererAlive=\(rendererLifetime != nil) buttonAlive=\(probe.button != nil) retiredContentAlive=\(host.diagnosticRetiredContentIsAlive) calls=\(log.calls)")
  }

  @MainActor
  private final class DiagnosticNativeButtonHolder {
    private var button: UIButton?
    init(probe: AttachmentActionProbe) throws { button = try XCTUnwrap(probe.button) }
    func sendAction() { button?.sendActions(for: .touchUpInside) }
    func release() { button = nil }
  }

  // The lifetime object is captured only by the renderer closure installed in
  // EnvironmentValues, never by the returned representable or native UIAction.
  private func installTracedRendererEnvironment(
    in view: ParagraphUIView, log: AttachmentActionLog, probe: AttachmentActionProbe,
    witness: (AttachmentActionOwner, DiagnosticRendererLifetime) -> Void
  ) {
    let lifetime = DiagnosticRendererLifetime(log: log, probe: probe)
    witness(lifetime.owner, lifetime)
    var environment = EnvironmentValues()
    environment.markdownConfig = config
    environment.markdownEmbeddedBlockRenderer = { _ in lifetime.render() }
    view.setAttachmentEnvironment(environment)
  }

  @MainActor
  private final class DiagnosticRendererLifetime {
    let owner: AttachmentActionOwner
    let probe: AttachmentActionProbe
    init(log: AttachmentActionLog, probe: AttachmentActionProbe) {
      owner = AttachmentActionOwner(log: log)
      self.probe = probe
    }
    func render() -> AnyView? {
      AnyView(EnvironmentOwnedDiagnosticButton(owner: owner, probe: probe))
    }
    deinit {
      print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.rendererLifetime.deinit")
    }
  }

  @MainActor
  private struct EnvironmentOwnedDiagnosticButton: UIViewRepresentable {
    weak var owner: AttachmentActionOwner?
    let probe: AttachmentActionProbe

    func makeUIView(context: Context) -> UIButton {
      let button = UIButton(type: .system)
      button.setTitle("Original embedded action", for: .normal)
      button.addAction(UIAction { [weak owner] _ in owner?.dispatch() }, for: .touchUpInside)
      probe.button = button
      print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.environmentButton.hasInheritedRenderer=\(context.environment.markdownEmbeddedBlockRenderer != nil)")
      return button
    }

    func updateUIView(_ view: UIButton, context: Context) {}

    static func dismantleUIView(_ view: UIButton, coordinator: ()) {
      print("HANLIN_ATTACHMENT_DIAGNOSTIC fixture.environmentButton.dismantle")
    }
  }

  #endif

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
#endif
