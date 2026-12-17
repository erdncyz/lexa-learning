import Foundation
import FirebaseFirestore

protocol UserRepositing: Sendable {
    func load(uid: String) async throws -> UserData?
    func save(_ data: UserData, uid: String) async throws
    func delete(uid: String) async throws
}

/// Firestore: `users/{uid}` — kullanıcı başına tek doküman.
/// Kayıtlar 1,5 sn gecikmeyle birleştirilerek yazılır (bkz. AppState), böylece
/// ücretsiz kotadaki günlük 20.000 yazma limiti rahatça yeter.
final class FirestoreUserRepository: UserRepositing {
    private var db: Firestore { Firestore.firestore() }

    func load(uid: String) async throws -> UserData? {
        let snapshot = try await db.collection("users").document(uid).getDocument()
        guard snapshot.exists, snapshot.data()?["onboarded"] != nil else { return nil }
        return try snapshot.data(as: UserData.self)
    }

    func save(_ data: UserData, uid: String) async throws {
        // Üst düzey profil alanlarını değiştir, yöneticiye ait adsEnabled alanını koru.
        // Boşaltılan tercihler ve silinen günlük kayıtlar bulutta kalmamalı.
        var fields = try Firestore.Encoder().encode(data)
        for key in ["displayName", "learnLang", "level", "goal", "exam", "refresh", "todayWordId", "todayWordShownAt"] where fields[key] == nil {
            fields[key] = NSNull()
        }
        try await db.collection("users").document(uid).setData(fields, mergeFields: Array(fields.keys))
    }

    func delete(uid: String) async throws {
        try await db.collection("users").document(uid).delete()
    }
}

/// Cihazdaki yerel kopya (misafir kullanıcı + çevrim dışı önbellek).
enum LocalStore {
    private static func url(for key: String) -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("lexa-\(key).json")
    }

    // İlk açılışta, kurulum akışı misafir verisi yazmadan önce belirlenir.
    static let guestAdsEnabled: Bool = {
        let defaults = UserDefaults.standard
        let key = "guestAdsEnabled"
        if let saved = defaults.object(forKey: key) as? Bool { return saved }
        let existing = lastSessionKey == "guest" || FileManager.default.fileExists(atPath: url(for: "guest").path)
        defaults.set(!existing, forKey: key)
        return !existing
    }()

    static func load(key: String) -> UserData? {
        guard let data = try? Data(contentsOf: url(for: key)) else { return nil }
        return try? JSONDecoder().decode(UserData.self, from: data)
    }

    static func save(_ value: UserData, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url(for: key), options: .atomic)
    }

    static func remove(key: String) {
        try? FileManager.default.removeItem(at: url(for: key))
    }

    /// Hangi oturumun açık olduğu (misafir / uid)
    static var lastSessionKey: String? {
        get { UserDefaults.standard.string(forKey: "lexa.session") }
        set { UserDefaults.standard.set(newValue, forKey: "lexa.session") }
    }
}
