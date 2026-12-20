import Foundation

/// Kullanıcının tüm tercih ve ilerleme verisi.
/// Misafirken cihazda, giriş yapınca Firestore'da `users/{uid}` dokümanında tutulur.
/// Tek doküman yaklaşımı Firebase ücretsiz (Spark) kotasını en az okuma/yazma ile kullanır.
struct UserData: Codable, Equatable, Sendable {
    var displayName: String?
    /// Profilde seçilen karakter (`ProfileAvatar.id`). Yoksa varsayılan simge/baş harf.
    var avatar: String?

    // Onboarding
    var onboarded = false
    var learnLang: LearningLanguage?
    var level: Level?
    var goal: LearningGoal?
    var exam: Exam?
    var refresh: RefreshOption?
    /// Anlam ve açıklamaların dili. Alan yoksa (eski kayıtlar) Türkçe.
    var explainLang: ExplanationLanguage?

    // Bildirim
    var notifyOn = false
    var notifyHour = 9
    var notifyMinute = 0

    // Kelime durumları (Word.id listeleri)
    var known: [String] = []
    var learning: [String] = []
    var saved: [String] = []
    var customWords: [Word] = []
    var decks: [Deck] = []

    // Bugün kartı
    var todayWordId: String?
    var todayWordShownAt: Date?

    // Pratik
    /// "yyyy-MM-dd" → doğru sayısı
    var dailyPractice: [String: Int] = [:]
    /// Eski sürümlerle uyumluluk için aktif seviyenin tamamlanan adım sayısı.
    var journeyDone = 0
    /// Dil + seviye bazlı tamamlanan alıştırma adımı (ör. "en-A1" → 5).
    var journeyProgress: [String: Int] = [:]

    var widgetMode: WidgetMode = .lock

    var updatedAt = Date()

    enum WidgetMode: String, Codable, Sendable { case lock, home }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        avatar = try? c.decodeIfPresent(String.self, forKey: .avatar)
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? false
        learnLang = try c.decodeIfPresent(LearningLanguage.self, forKey: .learnLang)
        level = try c.decodeIfPresent(Level.self, forKey: .level)
        goal = try c.decodeIfPresent(LearningGoal.self, forKey: .goal)
        exam = try c.decodeIfPresent(Exam.self, forKey: .exam)
        refresh = try c.decodeIfPresent(RefreshOption.self, forKey: .refresh)
        explainLang = try? c.decodeIfPresent(ExplanationLanguage.self, forKey: .explainLang)
        notifyOn = try c.decodeIfPresent(Bool.self, forKey: .notifyOn) ?? false
        notifyHour = try c.decodeIfPresent(Int.self, forKey: .notifyHour) ?? 9
        notifyMinute = try c.decodeIfPresent(Int.self, forKey: .notifyMinute) ?? 0
        known = try c.decodeIfPresent([String].self, forKey: .known) ?? []
        learning = try c.decodeIfPresent([String].self, forKey: .learning) ?? []
        saved = try c.decodeIfPresent([String].self, forKey: .saved) ?? []
        customWords = try c.decodeIfPresent([Word].self, forKey: .customWords) ?? []
        decks = try c.decodeIfPresent([Deck].self, forKey: .decks) ?? []
        todayWordId = try c.decodeIfPresent(String.self, forKey: .todayWordId)
        todayWordShownAt = try c.decodeIfPresent(Date.self, forKey: .todayWordShownAt)
        dailyPractice = try c.decodeIfPresent([String: Int].self, forKey: .dailyPractice) ?? [:]
        journeyDone = try c.decodeIfPresent(Int.self, forKey: .journeyDone) ?? 0
        if let savedProgress = try c.decodeIfPresent([String: Int].self, forKey: .journeyProgress) {
            journeyProgress = savedProgress
        } else if journeyDone > 0 {
            let activeExam = goal == .exam ? exam : nil
            let key = Self.journeyKey(lang: learnLang ?? .en, level: level ?? .b1, exam: activeExam)
            journeyProgress = [key: journeyDone]
        } else {
            journeyProgress = [:]
        }
        widgetMode = try c.decodeIfPresent(WidgetMode.self, forKey: .widgetMode) ?? .lock
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    var notifyTimeText: String { String(format: "%02d:%02d", notifyHour, notifyMinute) }
    var effectiveLang: LearningLanguage { learnLang ?? .en }
    /// Seçilen seviye; öğrenilen dilde yoksa (katalog değiştiyse) o dildeki en yakın seviye.
    var effectiveLevel: Level { effectiveLang.resolve(level) }
    var effectiveRefresh: RefreshOption { refresh ?? .hourly }
    /// Kayıtta öğrenme diliyle aynı dil duruyorsa (İngilizce + İngilizce) Türkçe sayılır.
    var effectiveExplainLang: ExplanationLanguage {
        guard let explainLang, explainLang.isAvailable(for: effectiveLang) else { return .tr }
        return explainLang
    }
    /// Öğrenme amacı “sınav” ise seçilen sınav; değilse nil (kelime önceliği için).
    var effectiveExam: Exam? { goal == .exam ? exam : nil }

