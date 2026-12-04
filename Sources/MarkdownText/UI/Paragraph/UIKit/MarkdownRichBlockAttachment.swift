// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.

#if canImport(UIKit)
import SwiftUI
import UIKit

#if DEBUG
/// Finite diagnostics for the original hosted regression only. No content or URLs.
@MainActor
fileprivate enum MarkdownAttachmentDiagnostic {
  private static var remaining = 300

  static func record(_ event: String, view: UIView? = nil, size: CGSize = .zero,
                     measured: CGSize = .zero, supports: Int = -1, phase: ScenePhase? = nil) {
    guard remaining > 0 else { return }
    remaining -= 1
    var responder: UIResponder? = view
    var controller: UIViewController?
    for _ in 0..<32 {
      guard let current = responder else { break }
      if let value = current as? UIViewController { controller = value; break }
      responder = current.next
    }
    let phaseValue: Int
    switch phase {
    case .active?: phaseValue = 1
    case .inactive?: phaseValue = 2
    case .background?: phaseValue = 3
    default: phaseValue = 0
    }
    let bounds = view?.bounds.size ?? .zero
    print("HANLIN_ATTACHMENT_DIAGNOSTIC event=\(event) view=\(view.map { String(describing: ObjectIdentifier($0)) } ?? "nil") bounds=\(bounds.width),\(bounds.height) size=\(size.width),\(size.height) measured=\(measured.width),\(measured.height) window=\(view?.window != nil) parent=\(controller.map { String(describing: type(of: $0)) } ?? "nil") supports=\(supports) phase=\(phaseValue)")
  }
}
#endif

/// Canonical parser attachments are immutable. A native text view creates its
/// own weakly owned copy only when that attachment enters the changed tail.
final class MarkdownRichBlockAttachment: NSTextAttachment {
  let block: MarkdownRenderable
  let selectionText: String
  private let isViewOwned: Bool
  fileprivate let layoutGeometry: MarkdownRichBlockLayoutCache.Geometry?
  @MainActor weak var owner: ParagraphUIView?
  @MainActor private var retainedHost: MarkdownRichBlockHostView?

  init(block: MarkdownRenderable, selectionText: String, isViewOwned: Bool = false) {
    self.block = block
    self.selectionText = selectionText
    self.isViewOwned = isViewOwned
    self.layoutGeometry = isViewOwned ? MarkdownRichBlockLayoutCache.Geometry() : nil
    // Rich blocks live in memory and supply their view provider directly.
    // They have no serialized file contents or file-type lookup contract.
    super.init(data: nil, ofType: nil)
    allowsTextAttachmentView = true
  }

  required init?(coder: NSCoder) { return nil }

  override func viewProvider(for parentView: UIView?, location: any NSTextLocation,
                             textContainer: NSTextContainer?) -> NSTextAttachmentViewProvider? {
    // This is an in-memory rich block, not an arbitrary attached file. Resolve
    // its renderer directly instead of relying on file-type registry lookup,
    // which can return no provider for attachments without document contents.
    MarkdownRichBlockViewProvider(textAttachment: self, parentView: parentView,
      textLayoutManager: textContainer?.textLayoutManager, location: location)
  }

  override func isEqual(_ object: Any?) -> Bool {
    guard let other = object as? MarkdownRichBlockAttachment else { return false }
    // Attributed strings coalesce equal values. A mounted copy must never be
    // replaced by the canonical attachment or a different text view's copy.
    if isViewOwned || other.isViewOwned { return self === other }
    return block == other.block && selectionText == other.selectionText
  }

  override var hash: Int {
    // The ownership tag is immutable; releasing the weak owner cannot change
    // the identity/hash of a value already stored in an attributed string.
    if isViewOwned { return ObjectIdentifier(self).hashValue }
    return block.id.hashValue ^ selectionText.hashValue
  }

  @MainActor func owned(by owner: ParagraphUIView) -> MarkdownRichBlockAttachment {
    let copy = MarkdownRichBlockAttachment(block: block, selectionText: selectionText, isViewOwned: true)
    copy.owner = owner
    return copy
  }

  @MainActor fileprivate func hostedView() -> MarkdownRichBlockHostView? {
    // TextKit may replace a provider while measuring or rebuilding its viewport.
    // The one document-owned attachment retains stateful content and geometry;
    // canonical parser values and other documents never own this mounted view.
    guard isViewOwned else { return nil }
    if let retainedHost { return retainedHost }
    let host = MarkdownRichBlockHostView()
    retainedHost = host
    return host
  }

  @MainActor func clearHostedContent() {
    guard isViewOwned else { return }
    retainedHost?.clear()
    _ = layoutGeometry?.store(.zero)
  }
}

