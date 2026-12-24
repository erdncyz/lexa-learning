import Foundation

/// Kelimeyi anlatan Wikimedia Commons fotoğrafı.
struct WordPicture: Codable, Hashable, Sendable {
    /// Fotoğrafın adresi. Uygulama fotoğrafı kaynağından yükler, cihazda saklar.
    var photo: String
    /// Fotoğrafı çeken ve lisans: "Ad Soyad · CC BY 2.0".
    var credit: String?
    /// Fotoğrafın Wikimedia Commons sayfası.
    var source: String?

    var photoURL: URL? { URL(string: photo) }
    var sourceURL: URL? { source.flatMap(URL.init(string:)) }
}