    static func journeyKey(lang: LearningLanguage, level: Level, exam: Exam? = nil) -> String {
        if let exam { return "\(lang.rawValue)-\(level.rawValue)-\(exam.rawValue)" }
        return "\(lang.rawValue)-\(level.rawValue)"
    }

    var currentJourneyKey: String {
        Self.journeyKey(lang: effectiveLang, level: effectiveLevel, exam: effectiveExam)
    }

    var currentJourneyDone: Int {
        journeyDone(for: currentJourneyKey)
    }

    func journeyDone(for key: String) -> Int {
        if let stored = journeyProgress[key] { return stored }
        return journeyProgress.isEmpty && key == currentJourneyKey ? journeyDone : 0
    }

    mutating func migrateLegacyJourneyIfNeeded() {
        guard journeyProgress.isEmpty, journeyDone > 0 else { return }
        journeyProgress[currentJourneyKey] = journeyDone
    }

    mutating func setJourneyDone(_ value: Int, for key: String? = nil) {
        let target = key ?? currentJourneyKey
        migrateLegacyJourneyIfNeeded()
        journeyProgress[target] = value
        if target == currentJourneyKey {
            journeyDone = value
        }
    }

    mutating func syncLegacyJourneyDone() {
        journeyDone = currentJourneyDone
    }

    // MARK: Günlük pratik (dil bazlı skor + hesap geneli seri)

    static func dailyPracticeKey(lang: LearningLanguage, day: String) -> String {
        "\(lang.rawValue)|\(day)"
    }

    func dailyScore(for lang: LearningLanguage, day: String) -> Int? {
        if let scoped = dailyPractice[Self.dailyPracticeKey(lang: lang, day: day)] {
            return scoped
        }
        // Eski sürümlerde dil öneki olmadan kaydedilen bugünkü kayıt: yalnızca başka dilde kayıt yoksa geçerli.
        return hasScopedDailyPractice(on: day) ? nil : dailyPractice[day]
    }

    func hasAnyDailyPractice(on day: String) -> Bool {
        if dailyPractice[day] != nil { return true }
        return hasScopedDailyPractice(on: day)
    }

    /// Herhangi bir dilde ("dil|gün") o güne ait kayıt var mı (katalogdan kalkmış diller dahil).
    private func hasScopedDailyPractice(on day: String) -> Bool {
        let suffix = "|" + day
        return dailyPractice.keys.contains { $0.hasSuffix(suffix) }
    }

    mutating func recordDailyPractice(score: Int, lang: LearningLanguage, day: String) {
        dailyPractice[Self.dailyPracticeKey(lang: lang, day: day)] = score
    }
}

/// Hesap bazında bekleyen bulut değişiklikleri (alan ve öğe düzeyinde).
/// Çıkış/çevrim dışı durumda veri kaybını önler ve çoklu cihaz değişikliklerini birleştirir.
struct UserDataPatch: Codable, Equatable, Sendable {
    enum ScalarField: String, Codable, Hashable, Sendable {
        case displayName, avatar, onboarded, learnLang, level, goal, exam, refresh, explainLang
        case notifyOn, notifyHour, notifyMinute
        case todayWordId, todayWordShownAt
        case journeyDone, widgetMode
    }

    var fullReplace = false
    var dirtyScalars: Set<ScalarField> = []

    var displayName: String?
    var avatar: String?
    var onboarded = false
    var learnLang: LearningLanguage?
    var level: Level?
    var goal: LearningGoal?
    var exam: Exam?
    var refresh: RefreshOption?
    // İsteğe bağlı: eski sürümün diske yazdığı bekleyen yamalar bu alan olmadan da çözülür.
    var explainLang: ExplanationLanguage?
    var notifyOn = false
    var notifyHour = 9
    var notifyMinute = 0
    var todayWordId: String?
    var todayWordShownAt: Date?
    var journeyDone = 0
    var widgetMode: UserData.WidgetMode = .lock

