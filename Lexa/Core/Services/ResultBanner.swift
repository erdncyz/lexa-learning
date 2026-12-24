import FirebaseFirestore
import FirebaseAuth
import GoogleMobileAds
import SwiftUI
import UserMessagingPlatform

enum AdAudience: Equatable {
    case guest
    case account(String)
}

enum AdPlacement: String {
    case today = "LexaTodayBannerID"
    case explore = "LexaExploreBannerID"
    case quiz = "LexaQuizBannerID"
    case result = "LexaResultBannerID"
    /// Oyun ekranının altı (oyun alanının dışında, ayrı bir şeritte).
    case game = "LexaGameBannerID"
    case appOpen = "LexaAppOpenID"
    /// Ödüllü reklam: sapan oyununda canlar bitince +1 can.
    case rewarded = "LexaRewardedID"
}

struct AdSettings: Equatable {
    struct Schedule: Equatable {
        let every: Int
        let dailyLimit: Int

        func matches(_ opening: Int, shown: Int) -> Bool {
            opening > 0 && shown < dailyLimit && opening.isMultiple(of: every)
        }
    }

    let placements: Set<AdPlacement>
    let schedule: Schedule?

    init(_ fields: [String: Any] = [:]) {
        func flag(_ name: String) -> Bool {
            guard let value = fields[name] as? NSNumber,
                  CFGetTypeID(value) == CFBooleanGetTypeID() else { return false }
            return value.boolValue
        }
        func positiveInteger(_ name: String) -> Int? {
            guard let value = fields[name] as? NSNumber,
                  CFGetTypeID(value) != CFBooleanGetTypeID(),
                  let number = value as? Int, number > 0 else { return nil }
            return number
        }
        var active = Set<AdPlacement>()
        if flag("enabled") {
            if flag("today_enabled") { active.insert(.today) }
            if flag("explore_enabled") { active.insert(.explore) }
            if flag("quiz_enabled") { active.insert(.quiz) }
            if flag("result_enabled") { active.insert(.result) }
            if flag("game_enabled") { active.insert(.game) }
            if flag("rewarded_enabled") { active.insert(.rewarded) }
        }
        if flag("enabled"), flag("app_open_enabled"),
           let every = positiveInteger("app_open_every"),
           let limit = positiveInteger("app_open_daily_limit") {
            schedule = Schedule(every: every, dailyLimit: limit)
            active.insert(.appOpen)
        } else {
            schedule = nil
        }
        placements = active
    }
}

/// Tüm reklam alanları aynı Firestore ayarını ve izin akışını paylaşır.
@MainActor
@Observable
final class LexaAds {
    static let shared = LexaAds()
    private(set) var settings = AdSettings()
    var isEnabled: Bool { !settings.placements.isEmpty }

    func allows(_ placement: AdPlacement) -> Bool {
        #if DEBUG
        // Mağaza görselleri: `-lexaNoAds YES` tüm reklam alanlarını kapatır.
        if UserDefaults.standard.bool(forKey: "lexaNoAds") { return false }
        // QA: `-lexaBannerTest YES` Firestore ayarı olmadan Google'ın test banner'larını açar.
        if Self.bannerTest, [.today, .explore, .quiz, .result, .game].contains(placement) { return true }
        #endif
        return settings.placements.contains(placement)
    }

    #if DEBUG
    static var bannerTest: Bool { UserDefaults.standard.bool(forKey: "lexaBannerTest") }
    #endif
    @ObservationIgnored private var listener: ListenerRegistration?
    private(set) var needsPrivacyOptions = false
    private var initialization: Task<Void, Never>?
    private var presentingConsent = false
    private var update: Task<Bool, Never>?

    @ObservationIgnored private var accountListener: ListenerRegistration?
    private var audience: AdAudience?
    private var receivedAccount = false
    private var configGeneration = 0

