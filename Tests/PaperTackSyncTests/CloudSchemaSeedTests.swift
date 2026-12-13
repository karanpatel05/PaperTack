import CloudKit
import Foundation
import Testing
import PaperTackCore
@testable import PaperTackStore
@testable import PaperTackSync

/// The records the sync lab saves to make the Development schema complete
/// before it is deployed to Production (PM, 2026-12-12). Production never
/// makes a type or a field on a save, and never drops or changes one once
/// deployed: so every type and every field must be there, each of the kind
/// and with the encryption the app writes.
@MainActor
@Suite struct CloudSchemaSeedTests {
    private let zone = CKRecordZone.ID(zoneName: "PaperTackSchemaSeed", ownerName: CKCurrentUserDefaultName)

    private func seed() throws -> (records: [CKRecord], directory: URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("CloudSchemaSeedTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return (try CloudSchemaSeed.records(in: zone, temporaryDirectory: directory), directory)
    }

    private static func filled(_ record: CKRecord) -> Set<String> {
        Set(record.allKeys()).union(record.encryptedValues.allKeys())
    }

    /// Every type the app saves, and every field of each, in the seed's own
    /// zone: a field that is only ever nil in Development is never made.
    @Test func everyTypeAndEveryFieldIsFilled() throws {
        let (records, directory) = try seed()
        defer { try? FileManager.default.removeItem(at: directory) }
        #expect(!records.isEmpty)
        #expect(records.allSatisfy { $0.recordID.zoneID == zone }, "a record outside the throwaway zone")
        let byType = Dictionary(grouping: records, by: \.recordType)
        #expect(Set(byType.keys) == Set(SyncRecordType.allCases.map(CloudSchema.recordType) + [CloudSchema.originalType]))
        for type in SyncRecordType.allCases {
            let name = CloudSchema.recordType(type)
            var expected = Set(CloudSchema.fields(type))
            for field in expected where CloudSchema.spillingFields.contains(field) { expected.insert(CloudSchema.spillField(field)) }
            let filled = (byType[name] ?? []).reduce(into: Set<String>()) { $0.formUnion(Self.filled($1)) }
            #expect(filled == expected, "\(name): missing \(expected.subtracting(filled).sorted()), not the app's \(filled.subtracting(expected).sorted())")
        }
        let original = try #require(byType[CloudSchema.originalType]?.first)
        #expect(Self.filled(original) == [CloudSchema.originalFileField, CloudSchema.originalBytesField])
        #expect(original[CloudSchema.originalFileField] is CKAsset)
        #expect((original[CloudSchema.originalBytesField] as? Int64) != nil)
    }

    /// What a person writes or names goes through `encryptedValues`, as the
    /// app sends it, and nothing else does: encryption cannot be changed for
    /// a field once it is in Production.
    @Test func theEncryptedFieldsAreTheAppsEncryptedFields() throws {
        let (records, directory) = try seed()
        defer { try? FileManager.default.removeItem(at: directory) }
        #expect(!records.isEmpty)
        for record in records {
            let encrypted = Set(record.encryptedValues.allKeys())
            let plain = Set(record.allKeys()).subtracting(encrypted)
            #expect(encrypted.isSubset(of: CloudSchema.encryptedFields), "\(record.recordType): \(encrypted.subtracting(CloudSchema.encryptedFields).sorted())")
            #expect(plain.isDisjoint(with: CloudSchema.encryptedFields), "\(record.recordType): \(plain.intersection(CloudSchema.encryptedFields).sorted())")
        }
    }

    /// A mark's payload and a signature's strokes past the size limit travel
    /// as a file; that is the only way their `…File` fields are made.
    @Test func largeTextTravelsAsAFile() throws {
        let (records, directory) = try seed()
        defer { try? FileManager.default.removeItem(at: directory) }
        for (type, field) in [(SyncRecordType.object, "payload"), (.signature, "strokes")] {
            let assets = records.filter { $0.recordType == CloudSchema.recordType(type) }
                .compactMap { $0[CloudSchema.spillField(field)] as? CKAsset }
            #expect(assets.count == 1, "\(CloudSchema.recordType(type)): \(assets.count) files")
            let url = try #require(assets.first?.fileURL)
            #expect(try Data(contentsOf: url).count > CloudSchema.spillThreshold)
        }
    }

    /// Each value is of the kind the store writes for that field: an INT64
    /// made as a DOUBLE in Development would refuse every such save once in
    /// Production. Checked against what a library really sends, for every
    /// field the calls below fill in.
    @Test func theSeedsKindsAreTheStoresKinds() async throws {
        let cloud = FakeCloud()
        let pad = try await TestDevice.syncing("iPad", cloud: cloud)
        let folder = try await pad.store.createFolder(named: "Taxes")
        _ = try await pad.store.createFolder(named: "2026", parentID: folder.id)
        let pdf = try await pad.makeDocument("Return", folder: folder.id)
        try await pad.store.setFavorite(pdf.id, true)
        try await pad.store.setColorLabel(.blue, for: [pdf.id])
        _ = try await pad.store.setDocumentInfo(DocumentInfo(title: "Return", author: "Me", subject: "Tax", keywords: ["2026"]), of: pdf.id)
        let notebook = try await pad.makeNotebook("Lecture")
        let stroke = try await pad.draw(on: try #require(try await pad.pages(notebook).first))
        let page = try #require(try await pad.pages(notebook).first)
        _ = try await pad.store.setLink(.url(try #require(URL(string: "https://example.com/notes"))), on: [stroke], expectedPage: page)
        let text = try pad.store.assets.store(Data("plain text".utf8), kind: .file, originalFilename: "notes.txt")
        _ = try await pad.store.createFileItem(named: "Notes", asset: text, uti: "public.plain-text", originalFilename: "notes.txt")
        try await pad.store.saveSignature(SavedSignature(name: "Me", strokes: [
            InkStroke(tool: .pen, color: .black, width: 2, points: [InkPoint(x: 0, y: 0), InkPoint(x: 1, y: 0.5)]),
        ]))
        _ = try await pad.store.addRecording(Data("AAC-synthetic".utf8), duration: 3, named: "Recording 1", to: notebook.id)
        _ = try await pad.store.addWebBookmark(try #require(URL(string: "https://example.com/a")), title: "A")
        try await pad.store.recordWebVisit(try #require(URL(string: "https://example.com/b")), title: "B")
        let old = try await pad.makeNotebook("Old")
        try await pad.store.moveToRecentlyDeleted([old.id])
        for _ in 0..<3 { await pad.syncNow() }

        var types = Set<String>()
        var checked = 0
        for incoming in try cloud.changes(since: 0).modifications {
            let type = CloudSchema.recordType(incoming.record.key.type)
            types.insert(type)
            for (name, value) in incoming.record.fields {
                #expect(Self.kind(value) == Self.kind(CloudSchemaSeed.value(for: name, large: false)), "\(type).\(name)")
                checked += 1
            }
        }
        #expect(types == Set(SyncRecordType.allCases.map(CloudSchema.recordType)), "types sent: \(types.sorted())")
        #expect(checked > 60, "only \(checked) values compared")
    }

    private static func kind(_ value: SyncValue) -> String {
        switch value {
        case .string: "string"
        case .int: "int"
        case .double: "double"
        }
    }
}
