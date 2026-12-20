import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import Foundation
import Observation

/// Oyun puanlarının liderlik tablosu.
///
/// Firestore: `leaderboards/{dönem}/entries/{uid}`. Dönem ya bu haftanın anahtarı
/// (`w-2026-51`, ISO hafta, UTC; her pazartesi sıfırlanır) ya da `all` (tüm zamanlar).
/// Kayıt: `uid`, `name`, `avatar`, `score`, `updatedAt`. Puan `FieldValue.increment` ile eklenir;
/// kurallar bir yazmada en fazla 8000 puan artışa ve 10 sn'de bir yazmaya izin verir.
///
/// Adın başkalarına görüneceği için tabloya katılmak isteğe bağlıdır. Katılmadan önce
/// kazanılan puanlar cihazda tutulur ve katılınca bu haftanınki tabloya eklenir.
///
/// Misafirler: ayrı bir Firebase örneğinde (`lexa-guest-board`) anonim oturum açılır.
/// Asıl hesap oturumu (`Auth.auth()`) hiç etkilenmez. Misafir hesap açınca misafir
/// kayıtları silinir, cihazdaki puanları yeni hesaba taşınır.
@MainActor
@Observable
final class Leaderboard {
    static let shared = Leaderboard()

    enum Period: String, CaseIterable, Identifiable {
        case week, allTime
        var id: String { rawValue }
        var title: String {
            switch self {
            case .week: L10n.text("Bu hafta")
            case .allTime: L10n.text("Tüm zamanlar")
            }
        }
        var key: String { self == .week ? Leaderboard.weekKey() : "all" }
    }

    struct Entry: Identifiable, Equatable {
        let id: String
        let name: String
        let avatar: String?
        let score: Int
    }

    struct Identity: Equatable {
        let uid: String
        let name: String
        let avatar: String?
        /// Misafirin anonim tablo oturumu (ayrı Firebase örneği).
        var isGuest = false
    }

    /// Misafirin anonim tablo kimliği (oturum açılınca dolar).
    private(set) var guestUid: String?

    /// Sonuç ekranı için son gönderimin özeti.
    private(set) var lastSubmission: (score: Int, joined: Bool)?

    private var db: Firestore { Firestore.firestore() }

    // MARK: Misafir oturumu

    private static let guestAppName = "lexa-guest-board"

    private var guestApp: FirebaseApp? {
        if let app = FirebaseApp.app(name: Self.guestAppName) { return app }
        guard let options = FirebaseApp.app()?.options else { return nil }
        FirebaseApp.configure(name: Self.guestAppName, options: options)
        return FirebaseApp.app(name: Self.guestAppName)
    }

    private func store(_ guest: Bool) -> Firestore {
        guard guest, let app = guestApp else { return db }
        return Firestore.firestore(app: app)
    }

    private func store(_ identity: Identity) -> Firestore { store(identity.isGuest) }

    /// Misafir için anonim tablo oturumunu açar (zaten açıksa hemen döner).
    func prepareGuest() async {
        guard let app = guestApp else { return }
        let auth = Auth.auth(app: app)
        if let user = auth.currentUser {
            guestUid = user.uid
            return
        }
        do {
            guestUid = try await auth.signInAnonymously().user.uid
        } catch {
            #if DEBUG
            NSLog("Leaderboard guest sign-in: %@", error.localizedDescription)
            #endif
        }
    }

    /// Misafir hesap açtı ya da giriş yaptı: misafir kayıtları silinir, anonim oturum kapanır,
    /// cihazdaki puanlar yeni hesaba geçer (hesapla katılınca bu haftaki puan eklenir).
    func guestBecameAccount(uid accountUid: String) async {
        guard let app = FirebaseApp.app(name: Self.guestAppName), let user = Auth.auth(app: app).currentUser else { return }
        let guest = user.uid
        try? await removeAll(uid: guest, in: store(true))
        let week = localScore(.week, uid: guest), all = localScore(.allTime, uid: guest)
        if week > 0 || all > 0 {
            let current = (localScore(.week, uid: accountUid), localScore(.allTime, uid: accountUid))
            defaults.set(["week": Self.weekKey(), "weekScore": current.0 + week, "allScore": current.1 + all], forKey: "lexa.lb.local.\(accountUid)")
        }
        for key in ["joined", "local", "pending"] { defaults.removeObject(forKey: "lexa.lb.\(key).\(guest)") }
        try? await user.delete()
        try? Auth.auth(app: app).signOut()
        guestUid = nil
    }
    private let defaults = UserDefaults.standard
    @ObservationIgnored private var flushing = false

