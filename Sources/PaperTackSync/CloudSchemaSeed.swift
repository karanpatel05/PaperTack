import CloudKit
import Foundation
import PaperTackCore

/// One record of each type the app saves to iCloud, with every field filled
/// in, for making a container's Development schema complete before it is
/// deployed to Production. Production never makes a type or a field on a
/// save: a record carrying one it lacks is refused for every reader. Nor can
/// a field's kind or its encryption be changed there once deployed.
///
/// The library records are built by the app's own `CloudRecordMapper`, so
/// each field gets exactly the kind and the encryption the app writes; the
/// original by the same calls as `CloudKitBlobTransport`. Only the sync lab
/// saves them (`test27_schemaSeed`), into a throwaway zone that it deletes
/// afterwards: types and fields stay in the schema after their records go.
public enum CloudSchemaSeed {
    /// The fields `LibraryStore.syncSnapshot` writes as whole numbers. Dates,
    /// a page's size and a recording's length are doubles
    /// (`CloudSchema.doubleFields`); everything else is text.
    static let intFields: Set<String> = ["isFavorite", "schemaVersion", "fileBytes", "pdfIndex", "assetBytes", "pdfNotes",
                                         SyncRecord.layoutVersionField]

    /// A value of the field's kind. With `large`, text that can outgrow a
    /// record (`CloudSchema.spillingFields`) is past the size limit, so the
    /// mapper sends it as a file: the only way its `…File` field is made.
    static func value(for name: String, large: Bool) -> SyncValue {
        if CloudSchema.doubleFields.contains(name) { return .double(1.5) }
        if intFields.contains(name) { return .int(1) }
        if large, CloudSchema.spillingFields.contains(name) {
            return .string(String(repeating: "x", count: CloudSchema.spillThreshold + 1))
        }
        return .string("seed")
    }

    static func record(_ type: SyncRecordType, large: Bool) -> SyncRecord {
        var fields: SyncFields = [:]
        for name in CloudSchema.fields(type) { fields[name] = value(for: name, large: large) }
        return SyncRecord(key: SyncRecordKey(type, large ? "schema-seed-large" : "schema-seed"), fields: fields)
    }

    /// The records to save, all in `zone`: one of each library type, a second
    /// mark and signature whose text is past the size limit, and one
    /// original. `temporaryDirectory` receives the files they carry; remove
    /// it once they are saved.
    public static func records(in zone: CKRecordZone.ID, temporaryDirectory: URL) throws -> [CKRecord] {
        let spilling = SyncRecordType.allCases.filter { type in
            CloudSchema.fields(type).contains { CloudSchema.spillingFields.contains($0) }
        }
        let sources = SyncRecordType.allCases.map { record($0, large: false) } + spilling.map { record($0, large: true) }
        var out = try sources.map {
            moved(try CloudRecordMapper.cloudRecord(for: $0, systemFields: nil, temporaryDirectory: temporaryDirectory), to: zone)
        }

        let bytes = Data("PaperTack schema seed".utf8)
        let file = temporaryDirectory.appendingPathComponent("schema-seed-original")
        try bytes.write(to: file)
        let original = CKRecord(recordType: CloudSchema.originalType, recordID: CKRecord.ID(recordName: "schema-seed", zoneID: zone))
        original[CloudSchema.originalFileField] = CKAsset(fileURL: file)
        original[CloudSchema.originalBytesField] = Int64(bytes.count)
        out.append(original)
        return out
    }

    /// The same record in another zone: its type, every plain field and
    /// every encrypted one, as they are. A file goes as a new `CKAsset` over
    /// the same file: CloudKit refuses one asset on two records.
    static func moved(_ record: CKRecord, to zone: CKRecordZone.ID) -> CKRecord {
        let copy = CKRecord(recordType: record.recordType, recordID: CKRecord.ID(recordName: record.recordID.recordName, zoneID: zone))
        let encrypted = Set(record.encryptedValues.allKeys())
        for key in record.allKeys() where !encrypted.contains(key) {
            if let asset = record[key] as? CKAsset, let file = asset.fileURL {
                copy[key] = CKAsset(fileURL: file)
            } else {
                copy[key] = record[key]
            }
        }
        for key in encrypted { copy.encryptedValues[key] = record.encryptedValues[key] }
        return copy
    }
}
