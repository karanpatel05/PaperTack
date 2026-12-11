import CoreGraphics
import Foundation
import PaperTackCore

/// Reads handwriting: the pen strokes someone selected, drawn black on white
/// and given to the same on-device Vision recognizer that reads printed pages.
///
/// Only what the strokes themselves show is read. The page underneath, its
/// filters, crop and rotation play no part: strokes live in the page's
/// upright source space, so how the page is shown cannot change the result.
/// Nothing here is guessed. A stroke Vision cannot read gives no line, and
/// a selection with nothing readable gives no lines at all.
public struct HandwritingRecognizer: Sendable {
    /// A line of writing as read, with where it lies in source space.
    public struct Line: Equatable, Sendable {
        /// A word of the line, where Vision could box it. A word it would not
        /// box is left out rather than given an invented box.
        public struct Word: Equatable, Sendable {
            public let text: String
            public let bounds: CGRect

            public init(text: String, bounds: CGRect) {
                self.text = text
                self.bounds = bounds
            }
        }

        public let text: String
        public let confidence: Double
        public let bounds: CGRect
        public let words: [Word]

        public init(text: String, confidence: Double, bounds: CGRect, words: [Word] = []) {
            self.text = text
            self.confidence = confidence
            self.bounds = bounds
            self.words = words
        }
    }

    /// Stored with each kept reading. Change it whenever what Vision is shown
    /// changes (`pixelsPerPoint`, `margin`, how strokes are drawn), so pages
    /// read the old way are read again.
    /// `.2` (2026-11-21) keeps each line's word boxes, so Find can highlight a
    /// handwritten word; pages read by `.1` are read again.
    public static let engineVersion = "vision.handwriting.2"

    /// The languages it reads in, as asked.
    public var languages: [String] { recognizer.languages }

    /// Room left around the writing, as a share of its height: Vision misses
    /// letters that touch the edge of the picture.
    static let margin: CGFloat = 0.35
    /// How many pixels a source point is drawn at. Writing a few points high
    /// on a page would otherwise come out too small for Vision to read.
    static let pixelsPerPoint: CGFloat = 3
    /// The longest side of the picture, so a whole page of writing does not
    /// make an image Vision struggles with.
    static let maximumSide: CGFloat = 4096
    /// The sizes the writing is shown to Vision at, in turn, until one is
    /// read: `pixelsPerPoint` first, then smaller, then larger.
    ///
    /// On the iPadOS 27.0 simulator Vision returns nothing at all for some
    /// pictures of plain writing and reads the same writing a size up or
    /// down: the word "hello" at 3 pixels a point gave no observation, and
    /// was read with full confidence at 2, 4 and 6 (2026-12-10; on iOS 26.5
    /// every size was read). A reader was told "No words could be read". So
    /// a picture that gives nothing is looked at again. A later look's words
    /// pass the same checks as the first's; nothing is lowered for them.
    static let looks: [CGFloat] = [pixelsPerPoint, 2, 4]

    private let recognizer: TextRecognizer
    /// What reads a picture: Vision, or a stand-in under test.
    private let read: @Sendable (CGImage, TextRecognizer.Priority) async throws -> [RecognizedLine]

    public init(languages: [String] = TextRecognizer.preferredLanguages) {
        let recognizer = TextRecognizer(languages: languages)
        self.recognizer = recognizer
        read = { image, priority in try await recognizer.recognizeOnADedicatedThread(image, priority: priority) }
        #if DEBUG
        debugLog = Self.debugLogInContainer
        #endif
    }

    /// For tests: `read` stands in for Vision, so what the recognizer does
    /// with an empty answer can be told apart from what Vision reads.
    init(languages: [String] = TextRecognizer.preferredLanguages,
         read: @escaping @Sendable (CGImage, TextRecognizer.Priority) async throws -> [RecognizedLine]) {
        recognizer = TextRecognizer(languages: languages)
        self.read = read
        #if DEBUG
        debugLog = nil
        #endif
    }

