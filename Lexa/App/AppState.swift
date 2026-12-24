import FirebaseAnalytics
import FirebaseFirestore
import Foundation
import Observation

/// Uygulamanın tek doğruluk kaynağı (single source of truth).
/// ViewModel'ler veriyi buradan okur ve `update` ile değiştirir; kalıcılık ve
/// Firestore senkronu burada merkezi olarak yönetilir.
@MainActor
@Observable
final class AppState {
    enum Phase: Equatable {
        case launching
        case landing
        case onboarding
        case ready
        case main
    }

    private(set) var phase: Phase = .launching
    private(set) var data = UserData()
    private(set) var user: AuthUser?
    private(set) var isGuest = false
    /// Kelime seti ya da açıklama dili değişince değişir (önbellekli havuzlar buna bakar).
    var wordsVersion: Int { wordsRevision * 2 + (data.effectiveExplainLang == .en ? 1 : 0) }
    private var wordsRevision = 0
    /// Dil/seviye kataloğu güncellenince artar (seçim listeleri buna bakar).
    private(set) var catalogRevision = 0
    /// İndirilmekte olan dil (seçim kartında yükleniyor göstergesi için).
    private(set) var preparingLanguage: LearningLanguage?
    /// Etkin dilin kelimeleri indirilemedi (Bugün'de “Tekrar dene” gösterilir).
    private(set) var wordsDownloadFailed = false
    private(set) var syncError: String?
    private(set) var syncBlocked = false
    private(set) var isSyncing = false
    var selectedTab: MainTab = .today
    var toast: ToastMessage?

    /// Veri setindeki hâliyle (Türkçe açıklamalı) kelimeler.
    private(set) var baseWords: WordRepository
    @ObservationIgnored private var englishWords: WordRepository?
    /// Kullanıcının seçtiği açıklama dilindeki kelimeler.
    var words: WordRepository {
        guard data.effectiveExplainLang == .en else { return baseWords }
        if let englishWords { return englishWords }
        let built = baseWords.explained(in: .en)
        englishWords = built
        return built
    }
    let auth: AuthServicing
    let repository: UserRepositing
    let dictionary: DictionaryServicing
    let speech: SpeechService
    let notifications: NotificationService
    private let saveDebounce: Duration

    @ObservationIgnored private var sessionId = UUID()
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var remoteSaveTask: Task<Void, Never>?
    @ObservationIgnored private var pendingPatch = UserDataPatch()
    @ObservationIgnored private var inFlightPatch: UserDataPatch?
    @ObservationIgnored private var isDeletingAccount = false
    @ObservationIgnored private var lastSyncErrorToastAt: Date?

    init(
        words: WordRepository = WordRepository(),
        auth: AuthServicing,
        repository: UserRepositing,
        dictionary: DictionaryServicing,
        speech: SpeechService? = nil,
        notifications: NotificationService? = nil,
        saveDebounce: Duration = .milliseconds(1500)
    ) {
        self.baseWords = words
        self.auth = auth
        self.repository = repository
        self.dictionary = dictionary
        self.speech = speech ?? .shared
        self.notifications = notifications ?? NotificationService()
        self.saveDebounce = saveDebounce
    }

    var adAudience: AdAudience? {
        if let user { return .account(user.uid) }
        return isGuest ? .guest : nil
    }

    var isSignedIn: Bool { user != nil }
    var hasPendingSync: Bool { !pendingPatch.isEmpty || inFlightPatch != nil }
    private var storeKey: String { user?.uid ?? "guest" }

    @discardableResult
    private func beginSession() -> UUID {
        loadTask?.cancel()
        loadTask = nil
        remoteSaveTask?.cancel()
        remoteSaveTask = nil
        let sid = UUID()
        sessionId = sid
        return sid
    }

    // MARK: - Açılış

    func bootstrap() async {
        let sid = beginSession()
        syncError = nil
        syncBlocked = false
        pendingPatch = UserDataPatch()
        inFlightPatch = nil

        if let current = auth.currentUser {
            user = current
            isGuest = false
            data = LocalStore.load(key: current.uid) ?? UserData()
            pendingPatch = LocalStore.loadPending(uid: current.uid) ?? UserDataPatch()
            phase = data.onboarded ? .main : .onboarding

            if LocalStore.pendingDeletionUid == current.uid {
                // Yarıda kalan silme işlemi tamamlanana kadar bulut yazmalarını durdur.
                syncBlocked = true
                syncError = L10n.text("Hesap silme işlemi tamamlanmamış. Profil › Hesabı Sil üzerinden tamamlayabilirsin.")
                publishWidget()
                return
            }

            publishWidget()
            let task = Task<Void, Never> { [weak self] in
                guard let self else { return }
                await self.loadRemoteProfile(uid: current.uid, session: sid)
            }
            loadTask = task
            await task.value
        } else if LocalStore.lastSessionKey == "guest", let local = LocalStore.load(key: "guest") {
            isGuest = true
            user = nil
            data = local
            phase = local.onboarded ? .main : .onboarding
            publishWidget()
        } else {
            user = nil
            isGuest = false
            phase = .landing
        }
    }

    private func loadRemoteProfile(uid: String, session sid: UUID) async {
        isSyncing = true
        defer {
            if sessionId == sid { isSyncing = false }
        }
        do {
            let remote = try await repository.load(uid: uid)
            guard !Task.isCancelled, sessionId == sid, user?.uid == uid else { return }
            syncBlocked = false
            syncError = nil
            if let remote {
                let pending = combinedPendingPatch()
                let merged = pending.isEmpty ? remote : pending.apply(to: remote)
                data = merged
                LocalStore.save(merged, key: uid)
                phase = merged.onboarded ? .main : .onboarding
                publishWidget()
                // Başka cihazda yeni bir dil seçilmiş olabilir: kelimeleri hazırla.
                if activeLanguageNeedsWords {
                    Task { _ = await prepareLanguage(merged.effectiveLang) }
                }
                if !pending.isEmpty {
                    await flushPendingSync()
                }
            } else if data.onboarded {
                // Sunucuda belge gerçekten yok ama yerel profil tamamlanmış: güvenle yükle.
                pendingPatch.fullReplace = true
                LocalStore.savePending(combinedPendingPatch(), uid: uid)
                await flushPendingSync()
            }
        } catch {
            guard !Task.isCancelled, sessionId == sid, user?.uid == uid else { return }
            // Uzak profil okunamadı: yerel veriyi koru, boş/eski veriyle bulutu ezme.
            if !data.onboarded {
                syncBlocked = true
            }
            syncError = L10n.text("Bulut verisi yüklenemedi. İnternetini kontrol edip tekrar dene.")
        }
    }

