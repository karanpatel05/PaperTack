import Foundation
import PaperTackExport

/// A kept file on its way out of the app: a file item's Share or Save, a
/// PDF's attachment, a file in a bulk export, a Wi-Fi Transfer download. For
/// Pro it goes as it is. For a free user a PDF or a picture goes with the
/// PaperTack mark (owner, 2026-12-14: "a free users should not have option
/// to export any document without watermark of papertack"; backups stay
/// clean, and files with no page, such as sound or an archive, go as they
/// are). The marked copy lives as long as this does.
final class OutgoingFile: @unchecked Sendable {
    enum Kind: Equatable, Sendable {
        /// Pro, or a file with no page to carry a mark.
        case asItIs
        /// A free user's PDF or picture, with the mark drawn on.
        case marked
        /// A free user's PDF or picture that cannot be marked as it is (a
        /// PDF that needs a password or is under its author's limits, a
        /// picture the system cannot read): Pro only.
        case needsPro
    }

    let kind: Kind
    /// What to hand out; nil when `needsPro`.
    let url: URL?
    private let directory: URL?

    private init(kind: Kind, url: URL?, directory: URL?) {
        self.kind = kind
        self.url = url
        self.directory = directory
    }

    deinit { if let directory { try? FileManager.default.removeItem(at: directory) } }

    /// The file to hand out for `original`, of type `uti`, going out as
    /// `filename`. `freeMark` is nil for Pro (`Watermark.freeExportMark`).
    static func prepare(_ original: URL, uti: String, filename: String, freeMark: Watermark?) async throws -> OutgoingFile {
        guard let freeMark, MarkedFileCopy.carriesMark(uti: uti) else {
            return OutgoingFile(kind: .asItIs, url: original, directory: nil)
        }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PaperTackMarked-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        do {
            let outcome = try await Task.detached(priority: .userInitiated) {
                try MarkedFileCopy.make(from: original, uti: uti, filename: filename, mark: freeMark, in: directory)
            }.value
            switch outcome {
            case .marked(let url):
                return OutgoingFile(kind: .marked, url: url, directory: directory)
            case .cannotCarryMark:
                try? FileManager.default.removeItem(at: directory)
                return OutgoingFile(kind: .asItIs, url: original, directory: nil)
            case .unmarkable:
                try? FileManager.default.removeItem(at: directory)
                return OutgoingFile(kind: .needsPro, url: nil, directory: nil)
            }
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }
}

/// A free user's PDF or picture that cannot carry the mark, in a selection
/// going out together (bulk export): the whole archive waits for Pro, said
/// in one line (`L10n.exportUnmarkable`).
struct UnmarkableFile: Error {}