    #if DEBUG
    // MARK: - What each look read (DEBUG builds only)

    /// DEBUG builds only; none of this is compiled into a Release build.
    ///
    /// Every reading appends one line to a file: the time, how many pen
    /// strokes, then each look in the order tried, with its size in pixels a
    /// point and what it read or that it read nothing, and which look's
    /// words were used. It is how a real iPad answers whether Vision there
    /// misses writing at one size and reads it at another, as the iPadOS
    /// 27.0 simulator did (the owner, 2026-12-11: "Debug hook in the app").
    ///
    /// **The file holds what the reader wrote.** That is why it exists only
    /// in DEBUG builds, for test devices, and is written nowhere but the
    /// app's own data container: `Library/Caches/PaperTackDebug/
    /// handwriting-looks.log`, which `devicectl device copy from` can fetch
    /// and which no backup carries. Nil where the app has no container of
    /// its own (a Mac build with no sandbox): nothing is written there.
    static var debugLogInContainer: URL? {
        #if os(macOS)
        guard ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil else { return nil }
        #endif
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("PaperTackDebug", isDirectory: true)
            .appendingPathComponent("handwriting-looks.log")
    }

    /// Where this recognizer's lines go; nil writes none.
    private let debugLog: URL?

    /// For tests: a stand-in for Vision, and a file for the lines.
    init(languages: [String] = TextRecognizer.preferredLanguages, debugLog: URL?,
         read: @escaping @Sendable (CGImage, TextRecognizer.Priority) async throws -> [RecognizedLine]) {
        recognizer = TextRecognizer(languages: languages)
        self.read = read
        self.debugLog = debugLog
    }

    private static let debugLock = NSLock()

    /// A look's size as the line writes it: "3", "2", "4".
    static func debugName(_ size: CGFloat) -> String {
        size == size.rounded() ? String(Int(size)) : String(Double(size))
    }

    /// One line for one reading. `used` is the size of the look whose words
    /// were returned, nil when none was.
    private func debugNote(strokes: Int, looked: [String], used: CGFloat?) {
        guard let debugLog else { return }
        let line = ([ISO8601DateFormatter().string(from: Date()), "strokes \(strokes)"] + looked
            + ["used: " + (used.map { "look \(Self.debugName($0)) px/pt" } ?? "none")]).joined(separator: " | ")
        Self.debugLock.lock()
        defer { Self.debugLock.unlock() }
        try? FileManager.default.createDirectory(at: debugLog.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = Data((line + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: debugLog) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: debugLog, options: .atomic)
        }
    }
    #endif

    /// The strokes that are writing: pen ink. A highlighter's mark is colour
    /// laid over the page, not letters.
    public static func writing(in strokes: [InkStroke]) -> [InkStroke] {
        strokes.filter { $0.tool == .pen && !$0.points.isEmpty }
    }

    /// The box the strokes cover in source space, their widths included.
    public static func bounds(of strokes: [InkStroke]) -> CGRect? {
        var box: CGRect?
        for stroke in strokes {
            for point in stroke.points {
                let half = stroke.width(at: point) / 2
                let dot = CGRect(x: point.x - half, y: point.y - half, width: half * 2, height: half * 2)
                box = box?.union(dot) ?? dot
            }
        }
        return box
    }

    /// The pen strokes drawn black on white, and the part of the page the
    /// picture covers (source space). Nil when there is no writing. This is
    /// the picture of the first look, and the one the sheet shows.
    public static func picture(of strokes: [InkStroke]) -> (image: CGImage, covers: CGRect)? {
        picture(of: strokes, pixelsPerPoint: pixelsPerPoint)
    }