    /// Firebase Hosting'deki dil/seviye kataloğunda ve kelime dosyalarında değişiklik varsa indirip uygular.
    /// Etkin dil ve daha önce indirilmiş diller tazelenir.
    func refreshWords() async {
        await refreshCatalog()
        let languages = [data.effectiveLang] + WordSync.downloadedLanguages()
        if let fresh = await WordSync.refresh(languages) {
            applyWords(fresh)
        }
        if !words.hasWords(for: data.effectiveLang) {
            _ = await prepareLanguage(data.effectiveLang)
        }
    }

    /// Kataloğu tazeler; değiştiyse dil/seviye listeleri ve widget yeniden çizilir.
    func refreshCatalog() async {
        guard let catalog = await CatalogSync.refresh(), catalog != LanguageCatalog.current else { return }
        LanguageCatalog.install(catalog)
        catalogRevision += 1
        // Seviye adları/renkleri değişmiş olabilir: kelimeye bağlı ekranlar da yenilensin.
        wordsRevision += 1
        publishWidget()
    }

    /// Seçim listelerinde gösterilen diller (gözlemlenir: katalog değişince liste yenilenir).
    var languageOptions: [LearningLanguage] {
        _ = catalogRevision
        return LearningLanguage.selectable(including: data.learnLang)
    }

    /// Dilde sunulan seviyeler (gözlemlenir).
    func levelOptions(for lang: LearningLanguage) -> [Level] {
        _ = catalogRevision
        return lang.levels
    }

    /// Dilin kelimeleri cihazda yoksa indirir. Kelimeler hazırsa (ya da indirildiyse) true.
    /// Yerleşik diller (yedekte kelimesi olanlar) hemen true döner.
    func prepareLanguage(_ lang: LearningLanguage) async -> Bool {
        if words.hasWords(for: lang) {
            if lang == data.effectiveLang { wordsDownloadFailed = false }
            return true
        }
        if preparingLanguage == lang { return false }
        preparingLanguage = lang
        defer { if preparingLanguage == lang { preparingLanguage = nil } }
        let outcome = await WordSync.download(lang)
        if outcome == .updated {
            applyWords(WordSync.localWords())
        }
        let ready = words.hasWords(for: lang)
        if lang == data.effectiveLang { wordsDownloadFailed = !ready }
        return ready
    }

    /// Keşfet'te ayrıntısı açılacak kelime; ekran açınca sıfırlar.
    var wordToOpen: String?

    func openWord(id: String) {
        wordToOpen = id
        selectedTab = .explore
    }

    /// Paylaşılan bağlantıdaki kelimeyi hazırlar. Kelime cihazda yoksa dilini indirir, dil varsa kelimeleri tazeler.
    func prepareSharedWord(id: String) async -> Bool {
        if word(id: id) != nil { return true }
        if let code = id.split(separator: ":").first, let lang = LearningLanguage(rawValue: String(code)),
           LearningLanguage.allCases.contains(lang) {
            showToast(ToastMessage(title: L10n.text("Kelime açılıyor…"), symbol: "arrow.down.circle"))
            // Aynı dil zaten iniyorsa (ör. ilk açılış) onu bekle.
            for _ in 0..<150 where preparingLanguage == lang { try? await Task.sleep(for: .milliseconds(200)) }
            if words.hasWords(for: lang) {
                await refreshWords()
            } else {
                _ = await prepareLanguage(lang)
            }
        }
        guard word(id: id) == nil else { return true }
        showToast(ToastMessage(title: L10n.text("Kelime açılamadı"),
                               detail: L10n.text("İnternet bağlantını kontrol edip tekrar dene."),
                               symbol: "exclamationmark.circle"))
        return false
    }

    /// Kelimeleri indirilemeyen dil (seçim ekranında uyarı gösterilir).
    private(set) var languageDownloadError: LearningLanguage?

    /// Dil seçimi: kelimeler cihazdaysa hemen uygular; değilse indirir, indirilemezse uyarır.
    func whenLanguageReady(_ lang: LearningLanguage, then apply: @escaping @MainActor () -> Void) {
        languageDownloadError = nil
        if words.hasWords(for: lang) {
            apply()
            return
        }
        guard preparingLanguage == nil else { return }
        Task {
            if await prepareLanguage(lang) {
                apply()
            } else {
                // Seçim listesinin altında `LanguageDownloadNotice` gösterilir.
                languageDownloadError = lang
            }
        }
    }

    private func applyWords(_ fresh: [Word]) {
        guard !fresh.isEmpty else { return }
        baseWords = WordRepository(words: fresh)
        englishWords = nil
        wordsRevision += 1
        publishWidget()
    }

    /// Etkin dilin kelimeleri hazır değil (yeni dil, henüz indirilmedi).
    var activeLanguageNeedsWords: Bool {
        _ = wordsRevision
        return !words.hasWords(for: data.effectiveLang)
    }

    /// Uygulama öne geldiğinde bildirim penceresini tazeler ve bekleyen bulut eşitlemesini dener.
    func handleForeground() {
        guard phase == .main else { return }
        rescheduleNotification()
        if activeLanguageNeedsWords, preparingLanguage == nil {
            Task { _ = await prepareLanguage(data.effectiveLang) }
        }
        if isSignedIn, (syncBlocked || hasPendingSync || syncError != nil) {
            Task { await retrySync(silent: true) }
        }
    }

