import Foundation
import Observation

/// Clipboard history backed by SQLite. Pinned clips come first, then history from most to least recently used.
@MainActor
@Observable
final class ClipStore {
    private(set) var clips: [Clip] = []
    private(set) var totalBytes: Int64 = 0

    @ObservationIgnored private let db: SQLiteDatabase
    @ObservationIgnored let blobs: BlobStore

    init(databaseURL: URL, blobs: BlobStore) throws {
        self.db = try SQLiteDatabase(url: databaseURL)
        self.blobs = blobs
        try migrate()
        reload()
        blobs.removeOrphans(keeping: Set(clips.flatMap { [$0.blob, $0.thumb, $0.preview].compactMap(\.self) }))
    }

    private func migrate() throws {
        let version = try db.query("PRAGMA user_version") { $0.int(0) }.first ?? 0
        if version < 1 {
            try db.execute("""
                CREATE TABLE clips (
                    id INTEGER PRIMARY KEY,
                    kind TEXT NOT NULL,
                    hash TEXT NOT NULL UNIQUE,
                    title TEXT NOT NULL,
                    text TEXT,
                    blob TEXT,
                    thumb TEXT,
                    preview TEXT,
                    bookmarks BLOB,
                    width INTEGER NOT NULL DEFAULT 0,
                    height INTEGER NOT NULL DEFAULT 0,
                    byte_size INTEGER NOT NULL DEFAULT 0,
                    pinned INTEGER NOT NULL DEFAULT 0,
                    source TEXT,
                    created_at REAL NOT NULL,
                    used_at REAL NOT NULL
                );
                CREATE INDEX clips_order ON clips (pinned DESC, used_at DESC);
                PRAGMA user_version = 1;
                """)
        }
    }

    // MARK: Reading

    func reload() {
        do {
            clips = try db.query("""
                SELECT id, kind, title, blob, thumb, preview,
                       CASE WHEN kind IN ('file', 'files') THEN text END,
                       width, height, byte_size, pinned, used_at
                FROM clips ORDER BY pinned DESC, used_at DESC
                """) { row in
                Clip(
                    id: row.int(0),
                    kind: ClipKind(rawValue: row.text(1) ?? "") ?? .text,
                    title: row.text(2) ?? "",
                    blob: row.text(3),
                    thumb: row.text(4),
                    preview: row.text(5),
                    filePaths: row.text(6)?.components(separatedBy: "\n") ?? [],
                    width: Int(row.int(7)),
                    height: Int(row.int(8)),
                    byteSize: row.int(9),
                    pinned: row.int(10) != 0,
                    usedAt: Date(timeIntervalSince1970: row.double(11)))
            }
            totalBytes = clips.reduce(0) { $0 + $1.byteSize }
        } catch {
            NSLog("ClipKit: failed to load history: \(error)")
        }
    }

    func text(for clip: Clip) -> String? {
        try? db.query("SELECT text FROM clips WHERE id = ?", [.int(clip.id)]) { $0.text(0) }.first ?? nil
    }

    func bookmarks(for clip: Clip) -> [Data] {
        guard let data = try? db.query("SELECT bookmarks FROM clips WHERE id = ?", [.int(clip.id)], map: { $0.blob(0) }).first ?? nil,
              let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [Data]
        else { return [] }
        return list
    }

    // MARK: Writing

    /// Inserts a capture, or moves an identical existing clip to the top. Purges afterwards.
    func insert(_ capture: CapturedClip, source: String?, at date: Date, limits: StorageLimits) {
        do {
            let existing = try db.query("SELECT id FROM clips WHERE hash = ?", [.text(capture.hash)]) { $0.int(0) }.first
            if let existing {
                try db.run("UPDATE clips SET used_at = ?, source = ? WHERE id = ?",
                           [.double(date.timeIntervalSince1970), source.map(SQLValue.text) ?? .null, .int(existing)])
                blobs.remove(capture.blobNames)
            } else {
                try db.run("""
                    INSERT INTO clips (kind, hash, title, text, blob, thumb, preview, bookmarks,
                                       width, height, byte_size, source, created_at, used_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """, [
                        .text(capture.kind.rawValue), .text(capture.hash), .text(capture.title),
                        capture.text.map(SQLValue.text) ?? .null,
                        capture.blob.map(SQLValue.text) ?? .null,
                        capture.thumb.map(SQLValue.text) ?? .null,
                        capture.preview.map(SQLValue.text) ?? .null,
                        capture.bookmarks.map(SQLValue.blob) ?? .null,
                        .int(Int64(capture.width)), .int(Int64(capture.height)), .int(capture.byteSize),
                        source.map(SQLValue.text) ?? .null,
                        .double(date.timeIntervalSince1970), .double(date.timeIntervalSince1970),
                    ])
            }
        } catch {
            NSLog("ClipKit: failed to save clip: \(error)")
            blobs.remove(capture.blobNames)
            return
        }
        purge(limits: limits)
    }

    /// Moves a clip to the top of the history after it was put back on the pasteboard.
    func markUsed(_ clip: Clip) {
        try? db.run("UPDATE clips SET used_at = ? WHERE id = ?", [.double(Date().timeIntervalSince1970), .int(clip.id)])
        reload()
    }

    func setPinned(_ pinned: Bool, ids: Set<Int64>) {
        do {
            try db.transaction {
                for id in ids {
                    try db.run("UPDATE clips SET pinned = ? WHERE id = ?", [.int(pinned ? 1 : 0), .int(id)])
                }
            }
        } catch {
            NSLog("ClipKit: failed to pin: \(error)")
        }
        reload()
    }

    func delete(ids: Set<Int64>) {
        let doomed = clips.filter { ids.contains($0.id) }
        do {
            try db.transaction {
                for clip in doomed {
                    try db.run("DELETE FROM clips WHERE id = ?", [.int(clip.id)])
                }
            }
        } catch {
            NSLog("ClipKit: failed to delete: \(error)")
            reload()
            return
        }
        for clip in doomed {
            blobs.remove([clip.blob, clip.thumb, clip.preview].compactMap(\.self))
        }
        reload()
    }

    /// Deletes every clip except pinned ones.
    func deleteHistory() {
        delete(ids: Set(clips.filter { !$0.pinned }.map(\.id)))
    }

    /// Drops the oldest unpinned clips until both the count and the byte limits are met.
    /// Pinned clips are never purged and do not count towards the clip limit.
    func purge(limits: StorageLimits) {
        reload()
        let history = clips.filter { !$0.pinned }  // most recent first
        var doomed = Set(history.dropFirst(limits.maxClips).map(\.id))
        var bytes = totalBytes - history.filter { doomed.contains($0.id) }.reduce(0) { $0 + $1.byteSize }
        for clip in history.prefix(limits.maxClips).reversed() where bytes > limits.maxBytes {
            doomed.insert(clip.id)
            bytes -= clip.byteSize
        }
        if !doomed.isEmpty {
            delete(ids: doomed)
        }
    }
}

struct StorageLimits {
    var maxClips: Int
    var maxBytes: Int64
}