    /// The same picture at another size. `pixelsPerPoint` is the size asked
    /// for; a large selection is drawn smaller, within `maximumSide`.
    static func picture(of strokes: [InkStroke], pixelsPerPoint: CGFloat) -> (image: CGImage, covers: CGRect)? {
        let pen = writing(in: strokes)
        guard let ink = bounds(of: pen) else { return nil }
        let pad = max(ink.height, 12) * margin
        let covers = ink.insetBy(dx: -pad, dy: -pad)
        let scale = min(pixelsPerPoint, maximumSide / max(covers.width, covers.height))
        let width = Int((covers.width * scale).rounded(.up)), height = Int((covers.height * scale).rounded(.up))
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // Source space has its origin at the top left, the bitmap at the
        // bottom left: one flip, here, and nowhere else.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -covers.minX, y: -covers.minY)
        for stroke in pen {
            var black = stroke
            black.color = .black
            PageRenderer.drawInk(black, in: context)
        }
        guard let image = context.makeImage() else { return nil }
        return (image, covers)
    }

    /// Reads the pen strokes among `strokes`, top line first. Empty when there
    /// is no writing or nothing in it Vision can read at any of `looks`.
    /// `priority` as for `TextRecognizer`: `.someoneIsWaiting` for Convert to
    /// Text.
    public func recognize(_ strokes: [InkStroke],
                          priority: TextRecognizer.Priority = .background) async throws -> [Line] {
        // A large selection comes out the same picture at two sizes asked
        // for, within `maximumSide`: not looked at twice.
        var seen: [CGSize] = []
        #if DEBUG
        // What each look read, for `debugNote`: nothing here changes what
        // is returned.
        let pen = Self.writing(in: strokes).count
        var looked: [String] = []
        #endif
        for size in Self.looks {
            guard let picture = Self.picture(of: strokes, pixelsPerPoint: size) else {
                #if DEBUG
                debugNote(strokes: pen, looked: looked + ["no writing to draw"], used: nil)
                #endif
                return []
            }
            let pixels = CGSize(width: picture.image.width, height: picture.image.height)
            guard !seen.contains(pixels) else {
                #if DEBUG
                looked.append("look \(Self.debugName(size)) px/pt: the same picture as an earlier look, not read again")
                #endif
                continue
            }
            seen.append(pixels)
            let answer: [RecognizedLine]
            do {
                answer = try await read(picture.image, priority)
            } catch {
                #if DEBUG
                debugNote(strokes: pen, looked: looked + ["look \(Self.debugName(size)) px/pt: failed, \(error)"], used: nil)
                #endif
                throw error
            }
            let lines = Self.lines(answer, covers: picture.covers)
            #if DEBUG
            looked.append("look \(Self.debugName(size)) px/pt: " + (lines.isEmpty ? "nothing (Vision gave \(answer.count))"
                : lines.map { "\"" + $0.text.replacingOccurrences(of: "\n", with: " ") + "\"" }.joined(separator: " / ")))
            #endif
            if !lines.isEmpty {
                #if DEBUG
                debugNote(strokes: pen, looked: looked, used: size)
                #endif
                return lines
            }
        }
        #if DEBUG
        debugNote(strokes: pen, looked: looked, used: nil)
        #endif
        return []
    }

    /// What Vision read in a picture, as lines in source space: the same
    /// checks whichever look they come from.
    static func lines(_ lines: [RecognizedLine], covers: CGRect) -> [Line] {
        // `TextRecognizer` already gives boxes with a top-left origin, as
        // shares of the picture: back to source space with no further flip.
        func source(_ box: NormalizedRect) -> CGRect {
            CGRect(x: covers.minX + box.x * covers.width, y: covers.minY + box.y * covers.height,
                   width: box.width * covers.width, height: box.height * covers.height)
        }
        return lines.compactMap { line in
            let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return Line(text: text, confidence: line.confidence, bounds: source(line.box),
                        words: line.words.map { Line.Word(text: $0.text, bounds: source($0.box)) })
        }
    }
}