    /// Başarısız veya bekleyen bulut eşitlemesini yeniden dener.
    func retrySync(silent: Bool = false) async {
        guard let uid = user?.uid, !isDeletingAccount else { return }
        guard LocalStore.pendingDeletionUid != uid else { return }
        let sid = sessionId
        if syncBlocked {
            await loadRemoteProfile(uid: uid, session: sid)
        } else if hasPendingSync {
            await flushPendingSync()
        } else {
            syncError = nil
        }
        if !silent, sessionId == sid, user?.uid == uid {
            if syncError == nil {
                showToast(ToastMessage(title: L10n.text("Verilerin eşitlendi"), symbol: "checkmark.icloud", tone: .mint))
            } else {
                showToast(ToastMessage(title: L10n.text("Eşitleme başarısız"), detail: syncError, symbol: "exclamationmark.icloud"))
            }
        }
    }

    // MARK: - Veri güncelleme

    func update(_ change: (inout UserData) -> Void) {
        let old = data
        var copy = data
        change(&copy)
        guard copy != old else { return }
        copy.updatedAt = Date()
        data = copy
        persist(diffFrom: old)
    }

    /// Yalnızca cihaza özgü geçici alanları (ör. aktif widget kelimesi işaretçisi) günceller;
    /// Firestore yazması tetiklemez, başka cihazlardaki desteleri/ilerlemeyi etkilemez.
    private func updateLocalOnly(_ change: (inout UserData) -> Void) {
        let old = data
        var copy = data
        change(&copy)
        guard copy != old else { return }
        data = copy
        guard isSignedIn || isGuest else { return }
        LocalStore.save(data, key: storeKey)
    }

    private func combinedPendingPatch() -> UserDataPatch {
        if let inFlight = inFlightPatch {
            return inFlight.merged(with: pendingPatch)
        }
        return pendingPatch
    }

    private func persist(diffFrom old: UserData) {
        // Oturum kapalıyken (landing fazında) misafir dosyasına yanlışlıkla yazma.
        if isSignedIn || isGuest || phase == .onboarding || phase == .ready {
            LocalStore.save(data, key: storeKey)
            LocalStore.lastSessionKey = storeKey
        }
        publishWidget()
        guard let uid = user?.uid, !isDeletingAccount, LocalStore.pendingDeletionUid != uid else { return }

        pendingPatch.recordDiff(from: old, to: data)
        LocalStore.savePending(combinedPendingPatch(), uid: uid)

        // Uzak okuma başarısız olduysa (syncBlocked) yerel farklar diskte birikir ama
        // başarılı bir okuma olmadan buluta yazılmaz.
        guard !syncBlocked else { return }
        scheduleRemoteFlush(for: uid)
    }

    private func scheduleRemoteFlush(for uid: String) {
        remoteSaveTask?.cancel()
        let sid = sessionId
        let delay = saveDebounce
        remoteSaveTask = Task { [weak self] in
            if delay > .zero {
                try? await Task.sleep(for: delay)
            }
            guard let self, !Task.isCancelled, self.sessionId == sid, self.user?.uid == uid else { return }
            await self.flushPendingSync()
        }
    }

    /// Bekleyen tüm farkları atomik olarak buluta gönderir.
    func flushPendingSync() async {
        guard let uid = user?.uid, !syncBlocked, !isDeletingAccount, LocalStore.pendingDeletionUid != uid else { return }
        guard inFlightPatch == nil else { return }
        guard !pendingPatch.isEmpty else {
            LocalStore.removePending(uid: uid)
            syncError = nil
            return
        }

        let sid = sessionId
        let patchToSend = pendingPatch
        inFlightPatch = patchToSend
        pendingPatch = UserDataPatch()
        // Gönderim başarısız olursa hiçbir değişiklik kaybolmasın diye diskte tut.
        LocalStore.savePending(patchToSend, uid: uid)
        isSyncing = true

        let snapshot = data
        do {
            let merged = try await repository.apply(patchToSend, base: snapshot, uid: uid)
            guard sessionId == sid, user?.uid == uid else {
                // Oturum değiştiyse bile gönderilen parça sunucuya ulaştı; eski uid'in disk kaydını temizle.
                if inFlightPatch == patchToSend { inFlightPatch = nil }
                LocalStore.removePending(uid: uid)
                return
            }
            inFlightPatch = nil
            isSyncing = false
            syncError = nil
            if pendingPatch.isEmpty {
                LocalStore.removePending(uid: uid)
                if merged != data {
                    data = merged
                    LocalStore.save(merged, key: uid)
                    publishWidget()
                }
            } else {
                // Gönderim sırasında yeni yerel değişiklik yapıldı: birleştirilmiş uzak verinin üstüne uygula ve tekrar gönder.
                let nextLocal = pendingPatch.apply(to: merged)
                data = nextLocal
                LocalStore.save(nextLocal, key: uid)
                LocalStore.savePending(pendingPatch, uid: uid)
                publishWidget()
                scheduleRemoteFlush(for: uid)
            }
        } catch {
            // Hata: gönderilemeyen yamayı yeni yerel değişikliklerin önüne geri koy ve diskte koru.
            let restored = patchToSend.merged(with: pendingPatch)
            LocalStore.savePending(restored, uid: uid)
            guard sessionId == sid, user?.uid == uid else {
                if inFlightPatch == patchToSend { inFlightPatch = nil }
                return
            }
            inFlightPatch = nil
            pendingPatch = restored
            isSyncing = false
            syncError = L10n.text("Değişikliklerin buluta kaydedilemedi. Bağlantı kurulunca tekrar denenecek.")
            notifySyncFailureIfNeeded()
        }
    }

