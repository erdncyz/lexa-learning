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
        .overlay {
            if OpeningAds.shared.waiting || OpeningAds.shared.isPresenting {
                ZStack {
                    PastelBackground()
                    Image("LexaLogo").resizable().scaledToFit().frame(width: 88, height: 88)
                }
                .ignoresSafeArea()
            }
        }
        .onChange(of: router.showDailyWord, initial: true) { _, show in
            if show { app.selectedTab = .practice }
        }
        // SwiftUI sekmeleri otomatik ekran görüntüleme olayı üretmez.
        .onChange(of: app.selectedTab, initial: true) { _, tab in
            Analytics.logEvent(AnalyticsEventScreenView,
                               parameters: [AnalyticsParameterScreenName: String(describing: tab)])
        }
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
