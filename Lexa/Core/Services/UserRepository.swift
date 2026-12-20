import Foundation
import FirebaseFirestore

protocol UserRepositing: Sendable {
    func load(uid: String) async throws -> UserData?
    func save(_ data: UserData, uid: String) async throws
    /// Yalnızca değişen alanları ve koleksiyon farklarını uzak profille birleştirerek yazar.
    func apply(_ patch: UserDataPatch, base: UserData, uid: String) async throws -> UserData
    func delete(uid: String) async throws
}

/// Firestore: `users/{uid}` — kullanıcı başına tek doküman.
/// Kayıtlar 1,5 sn gecikmeyle birleştirilerek yazılır (bkz. AppState), böylece
/// ücretsiz kotadaki günlük 20.000 yazma limiti rahatça yeter.
final class FirestoreUserRepository: UserRepositing {
    private var db: Firestore { Firestore.firestore() }
    private static let nullableScalars = ["displayName", "avatar", "learnLang", "level", "goal", "exam", "refresh", "explainLang", "todayWordId", "todayWordShownAt"]

    func load(uid: String) async throws -> UserData? {
        let snapshot = try await db.collection("users").document(uid).getDocument()
        guard snapshot.exists, snapshot.data()?["onboarded"] != nil else { return nil }
        return try snapshot.data(as: UserData.self)
    }

    func save(_ data: UserData, uid: String) async throws {
        // Üst düzey profil alanlarını değiştir, yöneticiye ait adsEnabled alanını koru.
        // Boşaltılan tercihler ve silinen günlük kayıtlar bulutta kalmamalı.
        var fields = try Firestore.Encoder().encode(data)
        for key in Self.nullableScalars where fields[key] == nil {
            fields[key] = NSNull()
        }
        try await db.collection("users").document(uid).setData(fields, mergeFields: Array(fields.keys))
    }

    func apply(_ patch: UserDataPatch, base: UserData, uid: String) async throws -> UserData {
        guard !patch.isEmpty else { return base }
        if patch.fullReplace {
            try await save(base, uid: uid)
            return base
        }
        let docRef = db.collection("users").document(uid)
        let dirtyKeys = patch.dirtyFirestoreKeys
        let result = try await db.runTransaction { transaction, errorPointer -> Any? in
            do {
                let snapshot = try transaction.getDocument(docRef)
                if snapshot.exists, snapshot.data()?["onboarded"] != nil {
                    let remote = try snapshot.data(as: UserData.self)
                    var merged = patch.apply(to: remote)
                    merged.updatedAt = Date()
                    let encoded = try Firestore.Encoder().encode(merged)
                    var subset: [String: Any] = [:]
                    for key in dirtyKeys {
                        if let value = encoded[key] {
                            subset[key] = value
                        } else if Self.nullableScalars.contains(key) {
                            subset[key] = NSNull()
                        }
                    }
                    if !subset.isEmpty {
                        transaction.setData(subset, forDocument: docRef, mergeFields: Array(subset.keys))
                    }
                    return merged
                } else {
                    var full = base
                    full.updatedAt = Date()
                    var fields = try Firestore.Encoder().encode(full)
                    for key in Self.nullableScalars where fields[key] == nil {
                        fields[key] = NSNull()
                    }
                    transaction.setData(fields, forDocument: docRef, mergeFields: Array(fields.keys))
                    return full
                }
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
        return (result as? UserData) ?? base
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

    private static func pendingURL(for uid: String) -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("lexa-pending-\(uid).json")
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

    static func loadPending(uid: String) -> UserDataPatch? {
        guard let data = try? Data(contentsOf: pendingURL(for: uid)) else { return nil }
        return try? JSONDecoder().decode(UserDataPatch.self, from: data)
    }

    static func savePending(_ patch: UserDataPatch, uid: String) {
        if patch.isEmpty {
            removePending(uid: uid)
            return
        }
        guard let data = try? JSONEncoder().encode(patch) else { return }
        try? data.write(to: pendingURL(for: uid), options: .atomic)
    }

    static func removePending(uid: String) {
        try? FileManager.default.removeItem(at: pendingURL(for: uid))
    }

    /// Yarıda kalan hesap silme işleminin UID'si (tekrar yazmayı engellemek için).
    static var pendingDeletionUid: String? {
        get { UserDefaults.standard.string(forKey: "lexa.pendingDeletionUid") }
        set { UserDefaults.standard.set(newValue, forKey: "lexa.pendingDeletionUid") }
    }

    /// Hangi oturumun açık olduğu (misafir / uid)
    static var lastSessionKey: String? {
        get { UserDefaults.standard.string(forKey: "lexa.session") }
        set { UserDefaults.standard.set(newValue, forKey: "lexa.session") }
    }
}