    private func notifySyncFailureIfNeeded() {
        let now = Date()
        if let last = lastSyncErrorToastAt, now.timeIntervalSince(last) < 15 { return }
        lastSyncErrorToastAt = now
        showToast(ToastMessage(
            title: L10n.text("Bulut kaydı bekliyor"),
            detail: L10n.text("Değişikliklerin cihazda güvende; internet gelince eşitlenecek."),
            symbol: "icloud.slash",
            duration: 3
        ))
    }

    // MARK: - Oturum

    func continueAsGuest() {
        _ = beginSession()
        isGuest = true
        user = nil
        syncError = nil
        syncBlocked = false
        pendingPatch = UserDataPatch()
        inFlightPatch = nil
        LocalStore.lastSessionKey = "guest"
        data = LocalStore.load(key: "guest") ?? UserData()
        phase = data.onboarded ? .main : .onboarding
        publishWidget()
    }

    func startOnboarding() {
        phase = .onboarding
    }

    /// Giriş / kayıt sonrası: buluttaki veri varsa onu kullan, yoksa misafir ilerlemesini taşı.
    /// Okuma hatası durumunda mevcut hesap verisinin üstüne asla boş profil yazılmaz.
    func didAuthenticate(_ authUser: AuthUser, isNewAccount: Bool) async {
        var guestData = data
        // "LEXA hazır!" ekranından gelindiyse kurulum tamamlanmış sayılır.
        if phase == .ready { guestData.onboarded = true }

        // Analytics'e kullanıcı kimliği veya öğrenme içeriği gönderilmez.
        Analytics.logEvent(isNewAccount ? AnalyticsEventSignUp : AnalyticsEventLogin,
                           parameters: [AnalyticsParameterMethod: String(describing: authUser.provider)])
        let sid = beginSession()
        let wasGuest = isGuest
        user = authUser
        isGuest = false
        if wasGuest {
            // Misafirin tablo kayıtları silinir; cihazdaki puanları hesaba geçer.
            Task { await Leaderboard.shared.guestBecameAccount(uid: authUser.uid) }
        }
        syncError = nil
        syncBlocked = false
        inFlightPatch = nil

        if LocalStore.pendingDeletionUid == authUser.uid {
            data = LocalStore.load(key: authUser.uid) ?? UserData()
            pendingPatch = UserDataPatch()
            syncBlocked = true
            syncError = L10n.text("Hesap silme işlemi tamamlanmamış. Profil › Hesabı Sil üzerinden tamamlayabilirsin.")
            phase = data.onboarded ? .main : .onboarding
            publishWidget()
            return
        }

        let savedPending = LocalStore.loadPending(uid: authUser.uid) ?? UserDataPatch()

        if isNewAccount {
            var resolved = guestData
            if resolved.displayName == nil { resolved.displayName = authUser.displayName }
            data = resolved
            LocalStore.save(resolved, key: authUser.uid)
            LocalStore.lastSessionKey = authUser.uid
            phase = resolved.onboarded ? .main : .onboarding
            publishWidget()

            do {
                try await repository.save(resolved, uid: authUser.uid)
                guard sessionId == sid, user?.uid == authUser.uid else { return }
                // Misafir kopyasını yalnızca buluta yazma başarıyla tamamlandıktan sonra sil.
                LocalStore.remove(key: "guest")
                LocalStore.removePending(uid: authUser.uid)
                pendingPatch = UserDataPatch()
            } catch {
                guard sessionId == sid, user?.uid == authUser.uid else { return }
                let initialPatch = UserDataPatch.full(from: resolved)
                pendingPatch = initialPatch
                LocalStore.savePending(initialPatch, uid: authUser.uid)
                syncError = L10n.text("Değişikliklerin buluta kaydedilemedi. Bağlantı kurulunca tekrar denenecek.")
                notifySyncFailureIfNeeded()
            }
            return
        }

        // Mevcut hesaba giriş: okuma hatasını, doğrulanmış eksik belgeden ayır.
        do {
            let remote = try await repository.load(uid: authUser.uid)
            guard sessionId == sid, user?.uid == authUser.uid else { return }

            if let remote {
                if remote.onboarded || !guestData.onboarded {
                    let resolved = savedPending.isEmpty ? remote : savedPending.apply(to: remote)
                    data = resolved
                    pendingPatch = savedPending
                    LocalStore.save(resolved, key: authUser.uid)
                    LocalStore.lastSessionKey = authUser.uid
                    phase = resolved.onboarded ? .main : .onboarding
                    publishWidget()
                    if !savedPending.isEmpty {
                        await flushPendingSync()
                    }
                } else {
                    // Bulutta belge var ama kurulum tamamlanmamış; misafir kurulumunu üzerine birleştir.
                    var guestPatch = UserDataPatch()
                    guestPatch.recordDiff(from: remote, to: guestData)
                    let combined = savedPending.merged(with: guestPatch)
                    var resolved = combined.apply(to: remote)
                    if resolved.displayName == nil { resolved.displayName = authUser.displayName }
                    data = resolved
                    pendingPatch = combined
                    LocalStore.save(resolved, key: authUser.uid)
                    LocalStore.savePending(combined, uid: authUser.uid)
                    LocalStore.lastSessionKey = authUser.uid
                    phase = resolved.onboarded ? .main : .onboarding
                    publishWidget()
                    await flushPendingSync()
                }
            } else {
                // Sunucuda bu UID için belge gerçekten yok (doğrulanmış eksik belge).
                let localCached = LocalStore.load(key: authUser.uid)
                var resolved = (localCached?.onboarded == true ? localCached! : guestData)
                if !savedPending.isEmpty {
                    resolved = savedPending.apply(to: resolved)
                }
                if resolved.displayName == nil { resolved.displayName = authUser.displayName }
                data = resolved
                LocalStore.save(resolved, key: authUser.uid)
                LocalStore.lastSessionKey = authUser.uid
                phase = resolved.onboarded ? .main : .onboarding
                publishWidget()

                do {
                    try await repository.save(resolved, uid: authUser.uid)
                    guard sessionId == sid, user?.uid == authUser.uid else { return }
                    LocalStore.removePending(uid: authUser.uid)
                    pendingPatch = UserDataPatch()
                } catch {
                    guard sessionId == sid, user?.uid == authUser.uid else { return }
                    let fullPatch = UserDataPatch.full(from: resolved)
                    pendingPatch = fullPatch
                    LocalStore.savePending(fullPatch, uid: authUser.uid)
                    syncError = L10n.text("Değişikliklerin buluta kaydedilemedi. Bağlantı kurulunca tekrar denenecek.")
                    notifySyncFailureIfNeeded()
                }
            }
        } catch {
            guard sessionId == sid, user?.uid == authUser.uid else { return }
            // Okuma hatası: mevcut hesap verisi üstüne ASLA yazma! Yerel kopyayı koru ve bulut kaydını durdur.
            let localCached = LocalStore.load(key: authUser.uid)
            let base = localCached ?? guestData
            let resolved = savedPending.isEmpty ? base : savedPending.apply(to: base)
            data = resolved
            pendingPatch = savedPending
            syncBlocked = true
            syncError = L10n.text("Profilin buluttan okunamadı. Verilerini korumak için bulut kaydı duraklatıldı.")
            LocalStore.lastSessionKey = authUser.uid
            phase = resolved.onboarded ? .main : .onboarding
            publishWidget()
            showToast(ToastMessage(
                title: L10n.text("Profil buluttan okunamadı"),
                detail: L10n.text("İnternetini kontrol edip Profil’den tekrar dene."),
                symbol: "exclamationmark.icloud",
                duration: 3.5
            ))
        }
    }