    func observeSettings(for next: AdAudience?) {
        guard next != audience else { return }
        accountListener?.remove()
        accountListener = nil
        if audience != nil { setEligible(false) }
        audience = next
        receivedAccount = false
        switch next {
        case nil: return
        case .guest:
            setEligible(LocalStore.guestAdsEnabled)
        case .account(let uid):
            let ref = Firestore.firestore().collection("users").document(uid)
            accountListener = ref.addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, error in
                Task { @MainActor in
                    guard let self, self.audience == next else { return }
                    guard error == nil, let snapshot, !snapshot.metadata.isFromCache else {
                        if error != nil || self.receivedAccount { self.setEligible(false) }
                        return
                    }
                    // Yerel ilerleme yazıları doğrulanmış reklam ayarını değiştirmez.
                    guard !snapshot.metadata.hasPendingWrites else { return }
                    self.receivedAccount = true
                    guard snapshot.exists else {
                        self.setEligible(false)
                        return
                    }
                    // Eski sürümler tüm profili yeniden yazarken alanı silebilir.
                    // Alan eksikse açık olarak yazılır; sonraki snapshot reklamları etkinleştirir.
                    if snapshot.data()?["adsEnabled"] == nil {
                        self.setEligible(false)
                        guard Auth.auth().currentUser?.uid == uid else { return }
                        try? await ref.updateData(["adsEnabled": true])
                        return
                    }
                    let value = snapshot.data()?["adsEnabled"] as? NSNumber
                    self.setEligible(value.map { CFGetTypeID($0) == CFBooleanGetTypeID() && $0.boolValue } ?? false)
                }
            }
        }
    }

    private func setEligible(_ eligible: Bool) {
        guard eligible else {
            configGeneration += 1
            listener?.remove()
            listener = nil
            settings = AdSettings()
            OpeningAds.shared.configure(nil)
            return
        }
        guard listener == nil else { return }
        let generation = configGeneration
        listener = Firestore.firestore().document("config/ads")
            .addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, error in
                let confirmed = snapshot?.metadata.isFromCache == false
                let next = AdSettings(confirmed && error == nil ? snapshot?.data() ?? [:] : [:])
                Task { @MainActor in
                    guard let self, generation == self.configGeneration else { return }
                    let previous = self.settings.schedule
                    self.settings = next
                    if confirmed || error != nil || previous != nil {
                        OpeningAds.shared.configure(next.schedule)
                    }
                    if error != nil { self.listener = nil }
                }
            }
    }

    func unitID(for placement: AdPlacement) -> String? {
        #if DEBUG
        switch placement {
        case .appOpen: return "ca-app-pub-3940256099942544/5575463023"
        case .rewarded: return "ca-app-pub-3940256099942544/1712485313"
        default: return "ca-app-pub-3940256099942544/2934735716"
        }
        #else
        let info = Bundle.main.infoDictionary
        guard let appID = info?["GADApplicationIdentifier"] as? String,
              let unit = info?[placement.rawValue] as? String,
              let publisher = appID.split(separator: "~").first,
              appID.hasPrefix("ca-app-pub-"), appID.contains("~"),
              !appID.hasPrefix("ca-app-pub-3940256099942544"),
              unit.hasPrefix(String(publisher) + "/") else { return nil }
        return unit
        #endif
    }

    func refreshConsent() async -> Bool {
        guard isEnabled else { return false }
        if let update { return await update.value }
        let task = Task {
            let consent = ConsentInformation.shared
            do {
                try await consent.requestConsentInfoUpdate(with: RequestParameters())
                needsPrivacyOptions = consent.privacyOptionsRequirementStatus == .required
                return true
            } catch {
                update = nil
                #if DEBUG
                NSLog("AdMob consent: %@", error.localizedDescription)
                #endif
                return false
            }
        }
        update = task
        return await task.value
    }

    func prepare(allowForm: Bool = true) async -> Bool {
        guard await refreshConsent(), isEnabled, !Task.isCancelled else { return false }
        guard !presentingConsent else { return false }
        if allowForm && !ConsentInformation.shared.canRequestAds {
            presentingConsent = true
            defer { presentingConsent = false }
            do {
                try await ConsentForm.loadAndPresentIfRequired(from: nil)
            } catch { return false }
        }
        guard isEnabled, ConsentInformation.shared.canRequestAds, !Task.isCancelled else { return false }
        if initialization == nil {
            let ads = MobileAds.shared
            ads.requestConfiguration.maxAdContentRating = .general
            ads.requestConfiguration.publisherPrivacyPersonalizationState = .disabled
            ads.requestConfiguration.coarseLocationCollectionEnabled = false
            ads.requestConfiguration.setPublisherFirstPartyIDEnabled(false)
            ads.isApplicationMuted = true
            initialization = Task { _ = await ads.start() }
        }
        await initialization?.value
        return isEnabled && !Task.isCancelled
    }

    func showPrivacyOptions() async throws {
        try await ConsentForm.presentPrivacyOptionsForm(from: nil)
        needsPrivacyOptions = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
    }
}

