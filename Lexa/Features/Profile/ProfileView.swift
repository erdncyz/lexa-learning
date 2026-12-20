import SwiftUI
import AuthenticationServices

enum ProfileRoute: Hashable { case notifications, help, about }

struct ProfileView: View {
    @State private var preferences: PreferencesViewModel
    @AppStorage(PushRegistration.preference) private var announcements = false
    @State private var showAuth = false
    @State private var showAvatarPicker = false
    @State private var showNameEditor = false
    @State private var confirmSignOut = false
    @State private var showDeleteAccount = false
    @State private var legalPage: LegalPage?
    @State private var deviceNotifyAuthorized = false
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppLanguage.storageKey, store: AppLanguage.store) private var language: AppLanguage = .system
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    init(app: AppState) {
        _preferences = State(initialValue: PreferencesViewModel(app: app))
    }

    private var app: AppState { preferences.app }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: LexaSpacing.l) {
                    ScreenTitle(title: L10n.text("Profil"))
                    accountCard
                    if app.isSignedIn, let syncMessage = app.syncError {
                        VStack(alignment: .leading, spacing: LexaSpacing.s) {
                            Label(L10n.text("Bulut eşitleme bekliyor"), systemImage: "exclamationmark.icloud")
                                .font(LexaFont.ui(16, weight: .semibold))
                                .foregroundStyle(LexaColor.dangerInk)
                            Text(syncMessage)
                                .font(LexaFont.ui(14))
                                .foregroundStyle(LexaColor.ink2)
                            Button(app.isSyncing ? L10n.text("Eşitleniyor…") : L10n.text("Tekrar Dene")) {
                                Task { await app.retrySync() }
                            }
                            .buttonStyle(.lexaSecondary)
                            .disabled(app.isSyncing)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lexaCard(padding: 16, tint: LexaColor.dangerSoft)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        SectionTitle(L10n.text("Öğrenme Tercihlerim")).padding(.bottom, 4)
                        SettingRow(symbol: "globe", label: L10n.text("Öğrenme Dili"), value: preferences.language.name) { preferences.sheet = .language }
                        Divider().overlay(LexaColor.line.opacity(0.5))
                        SettingRow(symbol: "text.bubble", label: L10n.text("Açıklama Dili"), value: preferences.explanation.name) { preferences.sheet = .explanation }
                        Divider().overlay(LexaColor.line.opacity(0.5))
                        SettingRow(symbol: "chart.bar", label: L10n.text("Kelime Seviyesi"), value: preferences.level.rawValue) { preferences.sheet = .level }
                        Divider().overlay(LexaColor.line.opacity(0.5))
                        SettingRow(symbol: "target", label: L10n.text("Öğrenme Amacı"), value: preferences.goalLabel) { preferences.sheet = .goal }
                    }
                    .lexaCard(padding: 18)

                    VStack(alignment: .leading, spacing: 4) {
                        SectionTitle(L10n.text("Uygulama Ayarları")).padding(.bottom, 4)
                        Menu {
                            Picker(L10n.text("Uygulama Dili"), selection: $language) {
                                ForEach(AppLanguage.allCases, id: \.self) { option in
                                    Text(option.title).tag(option)
                                }
                            }
                        } label: {
                            rowLabel(symbol: "globe", label: L10n.text("Uygulama Dili"), value: language.title)
                        }
                        Divider().overlay(LexaColor.line.opacity(0.5))
                        Menu {
                            Picker(L10n.text("Görünüm"), selection: $appearance) {
                                ForEach(AppAppearance.allCases) { mode in
                                    Label(mode.title, systemImage: mode.symbol).tag(mode)
                                }
                            }
                        } label: {
                            rowLabel(symbol: "circle.lefthalf.filled", label: L10n.text("Görünüm"), value: appearance.title)
                        }
                        Divider().overlay(LexaColor.line.opacity(0.5))
                        NavigationLink(value: ProfileRoute.notifications) {
                            rowLabel(symbol: "bell", label: L10n.text("Bildirimler"), value: (app.data.notifyOn && deviceNotifyAuthorized && announcements) ? L10n.text("Bildirim açık") : L10n.text("Kapalı"))
                        }
                    }
                    .buttonStyle(.plain)
                    .lexaCard(padding: 18)

                    legalCard

                    if LexaAds.shared.needsPrivacyOptions {
                        Button(L10n.text("Reklam gizliliği seçenekleri")) {
                            Task {
                                do {
                                    try await LexaAds.shared.showPrivacyOptions()
                                } catch {
                                    app.showToast(ToastMessage(title: L10n.text("Gizlilik seçenekleri açılamadı."),
                                                               detail: L10n.text("Lütfen tekrar dene."), symbol: "exclamationmark.circle"))
                                }
                            }
                        }
                        .buttonStyle(.lexaSecondary)
                    }

                    if app.isSignedIn {
                        Button(L10n.text("Çıkış Yap")) { confirmSignOut = true }
                            .buttonStyle(.lexaSecondary)
                        Button(L10n.text("Hesabı Sil")) { showDeleteAccount = true }
                            .font(LexaFont.ui(15, weight: .semibold))
                            .foregroundStyle(LexaColor.dangerInk)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }

                    Text(L10n.text("LEXA · Sürüm %@", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"))
                        .font(LexaFont.ui(13))
                        .foregroundStyle(LexaColor.ink2)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, LexaSpacing.gutter)
                .padding(.top, LexaSpacing.s)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .lexaScreenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ProfileRoute.self) { route in
                Group {
                    switch route {
                    case .notifications: NotificationsView(app: app)
                    case .help: HelpView()
                    case .about: AboutView()
                    }
                }
                .toolbar(.hidden, for: .navigationBar)
            }
        }
        .sheet(item: $preferences.sheet) { sheet in
            PreferenceSheet(viewModel: preferences, sheet: sheet)
        }
        .fullScreenCover(isPresented: $showAuth) {
            AuthFlowView(app: app, initial: .signup(keepProgress: true)) { showAuth = false }
        }
        .sheet(isPresented: $showAvatarPicker) {
            AvatarPickerSheet(selection: app.data.avatar) { id in
                app.update { $0.avatar = id }
                Task { await Leaderboard.shared.nameSaved(app, join: false) }
            }
        }
        .sheet(isPresented: $showNameEditor) {
            NameSheet(initial: Leaderboard.displayName(app) ?? "") { newName in
                app.update { $0.displayName = newName }
                Task { await Leaderboard.shared.nameSaved(app, join: false) }
            }
        }
        .sheet(isPresented: $showDeleteAccount) {
            DeleteAccountSheet(app: app)
        }
        .confirmationDialog(L10n.text("Hesabından çıkmak istiyor musun?"), isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button(L10n.text("Çıkış Yap"), role: .destructive) { Task { await app.signOut() } }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            let status = await app.notifications.authorizationStatus()
            deviceNotifyAuthorized = status == .authorized || status == .provisional || status == .ephemeral
        }
        .onAppear {
            Task {
                let status = await app.notifications.authorizationStatus()
                deviceNotifyAuthorized = status == .authorized || status == .provisional || status == .ephemeral
            }
        }
        .fullScreenCover(item: $legalPage) { page in
            SafariSheet(url: page.url)
                .ignoresSafeArea()
        }
    }

    private var accountCard: some View {
        VStack(spacing: LexaSpacing.s) {
            Button { showAvatarPicker = true } label: {
                AvatarBadge(avatar: ProfileAvatar.find(app.data.avatar), initial: app.isSignedIn || Leaderboard.displayName(app) != nil ? initial : nil, size: 72)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pencil")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(LexaColor.onAccent)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(LexaColor.accent))
                            .overlay(Circle().strokeBorder(LexaColor.surface, lineWidth: 2))
                            .offset(x: 2, y: 2)
                    }
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(L10n.text("Avatarını Seç"))
            Button { showNameEditor = true } label: {
                HStack(spacing: 6) {
                    Text(name).font(LexaFont.ui(21, weight: .bold)).foregroundStyle(LexaColor.ink)
                    Image(systemName: "pencil")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(LexaColor.accent)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.text("Adını düzenle: %@", name))
            Text(detail).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
            if !app.isSignedIn {
                Button(L10n.text("Hesap Oluştur / Giriş Yap")) { showAuth = true }
                    .buttonStyle(.lexaPrimary)
                    .padding(.top, LexaSpacing.s)
            }
        }
        .frame(maxWidth: .infinity)
        .lexaCard(padding: 20)
    }

    private enum InfoRow: Hashable {
        case route(ProfileRoute)
        case legal(LegalPage)
    }

    /// Yardım, hakkında ve yasal sayfalar: ayar olmayan bilgi satırları.
    /// Seçili dilde kısadan uzuna sıralanır; eşit uzunlukta asıl sıra korunur.
    private var infoRows: [InfoRow] {
        let rows: [InfoRow] = [.route(.help), .route(.about)] + LegalPage.allCases.map { .legal($0) }
        return rows.enumerated()
            .sorted { a, b in
                let (la, lb) = (infoTitle(a.element).count, infoTitle(b.element).count)
                return la == lb ? a.offset < b.offset : la < lb
            }
            .map(\.element)
    }

    private func infoTitle(_ row: InfoRow) -> String {
        switch row {
        case .route(.help): L10n.text("Yardım ve Destek")
        case .route(.about): L10n.text("Hakkında")
        case .route: ""
        case .legal(let page): page.title
        }
    }

    private func infoSymbol(_ row: InfoRow) -> String {
        switch row {
        case .route(.help): "bubble.left"
        case .route(.about): "info.circle"
        case .route: "circle"
        case .legal(let page): page.symbol
        }
    }

    private var legalCard: some View {
        let rows = infoRows
        return VStack(alignment: .leading, spacing: 4) {
            SectionTitle(L10n.text("Destek ve Bilgi")).padding(.bottom, 4)
            ForEach(rows, id: \.self) { row in
                Group {
                    switch row {
                    case .route(let route):
                        NavigationLink(value: route) { rowLabel(symbol: infoSymbol(row), label: infoTitle(row)) }
                    case .legal(let page):
                        Button { legalPage = page } label: { rowLabel(symbol: infoSymbol(row), label: infoTitle(row)) }
                    }
                }
                .buttonStyle(.plain)
                if row != rows.last {
                    Divider().overlay(LexaColor.line.opacity(0.5))
                }
            }
        }
        .lexaCard(padding: 18)
    }

    private var name: String {
        if let saved = Leaderboard.displayName(app) { return saved }
        return app.isSignedIn ? L10n.text("Hesabın") : L10n.text("Misafir Kullanıcı")
    }

    private var detail: String {
        app.isSignedIn ? (app.user?.email ?? "") : L10n.text("Hesabın olmadan devam ediyorsun.")
    }

    private var initial: String {
        String(name.prefix(1)).uppercased(with: AppLanguage.current.locale)
    }

    private func rowLabel(symbol: String, label: String, value: String? = nil) -> some View {
        HStack(spacing: LexaSpacing.m) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(LexaColor.accent)
                .frame(width: 28, height: 28)
                .background(Circle().fill(LexaColor.glass.opacity(0.7)))
            Text(label).font(LexaFont.ui(16, weight: .semibold)).foregroundStyle(LexaColor.ink)
            Spacer()
            if let value { Text(value).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2) }
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(LexaColor.ink2)
        }
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