    /// Bekleyen değişiklikleri göndermeyi dener (başarısız olursa cihazda saklar) ve oturumu temizce kapatır.
    func signOut() async {
        remoteSaveTask?.cancel()
        remoteSaveTask = nil
        if let uid = user?.uid, !syncBlocked, !isDeletingAccount, LocalStore.pendingDeletionUid != uid, !pendingPatch.isEmpty {
            await flushPendingSync()
        }
        await PushRegistration.shared.forgetAccount()
        try? auth.signOut()
        resetSession()
    }

    /// Hesabı kalıcı olarak siler: adımlar yarıda kalırsa güvenli biçimde devam edebilir
    /// ve bu sırada profil yazmaları durdurulur.
    func deleteAccount(reauth method: ReauthMethod) async throws {
        guard let uid = user?.uid else { return }
        loadTask?.cancel()
        loadTask = nil
        remoteSaveTask?.cancel()
        remoteSaveTask = nil
        isDeletingAccount = true
        defer { isDeletingAccount = false }

        try await auth.reauthenticate(method)

        // Silme başlamadan önce işaretle: yarıda kalırsa uygulama buluta geri yazmasın.
        LocalStore.pendingDeletionUid = uid
        syncBlocked = true

        do {
            // Liderlik tablosundaki ad ve puanlar da kaldırılır. Kurallar henüz yayınlanmadıysa
            // (izin yok) tabloda kayıt da olamaz; bu durumda silme engellenmez.
            do {
                try await Leaderboard.shared.removeAll(uid: uid)
            } catch let error as NSError where error.domain == FirestoreErrorDomain && error.code == FirestoreErrorCode.permissionDenied.rawValue {}
            try await repository.delete(uid: uid)
        } catch {
            throw AuthFailure.message(L10n.text("Verilerin silinemedi. İnternetini kontrol edip tekrar dene."))
        }

        var appleCode: String?
        if case .apple(let credential) = method { appleCode = credential.authorizationCode }
        do {
            try await auth.deleteCurrentUser(appleAuthorizationCode: appleCode)
        } catch {
            syncError = L10n.text("Bulut verilerin silindi ancak hesap kapatılamadı. Tekrar deneyerek işlemi tamamla.")
            throw AuthFailure.message(L10n.text("Bulut verilerin silindi ancak hesap kapatılamadı. Tekrar deneyerek işlemi tamamla."))
        }

        LocalStore.pendingDeletionUid = nil
        LocalStore.remove(key: uid)
        LocalStore.removePending(uid: uid)
        resetSession()
        showToast(ToastMessage(title: L10n.text("Hesabın silindi"), detail: L10n.text("Tüm verilerin kaldırıldı."), symbol: "trash"))
    }

    private func resetSession() {
        _ = beginSession()
        user = nil
        isGuest = false
        data = UserData()
        pendingPatch = UserDataPatch()
        inFlightPatch = nil
        syncError = nil
        syncBlocked = false
        isSyncing = false
        LocalStore.lastSessionKey = nil
        clearDeviceSessionState()
        selectedTab = .today
        phase = .landing
    }

    /// Hesaptan çıkınca veya hesap silinince cihaza özgü bildirim, günlük seçim ve widget içeriğini temizler.
    private func clearDeviceSessionState() {
        notifications.cancel()
        UserDefaults.standard.removeObject(forKey: Self.dailyPinKey)
        WidgetBridge.reset()
    }

    func finishOnboardingSteps() {
        if isSignedIn {
            completeOnboarding()
        } else {
            phase = .ready
        }
    }

    func completeOnboarding() {
        Analytics.logEvent(AnalyticsEventTutorialComplete, parameters: nil)
        update { $0.onboarded = true }
        selectedTab = .today
        phase = .main
    }

    func backToLanding() {
        phase = .landing
    }

    // MARK: - Bugünün kelimesi

