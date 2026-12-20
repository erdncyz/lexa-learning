import SwiftUI
import SafariServices
import UserNotifications

/// App Store ve uygulama içinden açılan yasal sayfalar. Firebase Hosting.
enum LexaWeb {
    static let privacy = URL(string: "https://lexa-learning.web.app/privacy/")!
    static let terms = URL(string: "https://lexa-learning.web.app/terms/")!
    static let support = URL(string: "https://lexa-learning.web.app/support/")!
    static let mail = URL(string: "mailto:lexalearning01@gmail.com")!
}

enum LegalPage: String, CaseIterable, Identifiable {
    case privacy, terms, support

    var id: String { rawValue }

    var url: URL {
        switch self {
        case .privacy: LexaWeb.privacy
        case .terms: LexaWeb.terms
        case .support: LexaWeb.support
        }
    }

    var title: String {
        switch self {
        case .privacy: L10n.text("Gizlilik")
        case .terms: L10n.text("Kullanım Şartları")
        case .support: L10n.text("Destek")
        }
    }

    var symbol: String {
        switch self {
        case .privacy: "hand.raised"
        case .terms: "doc.text"
        case .support: "envelope"
        }
    }
}

/// Sayfayı telefon genişliğinde, Safari sayfa görünümünde açar.
struct SafariSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let safari = SFSafariViewController(url: url)
        safari.preferredControlTintColor = UIColor(red: 0.08, green: 0.33, blue: 0.36, alpha: 1)
        safari.dismissButtonStyle = .close
        return safari
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

// MARK: - Bildirimler

@MainActor
@Observable
final class NotificationsViewModel {
    private let app: AppState
    private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    private(set) var isRequesting = false

    init(app: AppState) {
        self.app = app
    }

    var permissionDenied: Bool { authorizationStatus == .denied }
    var permissionGranted: Bool {
        authorizationStatus == .authorized || authorizationStatus == .provisional || authorizationStatus == .ephemeral
    }
    /// Hesap tercihi açık ama bu cihazda izin henüz sorulmamışsa bilgilendir.
    var needsDevicePermission: Bool { app.data.notifyOn && authorizationStatus == .notDetermined }
    /// Bu cihazdaki etkin bildirim durumu: hesap tercihi + cihaz izni birlikte.
    var isOn: Bool { app.data.notifyOn && permissionGranted }

    var time: Date {
        Calendar.current.date(from: DateComponents(hour: app.data.notifyHour, minute: app.data.notifyMinute)) ?? .now
    }

    /// Cihaz iznini yalnızca yerel olarak okur; bu cihazda izin kapalı diye başka cihazların hesap tercihini kapatmaz.
    func refreshPermission() async {
        authorizationStatus = await app.notifications.authorizationStatus()
        app.rescheduleNotification()
    }

    func requestPermission() async -> Bool {
        isRequesting = true
        defer { isRequesting = false }
        let granted = await app.notifications.requestPermission()
        authorizationStatus = await app.notifications.authorizationStatus()
        return granted
    }

    func setOn(_ on: Bool) async {
        guard on else {
            app.update { $0.notifyOn = false }
            app.rescheduleNotification()
            return
        }
        let granted = await requestPermission()
        // İzin reddedilirse başka cihazlardaki açık hesap tercihini bozma.
        if granted {
            app.update { $0.notifyOn = true }
        }
        app.rescheduleNotification()
    }

    func setTime(_ date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        app.update {
            $0.notifyHour = parts.hour ?? 9
            $0.notifyMinute = parts.minute ?? 0
        }
        app.rescheduleNotification()
    }
}

