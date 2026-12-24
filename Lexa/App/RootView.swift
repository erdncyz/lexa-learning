import FirebaseAnalytics
import SwiftUI

struct RootView: View {
    let app: AppState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    private let ratingPrompt = AppRatingPrompt.shared
    private let openingAds = OpeningAds.shared
    private let router = AppRouter.shared

    var body: some View {
        ZStack {
            PastelBackground()
            phase
                .frame(maxWidth: columnWidth)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(LexaMotion.base, value: app.phase)
        .tint(LexaColor.accent)
        .overlay { RatingPopupHost(app: app, prompt: ratingPrompt) }
        .overlay(alignment: .bottom) { ToastHost(app: app) }
        .onChange(of: app.phase, initial: true) { _, _ in
            ratingPrompt.evaluate(appPhase: app.phase, scenePhase: scenePhase)
        }
        .onChange(of: scenePhase, initial: true) { _, newPhase in
            if newPhase == .active {
                ratingPrompt.evaluate(appPhase: app.phase, scenePhase: newPhase)
            } else {
                ratingPrompt.cancelPending()
            }
        }
        .onChange(of: openingAds.waiting) { _, waiting in
            if !waiting { ratingPrompt.evaluate(appPhase: app.phase, scenePhase: scenePhase) }
        }
        .onChange(of: openingAds.splashVisible) { _, visible in
            if !visible { ratingPrompt.evaluate(appPhase: app.phase, scenePhase: scenePhase) }
        }
        .onChange(of: openingAds.isPresenting) { _, presenting in
            if !presenting { ratingPrompt.evaluate(appPhase: app.phase, scenePhase: scenePhase) }
        }
        .onChange(of: router.showDailyWord) { _, showing in
            if !showing { ratingPrompt.evaluate(appPhase: app.phase, scenePhase: scenePhase) }
        }
    }

    /// iPad'de içerik okunur genişlikte kalsın; tanıtım yan yana durduğu için daha geniş.
    private var columnWidth: CGFloat {
        guard sizeClass == .regular else { return .infinity }
        return app.phase == .landing ? 1080 : 760
    }

    @ViewBuilder
    private var phase: some View {
        switch app.phase {
        case .launching:
            Color.clear
        case .landing:
            LandingView(app: app)
                .transition(.opacity)
        case .onboarding:
            OnboardingView(app: app)
                .transition(.move(edge: .trailing).combined(with: .opacity))
        case .ready:
            ReadyView(app: app)
                .transition(.opacity)
        case .main:
            MainTabView(app: app)
                .environment(\.horizontalSizeClass, .compact)
                .transition(.opacity)
        }
    }
}

struct MainTabView: View {
    @Bindable var app: AppState
    private let router = AppRouter.shared
    @Bindable private var reminder = NotificationReminder.shared
    @Bindable private var updatePrompt = AppUpdatePrompt.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    var body: some View {
        TabView(selection: $app.selectedTab) {
            TodayView(app: app)
                .tabItem { Label(MainTab.today.title, systemImage: MainTab.today.symbol) }
                .tag(MainTab.today)
            ExploreView(app: app)
                .tabItem { Label(MainTab.explore.title, systemImage: MainTab.explore.symbol) }
                .tag(MainTab.explore)
            PracticeView(app: app)
                .tabItem { Label(MainTab.practice.title, systemImage: MainTab.practice.symbol) }
                .tag(MainTab.practice)
            WidgetsView(app: app)
                .tabItem { Label(MainTab.widgets.title, systemImage: MainTab.widgets.symbol) }
                .tag(MainTab.widgets)
            ProfileView(app: app)
                .tabItem { Label(MainTab.profile.title, systemImage: MainTab.profile.symbol) }
                .tag(MainTab.profile)
        }
        .task(id: LexaAds.shared.isEnabled) {
            if LexaAds.shared.isEnabled {
                _ = await LexaAds.shared.refreshConsent()
            }
        }
        .onChange(of: router.showDailyWord, initial: true) { _, show in
            if show { app.selectedTab = .practice }
        }
        // Paylaşılan kelime bağlantısı: başka dildeyse kelimeleri indirilir, sonra Keşfet'te ayrıntısı açılır.
        .onChange(of: router.sharedWordId, initial: true) { _, id in
            guard let id else { return }
            Task {
                let ready = await app.prepareSharedWord(id: id)
                guard router.sharedWordId == id else { return }
                router.sharedWordId = nil
                if ready { app.openWord(id: id) }
            }
        }
        // Bildirimleri kapalı kullanıcıya bir kez, sonra açana kadar haftada bir hatırlat.
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                updatePrompt.evaluate { Self.isBusy }
                reminder.evaluate(app: app) { Self.isBusy }
            } else {
                updatePrompt.cancel()
                reminder.cancel()
            }
        }
        // App Store'da yeni sürüm varsa sor; "Daha Sonra" denirse 3 gün sonra tekrar.
        .alert(L10n.text("Yeni sürüm hazır"), isPresented: $updatePrompt.isPresented) {
            Button(L10n.text("Güncelle")) { openURL(AppUpdatePrompt.storeURL) }
            Button(L10n.text("Daha Sonra"), role: .cancel) {}
        } message: {
            Text(L10n.text("LEXA %@ App Store’da. Şimdi güncellemek ister misin?", updatePrompt.storeVersion))
        }
        .alert(L10n.text("Bildirimleri aç"), isPresented: $reminder.isPresented) {
            Button(reminder.permissionDenied ? L10n.text("Ayarları Aç") : L10n.text("Aç")) {
                if reminder.permissionDenied {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } else {
                    Task { await NotificationSwitch.enable(app) }
                }
            }
            Button(L10n.text("Şimdi değil"), role: .cancel) {}
        } message: {
            Text(reminder.permissionDenied
                 ? L10n.text("Günün kelimesini ve LEXA yeniliklerini kaçırmamak için Ayarlar’dan bildirim izni ver.")
                 : L10n.text("Günün kelimesini ve LEXA yeniliklerini kaçırma. Her gün seçtiğin saatte yeni bir kelime gelsin."))
        }
        // SwiftUI sekmeleri otomatik ekran görüntüleme olayı üretmez.
        .onChange(of: app.selectedTab, initial: true) { _, tab in
            Analytics.logEvent(AnalyticsEventScreenView,
                               parameters: [AnalyticsParameterScreenName: String(describing: tab)])
        }
    }
}