/// Banner, isteği göndermeden önce kendi ekranında gerçek boyutuna yerleşir.
private struct BannerContent: UIViewControllerRepresentable {
    let placement: AdPlacement
    @Binding var loaded: Bool

    func makeUIViewController(context: Context) -> Controller {
        Controller(placement: placement, loaded: $loaded)
    }

    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController, BannerViewDelegate {
        private let placement: AdPlacement
        private let banner = BannerView(adSize: AdSizeBanner)
        private let loaded: Binding<Bool>
        private var request: Task<Void, Never>?

        init(placement: AdPlacement, loaded: Binding<Bool>) {
            self.placement = placement
            self.loaded = loaded
            super.init(nibName: nil, bundle: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override func viewDidLoad() {
            super.viewDidLoad()
            banner.rootViewController = self
            banner.delegate = self
            banner.frame = CGRect(origin: .zero, size: AdSizeBanner.size)
            view.addSubview(banner)
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard request == nil else { return }
            request = Task { [weak self, placement] in
                let ads = LexaAds.shared
                guard ads.allows(placement), let id = ads.unitID(for: placement) else { return }
                #if DEBUG
                let ready = LexaAds.bannerTest ? (await MobileAds.shared.start(), true).1 : await ads.prepare(allowForm: placement != .quiz)
                #else
                let ready = await ads.prepare(allowForm: placement != .quiz)
                #endif
                guard ready, ads.allows(placement),
                      !Task.isCancelled, let self, view.window != nil else { return }
                banner.adUnitID = id
                banner.load(Request())
            }
        }

        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            loaded.wrappedValue = LexaAds.shared.allows(placement)
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            loaded.wrappedValue = false
            #if DEBUG
            NSLog("AdMob banner: %@", error.localizedDescription)
            #endif
        }

        func stop() {
            request?.cancel()
            banner.delegate = nil
        }
    }

    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.stop()
    }
}

struct LexaBanner: View {
    let placement: AdPlacement

    var body: some View {
        if LexaAds.shared.allows(placement) && !OpeningAds.shared.isPresenting && !OpeningAds.shared.waiting {
            InlineBanner(placement: placement)
                .id(placement)
        }
    }
}

private struct InlineBanner: View {
    let placement: AdPlacement
    @State private var loaded = false
    @State private var fits = false

