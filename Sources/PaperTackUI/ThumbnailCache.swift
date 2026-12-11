import CoreGraphics
import Foundation
import PaperTackCore
import PaperTackRender
#if os(iOS)
import UIKit
#endif

/// Rendered page images keyed by page revision, so an edit naturally
/// produces a new entry. Rendering is limited to a few pages at a time so
/// scrolling a 100-page document stays responsive.
///
/// **Memory is bounded twice, least recently used out first:** by count, and
/// by what the pictures cost in memory (`cost`, `byteBudget`). The count
/// alone let a read through a long document keep every page: a full-page
/// picture is megabytes where a thumbnail is a few hundred KB, and 100 pages
/// read left about 520 MB held (Mac build, 2026-12-11). On iOS a memory
/// warning empties it. A view showing a picture holds it itself, so nothing
/// on screen is lost.
@MainActor
final class ThumbnailCache {
    /// The transform is part of the key, not just the revision: the crop
    /// editor renders an uncropped copy of a page with the same revision.
    struct Key: Hashable {
        let page: PageID
        let revision: Int
        let transform: PageTransform
        let pixelSize: Int
        /// The ink editor shows the page without its ink.
        let includesInk: Bool
        let excludedIDs: Set<PageObjectID>
        /// Whether the file's own notes are drawn: they stop being drawn
        /// when they are taken in, which leaves the revision as it was.
        let notesTakenIn: Bool
        /// The layers chosen on screen for the page's PDF (`PDFLayerViews`):
        /// 0 for the file's own, which leaves the revision as it was.
        let layerView: Int

        init(_ page: Page, pixelSize: CGFloat, includesInk: Bool = true, excludingObjectIDs: Set<PageObjectID> = [],
             layerView: Int = 0) {
            self.page = page.id
            revision = page.revision
            transform = page.transform
            self.pixelSize = ThumbnailCache.bucket(pixelSize)
            self.includesInk = includesInk
            excludedIDs = excludingObjectIDs
            notesTakenIn = page.pdfNotesTakenIn
            self.layerView = layerView
        }
    }

    private var images: [Key: CGImage] = [:]
    private var order: [Key] = []
    /// What the kept pictures cost in memory, in bytes (`cost`).
    private(set) var heldBytes = 0
    /// How many pictures are kept.
    var count: Int { order.count }
    static let countLimit = 240
    private let byteLimit: Int
    private let gate = AsyncGate(limit: 4)
    /// Written once in `init` and read once in `deinit`.
    nonisolated(unsafe) private var memoryWarning: NSObjectProtocol?

    init(byteLimit: Int = ThumbnailCache.byteBudget(physicalMemory: ProcessInfo.processInfo.physicalMemory)) {
        self.byteLimit = byteLimit
        #if os(iOS)
        memoryWarning = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.removeAll() }
        }
        #endif
    }

    deinit {
        if let memoryWarning { NotificationCenter.default.removeObserver(memoryWarning) }
    }

    /// What keeping a picture costs: **twice its own bytes.** Every picture
    /// here is made to be shown, and CoreAnimation keeps a copy of a picture
    /// it has shown for as long as the picture lives. Measured after 100
    /// pages (Mac build, 2026-12-11): 195 MB of pictures in this cache, and
    /// the app held 197 MB of raster data and another 201 MB under
    /// CoreAnimation; letting a picture go gave back both.
    nonisolated static func cost(_ image: CGImage) -> Int { 2 * image.bytesPerRow * image.height }

    /// The memory the kept pictures may cost: a thirty-second of the device's
    /// memory, no less than 96 MB and no more than 256 MB. Reckoned from the
    /// sizes pictures are made at, not measured on a device: a page filling
    /// an iPad's screen is about 13 MB (2,048 pixels tall) and one on a
    /// phone about 7 MB (1,536), each costing twice that kept. So the budget
    /// is some ten screens of pages on an iPad with 8 GB or more and about
    /// nine on a 4 GB phone, beside the thumbnails; the count alone allowed
    /// 240 of them, several gigabytes.
    nonisolated static func byteBudget(physicalMemory: UInt64) -> Int {
        let megabyte = 1 << 20
        return min(max(Int(clamping: physicalMemory / 32), 96 * megabyte), 256 * megabyte)
    }

    /// Lets every picture go (a memory warning). Views keep what they show.
    func removeAll() {
        images = [:]
        order = []
        heldBytes = 0
    }

    /// Rounds requested sizes up so small layout changes reuse renders.
    nonisolated static func bucket(_ pixels: CGFloat) -> Int {
        let steps = [96, 160, 256, 384, 512, 768, 1024, 1536, 2048, 3072, 4096]
        return steps.first { CGFloat($0) >= pixels } ?? 4096
    }

    func cached(_ page: Page, pixelSize: CGFloat, includesInk: Bool = true, excludingObjectIDs: Set<PageObjectID> = [],
                layerView: Int = 0) -> CGImage? {
        let key = Key(page, pixelSize: pixelSize, includesInk: includesInk, excludingObjectIDs: excludingObjectIDs,
                      layerView: layerView)
        guard let image = images[key] else { return nil }
        touch(key)
        return image
    }

    func image(for page: Page, pixelSize: CGFloat, includesInk: Bool = true, excludingObjectIDs: Set<PageObjectID> = [],
               layerView: Int = 0, renderer: PageRenderer) async throws -> CGImage {
        let key = Key(page, pixelSize: pixelSize, includesInk: includesInk, excludingObjectIDs: excludingObjectIDs,
                      layerView: layerView)
        if let hit = images[key] {
            touch(key)
            return hit
        }
        await gate.enter()
        let image: CGImage
        do {
            try Task.checkCancellation()
            image = try await renderer.renderThumbnail(page, maxPixelSize: CGFloat(key.pixelSize), includingInk: includesInk,
                                                       excludingObjectIDs: excludingObjectIDs, layerView: layerView)
            await gate.leave()
        } catch {
            await gate.leave()
            throw error
        }
        keep(image, for: key)
        return image
    }

    /// Keeps a picture as the most recently used, then lets the least
    /// recently used go until both bounds hold. The newest is never dropped,
    /// even alone over the budget: it is the one about to be shown.
    func keep(_ image: CGImage, for key: Key) {
        if let old = images[key] { heldBytes -= Self.cost(old) }
        images[key] = image
        heldBytes += Self.cost(image)
        touch(key)
    }

    private func touch(_ key: Key) {
        if let index = order.firstIndex(of: key) { order.remove(at: index) }
        order.append(key)
        while order.count > Self.countLimit || (heldBytes > byteLimit && order.count > 1) {
            drop(order.removeFirst())
        }
    }

    private func drop(_ key: Key) {
        if let image = images.removeValue(forKey: key) { heldBytes -= Self.cost(image) }
    }
}

/// A counting semaphore for async work.
actor AsyncGate {
    private let limit: Int
    private var running = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(limit: Int) {
        self.limit = limit
    }

    func enter() async {
        if running < limit {
            running += 1
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    func leave() {
        if waiters.isEmpty {
            running -= 1
        } else {
            waiters.removeFirst().resume()
        }
    }
}