    var addedKnown: [String] = []
    var removedKnown: Set<String> = []
    var addedLearning: [String] = []
    var removedLearning: Set<String> = []
    var addedSaved: [String] = []
    var removedSaved: Set<String> = []
    var upsertedCustomWords: [Word] = []
    var removedCustomWordIds: Set<String> = []
    var upsertedDecks: [Deck] = []
    var removedDeckIds: Set<String> = []
    var dailyPracticeUpdates: [String: Int] = [:]
    var journeyProgressUpdates: [String: Int] = [:]

    var isEmpty: Bool {
        !fullReplace
            && dirtyScalars.isEmpty
            && !hasCollectionChanges
    }

    var hasCollectionChanges: Bool {
        !addedKnown.isEmpty || !removedKnown.isEmpty
            || !addedLearning.isEmpty || !removedLearning.isEmpty
            || !addedSaved.isEmpty || !removedSaved.isEmpty
            || !upsertedCustomWords.isEmpty || !removedCustomWordIds.isEmpty
            || !upsertedDecks.isEmpty || !removedDeckIds.isEmpty
            || !dailyPracticeUpdates.isEmpty
            || !journeyProgressUpdates.isEmpty
    }

    /// Firestore `mergeFields` için yalnızca gerçekten değişen alan adları.
    var dirtyFirestoreKeys: Set<String> {
        var keys = Set(dirtyScalars.map(\.rawValue))
        if !addedKnown.isEmpty || !removedKnown.isEmpty { keys.insert("known") }
        if !addedLearning.isEmpty || !removedLearning.isEmpty { keys.insert("learning") }
        if !addedSaved.isEmpty || !removedSaved.isEmpty { keys.insert("saved") }
        if !upsertedCustomWords.isEmpty || !removedCustomWordIds.isEmpty { keys.insert("customWords") }
        if !upsertedDecks.isEmpty || !removedDeckIds.isEmpty { keys.insert("decks") }
        if !dailyPracticeUpdates.isEmpty { keys.insert("dailyPractice") }
        if !journeyProgressUpdates.isEmpty { keys.insert("journeyProgress") }
        if !keys.isEmpty || fullReplace { keys.insert("updatedAt") }
        return keys
    }

    static func full(from data: UserData) -> UserDataPatch {
        var patch = UserDataPatch()
        patch.fullReplace = true
        patch.recordDiff(from: UserData(), to: data)
        return patch
    }

    mutating func recordDiff(from old: UserData, to new: UserData) {
        if old.displayName != new.displayName { dirtyScalars.insert(.displayName); displayName = new.displayName }
        if old.avatar != new.avatar { dirtyScalars.insert(.avatar); avatar = new.avatar }
        if old.onboarded != new.onboarded { dirtyScalars.insert(.onboarded); onboarded = new.onboarded }
        if old.learnLang != new.learnLang { dirtyScalars.insert(.learnLang); learnLang = new.learnLang }
        if old.level != new.level { dirtyScalars.insert(.level); level = new.level }
        if old.goal != new.goal { dirtyScalars.insert(.goal); goal = new.goal }
        if old.exam != new.exam { dirtyScalars.insert(.exam); exam = new.exam }
        if old.refresh != new.refresh { dirtyScalars.insert(.refresh); refresh = new.refresh }
        if old.explainLang != new.explainLang { dirtyScalars.insert(.explainLang); explainLang = new.explainLang }
        if old.notifyOn != new.notifyOn { dirtyScalars.insert(.notifyOn); notifyOn = new.notifyOn }
        if old.notifyHour != new.notifyHour { dirtyScalars.insert(.notifyHour); notifyHour = new.notifyHour }
        if old.notifyMinute != new.notifyMinute { dirtyScalars.insert(.notifyMinute); notifyMinute = new.notifyMinute }
        if old.todayWordId != new.todayWordId { dirtyScalars.insert(.todayWordId); todayWordId = new.todayWordId }
        if old.todayWordShownAt != new.todayWordShownAt { dirtyScalars.insert(.todayWordShownAt); todayWordShownAt = new.todayWordShownAt }
        if old.journeyDone != new.journeyDone { dirtyScalars.insert(.journeyDone); journeyDone = new.journeyDone }
        if old.widgetMode != new.widgetMode { dirtyScalars.insert(.widgetMode); widgetMode = new.widgetMode }

        Self.recordIDDiff(old: old.known, new: new.known, added: &addedKnown, removed: &removedKnown)
        Self.recordIDDiff(old: old.learning, new: new.learning, added: &addedLearning, removed: &removedLearning)
        Self.recordIDDiff(old: old.saved, new: new.saved, added: &addedSaved, removed: &removedSaved)

        // Özel kelimeler
        let oldCustom = Dictionary(uniqueKeysWithValues: old.customWords.map { ($0.id, $0) })
        let newCustom = Dictionary(uniqueKeysWithValues: new.customWords.map { ($0.id, $0) })
        for word in new.customWords where oldCustom[word.id] != word {
            removedCustomWordIds.remove(word.id)
            if let i = upsertedCustomWords.firstIndex(where: { $0.id == word.id }) {
                upsertedCustomWords[i] = word
            } else {
                upsertedCustomWords.append(word)
            }
        }
        for word in old.customWords where newCustom[word.id] == nil {
            upsertedCustomWords.removeAll { $0.id == word.id }
            removedCustomWordIds.insert(word.id)
        }

        // Desteler
        let oldDecks = Dictionary(uniqueKeysWithValues: old.decks.map { ($0.id, $0) })
        let newDecks = Dictionary(uniqueKeysWithValues: new.decks.map { ($0.id, $0) })
        for deck in new.decks where oldDecks[deck.id] != deck {
            removedDeckIds.remove(deck.id)
            if let i = upsertedDecks.firstIndex(where: { $0.id == deck.id }) {
                upsertedDecks[i] = deck
            } else {
                upsertedDecks.append(deck)
            }
        }
        for deck in old.decks where newDecks[deck.id] == nil {
            upsertedDecks.removeAll { $0.id == deck.id }
            removedDeckIds.insert(deck.id)
        }

        for (key, value) in new.dailyPractice where old.dailyPractice[key] != value {
            dailyPracticeUpdates[key] = value
        }
        for (key, value) in new.journeyProgress where old.journeyProgress[key] != value {
            journeyProgressUpdates[key] = value
        }
    }