    /// Bugünün kelimesi. Widget ile aynı takvimden okunur (bkz. `todaySchedule`),
    /// böylece widget'a basıp uygulamayı açınca aynı kelime görünür.
    @discardableResult
    func syncTodayWord(now: Date = Date()) -> Word? {
        guard let schedule = todaySchedule(now: now),
              let current = schedule.current(at: now) else { return nil }
        WidgetBridge.publish(schedule)
        guard let id = current.entry.id, let word = word(id: id) else {
            updateLocalOnly {
                $0.todayWordId = nil
                $0.todayWordShownAt = nil
            }
            return nil
        }
        if data.todayWordId != id || data.todayWordShownAt != current.start {
            updateLocalOnly {
                $0.todayWordId = id
                $0.todayWordShownAt = current.start
            }
        }
        return word
    }

    /// Bugün ekranının bir sonraki kelime değişim zamanı (ekran açıkken otomatik yenileme için).
    func nextTodayRefreshDate(now: Date = Date()) -> Date? {
        guard let schedule = todaySchedule(now: now),
              let current = schedule.current(at: now),
              current.entry.id != nil else { return nil }
        let nextDate = current.start.addingTimeInterval(schedule.interval)
        return nextDate > now ? nextDate : now.addingTimeInterval(schedule.interval)
    }

    private var scheduleKey: String {
        var parts = [data.effectiveLang.rawValue, data.effectiveLevel.rawValue,
                     data.effectiveExam?.rawValue ?? "-", String(data.effectiveRefresh.rawValue)]
        // Türkçede anahtar eskisiyle aynı kalır (güncellemede widget takvimi sıfırlanmaz).
        if data.effectiveExplainLang != .tr { parts.append(data.effectiveExplainLang.rawValue) }
        return parts.joined(separator: "|")
    }

    /// Kelime takvimi: şu anki kelime + sıradaki kelimeler, her biri başlangıç zamanıyla.
    /// - Ayarlar aynıysa şu anki kelime App Group'taki takvimden alınır (widget'ın gösterdiği kelime).
    /// - Sıradaki kelimeler ayarlara ve başlangıç anına göre deterministik karıştırılır; “Biliyorum”
    ///   denen kelimeler çıkarılır. Aynı girdiler hep aynı takvimi üretir (widget gereksiz yenilenmez).
    func todaySchedule(now: Date = Date()) -> WidgetSnapshot? {
        let pool = remainingWords()
        let key = scheduleKey
        let interval = TimeInterval(max(data.effectiveRefresh.rawValue, 15) * 60)
        guard !pool.isEmpty else {
            let meaning: String
            if let exam = data.effectiveExam {
                meaning = L10n.text("%@ (%@) paketi tamamlandı.", exam.name, data.effectiveLevel.rawValue)
            } else {
                meaning = L10n.text("Tüm kelimeleri biliyorsun.")
            }
            let done = WidgetSnapshot.Entry(word: L10n.text("Tebrikler!"), ipa: nil, meaning: meaning, level: nil)
            return WidgetSnapshot(entries: [done], refreshMinutes: data.effectiveRefresh.rawValue,
                                  languageName: data.effectiveLang.name, scheduleKey: key)
        }

        var current: Word
        var start: Date
        if let shared = SharedStore.read(), shared.scheduleKey == key,
           let scheduled = shared.current(at: now), let id = scheduled.entry.id,
           let word = pool.first(where: { $0.id == id }) {
            current = word
            start = scheduled.start
        } else if let id = data.todayWordId, let word = pool.first(where: { $0.id == id }),
                  let shownAt = data.todayWordShownAt, now.timeIntervalSince(shownAt) < interval {
            // Takvim yok ama uygulamanın gösterdiği kelime hâlâ geçerli (ör. güncellemeden sonra ilk açılış).
            current = word
            start = shownAt
        } else {
            current = pool.randomElement()!
            start = now
        }

        var upcoming = pool.filter { $0.id != current.id }
        var generator = SeededGenerator(seed: Self.stableHash("\(key)|\(Int(start.timeIntervalSince1970))"))
        upcoming.shuffle(using: &generator)

        let entries = [current.widgetEntry(start: start)]
            + upcoming.prefix(23).enumerated().map { offset, word in
                word.widgetEntry(start: start.addingTimeInterval(TimeInterval(offset + 1) * interval))
            }
        return WidgetSnapshot(entries: entries, refreshMinutes: data.effectiveRefresh.rawValue,
                              languageName: data.effectiveLang.name, scheduleKey: key)
    }

    /// Uygulama açılışları arasında değişmeyen hash (Swift'in `Hasher`'ı her açılışta farklıdır).
    private static func stableHash(_ text: String) -> UInt64 {
        text.utf8.reduce(0xcbf29ce484222325) { ($0 ^ UInt64($1)) &* 0x100000001b3 }
    }

    func word(id: String) -> Word? {
        words.word(id: id, custom: data.customWords)
    }

    // MARK: - Widget

    func publishWidget() {
        guard data.onboarded || phase == .main else { return }
        if let schedule = todaySchedule() { WidgetBridge.publish(schedule) }
        // Günün kelimesi planı da güncel kalsın (değişmediyse servis hiçbir şey yapmaz).
        rescheduleNotification()
    }

    // MARK: - Bildirim

