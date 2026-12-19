import Foundation

enum ClipKind: String, Sendable {
    case text, url, image, file, files
}

/// A history entry as listed in the menu and in Settings. Full text and file bookmarks stay in the
/// database and are only fetched when the clip is restored.
struct Clip: Identifiable, Hashable, Sendable {
    let id: Int64
    var kind: ClipKind
    var title: String
    var blob: String?
    var thumb: String?
    var preview: String?
    var filePaths: [String]
    var width: Int
    var height: Int
    var byteSize: Int64
    var pinned: Bool
    var usedAt: Date

    /// Single-line label shared by the menu and the Clips Management list.
    var displayTitle: String {
        switch kind {
        case .text, .url: title
        case .image: "Image  \(width) × \(height)"
        case .file: title
        case .files: "\(filePaths.count) files"
        }
    }
}

/// The result of processing a pasteboard change, ready to be inserted in the store.
struct CapturedClip: Sendable {
    var kind: ClipKind
    var hash: String
    var title: String
    var text: String?
    var blob: String?
    var thumb: String?
    var preview: String?
    var bookmarks: Data?
    var width = 0
    var height = 0
    var byteSize: Int64

    var blobNames: [String] { [blob, thumb, preview].compactMap(\.self) }
}