struct NotificationsView: View {
    @State private var viewModel: NotificationsViewModel
    @AppStorage(PushRegistration.preference) private var announcements = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    init(app: AppState) {
        _viewModel = State(initialValue: NotificationsViewModel(app: app))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                PageHeader(title: L10n.text("Bildirimler"))
                VStack(alignment: .leading, spacing: LexaSpacing.s) {
                    Toggle(isOn: Binding(get: { viewModel.isOn }, set: { on in Task { await viewModel.setOn(on) } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.text("Günün Kelimesi")).font(LexaFont.ui(17, weight: .semibold)).foregroundStyle(LexaColor.ink)
                            Text(L10n.text("Her gün seçtiğin saatte yeni bir kelimeyle tanış.")).font(LexaFont.ui(14)).foregroundStyle(LexaColor.ink2)
                        }
                    }
                    .tint(LexaColor.accent)
                    .disabled(viewModel.isRequesting)

                    if viewModel.permissionDenied {
                        HStack(alignment: .firstTextBaseline) {
                            Text(L10n.text("Bildirim izni kapalı. Bildirim almak için Ayarlar’dan izin ver."))
                                .font(LexaFont.ui(14)).foregroundStyle(LexaColor.dangerInk)
                            Button(L10n.text("Ayarları Aç")) {
                                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                            }
                            .font(LexaFont.ui(14, weight: .semibold))
                        }
                    } else if viewModel.needsDevicePermission {
                        Text(L10n.text("Bildirimler hesabında açık, ancak bu cihazda henüz izin verilmedi. Açmak için anahtara dokun."))
                            .font(LexaFont.ui(14)).foregroundStyle(LexaColor.ink2)
                    }
                }
                .lexaCard(padding: 18)

                DatePicker(selection: Binding(get: { viewModel.time }, set: { viewModel.setTime($0) }), displayedComponents: .hourAndMinute) {
                    Text(L10n.text("Bildirim Saati")).font(LexaFont.ui(17, weight: .semibold)).foregroundStyle(LexaColor.ink)
                }
                .environment(\.locale, AppLanguage.current.locale)
                .disabled(!viewModel.isOn)
                .opacity(viewModel.isOn ? 1 : 0.55)
                .lexaCard(padding: 18)

                Text(L10n.text("Günün kelimesi bildirimi, seçtiğin öğrenme diline göre her gün belirlediğin saatte gönderilir."))
                    .font(LexaFont.ui(14)).foregroundStyle(LexaColor.ink2)

                Toggle(isOn: Binding(get: { announcements }, set: { enabled in
                    if enabled {
                        Task { announcements = await viewModel.requestPermission() }
                    } else {
                        announcements = false
                    }
                })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.text("LEXA duyuruları")).font(LexaFont.ui(17, weight: .semibold))
                        Text(L10n.text("Bu cihazda yeni içerik ve özelliklerden haberdar ol."))
                            .font(LexaFont.ui(14)).foregroundStyle(LexaColor.ink2)
                    }
                }
                .tint(LexaColor.accent)
                .disabled(viewModel.isRequesting)
                .lexaCard(padding: 18)
            }
            .padding(.horizontal, LexaSpacing.gutter)
            .padding(.vertical, LexaSpacing.s)
        }
        .lexaScreenBackground()
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await viewModel.refreshPermission()
            // Seçim yapılmamışsa kayıt oluşturma; izin sonradan verilirse duyurular otomatik açılabilsin.
            if viewModel.permissionDenied && announcements { announcements = false }
        }
    }
}

// MARK: - Yardım

struct HelpView: View {
    private struct FAQ: Identifiable {
        let id: String
        let question: String
        let answer: String
    }

    private let items: [FAQ] = [
        FAQ(id: "how", question: L10n.text("LEXA nasıl çalışır?"), answer: L10n.text("Her gün bir kelimeyle karşılaşırsın. Keşfet’te kelime kaydedip kendi desteni oluşturabilir, Pratik’te günlük test ve alıştırmalarla tekrar edebilirsin. Widget, seçtiğin kelimeyi kilit veya ana ekranda da gösterir.")),
        FAQ(id: "widget", question: L10n.text("Widget’ı nasıl ekleyebilirim?"), answer: L10n.text("Widget’lar sekmesinde Nasıl Eklenir? adımlarını izle. Kilit ekranı ve ana ekran için ayrı adımlar vardır. iOS yenilemeyi pil ve sistem yüküne göre erteleyebilir; seçtiğin süre bir hedeftir, kelime her zaman tam o dakikada değişmeyebilir.")),
        FAQ(id: "refresh", question: L10n.text("Kelimeler ne sıklıkla değişir?"), answer: L10n.text("Sıklığı Widget Ayarları’ndan seçersin: 30 dakika, 1 saat, 3 saat veya 1 gün. iOS bu yenilemeyi sınırlayabildiği için kelime, seçtiğin aralıktan biraz geç de değişebilir.")),
        FAQ(id: "lang", question: L10n.text("Öğrenme dilimi değiştirebilir miyim?"), answer: L10n.text("Evet. Profil’de Öğrenme Tercihlerim altından dili değiştirirsin. İngilizce, Almanca ve İspanyolca, Widget’lar ekranıyla aynı kaydı kullanır. Almanca veya İspanyolcaya geçince sınav amacı taşınmaz.")),
        FAQ(id: "saved", question: L10n.text("Kaydettiğim kelimeleri nerede bulabilirim?"), answer: L10n.text("Kaydettiğin kelimeler Keşfet’teki Kelimelerim bölümündedir. Kendi oluşturduğun desteler Destelerim altında durur.")),
        FAQ(id: "notify", question: L10n.text("Günün kelimesi bildirimlerini nasıl açabilirim?"), answer: L10n.text("Profil’den Bildirimler’e girip Günün Kelimesi anahtarını aç. Saati Bildirim Saati kartından seçersin. Telefonun bildirim izni kapalıysa anahtar açık görünmez."))
    ]