    /// Günün kelimesi bildirimi — widget kelimesinden bağımsız.
    /// iOS'un 64 bekleyen bildirim sınırına uyarak önümüzdeki 60 gün için her güne kendi kelimesiyle kurulur.
    /// Uygulama her öne geldiğinde pencere otomatik tamamlanır.
    func rescheduleNotification(now: Date = Date()) {
        guard data.onboarded || phase == .main else { return }
        guard data.notifyOn else {
            notifications.cancel()
            return
        }
        _ = dailyWord(on: now)   // bugünün kelimesini sabitle (bildirimle aynı kalsın)
        let calendar = Calendar.current
        var plan: [NotificationService.DailyItem] = []
        let horizonDays = 60
        for offset in 0..<horizonDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let fireDate = calendar.date(bySettingHour: data.notifyHour, minute: data.notifyMinute, second: 0, of: day),
                  fireDate > now else { continue }
            let word = dailyWord(on: day)
            let body = word.map { L10n.text("Günün kelimesi: %@ — %@", $0.term, $0.meaning) } ?? L10n.text("Bugünün kelimesi seni bekliyor.")
            plan.append(.init(
                date: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate),
                wordId: word?.id,
                body: body
            ))
        }
        notifications.scheduleDaily(plan)
    }

    private func remainingWords() -> [Word] {
        remainingWords(in: data, level: data.effectiveLevel)
    }

    private func remainingWords(in source: UserData, level: Level) -> [Word] {
        let known = Set(source.known)
        return words.todayPool(lang: source.effectiveLang, level: level, exam: source.effectiveExam)
            .filter { !known.contains($0.id) }
    }

    /// Verilen seviyeden yukarıda, henüz “Biliyorum” denmemiş kelimesi bulunan ilk seviye.
    func nextAvailableLevel(after level: Level? = nil, in userData: UserData? = nil) -> Level? {
        let source = userData ?? data
        let current = level ?? source.effectiveLevel
        return source.effectiveLang.levels.first { candidate in
            candidate > current && !remainingWords(in: source, level: candidate).isEmpty
        }
    }

    /// Genel havuzdaki seviye ilerlemesi; sınav paketi aktifken `nil` (paket kendi bitişiyle ilerler).
    func levelProgress(in userData: UserData? = nil) -> LevelProgress? {
        let source = userData ?? data
        guard source.effectiveExam == nil else { return nil }
        let level = source.effectiveLevel
        let levelWords = words.levelWords(lang: source.effectiveLang, level: level)
        guard !levelWords.isEmpty else { return nil }
        let known = Set(source.known)
        return LevelProgress(
            level: level,
            known: levelWords.filter { known.contains($0.id) }.count,
            target: min(level.promotionTarget, levelWords.count),
            next: nextAvailableLevel(after: level, in: source)
        )
    }

    func advanceLevel(to next: Level) {
        let previous = data.effectiveLevel
        guard next != previous else { return }
        let exam = data.effectiveExam
        update { data in
            data.migrateLegacyJourneyIfNeeded()
            data.level = next
            data.syncLegacyJourneyDone()
            data.todayWordId = nil
            data.todayWordShownAt = nil
        }
        if let exam {
            showToast(ToastMessage(
                title: L10n.text("%@ · %@ paketine geçtin", exam.name, next.rawValue),
                detail: L10n.text("%@ · Yeni kelimeler hazır.", next.name),
                symbol: "sparkles",
                tone: .mint,
                duration: 3.5
            ))
        } else {
            showLevelUpToast(from: previous, to: next)
        }
    }

    /// Sınav paketi bitince aynı seviyede genel kelime havuzuna geçer.
    func switchToGeneralPool() {
        guard data.effectiveExam != nil else { return }
        let level = data.effectiveLevel
        update { data in
            data.migrateLegacyJourneyIfNeeded()
            data.goal = .vocabularyGrowth
            data.exam = nil
            data.syncLegacyJourneyDone()
            data.todayWordId = nil
            data.todayWordShownAt = nil
        }
        showToast(ToastMessage(
            title: L10n.text("%@ genel kelimelerine geçtin", level.rawValue),
            detail: L10n.text("%@ · Yeni kelimeler hazır.", level.name),
            symbol: "book",
            tone: .mint,
            duration: 3
        ))
    }

    /// Günün kelimesi, kullanıcı “Biliyorum” diyene kadar bildirimle aynı kalır.
    func dailyWord(on date: Date) -> Word? {
        var candidates = remainingWords()
        guard !candidates.isEmpty else { return nil }
        let key = [data.effectiveLang.rawValue, data.effectiveLevel.rawValue, data.effectiveExam?.rawValue ?? "-"].joined(separator: "|")
        let day = DateKey.string(date)
        let isToday = Calendar.current.isDateInToday(date)
        if isToday,
           let pin = UserDefaults.standard.dictionary(forKey: Self.dailyPinKey) as? [String: String],
           pin["day"] == day, pin["key"] == key,
           let word = candidates.first(where: { $0.id == pin["id"] }) {
            return word
        }

        // Fotoğrafı olan kelimeler somut isimlerdir; her gün onlardan seçilse fiil ve sıfat hiç gelmezdi.
        // İki tarafta da yeterince kelime varsa bir gün fotoğraflı, ertesi gün fotoğrafsız kelime gelir.
        let dayNumber = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        var turn = dayNumber
        let pictured = candidates.filter { $0.picture != nil }
        if pictured.count >= Self.minAlternatingCandidates, candidates.count - pictured.count >= Self.minAlternatingCandidates {
            candidates = dayNumber.isMultiple(of: 2) ? pictured : candidates.filter { $0.picture == nil }
            turn = dayNumber / 2
        }

        var generator = SeededGenerator(seed: Self.stableHash("daily|\(key)"))
        candidates.shuffle(using: &generator)
        let word = candidates[turn % candidates.count]
        if isToday {
            UserDefaults.standard.set(["day": day, "key": key, "id": word.id], forKey: Self.dailyPinKey)
        }
        return word
    }

    private static let dailyPinKey = "lexa.dailyWord"
    /// Bildirimler 60 günlük kurulur ve her taraf 30 gününü doldurur; daha az kelime kalırsa kelimeler tekrar ederdi.
    private static let minAlternatingCandidates = 30

    // MARK: - Kelime kararları (Bugün ve Pratik ortak)

    func setDecision(_ decision: TodayViewModel.Decision, for word: Word) {
        guard let outcome = applyDecision(decision, for: word) else { return }
        if !announce(outcome) {
            showToast(ToastMessage(
                title: decision == .known ? L10n.text("Biliyorum olarak işaretlendi") : L10n.text("Öğreneceklerim'e eklendi"),
                detail: word.term,
                symbol: decision == .known ? "checkmark.circle" : "book",
                tone: decision == .known ? .mint : .lilac
            ))
        }
    }

    /// Pratik sonucundaki seçili kelimeleri tek seferde "Biliyorum" olarak işaretler;
    /// seviye atlama veya paket bitişi olursa o, yoksa tek bir özet bildirimi gösterilir.
    @discardableResult
    func markKnown(_ words: [Word]) -> Int {
        var count = 0
        var milestone: DecisionOutcome?
        for word in words {
            guard let outcome = applyDecision(.known, for: word) else { continue }
            count += 1
            if outcome.promoted != nil || outcome.completedExamPack != nil { milestone = outcome }
        }
        guard count > 0 else { return 0 }
        if let milestone, announce(milestone) { return count }
        showToast(ToastMessage(
            title: count == 1 ? L10n.text("Biliyorum olarak işaretlendi") : L10n.text("%@ kelime Biliyorum olarak işaretlendi", "\(count)"),
            detail: count == 1 ? words.first(where: { data.known.contains($0.id) })?.term : nil,
            symbol: "checkmark.circle",
            tone: .mint
        ))
        return count
    }

    private struct DecisionOutcome {
        var promoted: (from: Level, to: Level)?
        var completedExamPack: (exam: Exam, level: Level)?
    }

    /// Seviye atlama / paket bitişi bildirimi gösterildiyse `true`.
    private func announce(_ outcome: DecisionOutcome) -> Bool {
        if let promoted = outcome.promoted {
            showLevelUpToast(from: promoted.from, to: promoted.to)
            return true
        }
        if let completedExamPack = outcome.completedExamPack {
            showToast(ToastMessage(
                title: L10n.text("%@ (%@) paketi tamamlandı!", completedExamPack.exam.name, completedExamPack.level.rawValue),
                detail: L10n.text("Genel kelimelere dönebilir veya bir sonraki seviyeye geçebilirsin."),
                symbol: "sparkles",
                tone: .mint,
                duration: 3.5
            ))
            return true
        }
        return false
    }

    /// Kararı kaydeder; karar zaten aynıysa `nil`.
    private func applyDecision(_ decision: TodayViewModel.Decision, for word: Word) -> DecisionOutcome? {
        let current: TodayViewModel.Decision? = data.known.contains(word.id) ? .known : data.learning.contains(word.id) ? .learn : nil
        guard current != decision else { return nil }
        var promoted: (from: Level, to: Level)?
        var completedExamPack: (exam: Exam, level: Level)?
        update { data in
            data.known.removeAll { $0 == word.id }
            data.learning.removeAll { $0 == word.id }
            switch decision {
            case .known:
                let currentLevel = data.effectiveLevel
                let activeExam = data.effectiveExam
                let pool = words.todayPool(lang: data.effectiveLang, level: currentLevel, exam: activeExam)
                let knownBefore = Set(data.known)
                let hadRemaining = pool.contains { !knownBefore.contains($0.id) }
                let progressBefore = levelProgress(in: data)
                data.known.append(word.id)
                let isExhausted = hadRemaining && !pool.contains(where: { $0.id != word.id && !knownBefore.contains($0.id) })
                // Genel havuzda seviye hedefi bu kelimeyle doluyorsa da bir üst seviyeye geçilir.
                let reachedTarget = progressBefore.map { !$0.isReached && (levelProgress(in: data)?.isReached ?? false) } ?? false
                if isExhausted || reachedTarget {
                    if let activeExam {
                        // Sınav paketi bitişi genel dil seviyesini otomatik yükseltmez; kullanıcıya seçenek sunulur.
                        completedExamPack = (activeExam, currentLevel)
                    } else if let next = nextAvailableLevel(after: currentLevel, in: data) {
                        data.migrateLegacyJourneyIfNeeded()
                        data.level = next
                        data.syncLegacyJourneyDone()
                        data.todayWordId = nil
                        data.todayWordShownAt = nil
                        promoted = (currentLevel, next)
                    }
                }
            case .learn:
                data.learning.append(word.id)
            }
        }
        return DecisionOutcome(promoted: promoted, completedExamPack: completedExamPack)
    }

    private func showLevelUpToast(from previous: Level, to next: Level) {
        showToast(ToastMessage(
            title: L10n.text("%@ tamamlandı! %@ seviyesine geçtin", previous.rawValue, next.rawValue),
            detail: L10n.text("%@ · Yeni kelimeler hazır.", next.name),
            symbol: "sparkles",
            tone: .mint,
            duration: 3.5
        ))
    }

    func toggleSaved(_ word: Word) {
        let wasSaved = data.saved.contains(word.id)
        update { data in
            if wasSaved { data.saved.removeAll { $0 == word.id } } else { data.saved.append(word.id) }
        }
        showToast(ToastMessage(
            title: wasSaved ? L10n.text("“%@” Kelimelerim destesinden çıkarıldı", word.term) : L10n.text("“%@” Kelimelerim destesine eklendi", word.term),
            symbol: "bookmark"
        ))
    }

    // MARK: - Toast

    func showToast(_ message: ToastMessage) {
        toast = message
    }
}

enum MainTab: Hashable, CaseIterable {
    case today, explore, practice, widgets, profile

    var title: String {
        switch self {
        case .today: L10n.text("Bugün")
        case .explore: L10n.text("Keşfet")
        case .practice: L10n.text("Pratik")
        case .widgets: L10n.text("Widget’lar")
        case .profile: L10n.text("Profil")
        }
    }

    var symbol: String {
        switch self {
        case .today: "sun.max"
        case .explore: "safari"
        case .practice: "target"
        case .widgets: "square.grid.2x2"
        case .profile: "person"
        }
    }
}

struct ToastMessage: Identifiable, Equatable {
    enum Tone { case neutral, mint, lilac }
    let id = UUID()
    var title: String
    var detail: String?
    var symbol: String = "checkmark"
    var tone: Tone = .neutral
    var duration: TimeInterval = 2
}