extension MainTabView {
    /// Açılış reklamı, puanlama penceresi, günün kelimesi veya başka bir sayfa açıkken hatırlatma gösterilmez.
    @MainActor static var isBusy: Bool {
        if OpeningAds.shared.waiting || OpeningAds.shared.isPresenting || OpeningAds.shared.splashVisible { return true }
        if AppRatingPrompt.shared.isPresented || AppRouter.shared.showDailyWord { return true }
        if AppUpdatePrompt.shared.isPresented || NotificationReminder.shared.isPresented { return true }
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        return scene?.keyWindow?.rootViewController?.presentedViewController != nil
    }
}

/// Toast'ı süresi kadar gösterip kendiliğinden kapatır.
private struct ToastHost: View {
    @Bindable var app: AppState

    var body: some View {
        ZStack {
            if let toast = app.toast {
                ToastView(message: toast)
                    .padding(.horizontal, LexaSpacing.gutter)
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(toast.id)
                    .task(id: toast.id) {
                        try? await Task.sleep(for: .seconds(toast.duration))
                        if app.toast?.id == toast.id { app.toast = nil }
                    }
                    .onTapGesture { app.toast = nil }
            }
        }
        .animation(LexaMotion.spring, value: app.toast)
    }
}

// MARK: - Açılış ekranı

/// Açılış animasyonu. İlk karesi sistem açılış ekranının (Info.plist › UILaunchScreen)
/// birebir kopyasıdır: aynı renk varlığı (`LaunchBackground`) ve aynı boş logo karosu
/// (`LaunchTile`) doğal boyutunda, tam ekranın ortasında. Sonra karonun üstüne L harfi
/// çizilir, gerçek logo belirir ve altında "Lexa Learning" yazısı yükselir.
struct LaunchSplash: View {
    var onFinished: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0
    @State private var logo = false
    @State private var title = false
    @State private var pop = false