/// Public TextKit 2 view attachment. SwiftUI retains the original rich block
/// type/state; no raster snapshot or sibling selection surface is substituted.
final class MarkdownRichBlockViewProvider: NSTextAttachmentViewProvider {
  private let block: MarkdownRenderable
  private let layoutCache: MarkdownRichBlockLayoutCache
  @MainActor private weak var owner: ParagraphUIView?
  @MainActor private var host: MarkdownRichBlockHostView?
  @MainActor private var invalidationScheduled = false

  required override init(textAttachment attachment: NSTextAttachment, parentView: UIView?,
                         textLayoutManager: NSTextLayoutManager?, location: any NSTextLocation) {
    let rich = attachment as? MarkdownRichBlockAttachment
    self.block = rich?.block ?? .thematicBreak(id: "unavailable")
    self.layoutCache = MarkdownRichBlockLayoutCache(geometry: rich?.layoutGeometry ?? .init())
    super.init(textAttachment: attachment, parentView: parentView,
      textLayoutManager: textLayoutManager, location: location)
    if Thread.isMainThread {
      MainActor.assumeIsolated { connectOwner() }
    } else if layoutCache.requestSetup() {
      enqueueMainUpdate()
    }
  }

  override func loadView() {
    if Thread.isMainThread {
      MainActor.assumeIsolated { ensureHost() }
    } else if layoutCache.requestSetup() {
      enqueueMainUpdate()
    }
  }

  @MainActor private func connectOwner() {
    tracksTextAttachmentViewBounds = true
    guard owner == nil, let currentOwner = (textAttachment as? MarkdownRichBlockAttachment)?.owner else { return }
    owner = currentOwner
    currentOwner.registerAttachmentProvider(self)
  }

  @MainActor private func ensureHost() {
    connectOwner()
    guard host == nil else { return }
    let host = (textAttachment as? MarkdownRichBlockAttachment)?.hostedView()
      ?? MarkdownRichBlockHostView()
    host.observeGeometry(self)
    self.host = host
    self.view = host
    refreshEnvironment()
  }

  @MainActor func refreshEnvironment() {
    guard let host else { return }
    guard let environment = owner?.attachmentEnvironment else { host.clear(); return }
    // Updating the configuration of the same content view preserves the hosted
    // view's identity while refreshing actions, locale, RTL, theme and Dynamic Type.
    host.update(block: block, environment: environment)
  }

  override func attachmentBounds(for attributes: [NSAttributedString.Key: Any],
                                 location: any NSTextLocation, textContainer: NSTextContainer?,
                                 proposedLineFragment: CGRect, position: CGPoint) -> CGRect {
    let width = proposedLineFragment.width
    if Thread.isMainThread {
      return MainActor.assumeIsolated { measureOnMain(proposedWidth: width).bounds }
    }
    // TextKit's public provider callbacks have no main-thread contract. Never
    // read a UIView here or block a layout worker waiting for the main queue.
    let snapshot = layoutCache.bounds(proposedWidth: width)
    if snapshot.needsHandoff { enqueueMainUpdate() }
    return snapshot.bounds
  }

  @MainActor private func measureOnMain(proposedWidth: CGFloat) -> (bounds: CGRect, changed: Bool) {
    // loadView is a framework entry point, not a helper to invoke ourselves.
    ensureHost()
    let fallbackWidth = owner?.bounds.width ?? 1
    let width = max(1, proposedWidth.isFinite && proposedWidth > 0 ? proposedWidth : fallbackWidth)
    let measured = host?.fittingSize(width: width) ?? CGSize(width: width, height: 1)
    #if DEBUG
    MarkdownAttachmentDiagnostic.record("provider.measure", view: host, size: CGSize(width: width, height: 0), measured: measured)
    #endif
    let height = measured.height.isFinite ? max(1, measured.height.rounded(.up)) : 1
    let size = CGSize(width: width, height: height)
    let changed = layoutCache.store(size)
    // A block attachment fills its own paragraph's available line width.
    // Keep its bottom on the baseline; TextKit supplies the paragraph spacing.
    return (CGRect(origin: .zero, size: size), changed)
  }

  private func enqueueMainUpdate() {
    Task { @MainActor [weak self] in
      guard let self else { return }
      let width = self.layoutCache.beginHandoff()
      let measurement = self.measureOnMain(proposedWidth: width ?? 0)
      if measurement.changed { self.scheduleLayoutInvalidation() }
    }
  }

