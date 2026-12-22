import ImageIO
import SwiftUI
import UIKit

/// Loads YouTube Music artwork once and keeps it: decoded and shrunk to the size shown in
/// memory, the downloaded file in a disk cache, so scrolling back or reopening a page shows it
/// at once instead of loading again (`AsyncImage` keeps nothing).
@MainActor
final class ArtworkLoader {
    static let shared = ArtworkLoader()

    private let memory = NSCache<NSString, UIImage>()
    private let session: URLSession
    private var running: [String: Task<UIImage?, Never>] = [:]

    private init() {
        memory.totalCostLimit = 60 * 1024 * 1024
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: 8 * 1024 * 1024, diskCapacity: 200 * 1024 * 1024)
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        configuration.httpCookieStorage = nil
        session = URLSession(configuration: configuration)
    }

    private static func key(_ url: URL, _ pixels: Int) -> String { "\(pixels)|\(url.absoluteString)" }

    /// A downloaded song's cover kept with a song by its old path: iOS moves the app's folder when
    /// the app is installed again, so the file is looked up in today's Downloads folder.
    private static func current(_ url: URL) -> URL {
        guard url.isFileURL, url.deletingLastPathComponent().lastPathComponent == "Downloads" else { return url }
        return Downloads.folder.appendingPathComponent(url.lastPathComponent)
    }

    /// The image if it is already in memory at this size.
    func cached(_ url: URL, pixels: Int) -> UIImage? {
        memory.object(forKey: Self.key(url, pixels) as NSString)
    }

    func image(_ url: URL, pixels: Int) async -> UIImage? {
        let key = Self.key(url, pixels)
        if let image = memory.object(forKey: key as NSString) { return image }
        if let task = running[key] { return await task.value }
        let session = session
        let source = Self.current(url)
        let task = Task<UIImage?, Never> {
            guard let (data, _) = try? await session.data(from: source) else { return nil }
            return await Task.detached(priority: .userInitiated) { Self.downsample(data, pixels: pixels) }.value
        }
        running[key] = task
        let image = await task.value
        running[key] = nil
        if let image {
            memory.setObject(image, forKey: key as NSString, cost: Int(image.size.width * image.size.height * 4))
        }
        return image
    }

    /// Decodes the image no larger than `pixels` on its long side.
    nonisolated private static func downsample(_ data: Data, pixels: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}
