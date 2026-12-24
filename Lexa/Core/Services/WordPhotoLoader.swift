import UIKit

/// Kelime fotoğraflarını indirir ve cihazda saklar: bir kez görülen fotoğraf internetsiz de açılır.
enum WordPhotoLoader {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        // Saklamayı `saved` yapar. Oturumun kendi önbelleği hata yanıtlarını da (ör. 404) saklar;
        // öyle bir yanıt saklanınca fotoğraf bir daha hiç denenmezdi.
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        // Düşük Veri Modu'nda fotoğraf indirilmez; kart resimsiz görünür.
        config.allowsConstrainedNetworkAccess = false
        // Wikimedia her yanıtta kimlik çerezi yollar; saklanmaz ve geri gönderilmez.
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        return URLSession(configuration: config)
    }()

    /// İnmiş fotoğraflar; yalnızca açılabilen fotoğraflar girer.
    private static let saved: URLCache = {
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appending(path: "WordPhotos", directoryHint: .isDirectory)
        return URLCache(memoryCapacity: 4_000_000, diskCapacity: 80_000_000, directory: folder)
    }()

    /// Ekrana hazır (çözülmüş) son fotoğraflar; kart yeniden çizilirken titremesin.
    private static let ready: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 12
        return cache
    }()

    static func cached(_ url: URL) -> UIImage? {
        ready.object(forKey: url as NSURL)
    }

    static func image(at url: URL) async -> UIImage? {
        if let hit = cached(url) { return hit }
        let request = URLRequest(url: url)
        var image = saved.cachedResponse(for: request).flatMap { photo(in: $0.data, of: $0.response) }
        if image == nil {
            guard let (data, response) = try? await session.data(for: request),
                  let fresh = photo(in: data, of: response) else { return nil }
            saved.storeCachedResponse(CachedURLResponse(response: response, data: data), for: request)
            image = fresh
        }
        guard let image else { return nil }
        let prepared = await image.byPreparingForDisplay() ?? image
        ready.setObject(prepared, forKey: url as NSURL)
        return prepared
    }

    private static func photo(in data: Data, of response: URLResponse) -> UIImage? {
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return UIImage(data: data)
    }
}
