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
    case appOpen = "LexaAppOpenID"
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
        settings.placements.contains(placement)
    }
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
                    // Geçiş öncesinde açılan hesaplar bu durumda da kapalı başlar.
                    if snapshot.data()?["adsEnabled"] == nil {
                        self.setEligible(false)
                        guard let user = Auth.auth().currentUser, user.uid == uid,
                              let created = user.metadata.creationDate else { return }
                        let migration = Date(timeIntervalSince1970: 1797524276.868337)
                        try? await ref.updateData(["adsEnabled": created > migration])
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
        return placement == .appOpen ? "ca-app-pub-3940256099942544/5575463023" : "ca-app-pub-3940256099942544/2934735716"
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
                guard ads.allows(placement), let id = ads.unitID(for: placement),
                      await ads.prepare(allowForm: placement != .quiz), ads.allows(placement),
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
        case .active:
            let cold = counter.count == 0
            guard counter.activate(day: DateKey.string(Date())) else { return }
            guard !AppRouter.shared.showDailyWord, !isPresenting else { return }
            if cold && (app == nil || app?.phase == .launching || app?.phase == .main) {
                let saved = UserDefaults.standard.dictionary(forKey: lastScheduleKey)
                if let every = saved?["every"] as? Int, every > 0,
                   let limit = saved?["limit"] as? Int,
                   AdSettings.Schedule(every: every, dailyLimit: limit).matches(counter.count, shown: counter.shown) {
                    waiting = true
                    deadline = Task { [weak self] in
                        try? await Task.sleep(for: .milliseconds(1500))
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
            if waiting { presentIfReady() }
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
        current = ad
        ad.fullScreenContentDelegate = self
        ad.present(from: root)
    }

    func adWillPresentFullScreenContent(_ ad: FullScreenPresentingAd) {
        counter.recordPresentation()
    }

    private func finishWaiting() {
        deadline?.cancel()
        waiting = false
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        current = nil
        isPresenting = false
        preloadIfNeeded()
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        current = nil
        isPresenting = false
        preloadIfNeeded()
    }
}
