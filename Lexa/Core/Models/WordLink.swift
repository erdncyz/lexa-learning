import Foundation

/// Kelime kartının paylaşım bağlantısı ve uygulama içi adresi.
///
/// - Paylaşılan: `https://lexa-learning.web.app/k/en/wane` — kelimeyi tarayıcıda gösterir,
///   uygulama yüklüyse "LEXA'da aç" düğmesiyle kartı açar (sayfaları `tools/words/share_pages.py` üretir).
/// - Uygulamanın açtığı: `lexa://kelime/en:wane`
enum WordLink {
    private static let scheme = "lexa"
    private static let host = "kelime"
    private static let site = "https://lexa-learning.web.app/k/"

    /// Yayındaki kelimelerin sayfası vardır; kullanıcının kartlarının ve çevrim içi sözlük sonuçlarının yoktur.
    static func page(for word: Word) -> URL? {
        guard !word.isCustom, word.level != nil, let colon = word.id.firstIndex(of: ":") else { return nil }
        let slug = slug(String(word.id[word.id.index(after: colon)...]))
        return slug.isEmpty ? nil : URL(string: site + word.lang.rawValue + "/" + slug)
    }

    /// Adreste kullanılan sade ad: "die Größe" → "die-groesse". `share_pages.py` içindeki `slug` ile aynı olmalıdır.
    static func slug(_ text: String) -> String {
        let spelled: [Character: String] = ["ä": "ae", "ö": "oe", "ü": "ue", "ß": "ss", "ñ": "ny", "œ": "oe", "æ": "ae"]
        let latin = text.lowercased().precomposedStringWithCanonicalMapping.map { spelled[$0] ?? String($0) }.joined()
        var slug = ""
        for scalar in latin.decomposedStringWithCanonicalMapping.unicodeScalars where scalar.properties.canonicalCombiningClass == .notReordered {
            if ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar) {
                slug.unicodeScalars.append(scalar)
            } else if !slug.isEmpty, slug.last != "-" {
                slug.append("-")
            }
        }
        return slug.last == "-" ? String(slug.dropLast()) : slug
    }

    /// `lexa://kelime/en:wane` → "en:wane". Başka adreslerde `nil`.
    static func wordId(from url: URL) -> String? {
        guard url.scheme?.lowercased() == scheme, url.host()?.lowercased() == host else { return nil }
        let id = url.path(percentEncoded: false).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return id.contains(":") ? id : nil
    }

    /// Paylaşılan metin: kelime, anlamı, örnek cümle ve bağlantı.
    static func message(for word: Word, isDaily: Bool = false) -> String {
        let title = isDaily ? L10n.text("Günün kelimesi: %@", word.term) : word.term
        var lines = [title, word.meaning]
        if let example = word.example, !example.isEmpty { lines += ["", "“\(example)”"] }
        lines += ["", (page(for: word) ?? LeaderboardShare.link).absoluteString]
        return lines.joined(separator: "\n")
    }
}