    var body: some View {
        VStack(spacing: 6) {
            if fits {
                Text(L10n.text("Reklam"))
                    .font(LexaFont.ui(12))
                    .foregroundStyle(LexaColor.ink2)
                BannerContent(placement: placement, loaded: $loaded)
                    .frame(width: AdSizeBanner.size.width, height: AdSizeBanner.size.height)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .frame(height: loaded ? nil : 0)
        .opacity(loaded ? 1 : 0)
        .allowsHitTesting(loaded)
        .accessibilityHidden(!loaded)
        .onGeometryChange(for: Bool.self) { $0.size.width >= AdSizeBanner.size.width } action: {
            fits = $0
            if !fits { loaded = false }
        }
    }
}

/// Sadece ilk açılış ve arka plandan dönüş sayılır. İzin pencereleri sayacı artırmaz.
struct DailyOpenCounter {
    private var awaitingOpen = true
    private(set) var count = 0
    private(set) var shown = 0
    private var day = ""
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    mutating func background() { awaitingOpen = true }

    mutating func activate(day: String) -> Bool {
        guard awaitingOpen else { return false }
        awaitingOpen = false
        let saved = defaults.dictionary(forKey: "lexa.dailyOpens")
        let sameDay = saved?["day"] as? String == day
        self.day = day
        count = (sameDay ? saved?["count"] as? Int ?? 0 : 0) + 1
        shown = sameDay ? saved?["shown"] as? Int ?? 0 : 0
        save()
        return true
    }

    mutating func recordPresentation() {
        shown += 1
        save()
    }

    private func save() {
        defaults.set(["day": day, "count": count, "shown": shown], forKey: "lexa.dailyOpens")
    }
}

@MainActor
@Observable
final class OpeningAds: NSObject, FullScreenContentDelegate {
    static let shared = OpeningAds()
    private var counter = DailyOpenCounter()
    private var cached: AppOpenAd?
    private var loadedAt: Date?
    private var loading: Task<Void, Never>?
    private var deadline: Task<Void, Never>?
    private(set) var waiting = false
    private(set) var isPresenting = false
    private var current: AppOpenAd?
    /// Soğuk açılışta reklam kararı verildi mi (bekle / bekleme).
    private(set) var coldStartResolved = false
    /// Reklam sunum animasyonu bitti, ekranı tamamen kaplıyor.
    private(set) var coversScreen = false
    /// Açılış ekranı (splash) bu sürece kadar kalmalı: karar bekleniyor, reklam yükleniyor
    /// ya da reklam henüz ekranı kaplamadı. Reklam ekranı kaplayınca splash anında kaldırılır;
    /// böylece reklam kapanınca logo yerine doğrudan ana ekran görünür.
    var holdsLaunch: Bool { !coldStartResolved || waiting || (isPresenting && !coversScreen) }
    /// Açılış animasyonu oynarken reklam bekletilir, animasyon bitince gösterilir.
    private(set) var introPlaying = false
    /// Açılış splash'i ekranda; puanlama penceresi gibi katmanlar bunu bekler.
    private(set) var splashVisible = true
    /// Soğuk açılışta reklamın gelmesi için beklenecek en uzun süre.
    static let coldStartTimeout: Duration = .seconds(4)

    // Son program yalnızca soğuk başlangıç ekranını planlar. Gösterim için
    // Firestore'un bu oturumda doğruladığı güncel program zorunludur.
    private let lastScheduleKey = "lexa.lastOpeningSchedule"
    private var schedule: AdSettings.Schedule? { LexaAds.shared.settings.schedule }
    private var due: Bool { schedule?.matches(counter.count, shown: counter.shown) == true }
    private var nextDue: Bool { schedule?.matches(counter.count + 1, shown: counter.shown) == true }

    func configure(_ schedule: AdSettings.Schedule?) {
        if let schedule {
            UserDefaults.standard.set(["every": schedule.every, "limit": schedule.dailyLimit],
                                      forKey: lastScheduleKey)
        } else {
            UserDefaults.standard.removeObject(forKey: lastScheduleKey)
        }
        if waiting && !due { finishWaiting() }
        if schedule == nil || (!waiting && !nextDue) {
            loading?.cancel()
            loading = nil
            cached = nil
        }
        preloadIfNeeded()
    }

    func sceneChanged(_ phase: ScenePhase, app: AppState?) {
        switch phase {
        case .background:
            counter.background()
            finishWaiting()
            coldStartResolved = true
        case .active:
            defer { coldStartResolved = true }
            let cold = counter.count == 0
            guard counter.activate(day: DateKey.string(Date())) else { return }
            guard !AppRouter.shared.showDailyWord, AppRouter.shared.sharedWordId == nil, !isPresenting else { return }
            if cold && (app == nil || app?.phase == .launching || app?.phase == .main) {
                let saved = UserDefaults.standard.dictionary(forKey: lastScheduleKey)
                if let every = saved?["every"] as? Int, every > 0,
                   let limit = saved?["limit"] as? Int,
                   AdSettings.Schedule(every: every, dailyLimit: limit).matches(counter.count, shown: counter.shown) {
                    waiting = true
                    deadline = Task { [weak self] in
                        // Soğuk başlangıçta ayar doğrulaması, izin ve reklam yüklemesi sırayla tamamlanmalı.
                        try? await Task.sleep(for: Self.coldStartTimeout)
                        if !Task.isCancelled { self?.finishWaiting() }
                    }
                }
            } else if due && app?.phase == .main && app?.selectedTab != .practice {
                presentIfReady()
            }
            if app?.phase == .main { preloadIfNeeded() }
        default: break
        }
    }

    private var fresh: Bool {
        guard cached != nil, let loadedAt else { return false }
        return Date().timeIntervalSince(loadedAt) < 4 * 3600
    }

    private func preloadIfNeeded() {
        guard schedule != nil, counter.count > 0, loading == nil, !isPresenting,
              !fresh, nextDue || (waiting && due) else { return }
        loading = Task { [weak self] in
            guard let self else { return }
            defer { if !Task.isCancelled { loading = nil } }
            let ads = LexaAds.shared
            guard let id = ads.unitID(for: .appOpen), await ads.prepare(allowForm: false),
                  !Task.isCancelled else {
                if !Task.isCancelled { finishWaiting() }
                return
            }
            let ad = try? await AppOpenAd.load(with: id, request: Request())
            guard !Task.isCancelled, ads.allows(.appOpen) else { return }
            cached = ad
            loadedAt = Date()
            if waiting && !introPlaying { presentIfReady() }
        }
    }

    private func presentIfReady() {
        defer { cached = nil; finishWaiting() }
        guard due, fresh, let ad = cached, ConsentInformation.shared.canRequestAds,
              !AppRouter.shared.showDailyWord, !isPresenting, !AppRatingPrompt.shared.isPresented,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }),
              let root = scene.keyWindow?.rootViewController, root.presentedViewController == nil,
              (try? ad.canPresent(from: root)) != nil else { return }
        isPresenting = true
        coversScreen = false
        current = ad
        ad.fullScreenContentDelegate = self
        ad.present(from: root)
    }

