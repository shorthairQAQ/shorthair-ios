import UIKit

/// High-performance memory + disk image cache for smooth 120Hz scrolling across
/// hundreds of historical moments and NetEase album covers.
/// Sends no Referer header so historical QQ CDN images load cleanly.
actor ImageCache {
    static let shared = ImageCache()

    private let memory = NSCache<NSString, UIImage>()
    private let session: URLSession
    private var inFlight: [URL: Task<UIImage?, Never>] = [:]

    init() {
        memory.countLimit = 220
        memory.totalCostLimit = 80 * 1024 * 1024 // 80 MB

        let cache = URLCache(
            memoryCapacity: 24 * 1024 * 1024,
            diskCapacity: 180 * 1024 * 1024,
            directory: nil
        )
        let config = URLSessionConfiguration.default
        config.urlCache = cache
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 15
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15"
        ]
        self.session = URLSession(configuration: config)
    }

    func image(for url: URL) async -> UIImage? {
        let key = url.absoluteString as NSString
        if let hit = memory.object(forKey: key) {
            return hit
        }
        if let existing = inFlight[url] {
            return await existing.value
        }

        let task = Task<UIImage?, Never> {
            var req = URLRequest(url: url)
            req.cachePolicy = .returnCacheDataElseLoad
            // Explicitly omit Referer for QQ space archival images
            req.setValue(nil, forHTTPHeaderField: "Referer")
            do {
                let (data, resp) = try await session.data(for: req)
                if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    return nil
                }
                guard let image = UIImage(data: data) else { return nil }
                return image
            } catch {
                return nil
            }
        }

        inFlight[url] = task
        let result = await task.value
        inFlight[url] = nil

        if let img = result {
            let cost = Int(img.size.width * img.size.height * img.scale * img.scale * 4)
            memory.setObject(img, forKey: key, cost: cost)
        }
        return result
    }

    func clearMemory() {
        memory.removeAllObjects()
    }
}

/// Helper to smartly compress and orient iPhone photos into crisp web-compatible JPEGs.
enum ImageCompressor {
    static func compressToJPEG(data: Data, maxDimension: CGFloat = 2200, quality: CGFloat = 0.85) -> (UIImage, Data)? {
        guard let original = UIImage(data: data) else { return nil }
        let normalized = normalizeAndResize(original, maxDimension: maxDimension)
        guard let jpeg = normalized.jpegData(compressionQuality: quality) else { return nil }
        return (normalized, jpeg)
    }

    static func compressToJPEG(image: UIImage, maxDimension: CGFloat = 2200, quality: CGFloat = 0.85) -> (UIImage, Data)? {
        let normalized = normalizeAndResize(image, maxDimension: maxDimension)
        guard let jpeg = normalized.jpegData(compressionQuality: quality) else { return nil }
        return (normalized, jpeg)
    }

    private static func normalizeAndResize(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let longest = max(size.width, size.height)
        let scaleFactor = longest > maxDimension ? (maxDimension / longest) : 1.0
        let targetSize = CGSize(
            width: floor(size.width * scaleFactor),
            height: floor(size.height * scaleFactor)
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}