  @MainActor fileprivate func recordContentSize(_ size: CGSize) -> Bool {
    guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return false }
    let measured = CGSize(width: size.width, height: max(1, size.height.rounded(.up)))
    let changed = layoutCache.store(measured)
    #if DEBUG
    MarkdownAttachmentDiagnostic.record(changed ? "provider.geometry.changed" : "provider.geometry.same", view: host, size: measured)
    #endif
    return changed
  }

  @MainActor fileprivate func scheduleLayoutInvalidation() {
    guard !invalidationScheduled else {
      #if DEBUG
      MarkdownAttachmentDiagnostic.record("provider.invalidate.alreadyScheduled", view: host)
      #endif
      return
    }
    #if DEBUG
    MarkdownAttachmentDiagnostic.record("provider.invalidate.schedule", view: host)
    #endif
    invalidationScheduled = true
    // Geometry changes arrive after SwiftUI layout. Defer invalidation to avoid
    // changing text layout recursively during an attachment's own measurement.
    Task { @MainActor [weak self] in
      guard let self else {
        #if DEBUG
        MarkdownAttachmentDiagnostic.record("provider.invalidate.retired")
        #endif
        return
      }
      #if DEBUG
      MarkdownAttachmentDiagnostic.record("provider.invalidate.run.manager=\(self.textLayoutManager != nil)", view: self.host)
      #endif
      self.invalidationScheduled = false
      // A live text view can be measured before it enters a window. Teardown
      // clears the environment; window presence must not discard fresh geometry.
      guard let owner = self.owner, owner.attachmentEnvironment != nil else {
        #if DEBUG
        MarkdownAttachmentDiagnostic.record("provider.invalidate.noEnvironment", view: self.owner)
        #endif
        return
      }
      let range = NSTextRange(location: self.location)
      #if DEBUG
      MarkdownAttachmentDiagnostic.record("provider.invalidate.rangeEmpty=\(range.isEmpty)", view: owner)
      #endif
      self.textLayoutManager?.invalidateLayout(for: range)
      owner.attachmentSizeDidChange()
      #if DEBUG
      MarkdownAttachmentDiagnostic.record("provider.invalidate.ownerNotified", view: self.host)
      #endif
    }
  }
}

/// The only state shared with a non-main TextKit measurement callback. No UI,
/// framework layout object, closure, or actor reference is accessed under this lock.
fileprivate final class MarkdownRichBlockLayoutCache {
  final class Geometry {
    private let lock = NSLock()
    private var size = CGSize.zero

    func snapshot() -> CGSize {
      lock.lock()
      defer { lock.unlock() }
      return size
    }

    func store(_ newSize: CGSize) -> Bool {
      lock.lock()
      defer { lock.unlock() }
      let changed = abs(size.height - newSize.height) > 0.5 || abs(size.width - newSize.width) > 0.5
      size = newSize
      return changed
    }
  }

  private let geometry: Geometry
  private let lock = NSLock()
  private var requestedWidth: CGFloat?
  private var handoffPending = false

  init(geometry: Geometry) { self.geometry = geometry }

  func requestSetup() -> Bool {
    lock.lock()
    defer { lock.unlock() }
    guard !handoffPending else { return false }
    handoffPending = true
    return true
  }

  func bounds(proposedWidth: CGFloat) -> (bounds: CGRect, needsHandoff: Bool) {
    lock.lock()
    defer { lock.unlock() }
    let size = geometry.snapshot()
    let width = max(1, proposedWidth.isFinite && proposedWidth > 0 ? proposedWidth : max(1, size.width))
    let needsMeasurement = size.height <= 0 || abs(size.width - width) > 0.5
    var needsHandoff = false
    if needsMeasurement {
      requestedWidth = width
      if !handoffPending {
        handoffPending = true
        needsHandoff = true
      }
    }
    return (CGRect(x: 0, y: 0, width: width, height: max(1, size.height)), needsHandoff)
  }

  func beginHandoff() -> CGFloat? {
    lock.lock()
    defer { lock.unlock() }
    let width = requestedWidth
    requestedWidth = nil
    handoffPending = false
    return width
  }

  @discardableResult func store(_ newSize: CGSize) -> Bool { geometry.store(newSize) }
}

/// Its public type also gives gesture arbitration an explicit boundary for
/// embedded buttons/links, without inspecting UIKit's private view hierarchy.
final class MarkdownRichBlockHostView: UIView {
  private var content: (any UIView & UIContentView)?
  #if DEBUG
  private weak var diagnosticRetiredContent: UIView?
  var diagnosticRetiredContentIsAlive: Bool { diagnosticRetiredContent != nil }
  #endif
  private var generation: UInt64 = 0
  private var measuredContentSize = CGSize.zero
  private let geometryObservers = NSHashTable<MarkdownRichBlockViewProvider>.weakObjects()

  fileprivate func observeGeometry(_ provider: MarkdownRichBlockViewProvider) {
    geometryObservers.add(provider)
  }