    // MARK: Hafta

    nonisolated private static var calendar: Calendar {
        var c = Calendar(identifier: .iso8601)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    nonisolated static func weekKey(_ date: Date = Date()) -> String {
        let c = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return String(format: "w-%04d-%02d", c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
    }

    /// Haftalık tablonun sıfırlanacağı an (pazartesi 00:00 UTC).
    nonisolated static func nextReset(after date: Date = Date()) -> Date {
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.end
        return start ?? date.addingTimeInterval(7 * 86400)
    }

    // MARK: Katılım

    func isJoined(_ uid: String) -> Bool { defaults.bool(forKey: "lexa.lb.joined.\(uid)") }

    private func setJoined(_ joined: Bool, uid: String) {
        defaults.set(joined, forKey: "lexa.lb.joined.\(uid)")
    }

    /// Bu cihazda bu hafta ve toplamda kazanılan puan (katılmadan önce de tutulur).
    func localScore(_ period: Period, uid: String) -> Int {
        let tally = defaults.dictionary(forKey: "lexa.lb.local.\(uid)") ?? [:]
        switch period {
        case .week: return tally["week"] as? String == Self.weekKey() ? tally["weekScore"] as? Int ?? 0 : 0
        case .allTime: return tally["allScore"] as? Int ?? 0
        }
    }

    private func addLocal(_ score: Int, uid: String) {
        let week = localScore(.week, uid: uid) + score
        let all = localScore(.allTime, uid: uid) + score
        defaults.set(["week": Self.weekKey(), "weekScore": week, "allScore": all], forKey: "lexa.lb.local.\(uid)")
    }

    private var pendingKey: (String) -> String { { "lexa.lb.pending.\($0)" } }

    private func pending(_ uid: String) -> Int { defaults.integer(forKey: pendingKey(uid)) }
    private func setPending(_ value: Int, uid: String) { defaults.set(value, forKey: pendingKey(uid)) }

    private func entryRefs(uid: String, in db: Firestore) -> [DocumentReference] {
        [Period.week.key, Period.allTime.key].map { db.collection("leaderboards").document($0).collection("entries").document(uid) }
    }

    private static func cleanName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return String((trimmed.isEmpty ? L10n.text("Oyuncu") : trimmed).prefix(24))
    }

    /// Tabloya katılır: kayıt yoksa bu haftanın ve toplamın yerel puanıyla oluşturulur.
    func join(_ identity: Identity) async throws {
        let db = store(identity)
        let refs = entryRefs(uid: identity.uid, in: db)
        let batch = db.batch()
        var wrote = false
        for (ref, period) in zip(refs, Period.allCases) {
            let existing = try await ref.getDocument()
            guard !existing.exists else { continue }
            batch.setData(fields(identity, score: min(30000, localScore(period, uid: identity.uid)), increment: false), forDocument: ref)
            wrote = true
        }
        if wrote { try await batch.commit() }
        setJoined(true, uid: identity.uid)
        setPending(0, uid: identity.uid)
    }

    /// Tablodan çıkar: bütün haftalardaki kayıtlar silinir.
    func leave(_ identity: Identity) async throws {
        let uid = identity.uid
        try await removeAll(uid: uid, in: store(identity))
        setJoined(false, uid: uid)
        setPending(0, uid: uid)
    }

    /// Hesap silinirken çağrılır: kullanıcının tüm tablo kayıtlarını siler.
    func removeAll(uid: String) async throws {
        try await removeAll(uid: uid, in: db)
    }

    private func removeAll(uid: String, in db: Firestore) async throws {
        let snapshot = try await db.collectionGroup("entries").whereField("uid", isEqualTo: uid).getDocuments()
        var refs: [String: DocumentReference] = [:]
        for doc in snapshot.documents where doc.reference.parent.parent?.parent.collectionID == "leaderboards" {
            refs[doc.reference.path] = doc.reference
        }
        for ref in entryRefs(uid: uid, in: db) { refs[ref.path] = ref }
        let batch = db.batch()
        for ref in refs.values { batch.deleteDocument(ref) }
        try await batch.commit()
    }

    private func fields(_ identity: Identity, score: Int, increment: Bool) -> [String: Any] {
        [
            "uid": identity.uid,
            "name": Self.cleanName(identity.name),
            "avatar": identity.avatar.map { String($0.prefix(24)) } ?? NSNull(),
            "score": increment ? FieldValue.increment(Int64(score)) : score,
            "updatedAt": FieldValue.serverTimestamp()
        ]
    }

    /// Ad ya da avatar değişti: katıldıysa tablodaki kayıtlar hemen güncellenir (puan değişmez).
    func updateProfile(_ identity: Identity) async {
        guard isJoined(identity.uid) else { return }
        let db = store(identity)
        let batch = db.batch()
        for ref in entryRefs(uid: identity.uid, in: db) {
            batch.setData(fields(identity, score: 0, increment: true), forDocument: ref, merge: true)
        }
        try? await batch.commit()
    }

    // MARK: Uygulama verisiyle

    /// Kullanıcının tablo adı (hesap ya da misafir); boşsa nil.
    static func displayName(_ app: AppState) -> String? {
        let name = (app.data.displayName ?? app.user?.displayName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    /// Tablodaki kimlik: hesapta Firebase uid'i, misafirde anonim tablo oturumu.
    func identity(for app: AppState) -> Identity? {
        let name = Self.displayName(app) ?? ""
        if let user = app.user { return Identity(uid: user.uid, name: name, avatar: app.data.avatar) }
        guard app.isGuest, let guestUid else { return nil }
        return Identity(uid: guestUid, name: name, avatar: app.data.avatar, isGuest: true)
    }

    /// Ad (ya da avatar) kaydedildi: tabloya katılır, zaten katıldıysa kayıtları günceller.
    func nameSaved(_ app: AppState, join shouldJoin: Bool) async {
        if app.isGuest { await prepareGuest() }
        guard let identity = identity(for: app), !identity.name.isEmpty else { return }
        if isJoined(identity.uid) {
            await updateProfile(identity)
        } else if shouldJoin {
            try? await join(identity)
        }
    }

    // MARK: Puan gönderme

    /// Biten oyunun puanını ekler. Katılmadıysa yalnız cihazda tutulur.
    func submit(_ score: Int, identity: Identity?) {
        guard score > 0, let identity else { return }
        addLocal(score, uid: identity.uid)
        let joined = isJoined(identity.uid)
        lastSubmission = (score, joined)
        guard joined else { return }
        setPending(pending(identity.uid) + score, uid: identity.uid)
        Task { await flush(identity) }
    }

    /// Bekleyen puanı gönderir. Kural reddederse (ör. çok sık yazma) sonraki oyunda tekrar denenir.
    func flush(_ identity: Identity) async {
        guard !flushing, isJoined(identity.uid) else { return }
        let amount = min(pending(identity.uid), 8000)
        guard amount > 0 else { return }
        flushing = true
        defer { flushing = false }
        let db = store(identity)
        let batch = db.batch()
        for ref in entryRefs(uid: identity.uid, in: db) {
            batch.setData(fields(identity, score: amount, increment: true), forDocument: ref, merge: true)
        }
        do {
            try await batch.commit()
            setPending(max(0, pending(identity.uid) - amount), uid: identity.uid)
        } catch {
            #if DEBUG
            NSLog("Leaderboard flush: %@", error.localizedDescription)
            #endif
        }
    }

    // MARK: Okuma

    func top(_ period: Period, identity: Identity, limit: Int = 50) async throws -> [Entry] {
        let snapshot = try await store(identity).collection("leaderboards").document(period.key).collection("entries")
            .order(by: "score", descending: true)
            .limit(to: limit)
            .getDocuments()
        return snapshot.documents.compactMap(Self.entry)
    }

    /// Kullanıcının kaydı ve sırası (kayıt yoksa nil).
    func mine(_ period: Period, identity: Identity) async throws -> (entry: Entry, rank: Int)? {
        let uid = identity.uid
        let db = store(identity)
        let doc = try await db.collection("leaderboards").document(period.key).collection("entries").document(uid).getDocument()
        guard let entry = Self.entry(doc) else { return nil }
        // Başka cihazda katılmış olabilir.
        if !isJoined(uid) { setJoined(true, uid: uid) }
        let ahead = try await db.collection("leaderboards").document(period.key).collection("entries")
            .whereField("score", isGreaterThan: entry.score)
            .count
            .getAggregation(source: .server)
        return (entry, ahead.count.intValue + 1)
    }

    private static func entry(_ doc: DocumentSnapshot) -> Entry? {
        guard let data = doc.data(), let score = data["score"] as? Int, let name = data["name"] as? String else { return nil }
        return Entry(id: doc.documentID, name: name, avatar: data["avatar"] as? String, score: score)
    }
}