/// Hesap silme onayı: kalıcı olduğunu anlatır ve güvenlik için şifre ister.
private struct DeleteAccountSheet: View {
    let app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var isDeleting = false
    @State private var errorMessage: String?
    @State private var confirmFinal = false
    @State private var pendingReauth: ReauthMethod?
    @FocusState private var focus: AuthViewModel.Field?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.text("Hesabını Sil")).font(LexaFont.ui(28, weight: .bold)).foregroundStyle(LexaColor.ink)
                    Text(L10n.text("Bu işlem geri alınamaz. Hesabınla birlikte şunlar kalıcı olarak silinir:"))
                        .font(LexaFont.ui(16)).foregroundStyle(LexaColor.ink2)
                }

                VStack(alignment: .leading, spacing: 10) {
                    bullet(L10n.text("Kaydettiğin ve öğrendiğin kelimeler"))
                    bullet(L10n.text("Oluşturduğun desteler ve kendi kelimelerin"))
                    bullet(L10n.text("Öğrenme tercihlerin ve pratik ilerlemen"))
                }
                .lexaCard(padding: 18)

                if provider == .apple || provider == .google {
                    Text(L10n.text("Güvenliğin için devam etmeden önce %@ ile kimliğini doğrula.", provider == .apple ? "Apple" : "Google"))
                        .font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
                } else {
                    AuthTextField(
                        label: L10n.text("Devam etmek için şifreni gir"),
                        text: $password,
                        error: nil,
                        content: .password,
                        secure: true,
                        focus: $focus,
                        field: .password,
                        onCommit: {}
                    )
                }

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.circle")
                        .font(LexaFont.ui(14, weight: .medium))
                        .foregroundStyle(LexaColor.dangerInk)
                }

                if isDeleting {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 52)
                } else if provider == .apple {
                    AppleSignInButton(title: L10n.text("Apple ile doğrula")) { result, nonce in
                        handleApple(result, nonce: nonce)
                    }
                } else if provider == .google {
                    GoogleButton(title: L10n.text("Google ile doğrula")) { Task { await handleGoogle() } }
                } else {
                    Button(L10n.text("Hesabımı Kalıcı Olarak Sil")) {
                        focus = nil
                        pendingReauth = .password(password)
                        confirmFinal = true
                    }
                    .buttonStyle(.lexaPrimary)
                    .disabled(password.isEmpty)
                }

                Button(L10n.text("Vazgeç")) { dismiss() }
                    .buttonStyle(.lexaSecondary)
                    .disabled(isDeleting)
            }
            .padding(.horizontal, LexaSpacing.gutter)
            .padding(.vertical, LexaSpacing.l)
        }
        .lexaScreenBackground()
        .interactiveDismissDisabled(isDeleting)
        .confirmationDialog(L10n.text("Hesabın ve tüm verilerin silinecek. Emin misin?"), isPresented: $confirmFinal, titleVisibility: .visible) {
            Button(L10n.text("Hesabı Sil"), role: .destructive) { Task { await delete() } }
            Button(L10n.text("Vazgeç"), role: .cancel) { pendingReauth = nil }
        }
    }

    private var provider: AuthProvider { app.user?.provider ?? .password }

    private func handleGoogle() async {
        errorMessage = nil
        do {
            pendingReauth = .google(try await GoogleSignInFlow.run())
            confirmFinal = true
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func handleApple(_ result: Result<ASAuthorization, Error>, nonce: AppleNonce) {
        errorMessage = nil
        switch result {
        case .success(let authorization):
            guard let credential = AppleCredential(authorization: authorization, rawNonce: nonce.raw) else {
                errorMessage = L10n.text("Apple ile doğrulanamadı. Lütfen tekrar dene.")
                return
            }
            pendingReauth = .apple(credential)
            confirmFinal = true
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            errorMessage = L10n.text("Apple ile doğrulanamadı. Lütfen tekrar dene.")
        }
    }

    private func bullet(_ text: String) -> some View {
        Label(text, systemImage: "minus.circle")
            .font(LexaFont.ui(15))
            .foregroundStyle(LexaColor.ink)
    }

    private func delete() async {
        guard let method = pendingReauth else { return }
        pendingReauth = nil
        isDeleting = true
        errorMessage = nil
        do {
            try await app.deleteAccount(reauth: method)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
        isDeleting = false
    }
}

#Preview {
    ProfileView(app: .preview)
}