  private func contentSizeChanged(_ size: CGSize) {
    #if DEBUG
    MarkdownAttachmentDiagnostic.record("host.geometry", view: self, size: size, measured: measuredContentSize)
    #endif
    guard content != nil, size.width.isFinite, size.height.isFinite,
          size.width > 0, size.height > 0 else { return }
    measuredContentSize = size
    let observers = geometryObservers.allObjects
    #if DEBUG
    MarkdownAttachmentDiagnostic.record("host.geometry.observerCount=\(observers.count)", view: self, size: size)
    #endif
    var changed = false
    for observer in observers { changed = observer.recordContentSize(size) || changed }
    // A transient measurement provider may disappear. Notify all surviving
    // providers so it cannot steal the mounted provider's geometry callback.
    if changed { for observer in observers { observer.scheduleLayoutInvalidation() } }
  }

  func update(block: MarkdownRenderable, environment: EnvironmentValues) {
    #if DEBUG
    MarkdownAttachmentDiagnostic.record("host.update", view: self, measured: measuredContentSize, phase: environment.scenePhase)
    #endif
    let generation = self.generation
    let configuration = UIHostingConfiguration {
      MarkdownRichBlockContent(block: block, environment: environment) { [weak self] size in
        guard let self, self.generation == generation else { return }
        self.contentSizeChanged(size)
      }
    }.margins(.all, 0).minSize(width: 0, height: 0)
    if let content {
      content.configuration = configuration
    } else {
      let content = configuration.makeContentView()
      self.content = content
      addSubview(content)
      content.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        content.leadingAnchor.constraint(equalTo: leadingAnchor),
        content.trailingAnchor.constraint(equalTo: trailingAnchor),
        content.topAnchor.constraint(equalTo: topAnchor),
        content.bottomAnchor.constraint(equalTo: bottomAnchor)
      ])
    }
    invalidateIntrinsicContentSize()
  }

  func clear() {
    #if DEBUG
    MarkdownAttachmentDiagnostic.record("host.clear.before", view: self, measured: measuredContentSize)
    diagnosticRetiredContent = content
    #endif
    generation &+= 1
    measuredContentSize = .zero
    // A retained native control can outlive its removed hosting view. Replace
    // the same configuration Content type before detaching so that its SwiftUI
    // subtree releases the renderer environment and action owner as well.
    let clearedConfiguration = UIHostingConfiguration {
      MarkdownRichBlockContent(block: nil, environment: nil, sizeChanged: { _ in })
    }.margins(.all, 0).minSize(width: 0, height: 0)
    #if DEBUG
    let compatible = content?.supports(clearedConfiguration)
    MarkdownAttachmentDiagnostic.record("host.clear.support", view: content, supports: compatible.map { $0 ? 1 : 0 } ?? -1)
    #endif
    content?.configuration = clearedConfiguration
    content?.removeFromSuperview()
    content = nil
    #if DEBUG
    MarkdownAttachmentDiagnostic.record("host.clear.after", view: self)
    #endif
  }

  func fittingSize(width: CGFloat) -> CGSize {
    #if DEBUG
    MarkdownAttachmentDiagnostic.record("host.fit", view: self, size: CGSize(width: width, height: 0), measured: measuredContentSize)
    #endif
    guard let content else { return CGSize(width: width, height: 1) }
    // SwiftUI reports the actual laid-out size after an asynchronous update.
    // A fresh TextKit measurement must not replace it with a cached compressed
    // intrinsic size. New widths still require their own initial measurement.
    if abs(measuredContentSize.width - width) <= 0.5, measuredContentSize.height > 0 {
      return CGSize(width: width, height: measuredContentSize.height)
    }
    let size = content.systemLayoutSizeFitting(CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
      withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
    #if DEBUG
    MarkdownAttachmentDiagnostic.record("host.fit.intrinsic", view: content, size: size, measured: measuredContentSize)
    #endif
    return CGSize(width: width, height: max(1, size.height))
  }
}

private struct MarkdownRichBlockContent: View {
  let block: MarkdownRenderable?
  let environment: EnvironmentValues?
  let sizeChanged: @MainActor (CGSize) -> Void

  var body: some View {
    #if DEBUG
    let _ = MarkdownAttachmentDiagnostic.record("content.body", supports: block == nil ? 0 : 1, phase: environment?.scenePhase)
    #endif
    if let block, let environment {
      SingleBlockView(renderable: block)
        .environment(\.self, environment)
        .environment(\.markdownIsRichAttachment, true)
        .environment(\.markdownLongPressPreview, nil)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { sizeChanged($0) }
        #if DEBUG
        .onAppear { MarkdownAttachmentDiagnostic.record("content.appear", phase: environment.scenePhase) }
        .onDisappear { MarkdownAttachmentDiagnostic.record("content.disappear", phase: environment.scenePhase) }
        #endif
    }
  }
}
#endif
