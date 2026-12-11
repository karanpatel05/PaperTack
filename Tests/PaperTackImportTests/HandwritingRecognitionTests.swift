import CoreGraphics
import Foundation
import Testing
import PaperTackCore
@testable import PaperTackRender
// In the package the writing comes from the test-support module; in the
// iOS app's canvas test target the file is compiled in alongside this one.
#if canImport(PaperTackTestSupport)
import PaperTackTestSupport
#endif

/// Handwriting read by on-device Vision. The writing is synthetic: printed
/// single-stroke letters with a wobble (`SyntheticHandwriting`), not anyone's
/// real hand, and no Apple Pencil was involved. What passes here says that
/// this kind of writing is read, and that nothing is made up when it is not.
@Suite struct HandwritingRecognitionTests {
    /// `text` as pen strokes, the way the editor stores them: source points,
    /// a top-left origin, a width that varies a little along each stroke.
    static func ink(_ text: String, size: CGFloat = 18, width: Double = 2.2, tool: InkStroke.Tool = .pen,
                    origin: CGPoint = CGPoint(x: 60, y: 140), seed: UInt64 = 1) throws -> [InkStroke] {
        try SyntheticHandwriting.strokes(text, origin: origin, size: size, seed: seed).map { path in
            InkStroke(tool: tool, color: RGBAColor(red: 0.1, green: 0.15, blue: 0.55), width: width,
                      points: path.enumerated().map { index, point in
                          InkPoint(x: point.x, y: point.y, widthScale: 0.85 + Double(index * 7 % 10) * 0.03,
                                   time: Double(index) * 0.012)
                      })
        }
    }

    static func read(_ strokes: [InkStroke], languages: [String] = TextRecognizer.preferredLanguages)
        async throws -> [HandwritingRecognizer.Line] {
        try await HandwritingRecognizer(languages: languages).recognize(strokes)
    }

    static func texts(_ lines: [HandwritingRecognizer.Line]) -> [String] { lines.map { $0.text } }