    @State private var open: Set<String> = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                PageHeader(title: L10n.text("Yardım ve Destek"), subtitle: L10n.text("LEXA hakkında merak ettiklerinin cevapları burada."))
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(L10n.text("Sık Sorulan Sorular")).padding(.bottom, LexaSpacing.s)
                    ForEach(items) { item in
                        DisclosureGroup(isExpanded: Binding(
                            get: { open.contains(item.id) },
                            set: { isOpen in if isOpen { open.insert(item.id) } else { open.remove(item.id) } }
                        )) {
                            Text(item.answer)
                                .font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, LexaSpacing.s)
                        } label: {
                            Text(item.question).font(LexaFont.ui(16, weight: .semibold)).foregroundStyle(LexaColor.ink)
                        }
                        .tint(LexaColor.ink2)
                        .padding(.vertical, 10)
                        if item.id != items.last?.id { Divider().overlay(LexaColor.line.opacity(0.5)) }
                    }
                }
                .lexaCard(padding: 18)

                VStack(alignment: .leading, spacing: LexaSpacing.s) {
                    SectionTitle(L10n.text("Yardıma mı ihtiyacın var?"))
                    Text(L10n.text("Yanıtını bulamadığın bir konu varsa bizimle iletişime geçebilirsin."))
                        .font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
                    Link(L10n.text("Bize Ulaş"), destination: LexaWeb.mail)
                        .buttonStyle(.lexaPrimary)
                        .padding(.top, 4)
                }
                .lexaCard(padding: 18)
            }
            .padding(.horizontal, LexaSpacing.gutter)
            .padding(.vertical, LexaSpacing.s)
        }
        .lexaScreenBackground()
    }
}

// MARK: - Hakkında

struct AboutView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                PageHeader(title: L10n.text("Hakkında"))
                VStack(spacing: 6) {
                    Image("LexaLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 130, height: 130)
                        .accessibilityLabel(L10n.text("LEXA logosu"))
                    Text("LEXA").font(LexaFont.ui(24, weight: .bold)).foregroundStyle(LexaColor.ink)
                    Text(L10n.text("Kelimelerle her gün biraz daha ileri.")).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 0) {
                    fact(L10n.text("Uygulama Adı"), "LEXA")
                    Divider().overlay(LexaColor.line.opacity(0.5))
                    fact(L10n.text("Sürüm"), Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                    Divider().overlay(LexaColor.line.opacity(0.5))
                    fact("Platform", "iOS")
                }
                .lexaCard(padding: 18)

                Text(L10n.text("LEXA; yeni kelimeler keşfetmeni, öğrendiklerini tekrar etmeni ve kelimeleri iPhone widget'ların aracılığıyla günlük hayatına taşımanı sağlayan bir kelime öğrenme uygulamasıdır."))
                    .font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
                    .lexaCard(padding: 18)

                Text(L10n.text("Kelime seviyeleri: CEFR-J Wordlist (Tono Laboratory, TUFS) ve Octanove Vocabulary Profile C1/C2 (CC BY-SA 4.0). Akademik kelimeler: New Academic Word List — Browne, Culligan ve Phillips (CC BY-SA 4.0). Sözlük verileri: Free Dictionary API, MyMemory. Yazı tipleri: Newsreader, IBM Plex Sans (SIL OFL)."))
                    .font(LexaFont.ui(12)).foregroundStyle(LexaColor.ink2)
            }
            .padding(.horizontal, LexaSpacing.gutter)
            .padding(.vertical, LexaSpacing.s)
        }
        .lexaScreenBackground()
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
            Spacer()
            Text(value).font(LexaFont.ui(15, weight: .semibold)).foregroundStyle(LexaColor.ink)
        }
        .padding(.vertical, 12)
    }
}
