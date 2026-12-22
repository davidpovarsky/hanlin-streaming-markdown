// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.

#if canImport(UIKit)
import SwiftUI
import UIKit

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

  /// `previous` is the attachment this text view already shows for the same block.
  @MainActor func owned(by owner: ParagraphUIView,
                        continuing previous: MarkdownRichBlockAttachment? = nil) -> MarkdownRichBlockAttachment {
    if let previous, previous.owner === owner, previous.block == block, previous.selectionText == selectionText {
      return previous
    }
    let copy = MarkdownRichBlockAttachment(block: block, selectionText: selectionText, isViewOwned: true)
    copy.owner = owner
    if let previous, previous.owner === owner, block.isLaterVersion(of: previous.block) {
      copy.retainedHost = previous.retainedHost
      previous.retainedHost = nil
      copy.retainedHost?.beginTenancy()
    }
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

  /// The attachment owns the view, so it also delivers a new environment to it. TextKit
  /// can release the provider while the view stays on screen; without this the block
  /// keeps renderers that no longer answer, and a diagram falls back to plain code.
  @MainActor func refreshHostedContent() {
    guard let owner, let retainedHost else { return }
    retainedHost.show(block, in: owner)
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
  @MainActor private var hostTenancy: UInt64 = 0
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
    hostTenancy = host.tenancy
    self.view = host
    refreshEnvironment()
  }

  @MainActor func refreshEnvironment() {
    // A provider that TextKit has not released yet must not put its older block
    // back into a host that a later version of the block has taken over.
    guard let host, host.tenancy == hostTenancy else { return }
    guard let owner else { host.clear(); return }
    host.show(block, in: owner)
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
    return layoutCache.store(measured)
  }

  @MainActor fileprivate func scheduleLayoutInvalidation() {
    guard !invalidationScheduled else { return }
    invalidationScheduled = true
    // Geometry changes arrive after SwiftUI layout. Defer invalidation to avoid
    // changing text layout recursively during an attachment's own measurement.
    Task { @MainActor [weak self] in
      guard let self else { return }
      self.invalidationScheduled = false
      // A live text view can be measured before it enters a window. Teardown
      // clears the environment; window presence must not discard fresh geometry.
      guard let owner = self.owner, owner.attachmentEnvironment != nil else { return }
      // A location-only range is empty and does not invalidate this attachment.
      // Use its one-character span in the actual content manager; a retired
      // provider may no longer have a valid following location.
      if let manager = self.textLayoutManager,
         let content = manager.textContentManager,
         let end = content.location(self.location, offsetBy: 1),
         let range = NSTextRange(location: self.location, end: end) {
        manager.invalidateLayout(for: range)
      }
      owner.attachmentSizeDidChange()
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

/// The host owns the original callbacks for one configuration. An externally
/// retained native child may keep its SwiftUI environment after removal, so
/// that environment forwards through weak references to this lifetime instead.
@MainActor
private final class MarkdownRichBlockRendererLifetime {
  private(set) var embedded: MarkdownEmbeddedBlockRenderer?
  private(set) var code: MarkdownCodeBlockRenderer?
  private(set) var revision: UInt64 = 0
  private(set) var calledRevision: UInt64 = 0

  func adopt(_ environment: EnvironmentValues) -> UInt64 {
    embedded = environment.markdownEmbeddedBlockRenderer
    code = environment.markdownCodeBlockRenderer
    revision &+= 1
    return revision
  }

  func renderEmbedded(_ id: String, from revision: UInt64) -> AnyView? {
    calledRevision = revision
    return embedded?(id)
  }

  func renderCode(_ block: MarkdownCodeBlock, from revision: UInt64) -> AnyView? {
    calledRevision = revision
    return code?(block)
  }
}

/// Its public type also gives gesture arbitration an explicit boundary for
/// embedded buttons/links, without inspecting UIKit's private view hierarchy.
final class MarkdownRichBlockHostView: UIView {
  private var content: (any UIView & UIContentView)?
  private var generation: UInt64 = 0
  private var rendererLifetime: MarkdownRichBlockRendererLifetime?
  private var measuredContentSize = CGSize.zero
  private let geometryObservers = NSHashTable<MarkdownRichBlockViewProvider>.weakObjects()
  private var displayedBlock: MarkdownRenderable?
  private var environmentRevision: UInt64?
  /// Changes when a later version of the block takes over this view.
  fileprivate private(set) var tenancy: UInt64 = 0

  fileprivate func beginTenancy() {
    tenancy &+= 1
    geometryObservers.removeAllObjects()
  }

  fileprivate func show(_ block: MarkdownRenderable, in owner: ParagraphUIView) {
    guard let environment = owner.attachmentEnvironment else { clear(); return }
    // TextKit replaces providers often. Only a new block or environment needs a render.
    let revision = owner.attachmentEnvironmentRevision
    guard content == nil || environmentRevision != revision || displayedBlock != block else { return }
    // Updating the configuration of the same content view preserves the hosted
    // view's identity while refreshing actions, locale, RTL, theme and Dynamic Type.
    update(block: block, environment: environment)
    environmentRevision = revision
  }

  fileprivate func observeGeometry(_ provider: MarkdownRichBlockViewProvider) {
    geometryObservers.add(provider)
  }

  private func contentSizeChanged(_ size: CGSize) {
    guard content != nil, size.width.isFinite, size.height.isFinite,
          size.width > 0, size.height > 0 else { return }
    measuredContentSize = size
    let observers = geometryObservers.allObjects
    var changed = false
    for observer in observers { changed = observer.recordContentSize(size) || changed }
    // A transient measurement provider may disappear. Notify all surviving
    // providers so it cannot steal the mounted provider's geometry callback.
    if changed { for observer in observers { observer.scheduleLayoutInvalidation() } }
  }

  func update(block: MarkdownRenderable, environment: EnvironmentValues) {
    let generation = self.generation
    // The measured height belongs to the earlier version of a growing block.
    if displayedBlock != block { measuredContentSize = .zero }
    displayedBlock = block
    environmentRevision = nil
    // Keep one lifetime until the view is cleared. Replacing it here ended the
    // earlier one before SwiftUI had left it, and a finished diagram became code.
    let lifetime = rendererLifetime ?? MarkdownRichBlockRendererLifetime()
    rendererLifetime = lifetime
    let revision = lifetime.adopt(environment)
    var hostedEnvironment = environment
    if lifetime.embedded != nil {
      hostedEnvironment.markdownEmbeddedBlockRenderer = { [weak lifetime] id in
        lifetime?.renderEmbedded(id, from: revision)
      }
    }
    if lifetime.code != nil {
      hostedEnvironment.markdownCodeBlockRenderer = { [weak lifetime] block in
        lifetime?.renderCode(block, from: revision)
      }
    }
    let configuration = UIHostingConfiguration {
      MarkdownRichBlockContent(block: block, environment: hostedEnvironment) { [weak self] size in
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
    rendererLifetime = nil
    displayedBlock = nil
    environmentRevision = nil
    generation &+= 1
    measuredContentSize = .zero
    // A retained native control can outlive its removed hosting view. Replace
    // the same configuration Content type before detaching so that its SwiftUI
    // subtree releases the renderer environment and action owner as well.
    content?.configuration = UIHostingConfiguration {
      MarkdownRichBlockContent(block: nil, environment: nil, sizeChanged: { _ in })
    }.margins(.all, 0).minSize(width: 0, height: 0)
    content?.removeFromSuperview()
    content = nil
  }

  func fittingSize(width: CGFloat) -> CGSize {
    guard let content else { return CGSize(width: width, height: 1) }
    // SwiftUI reports the actual laid-out size after an asynchronous update.
    // A fresh TextKit measurement must not replace it with a cached compressed
    // intrinsic size. New widths still require their own initial measurement.
    if abs(measuredContentSize.width - width) <= 0.5, measuredContentSize.height > 0 {
      return CGSize(width: width, height: measuredContentSize.height)
    }
    let size = content.systemLayoutSizeFitting(CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
      withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
    return CGSize(width: width, height: max(1, size.height))
  }
}

private extension MarkdownRenderable {
  /// Kinds that grow while an answer is written. Their view takes the new content
  /// in place and keeps its state; other kinds keep a view only when equal.
  func isLaterVersion(of other: MarkdownRenderable) -> Bool {
    guard id == other.id else { return false }
    switch (self, other) {
    case (.codeBlock, .codeBlock), (.table, .table), (.blockQuote, .blockQuote): return true
    default: return false
    }
  }
}

private struct MarkdownRichBlockContent: View {
  let block: MarkdownRenderable?
  let environment: EnvironmentValues?
  let sizeChanged: @MainActor (CGSize) -> Void

  var body: some View {
    if let block, let environment {
      SingleBlockView(renderable: block)
        .environment(\.self, environment)
        .environment(\.markdownIsRichAttachment, true)
        .environment(\.markdownLongPressPreview, nil)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { sizeChanged($0) }
    }
  }
}
#endif
