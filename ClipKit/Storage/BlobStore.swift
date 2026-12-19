import Foundation

/// Image files (originals, menu thumbnails, hover previews) live next to the database.
struct BlobStore: Sendable {
    let directory: URL

    static let applicationSupport: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("ClipKit", isDirectory: true)
    }()

    init(directory: URL = BlobStore.applicationSupport.appendingPathComponent("blobs", isDirectory: true)) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func url(for name: String) -> URL {
        directory.appendingPathComponent(name, isDirectory: false)
    }

    func remove(_ names: [String]) {
        for name in names {
            try? FileManager.default.removeItem(at: url(for: name))
        }
    }

    /// Deletes files no clip references anymore (e.g. left over by a crash between write and insert).
    func removeOrphans(keeping referenced: Set<String>) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        remove(names.filter { !referenced.contains($0) })
    }
}
