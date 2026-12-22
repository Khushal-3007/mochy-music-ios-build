import ImageIO
import UIKit

@MainActor
enum ArtworkLoader {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 72 * 1024 * 1024
        return cache
    }()
    private static let rawCache: NSCache<NSURL, NSData> = {
        let cache = NSCache<NSURL, NSData>()
        cache.totalCostLimit = 16 * 1024 * 1024
        return cache
    }()
    private static let misses: NSCache<NSString, NSDate> = {
        let cache = NSCache<NSString, NSDate>()
        cache.countLimit = 2048
        return cache
    }()
    private static let resolvedCovers = NSCache<NSString, NSURL>()
    private static var imageRequests = [String: Task<UIImage?, Never>]()
    private static var dataRequests = [URL: Task<Data?, Never>]()
    private static var resolutionRequests = [String: Task<URL?, Never>]()
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: 12 * 1024 * 1024,
                                          diskCapacity: 120 * 1024 * 1024,
                                          diskPath: "MusicXArtwork")
        configuration.requestCachePolicy = .useProtocolCachePolicy
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 12
        configuration.httpMaximumConnectionsPerHost = 6
        return URLSession(configuration: configuration)
    }()

    nonisolated static func renditionSize(_ pixels: Int) -> Int {
        [180, 320, 640, 960, 1440].first(where: { $0 >= pixels }) ?? 1440
    }

    static func image(for original: URL, pixels: Int, originalOnly: Bool = false) async -> UIImage? {
        let size = renditionSize(pixels)
        let key = "\(size)|\(originalOnly)|\(original.absoluteString)"
        if let cached = cache.object(forKey: key as NSString) { return cached }
        if let request = imageRequests[key] { return await request.value }
        if let until = misses.object(forKey: key as NSString), until.timeIntervalSinceNow > 0 { return nil }

        let request = Task<UIImage?, Never> {
            defer { imageRequests[key] = nil }
            var urls = originalOnly ? [original] : ArtworkRenditions.candidates(original, pixels: size)
            if urls.count > 1, original.host == "i.ytimg.com", size >= 900 {
                let medium = ArtworkRenditions.candidates(original, pixels: 544)[0]
                if !urls.contains(medium) { urls.insert(medium, at: 1) }
            }
            for url in urls {
                guard let data = await bytes(for: url) else { continue }
                let image = await decode(data, url: url, pixels: size)
                guard let image, let decoded = image.cgImage else { continue }
                cache.setObject(image, forKey: key as NSString, cost: decoded.bytesPerRow * decoded.height)
                return image
            }
            misses.setObject(Date(timeIntervalSinceNow: 30) as NSDate, forKey: key as NSString)
            return nil
        }
        imageRequests[key] = request
        return await request.value
    }

    static func image(for track: Track, pixels: Int) async -> UIImage? {
        if let url = track.artwork, let image = await image(for: url, pixels: pixels) { return image }
        guard !Task.isCancelled, let cover = await resolveCover(for: track), cover != track.artwork else { return nil }
        return await image(for: cover, pixels: pixels)
    }

    private static func bytes(for url: URL) async -> Data? {
        if let cached = rawCache.object(forKey: url as NSURL) { return cached as Data }
        if let request = dataRequests[url] { return await request.value }
        let request = Task<Data?, Never> {
            defer { dataRequests[url] = nil }
            if url.isFileURL {
                return await Task.detached(priority: .utility) { try? Data(contentsOf: url) }.value
            }
            guard let (data, response) = try? await session.data(from: url),
                  let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  http.mimeType?.hasPrefix("image/") == true, data.count <= 16 * 1024 * 1024 else { return nil }
            rawCache.setObject(data as NSData, forKey: url as NSURL, cost: data.count)
            return data
        }
        dataRequests[url] = request
        return await request.value
    }

    private static func decode(_ data: Data, url: URL, pixels: Int) async -> UIImage? {
        let decoded = await Task.detached(priority: .utility) {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil as CGImage? }
            if url.host == "i.ytimg.com", url.lastPathComponent != "default.jpg",
               let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
               let width = properties[kCGImagePropertyPixelWidth] as? Int, width <= 120 {
                // The CDN returns a generic 120-pixel thumbnail when a rendition is missing.
                return nil
            }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: pixels,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }.value
        return decoded.map { UIImage(cgImage: $0) }
    }

    private static func resolveCover(for track: Track) async -> URL? {
        if track.source == .youtube { return Catalog.youtubeThumbnail(String(track.id.dropFirst(3))) }
        guard track.source == .metadata else { return nil }
        let key = "track|\(track.id)"
        if let cached = resolvedCovers.object(forKey: key as NSString) { return cached as URL }
        if let request = resolutionRequests[key] { return await request.value }
        if let until = misses.object(forKey: key as NSString), until.timeIntervalSinceNow > 0 { return nil }
        let request = Task<URL?, Never> {
            defer { resolutionRequests[key] = nil }
            let cover: URL?
            if let spotify = await spotifyCover(track) { cover = spotify }
            else { cover = await matchingCover(track) }
            if let cover {
                resolvedCovers.setObject(cover as NSURL, forKey: key as NSString)
            } else {
                misses.setObject(Date(timeIntervalSinceNow: 120) as NSDate, forKey: key as NSString)
            }
            return cover
        }
        resolutionRequests[key] = request
        return await request.value
    }

    private static func spotifyCover(_ track: Track) async -> URL? {
        guard track.id.hasPrefix("spotify:track:") else { return nil }
        let id = String(track.id.dropFirst("spotify:track:".count))
        guard id.range(of: #"^[A-Za-z0-9]{22}$"#, options: .regularExpression) != nil else { return nil }
        var endpoint = URLComponents(string: "https://open.spotify.com/oembed")!
        endpoint.queryItems = [.init(name: "url", value: "https://open.spotify.com/track/\(id)")]
        guard let url = endpoint.url, let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let fields = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let raw = fields["thumbnail_url"] as? String else { return nil }
        return secureURL(URL(string: raw))
    }

    private static func matchingCover(_ track: Track) async -> URL? {
        guard !track.artist.isEmpty else { return nil }
        let query = "\(RecordingMatcher.core(track.title)) \(track.artist)"
        guard let candidates = try? await Catalog.search(query, source: .youtube) else { return nil }
        return candidates.filter { candidate in
            let album = track.album?.nonEmpty
            let albumMatches = album.map { $0.caseInsensitiveCompare(candidate.album ?? "") == .orderedSame } ?? true
            return candidate.artwork != nil && RecordingMatcher.core(candidate.title) == RecordingMatcher.core(track.title)
                && RecordingMatcher.score(track, candidate) >= 0.91 && albumMatches
        }.max { RecordingMatcher.score(track, $0) < RecordingMatcher.score(track, $1) }?.artwork
    }
}