    /// Letters, spaces and case aside: what was written.
    static func letters(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter }
    }

    @Test func aWrittenWordIsRead() async throws {
        let lines = try await Self.read(try Self.ink("hello"))
        #expect(lines.count == 1)
        #expect(Self.letters(lines.first?.text ?? "") == "hello", "read \(Self.texts(lines))")
    }

    @Test func twoLinesAreReadTopFirst() async throws {
        let lines = try await Self.read(try Self.ink("send notes\nplan lunch"))
        #expect(lines.map { Self.letters($0.text) } == ["sendnotes", "planlunch"], "read \(Self.texts(lines))")
        if lines.count == 2 { #expect(lines[0].bounds.maxY <= lines[1].bounds.minY + 1, "the first line is above") }
    }

    /// The box a line comes back with lies over the strokes it was read from,
    /// in source space: the one flip in `picture` and the one in
    /// `TextRecognizer` cancel out.
    @Test func aLinesBoxCoversItsStrokes() async throws {
        let strokes = try Self.ink("hello", origin: CGPoint(x: 210, y: 430))
        let ink = try #require(HandwritingRecognizer.bounds(of: strokes))
        let line = try #require(try await Self.read(strokes).first)
        #expect(line.bounds.intersects(ink))
        #expect(abs(line.bounds.midX - ink.midX) < ink.width * 0.25, "\(line.bounds) against \(ink)")
        #expect(abs(line.bounds.midY - ink.midY) < ink.height * 0.5, "\(line.bounds) against \(ink)")
    }

    @Test func smallAndLargeWritingAreBothRead() async throws {
        for size in [9.0, 40.0] {
            let lines = try await Self.read(try Self.ink("notes", size: size, width: size / 8))
            #expect(Self.letters(lines.first?.text ?? "") == "notes", "at \(size) points read \(Self.texts(lines))")
        }
    }

    @Test func noStrokesReadNothing() async throws {
        #expect(try await Self.read([]).isEmpty)
        #expect(HandwritingRecognizer.picture(of: []) == nil)
    }

    /// A highlighter stroke is colour over the page, not writing: a word
    /// written with one is not read, and does not disturb pen writing beside it.
    @Test func highlighterInkIsNotRead() async throws {
        #expect(try await Self.read(try Self.ink("hello", width: 14, tool: .highlighter)).isEmpty)
        let both = try Self.ink("hello") + Self.ink("plan", width: 14, tool: .highlighter, origin: CGPoint(x: 60, y: 260))
        let lines = try await Self.read(both)
        #expect(lines.map { Self.letters($0.text) } == ["hello"], "read \(Self.texts(lines))")
    }

    /// Scribbles are not words. Whatever Vision makes of a tangle, it must not
    /// come back as confident text.
    @Test func aScribbleIsNotReadAsAWord() async throws {
        var wobble = SyntheticHandwriting.Wobble(seed: 7)
        let tangle = (0..<6).map { _ in
            InkStroke(tool: .pen, color: .black, width: 2.5, points: (0..<40).map { i in
                InkPoint(x: 200 + Double(i) * 3 + wobble.next(30), y: 300 + wobble.next(40))
            })
        }
        let lines = try await Self.read(tangle)
        #expect(lines.allSatisfy { Self.letters($0.text).count < 4 }, "read \(Self.texts(lines))")
    }

    // MARK: - Looking again

    /// A stand-in for Vision: it records the size of each picture it is
    /// shown and answers each look in turn from `answers` (nothing once they
    /// run out).
    final class Looks: @unchecked Sendable {
        private let lock = NSLock()
        private var shown: [CGSize] = []
        private var answers: [[RecognizedLine]]

        init(_ answers: [[RecognizedLine]]) { self.answers = answers }

        var sizes: [CGSize] { lock.withLock { shown } }

        func look(at image: CGImage) -> [RecognizedLine] {
            lock.withLock {
                shown.append(CGSize(width: image.width, height: image.height))
                return answers.isEmpty ? [] : answers.removeFirst()
            }
        }

        var recognizer: HandwritingRecognizer {
            HandwritingRecognizer { [self] image, _ in look(at: image) }
        }

        #if DEBUG
        /// The same, writing what each look read to `log`.
        func recognizer(writingTo log: URL) -> HandwritingRecognizer {
            HandwritingRecognizer(debugLog: log) { [self] image, _ in look(at: image) }
        }
        #endif
    }

    #if DEBUG
    /// DEBUG builds write one line per reading, saying what each look read
    /// and which was used (the owner, 2026-12-11: "Debug hook in the app",
    /// for the iPad on iPadOS 27). The line says what happened, and what is
    /// returned is what it was without the file.
    @Test func aDebugBuildWritesWhatEachLookRead() async throws {
        let log = FileManager.default.temporaryDirectory
            .appendingPathComponent("handwriting-looks-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("PaperTackDebug/handwriting-looks.log")
        defer { try? FileManager.default.removeItem(at: log.deletingLastPathComponent().deletingLastPathComponent()) }
        let strokes = try Self.ink("hello")
        // After the time: the strokes, each look tried, the look used.
        func lines() throws -> [[String]] {
            try String(contentsOf: log, encoding: .utf8).split(separator: "\n").map { line in
                Array(line.components(separatedBy: " | ").dropFirst())
            }
        }
        // The first look reads.
        let first = try await Looks([[Self.line("hello")]]).recognizer(writingTo: log).recognize(strokes)
        #expect(Self.texts(first) == ["hello"])
        // The first reads nothing, the second reads.
        let second = try await Looks([[], [Self.line("hello")]]).recognizer(writingTo: log).recognize(strokes)
        #expect(Self.texts(second) == ["hello"])
        // All three read nothing.
        let none = try await Looks([]).recognizer(writingTo: log).recognize(strokes)
        #expect(none.isEmpty)
        // A blank answer is nothing too, and the line says Vision gave one.
        let blank = try await Looks([[Self.line("   ")], [Self.line("hello")]]).recognizer(writingTo: log).recognize(strokes)
        #expect(Self.texts(blank) == ["hello"])
        // Nothing to draw: no look at all.
        let empty = try await Looks([]).recognizer(writingTo: log).recognize([])
        #expect(empty.isEmpty)

        let written = try lines()
        let pen = "strokes \(HandwritingRecognizer.writing(in: strokes).count)"
        #expect(written.count == 5)
        #expect(written[0] == [pen, "look 3 px/pt: \"hello\"", "used: look 3 px/pt"])
        #expect(written[1] == [pen, "look 3 px/pt: nothing (Vision gave 0)", "look 2 px/pt: \"hello\"", "used: look 2 px/pt"])
        #expect(written[2] == [pen, "look 3 px/pt: nothing (Vision gave 0)", "look 2 px/pt: nothing (Vision gave 0)",
                               "look 4 px/pt: nothing (Vision gave 0)", "used: none"])
        #expect(written[3] == [pen, "look 3 px/pt: nothing (Vision gave 1)", "look 2 px/pt: \"hello\"", "used: look 2 px/pt"])
        #expect(written[4] == ["strokes 0", "no writing to draw", "used: none"])
        // Each line starts with its time.
        let raw = try String(contentsOf: log, encoding: .utf8)
        #expect(raw.split(separator: "\n").allSatisfy { ISO8601DateFormatter().date(from: String($0.prefix(20))) != nil })
        // With no file named, none is written: the tests' other recognizers,
        // and a Mac build with no sandbox.
        #expect(try await Looks([[Self.line("hello")]]).recognizer.recognize(strokes).count == 1)
        #expect(try lines().count == 5)
    }
    #endif

    static func line(_ text: String, confidence: Double = 1) -> RecognizedLine {
        RecognizedLine(text: text, box: .exact(x: 0.2, y: 0.25, width: 0.6, height: 0.5), confidence: confidence, words: [])
    }

    static func size(of strokes: [InkStroke], at pixelsPerPoint: CGFloat) throws -> CGSize {
        let picture = try #require(HandwritingRecognizer.picture(of: strokes, pixelsPerPoint: pixelsPerPoint))
        return CGSize(width: picture.image.width, height: picture.image.height)
    }

    /// On the iPadOS 27.0 simulator Vision gave nothing for "hello" at 3
    /// pixels a point and read it at 2 and at 4 (2026-12-10): a picture that
    /// gives nothing is shown again, smaller, then larger.
    @Test func writingThatGivesNothingIsLookedAtAgain() async throws {
        let strokes = try Self.ink("hello", size: 26, width: 3)
        let looks = Looks([[], [Self.line("hello")]])
        let lines = try await looks.recognizer.recognize(strokes)
        #expect(Self.texts(lines) == ["hello"])
        let asked = try Self.size(of: strokes, at: 3), smaller = try Self.size(of: strokes, at: 2)
        #expect(looks.sizes == [asked, smaller])
        #expect(smaller.width < asked.width)
    }

    @Test func theThirdLookIsLargerAndTheLast() async throws {
        let strokes = try Self.ink("hello", size: 26, width: 3)
        let third = Looks([[], [], [Self.line("hello")]])
        let lines = try await third.recognizer.recognize(strokes)
        #expect(Self.texts(lines) == ["hello"])
        let asked = try Self.size(of: strokes, at: 3), smaller = try Self.size(of: strokes, at: 2), larger = try Self.size(of: strokes, at: 4)
        #expect(third.sizes == [asked, smaller, larger])
        // Nothing at any size: nothing is read, and nothing is made up.
        let never = Looks([])
        let nothing = try await never.recognizer.recognize(strokes)
        #expect(nothing.isEmpty)
        #expect(never.sizes.count == 3)
    }

    @Test func writingReadAtOnceIsNotLookedAtAgain() async throws {
        let looks = Looks([[Self.line("hello")], [Self.line("other")]])
        let lines = try await looks.recognizer.recognize(try Self.ink("hello"))
        #expect(Self.texts(lines) == ["hello"])
        #expect(looks.sizes.count == 1)
        // No writing: no look at all.
        let none = Looks([[Self.line("hello")]])
        let nothing = try await none.recognizer.recognize([])
        #expect(nothing.isEmpty)
        #expect(none.sizes.isEmpty)
    }

    /// A later look's words pass the same checks as the first's and lie
    /// where the strokes are: an answer that is only spaces is no reading,
    /// and a box is a share of the same part of the page at every size.
    @Test func aLaterLookIsHeldToTheSameChecks() async throws {
        let strokes = try Self.ink("hello", size: 26, width: 3)
        let blank = Looks([[], [Self.line("   ")], [Self.line(" hello ")]])
        let lines = try await blank.recognizer.recognize(strokes)
        #expect(Self.texts(lines) == ["hello"])
        #expect(blank.sizes.count == 3)
        let first = try await Looks([[Self.line("hello")]]).recognizer.recognize(strokes)
        #expect(lines.map(\.bounds) == first.map(\.bounds), "the same place whichever look read it")
        let ink = try #require(HandwritingRecognizer.bounds(of: strokes))
        #expect(lines.allSatisfy { $0.bounds.intersects(ink) })
    }

    /// A selection so wide that it is drawn smaller than asked comes out
    /// the same picture at 3 and at 4 pixels a point: it is shown once.
    @Test func aPictureIsNotShownTwiceAtTheSameSize() async throws {
        let wide = try Self.ink("hello", origin: CGPoint(x: 20, y: 140)) + Self.ink("hello", origin: CGPoint(x: 1900, y: 140))
        let asked = try Self.size(of: wide, at: 3), smaller = try Self.size(of: wide, at: 2), larger = try Self.size(of: wide, at: 4)
        #expect(asked == larger)
        let looks = Looks([])
        let nothing = try await looks.recognizer.recognize(wide)
        #expect(nothing.isEmpty)
        #expect(looks.sizes == [asked, smaller])
    }

    /// What the extra looks cost, with Vision itself: a page covered in
    /// scribbles, which has no words and so gets all three looks, and a
    /// single small scribble. Printed, not judged.
    @Test func whatThreeLooksCost() async throws {
        var wobble = SyntheticHandwriting.Wobble(seed: 11)
        func tangles(_ count: Int, across page: CGSize) -> [InkStroke] {
            (0..<count).map { index in
                let x = 40 + Double(index % 6) * (page.width - 120) / 5, y = 60 + Double(index / 6) * (page.height - 140) / 7
                return InkStroke(tool: .pen, color: .black, width: 2.5, points: (0..<40).map { i in
                    InkPoint(x: x + Double(i) * 1.6 + wobble.next(24), y: y + wobble.next(30))
                })
            }
        }
        let recognizer = TextRecognizer()
        // One look that is not timed: Vision's first call loads its model.
        let first = try #require(HandwritingRecognizer.picture(of: try Self.ink("hello")))
        _ = try await recognizer.recognizeOnADedicatedThread(first.image, priority: .someoneIsWaiting)
        for (name, strokes) in [("a page of scribbles, 48 tangles over 600 by 800 points", tangles(48, across: CGSize(width: 600, height: 800))),
                                ("one scribble", tangles(1, across: CGSize(width: 600, height: 800)))] {
            var seconds: [Double] = [], read: [Int] = []
            for size in HandwritingRecognizer.looks {
                let picture = try #require(HandwritingRecognizer.picture(of: strokes, pixelsPerPoint: size))
                let start = ContinuousClock.now
                let lines = try await recognizer.recognizeOnADedicatedThread(picture.image, priority: .someoneIsWaiting)
                let took = ContinuousClock.now - start
                seconds.append(Double(took.components.seconds) + Double(took.components.attoseconds) / 1e18)
                read.append(HandwritingRecognizer.lines(lines, covers: picture.covers).count)
            }
            let each = zip(HandwritingRecognizer.looks, seconds).map { "\(Int($0)) px/pt \(String(format: "%.2f", $1)) s" }.joined(separator: ", ")
            print("HANDWRITING LOOKS | \(name) | one look \(String(format: "%.2f", seconds[0])) s | three looks "
                  + "\(String(format: "%.2f", seconds.reduce(0, +))) s | \(each) | lines read at each: \(read)")
        }
    }

    /// The picture Vision is shown: black writing on white, the writing's
    /// colour and the page beneath left out.
    @Test func thePictureIsBlackOnWhite() throws {
        let strokes = try Self.ink("hi")
        let picture = try #require(HandwritingRecognizer.picture(of: strokes))
        let ink = try #require(HandwritingRecognizer.bounds(of: strokes))
        #expect(picture.covers.contains(ink))
        #expect(picture.image.width == Int((picture.covers.width * HandwritingRecognizer.pixelsPerPoint).rounded(.up)))
        let gray = try #require(picture.image.dataProvider?.data as Data?)
        let values = Set(gray)
        #expect(values.contains(255) && values.contains(where: { $0 < 40 }), "white paper and dark ink")
    }

    /// Accented writing in French and Spanish. Vision reads handwriting less
    /// well than print, and accents least of all, so this records what it
    /// does: the letters must be read, and an accent dropped is said, not
    /// hidden.
    @Test func accentedWritingInFrenchAndSpanish() async throws {
        for (language, word) in [("fr-FR", "café"), ("es-ES", "año")] {
            let lines = try await Self.read(try Self.ink(word), languages: [language])
            let read = lines.first?.text ?? ""
            let bare = { (s: String) in s.folding(options: .diacriticInsensitive, locale: nil).lowercased().filter(\.isLetter) }
            #expect(bare(read) == bare(word), "\(language): read \(Self.texts(lines))")
            print("HANDWRITING-ACCENTS \(language) wrote \(word) read \(read)")
        }
    }
}
