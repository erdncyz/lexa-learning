import SwiftUI

struct WidgetsView: View {
    @State private var preferences: PreferencesViewModel
    @State private var showGuide = false

    init(app: AppState) {
        _preferences = State(initialValue: PreferencesViewModel(app: app))
    }

    private var app: AppState { preferences.app }

    private var modeBinding: Binding<UserData.WidgetMode> {
        Binding(get: { app.data.widgetMode }, set: { mode in app.update { $0.widgetMode = mode } })
    }

    private var sampleWord: Word {
        app.data.todayWordId.flatMap(app.word(id:))
            ?? app.words.todayPool(lang: preferences.language, level: preferences.level).first
            ?? .preview
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                ScreenTitle(title: L10n.text("Widget’lar"), lead: L10n.text("Kelimelerin her zaman seninle."))
                SegmentedTabs(options: [(.lock, L10n.text("Kilit Ekranı")), (.home, L10n.text("Ana Ekran"))], selection: modeBinding)

                WidgetPreviewStage(mode: app.data.widgetMode, word: sampleWord)

                VStack(alignment: .leading, spacing: 4) {
                    SectionTitle(L10n.text("Widget Ayarları")).padding(.bottom, 4)
                    SettingRow(label: L10n.text("Öğrenme Dili"), value: preferences.language.name) { preferences.sheet = .language }
                    Divider().overlay(LexaColor.line.opacity(0.5))
                    SettingRow(label: L10n.text("Kelime Seviyesi"), value: preferences.level.rawValue) { preferences.sheet = .level }
                    Divider().overlay(LexaColor.line.opacity(0.5))
                    SettingRow(label: L10n.text("Kelime Değişim Sıklığı"), value: preferences.refresh.shortName) { preferences.sheet = .frequency }
                }
                .lexaCard(padding: 18)

                VStack(alignment: .leading, spacing: LexaSpacing.s) {
                    SectionTitle(L10n.text("Widget’ını Ekle"))
                    Text(L10n.text("LEXA’yı kilit ekranına veya ana ekranına eklemek için adımları takip et."))
                        .font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
                    Button(L10n.text("Nasıl Eklenir?")) { showGuide = true }
                        .buttonStyle(.lexaPrimary)
                        .padding(.top, 4)
                }
                .lexaCard(padding: 18)
            }
            .padding(.horizontal, LexaSpacing.gutter)
            .padding(.top, LexaSpacing.s)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .lexaScreenBackground()
        .sheet(item: $preferences.sheet) { sheet in
            PreferenceSheet(viewModel: preferences, sheet: sheet)
        }
        .sheet(isPresented: $showGuide) {
            WidgetGuideView(initial: app.data.widgetMode)
        }
    }
}

/// Kilit ekranı / ana ekran önizlemesi.
struct WidgetPreviewStage: View {
    let mode: UserData.WidgetMode
    let word: Word

    var body: some View {
        VStack(spacing: LexaSpacing.m) {
            if mode == .lock {
                Text(Date.now, format: .dateTime.day().month(.wide).weekday(.wide).locale(AppLanguage.current.locale))
                    .font(LexaFont.ui(15, weight: .semibold))
                Text("9:41").font(.system(size: 64, weight: .bold, design: .rounded))
                VStack(spacing: 4) {
                    Text("LEXA").font(LexaFont.ui(11, weight: .bold)).tracking(1.4).foregroundStyle(LexaColor.accent)
                    Text(word.term).font(LexaFont.display(30))
                    Text(word.meaning).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(RoundedRectangle(cornerRadius: 20).fill(LexaColor.glass.opacity(0.75)))
            } else {
                HStack(alignment: .top, spacing: LexaSpacing.m) {
                    HomeWidgetWord(term: word.term, ipa: word.ipa, meaning: word.meaning, size: 26)
                        .padding(14)
                        .frame(width: 150, height: 150, alignment: .topLeading)
                        .background(RoundedRectangle(cornerRadius: 24).fill(LexaColor.widgetBackground))
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(58), spacing: 14), count: 2), spacing: 14) {
                        ForEach(["safari", "photo", "message", "note.text"], id: \.self) { symbol in
                            Image(systemName: symbol)
                                .foregroundStyle(LexaColor.onAccent)
                                .frame(width: 58, height: 58)
                                .background(RoundedRectangle(cornerRadius: 14).fill(LexaColor.accent.opacity(0.75)))
                        }
                    }
                }
            }
        }
        .foregroundStyle(LexaColor.ink)
        .frame(maxWidth: .infinity, minHeight: 240)
        .padding(20)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(LinearGradient(colors: [LexaColor.pink.opacity(0.8), LexaColor.lavender.opacity(0.8), LexaColor.mint.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .lexaCard(padding: 10, radius: 30)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mode == .lock ? L10n.text("Kilit ekranı önizlemesi. Kelime %@, anlamı %@.", word.term, word.meaning) : L10n.text("Ana ekran önizlemesi. Kelime %@, anlamı %@.", word.term, word.meaning))
        .animation(LexaMotion.base, value: mode)
    }
}

struct WidgetGuideView: View {
    @State var place: UserData.WidgetMode
    @Environment(\.dismiss) private var dismiss

    init(initial: UserData.WidgetMode) {
        _place = State(initialValue: initial)
    }

    private var steps: [String] {
        place == .lock
            ? [L10n.text("Kilit ekranını basılı tut."), L10n.text("Özelleştir seçeneğine dokun."), L10n.text("Kilit Ekranı’nı seç."), L10n.text("Saatin altındaki widget alanına dokun."), L10n.text("LEXA widget’ını seç ve Bitti’ye dokun.")]
            : [L10n.text("Ana ekranda boş bir alana basılı tut."), L10n.text("Düzenleme menüsünden Widget Ekle’yi aç."), L10n.text("LEXA’yı bul."), L10n.text("Widget boyutunu seç ve ekle."), L10n.text("Widget’ı yerleştirerek işlemi tamamla.")]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                HStack {
                    Spacer()
                    CircleIconButton(symbol: "xmark", label: L10n.text("Kapat")) { dismiss() }
                }
                ScreenTitle(title: L10n.text("Widget Nasıl Eklenir?"), lead: L10n.text("LEXA kelimelerini ekranına taşımak için aşağıdaki adımları izle."))
                SegmentedTabs(options: [(.lock, L10n.text("Kilit ekranı")), (.home, L10n.text("Ana ekran"))], selection: $place)
                VStack(spacing: LexaSpacing.s) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                        HStack(spacing: LexaSpacing.m) {
                            Text("\(i + 1)")
                                .font(LexaFont.ui(15, weight: .bold))
                                .foregroundStyle(LexaColor.onAccent)
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(LexaColor.accent))
                            Text(step).font(LexaFont.ui(16)).foregroundStyle(LexaColor.ink)
                            Spacer(minLength: 0)
                        }
                        .lexaCard(padding: 14, radius: LexaRadius.tile)
                    }
                }
            }
            .padding(LexaSpacing.gutter)
        }
        .background(PastelBackground())
        .presentationDragIndicator(.visible)
    }
}

#Preview {
    WidgetsView(app: .preview)
}