    func adWillPresentFullScreenContent(_ ad: FullScreenPresentingAd) {
        counter.recordPresentation()
        // Sunum animasyonu bitince reklam ekranı kaplar; altındaki splash o an kaldırılabilir.
        let root = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        if let coordinator = root?.transitionCoordinator {
            coordinator.animate(alongsideTransition: nil) { [weak self] _ in self?.markCovering() }
        } else {
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(600))
                self?.markCovering()
            }
        }
    }

    private func markCovering() {
        if isPresenting { coversScreen = true }
    }

    func introStarted() { introPlaying = true }

    func splashEnded() { splashVisible = false }

    func introFinished() {
        guard introPlaying else { return }
        introPlaying = false
        if waiting && cached != nil { presentIfReady() }
    }

    private func finishWaiting() {
        deadline?.cancel()
        waiting = false
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        current = nil
        isPresenting = false
        coversScreen = false
        preloadIfNeeded()
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        current = nil
        isPresenting = false
        coversScreen = false
        preloadIfNeeded()
    }
}

// MARK: - Oyun banner'ı

/// Oyun ekranının banner'ı oyun açılmadan (Oyun listesindeyken) yüklenir.
/// Oyun açılırken hazırsa en baştan gösterilir; hazır değilse o el reklamsız oynanır,
/// böylece reklam geç gelince oyun alanı kaymaz ve sahne yeniden kurulmaz.
@MainActor
final class GameBannerCache: NSObject, BannerViewDelegate {
    static let shared = GameBannerCache()

    private var banner: BannerView?
    private var ready = false
    private var loading: Task<Void, Never>?

    /// Oyun listesi göründüğünde ve bir oyun kapandığında çağrılır.
    func preload() {
        guard !ready, loading == nil else { return }
        let ads = LexaAds.shared
        guard ads.allows(.game), let id = ads.unitID(for: .game) else { return }
        loading = Task { [weak self] in
            #if DEBUG
            let prepared = LexaAds.bannerTest ? (await MobileAds.shared.start(), true).1 : await ads.prepare(allowForm: false)
            #else
            let prepared = await ads.prepare(allowForm: false)
            #endif
            guard let self else { return }
            guard prepared, ads.allows(.game), !Task.isCancelled else {
                self.loading = nil
                return
            }
            let banner = self.banner ?? BannerView(adSize: AdSizeBanner)
            banner.adUnitID = id
            banner.delegate = self
            self.banner = banner
            banner.load(Request())
        }
    }

    /// Oyun açılırken bir kez sorulur: hazır banner varsa onu verir.
    func readyBanner() -> BannerView? {
        guard ready, LexaAds.shared.allows(.game) else { return nil }
        return banner
    }

    func bannerViewDidReceiveAd(_ bannerView: BannerView) {
        ready = true
        loading = nil
    }

    func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
        // Ekrandaki banner'ın yenilemesi başarısız olursa önceki reklam görünmeye devam eder;
        // yalnızca henüz hiç yüklenmemişse “hazır değil” sayılır.
        if bannerView.superview == nil { ready = false }
        loading = nil
        #if DEBUG
        NSLog("AdMob game banner: %@", error.localizedDescription)
        #endif
    }
}

/// Önceden yüklenmiş oyun banner'ını ekrana yerleştirir.
struct PreloadedGameBanner: UIViewControllerRepresentable {
    let banner: BannerView

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.backgroundColor = .clear
        banner.removeFromSuperview()
        banner.rootViewController = controller
        banner.frame = CGRect(origin: .zero, size: AdSizeBanner.size)
        controller.view.addSubview(banner)
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: UIViewController, coordinator: ()) {
        controller.view.subviews.forEach { $0.removeFromSuperview() }
    }
}