    /// Bu yamayı önce uygulanmış bir yamanın üstüne sırayla ekler (başarısız yükleme sonrası geri birleştirme).
    func merged(with newer: UserDataPatch) -> UserDataPatch {
        var combined = self
        if newer.fullReplace { combined.fullReplace = true }
        for field in newer.dirtyScalars {
            combined.dirtyScalars.insert(field)
            switch field {
            case .displayName: combined.displayName = newer.displayName
            case .avatar: combined.avatar = newer.avatar
            case .onboarded: combined.onboarded = newer.onboarded
            case .learnLang: combined.learnLang = newer.learnLang
            case .level: combined.level = newer.level
            case .goal: combined.goal = newer.goal
            case .exam: combined.exam = newer.exam
            case .refresh: combined.refresh = newer.refresh
            case .explainLang: combined.explainLang = newer.explainLang
            case .notifyOn: combined.notifyOn = newer.notifyOn
            case .notifyHour: combined.notifyHour = newer.notifyHour
            case .notifyMinute: combined.notifyMinute = newer.notifyMinute
            case .todayWordId: combined.todayWordId = newer.todayWordId
            case .todayWordShownAt: combined.todayWordShownAt = newer.todayWordShownAt
            case .journeyDone: combined.journeyDone = newer.journeyDone
            case .widgetMode: combined.widgetMode = newer.widgetMode
            }
        }
        Self.mergeIDDelta(intoAdded: &combined.addedKnown, intoRemoved: &combined.removedKnown, added: newer.addedKnown, removed: newer.removedKnown)
        Self.mergeIDDelta(intoAdded: &combined.addedLearning, intoRemoved: &combined.removedLearning, added: newer.addedLearning, removed: newer.removedLearning)
        Self.mergeIDDelta(intoAdded: &combined.addedSaved, intoRemoved: &combined.removedSaved, added: newer.addedSaved, removed: newer.removedSaved)

        for id in newer.removedCustomWordIds {
            combined.upsertedCustomWords.removeAll { $0.id == id }
            combined.removedCustomWordIds.insert(id)
        }
        for word in newer.upsertedCustomWords {
            combined.removedCustomWordIds.remove(word.id)
            if let i = combined.upsertedCustomWords.firstIndex(where: { $0.id == word.id }) {
                combined.upsertedCustomWords[i] = word
            } else {
                combined.upsertedCustomWords.append(word)
            }
        }

        for id in newer.removedDeckIds {
            combined.upsertedDecks.removeAll { $0.id == id }
            combined.removedDeckIds.insert(id)
        }
        for deck in newer.upsertedDecks {
            combined.removedDeckIds.remove(deck.id)
            if let i = combined.upsertedDecks.firstIndex(where: { $0.id == deck.id }) {
                combined.upsertedDecks[i] = deck
            } else {
                combined.upsertedDecks.append(deck)
            }
        }

        for (k, v) in newer.dailyPracticeUpdates {
            combined.dailyPracticeUpdates[k] = max(combined.dailyPracticeUpdates[k] ?? 0, v)
        }
        for (k, v) in newer.journeyProgressUpdates {
            combined.journeyProgressUpdates[k] = max(combined.journeyProgressUpdates[k] ?? 0, v)
        }
        return combined
    }

