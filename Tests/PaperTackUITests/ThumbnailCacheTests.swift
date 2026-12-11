import CoreGraphics
import Foundation
import Testing
import PaperTackCore
import PaperTackStore
import PaperTackTestSupport
@testable import PaperTackUI

/// The page-picture cache is bounded by what it holds in bytes as well as by
/// count: a full-page picture is megabytes, a thumbnail kilobytes, and
/// reading through 100 pages of a long document left about 520 MB held when
/// only the count (240) was bounded (measured on the Mac build, 2026-12-11).
@MainActor @Suite struct ThumbnailCacheTests {
    /// One page to key pictures by; `layerView` makes as many keys as a test needs.
    private func page() async throws -> Page {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PaperTackCache-\(UUID())")
        let store = try LibraryStore(directory: root)
        let asset = try store.assets.store(SyntheticDocuments.textPDF(pages: ["One"]), kind: .pdf, originalFilename: nil)
        let item = try await store.createItem(kind: .document, name: "Paper", pages: [
            .init(sourceSize: CGSize(width: 612, height: 792), content: .pdfPage(asset.id, index: 0)),
        ], assets: [asset])
        return try #require(try await store.pages(of: item.id).first)
    }

    /// A picture of `side` × `side` pixels, four bytes each.
    private func picture(_ side: Int) throws -> CGImage {
        let context = try #require(CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                             space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        return try #require(context.makeImage())
    }

    /// Twice its bytes: the picture, and the copy kept for showing it.
    @Test func aPictureCostsTwiceItsBytes() throws {
        #expect(ThumbnailCache.cost(try picture(100)) == 80_000)
    }

    @Test func overTheByteBudgetTheLeastRecentlyUsedGoesFirst() async throws {
        let page = try await page()
        let cache = ThumbnailCache(byteLimit: 200_000)
        cache.keep(try picture(100), for: .init(page, pixelSize: 96, layerView: 1))
        cache.keep(try picture(100), for: .init(page, pixelSize: 96, layerView: 2))
        #expect(cache.heldBytes == 160_000)
        // The first is looked at again, so the second is now the least recently used.
        #expect(cache.cached(page, pixelSize: 96, layerView: 1) != nil)
        cache.keep(try picture(100), for: .init(page, pixelSize: 96, layerView: 3))
        #expect(cache.cached(page, pixelSize: 96, layerView: 2) == nil, "the least recently used picture stayed")
        #expect(cache.cached(page, pixelSize: 96, layerView: 1) != nil, "the picture just looked at went")
        #expect(cache.cached(page, pixelSize: 96, layerView: 3) != nil, "the newest picture went")
        #expect(cache.heldBytes == 160_000)
    }

    @Test func manyLargePicturesStayWithinTheBudget() async throws {
        let page = try await page()
        let cache = ThumbnailCache(byteLimit: 2_000_000)
        for view in 1...100 { cache.keep(try picture(200), for: .init(page, pixelSize: 256, layerView: view)) }
        #expect(cache.heldBytes <= 2_000_000, "100 pictures costing 320,000 bytes each are all held")
        #expect(cache.heldBytes >= 1_600_000, "the budget is not being used")
        #expect(cache.cached(page, pixelSize: 256, layerView: 100) != nil)
        #expect(cache.cached(page, pixelSize: 256, layerView: 1) == nil)
    }

    @Test func aPictureLargerThanTheBudgetIsStillKeptAlone() async throws {
        let page = try await page()
        let cache = ThumbnailCache(byteLimit: 10_000)
        cache.keep(try picture(100), for: .init(page, pixelSize: 96, layerView: 1))
        cache.keep(try picture(100), for: .init(page, pixelSize: 96, layerView: 2))
        #expect(cache.cached(page, pixelSize: 96, layerView: 2) != nil, "the picture on screen was dropped at once")
        #expect(cache.cached(page, pixelSize: 96, layerView: 1) == nil)
        #expect(cache.heldBytes == 80_000)
    }

    @Test func theCountIsStillBounded() async throws {
        let page = try await page()
        let cache = ThumbnailCache(byteLimit: 1 << 30)
        let small = try picture(2)
        for view in 1...(ThumbnailCache.countLimit + 10) { cache.keep(small, for: .init(page, pixelSize: 96, layerView: view)) }
        #expect(cache.count == ThumbnailCache.countLimit)
        #expect(cache.cached(page, pixelSize: 96, layerView: 1) == nil)
    }

    @Test func keepingTheSamePictureAgainDoesNotCountItTwice() async throws {
        let page = try await page()
        let cache = ThumbnailCache(byteLimit: 1_000_000)
        cache.keep(try picture(100), for: .init(page, pixelSize: 96, layerView: 1))
        cache.keep(try picture(100), for: .init(page, pixelSize: 96, layerView: 1))
        #expect(cache.heldBytes == 80_000)
        #expect(cache.count == 1)
    }

    @Test func emptyingLetsEverythingGo() async throws {
        let page = try await page()
        let cache = ThumbnailCache(byteLimit: 1_000_000)
        cache.keep(try picture(100), for: .init(page, pixelSize: 96, layerView: 1))
        cache.removeAll()
        #expect(cache.heldBytes == 0)
        #expect(cache.count == 0)
        #expect(cache.cached(page, pixelSize: 96, layerView: 1) == nil)
    }

    @Test func theBudgetFollowsTheDevicesMemory() {
        let megabyte = 1 << 20
        #expect(ThumbnailCache.byteBudget(physicalMemory: 2 << 30) == 96 * megabyte, "a small device keeps the floor")
        #expect(ThumbnailCache.byteBudget(physicalMemory: 4 << 30) == 128 * megabyte)
        #expect(ThumbnailCache.byteBudget(physicalMemory: 8 << 30) == 256 * megabyte)
        #expect(ThumbnailCache.byteBudget(physicalMemory: 64 << 30) == 256 * megabyte, "a large Mac keeps the ceiling")
    }
}
