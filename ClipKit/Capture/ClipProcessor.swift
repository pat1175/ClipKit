import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Turns raw pasteboard content into a `CapturedClip`. Pure and thread-safe: image work runs off the main thread.
enum ClipProcessor {
    static let menuThumbnailPixels = 96
    static let previewPixels = 800

    static func text(_ string: String) -> CapturedClip {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let isURL = !trimmed.contains(where: \.isWhitespace)
            && URL(string: trimmed).flatMap(\.scheme).map { ["http", "https", "ftp", "mailto"].contains($0.lowercased()) } == true
        return CapturedClip(
            kind: isURL ? .url : .text,
            hash: sha256(Data(("text:" + string).utf8)),
            title: isURL ? trimmed : title(forText: string),
            text: string,
            byteSize: Int64(string.utf8.count))
    }

    /// Writes the image as PNG plus a menu thumbnail and a hover preview into `blobs`.
    static func image(_ data: Data, isPNG: Bool, blobs: BlobStore) throws -> CapturedClip {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let full = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw ProcessingError.unreadableImage }

        let png = isPNG ? data : try encodePNG(full)
        let thumbnail = try encodePNG(downsample(source, maxPixels: menuThumbnailPixels))
        let preview = try encodePNG(downsample(source, maxPixels: previewPixels))

        let id = UUID().uuidString
        let names = (blob: "\(id).png", thumb: "\(id)-thumb.png", preview: "\(id)-preview.png")
        do {
            try png.write(to: blobs.url(for: names.blob))
            try thumbnail.write(to: blobs.url(for: names.thumb))
            try preview.write(to: blobs.url(for: names.preview))
        } catch {
            blobs.remove([names.blob, names.thumb, names.preview])
            throw error
        }

        return CapturedClip(
            kind: .image,
            hash: sha256(data),
            title: "Image",
            blob: names.blob,
            thumb: names.thumb,
            preview: names.preview,
            width: full.width,
            height: full.height,
            byteSize: Int64(png.count + thumbnail.count + preview.count))
    }

    /// Files are kept by reference: bookmarks survive renames and moves on the same volume.
    static func files(_ urls: [URL]) -> CapturedClip? {
        let bookmarks = urls.compactMap { try? $0.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) }
        guard bookmarks.count == urls.count,
              let archive = try? PropertyListSerialization.data(fromPropertyList: bookmarks, format: .binary, options: 0)
        else { return nil }
        let paths = urls.map(\.path)
        return CapturedClip(
            kind: urls.count == 1 ? .file : .files,
            hash: sha256(Data(("files:" + paths.joined(separator: "\n")).utf8)),
            title: urls.count == 1 ? FileManager.default.displayName(atPath: paths[0]) : "\(urls.count) files",
            text: paths.joined(separator: "\n"),
            bookmarks: archive,
            byteSize: Int64(archive.count))
    }

    /// First non-blank line with whitespace runs collapsed, capped to keep the database row small.
    static func title(forText text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline)
            .lazy
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .first { !$0.isEmpty } ?? ""
        return String(line.prefix(200))
    }

    enum ProcessingError: Error {
        case unreadableImage
        case encodingFailed
    }

    private static func downsample(_ source: CGImageSource, maxPixels: Int) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ProcessingError.unreadableImage
        }
        return image
    }

    private static func encodePNG(_ image: CGImage) throws -> Data {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil) else {
            throw ProcessingError.encodingFailed
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw ProcessingError.encodingFailed }
        return output as Data
    }

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