    /// Yamayı uzak profil verisinin üstüne deterministik olarak uygular.
    func apply(to remote: UserData) -> UserData {
        var result = remote
        for field in dirtyScalars {
            switch field {
            case .displayName: result.displayName = displayName
            case .avatar: result.avatar = avatar
            case .onboarded: result.onboarded = onboarded
            case .learnLang: result.learnLang = learnLang
            case .level: result.level = level
            case .goal: result.goal = goal
            case .exam: result.exam = exam
            case .refresh: result.refresh = refresh
            case .explainLang: result.explainLang = explainLang
            case .notifyOn: result.notifyOn = notifyOn
            case .notifyHour: result.notifyHour = notifyHour
            case .notifyMinute: result.notifyMinute = notifyMinute
            case .todayWordId: result.todayWordId = todayWordId
            case .todayWordShownAt: result.todayWordShownAt = todayWordShownAt
            case .journeyDone: result.journeyDone = journeyDone
            case .widgetMode: result.widgetMode = widgetMode
            }
        }

        result.known = Self.applyIDDelta(to: result.known, added: addedKnown, removed: removedKnown)
        result.learning = Self.applyIDDelta(to: result.learning, added: addedLearning, removed: removedLearning)
        result.saved = Self.applyIDDelta(to: result.saved, added: addedSaved, removed: removedSaved)

        if !removedCustomWordIds.isEmpty {
            result.customWords.removeAll { removedCustomWordIds.contains($0.id) }
        }
        for word in upsertedCustomWords {
            if let i = result.customWords.firstIndex(where: { $0.id == word.id }) {
                result.customWords[i] = word
            } else {
                result.customWords.append(word)
            }
        }

        if !removedDeckIds.isEmpty {
            result.decks.removeAll { removedDeckIds.contains($0.id) }
        }
        for deck in upsertedDecks {
            if let i = result.decks.firstIndex(where: { $0.id == deck.id }) {
                var mergedDeck = deck
                var seen = Set(result.decks[i].wordIds)
                var mergedIds = result.decks[i].wordIds
                for id in deck.wordIds where seen.insert(id).inserted {
                    mergedIds.append(id)
                }
                mergedDeck.wordIds = mergedIds
                result.decks[i] = mergedDeck
            } else {
                result.decks.append(deck)
            }
        }

        for (k, v) in dailyPracticeUpdates {
            result.dailyPractice[k] = max(result.dailyPractice[k] ?? 0, v)
        }
        for (k, v) in journeyProgressUpdates {
            result.journeyProgress[k] = max(result.journeyProgress[k] ?? 0, v)
        }
        if !journeyProgressUpdates.isEmpty || dirtyScalars.contains(.level) || dirtyScalars.contains(.learnLang) || dirtyScalars.contains(.goal) || dirtyScalars.contains(.exam) {
            result.syncLegacyJourneyDone()
        }
        return result
    }

    private static func recordIDDiff(old: [String], new: [String], added: inout [String], removed: inout Set<String>) {
        let oldSet = Set(old)
        let newSet = Set(new)
        for id in new where !oldSet.contains(id) {
            removed.remove(id)
            if !added.contains(id) { added.append(id) }
        }
        for id in old where !newSet.contains(id) {
            added.removeAll { $0 == id }
            removed.insert(id)
        }
    }

    private static func mergeIDDelta(intoAdded: inout [String], intoRemoved: inout Set<String>, added: [String], removed: Set<String>) {
        for id in removed {
            intoAdded.removeAll { $0 == id }
            intoRemoved.insert(id)
        }
        for id in added {
            intoRemoved.remove(id)
            if !intoAdded.contains(id) { intoAdded.append(id) }
        }
    }

    private static func applyIDDelta(to list: [String], added: [String], removed: Set<String>) -> [String] {
        var out = removed.isEmpty ? list : list.filter { !removed.contains($0) }
        var seen = Set(out)
        for id in added where seen.insert(id).inserted {
            out.append(id)
        }
        return out
    }
}

struct Deck: Codable, Identifiable, Hashable, Sendable {
    var id: String = UUID().uuidString
    var name: String
    var wordIds: [String] = []
}