    /// `LaunchTile` görselinin nokta boyutu (1x/2x/3x: 96/192/288 px).
    private static let tile: CGFloat = 96

    var body: some View {
        ZStack {
            Color("LaunchBackground")
            ZStack {
                Image("LaunchTile")
                LaunchLetterL()
                    .trim(from: 0, to: drawn)
                    .stroke(
                        LinearGradient(colors: [Color(hex: 0x2A7F87), Color(hex: 0x145F68)],
                                       startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: Self.tile * 64 / 390, lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: Self.tile, height: Self.tile)
                    .opacity(logo ? 0 : 1)
                Image("LexaLogo")
                    .resizable()
                    .frame(width: Self.tile, height: Self.tile)
                    .opacity(logo ? 1 : 0)
            }
            .scaleEffect(pop ? 1.05 : 1)
            .overlay(alignment: .top) {
                Text(verbatim: "Lexa Learning")
                    .font(LexaFont.display(26))
                    .foregroundStyle(LexaColor.ink)
                    .fixedSize()
                    .offset(y: Self.tile + 22 + (title ? 0 : 10))
                    .opacity(title ? 1 : 0)
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Lexa Learning"))
        .task { await play() }
    }

    private func play() async {
        if reduceMotion {
            drawn = 1
            withAnimation(.easeOut(duration: 0.3)) { logo = true; title = true }
            try? await Task.sleep(for: .milliseconds(400))
            onFinished()
            return
        }
        try? await Task.sleep(for: .milliseconds(150))
        withAnimation(.easeInOut(duration: 0.7)) { drawn = 1 }
        try? await Task.sleep(for: .milliseconds(650))
        withAnimation(.easeOut(duration: 0.3)) { logo = true; pop = true }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.08)) { title = true }
        try? await Task.sleep(for: .milliseconds(320))
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { pop = false }
        try? await Task.sleep(for: .milliseconds(380))
        onFinished()
    }
}

/// Logodaki L harfinin orta çizgisi (390 px'lik logo karosu ölçeğinde ölçüldü).
private struct LaunchLetterL: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 390
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 138 * s, y: rect.minY + 116 * s))
        path.addLine(to: CGPoint(x: rect.minX + 138 * s, y: rect.minY + 268 * s))
        path.addLine(to: CGPoint(x: rect.minX + 270 * s, y: rect.minY + 268 * s))
        return path
    }
}

/// Soğuk açılışta tek, kesintisiz splash. Açılış animasyonu bitene, uygulama durumu hazır
/// olana ve açılış reklamı kararı verilene kadar kalır; sonra bir kez yumuşakça kaybolur.
/// Reklam gösterilirse animasyon bittikten sonra açılır ve splash, reklam ekranı kapladığı
/// anda animasyonsuz kaldırılır; reklam kapanınca doğrudan ana ekran görünür.
struct LaunchSplashOverlay: View {
    let app: AppState?
    @State private var visible = true
    @State private var introDone = false
    private let ads = OpeningAds.shared

    /// Reklam takılırsa bile splash bu süreden uzun kalmaz.
    private static let safetyLimit: Duration = OpeningAds.coldStartTimeout + .seconds(2)

    private var settled: Bool {
        guard introDone, let app, app.phase != .launching else { return false }
        return !ads.holdsLaunch
    }

    var body: some View {
        ZStack {
            if visible {
                LaunchSplash {
                    introDone = true
                    ads.introFinished()
                }
                .transition(.opacity)
            }
        }
        .allowsHitTesting(visible)
        .onAppear { ads.introStarted() }
        .onChange(of: settled, initial: true) { _, settled in
            if settled { finish() }
        }
        .task {
            try? await Task.sleep(for: Self.safetyLimit)
            ads.introFinished()
            finish()
        }
    }

    private func finish() {
        guard visible else { return }
        defer { ads.splashEnded() }
        if ads.coversScreen {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { visible = false }
        } else {
            withAnimation(.easeOut(duration: 0.35)) { visible = false }
        }
    }
}
