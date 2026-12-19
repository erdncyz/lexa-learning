import SwiftUI

struct WidgetsView: View {
    @State private var preferences: PreferencesViewModel
    @State private var showGuide = false
    @State private var homeDesign: WidgetDesign = .classic
    @State private var lockDesign: LockWidgetDesign = .classic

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
        #if DEBUG
        if let gallery = UserDefaults.standard.string(forKey: "lexaWidgetGallery") {
            WidgetDesignGallery(page: gallery, word: sampleWord.widgetEntry())
        } else {
            screen
        }
        #else
        screen
        #endif
    }

    private var screen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                ScreenTitle(title: L10n.text("Widget’lar"), lead: L10n.text("Kelimelerin her zaman seninle."))
                SegmentedTabs(options: [(.lock, L10n.text("Kilit Ekranı")), (.home, L10n.text("Ana Ekran"))], selection: modeBinding)

                WidgetPreviewStage(mode: app.data.widgetMode, word: sampleWord, homeDesign: $homeDesign, lockDesign: $lockDesign)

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

/// Kilit ekranı / ana ekran önizlemesi. Tasarımlar arasında yana kaydırarak (ya da noktalara dokunarak) geçilir.
/// Seçim yalnızca önizlemeyi değiştirir; gerçek widget'ta tasarım, iOS'un widget galerisinde
/// LEXA'nın widget'ları arasında kaydırılarak seçilir.
struct WidgetPreviewStage: View {
    let mode: UserData.WidgetMode
    let word: Word
    @Binding var homeDesign: WidgetDesign
    @Binding var lockDesign: LockWidgetDesign

    private var entry: WidgetSnapshot.Entry { word.widgetEntry() }

    var body: some View {
        VStack(spacing: LexaSpacing.m) {
            if mode == .lock {
                Text(Date.now, format: .dateTime.day().month(.wide).weekday(.wide).locale(AppLanguage.current.locale))
                    .font(LexaFont.ui(15, weight: .semibold))
                Text("9:41").font(.system(size: 64, weight: .bold, design: .rounded))
                TabView(selection: $lockDesign) {
                    ForEach(LockWidgetDesign.allCases) { design in
                        lockPage(design).tag(design)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: 76 * Self.lockScale + 16)
                pager(LockWidgetDesign.allCases, selection: $lockDesign, title: \.title)
            } else {
                // Gerçek ana ekran düzeni: üstte orta boy, altında küçük boy widget ve yanında uygulama ikonları.
                TabView(selection: $homeDesign) {
                    ForEach(WidgetDesign.allCases) { design in
                        VStack(alignment: .leading, spacing: 12) {
                            WidgetDesignPreview(design: design, word: entry, size: .medium, fillsWidth: true)
                            ScaledWidget(width: 158, height: 158, scale: Self.smallScale) {
                                WidgetDesignPreview(design: design, word: entry, size: .small)
                            }
                        }
                        .padding(.horizontal, 2)
                        .tag(design)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: 158 + 12 + 158 * Self.smallScale)
                .overlay(alignment: .bottomTrailing) { homeIcons }
                pager(WidgetDesign.allCases, selection: $homeDesign, title: \.title)
            }
            Text(L10n.text("Tasarımı, widget eklerken LEXA’nın widget listesini kaydırarak seçersin."))
                .font(LexaFont.ui(12)).foregroundStyle(LexaColor.ink2)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(LexaColor.ink)
        .frame(maxWidth: .infinity, minHeight: 240)
        .padding(20)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(LinearGradient(colors: [LexaColor.pink.opacity(0.8), LexaColor.lavender.opacity(0.8), LexaColor.mint.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .lexaCard(padding: 10, radius: 30)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(mode == .lock ? L10n.text("Kilit ekranı önizlemesi. Kelime %@, anlamı %@.", word.term, word.meaning) : L10n.text("Ana ekran önizlemesi. Kelime %@, anlamı %@.", word.term, word.meaning))
        .animation(LexaMotion.base, value: mode)
    }

    private static let smallScale: CGFloat = 0.86

    /// Ana ekran olduğu anlaşılsın diye küçük widget'ın yanında 2×2 örnek uygulama ikonu.
    private var homeIcons: some View {
        let icons: [[(symbol: String, level: String)]] = [[("phone.fill", "A1"), ("message.fill", "A2")],
                                                          [("camera.fill", "C1"), ("music.note", "C2")]]
        let side = 158 * Self.smallScale
        return VStack(spacing: 0) {
            ForEach(icons, id: \.first?.symbol) { row in
                HStack(spacing: 0) {
                    ForEach(row, id: \.symbol) { icon in
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(LexaColor.level(icon.level).gradient)
                            .frame(width: 52, height: 52)
                            .overlay(Image(systemName: icon.symbol).font(.system(size: 23, weight: .semibold)).foregroundStyle(.white))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .frame(width: side - 14, height: side)
        .padding(.trailing, 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static let lockScale: CGFloat = 1.1

    /// Gerçek kilit ekranı düzeni: saatin altında dikdörtgen widget ve yanında yuvarlak widget.
    private func lockPage(_ design: LockWidgetDesign) -> some View {
        HStack(spacing: 10) {
            ScaledWidget(width: 170, height: 76, scale: Self.lockScale) {
                switch design {
                case .classic:
                    LockClassicPreview(word: entry)
                case .big:
                    LockBigWord(word: entry)
                case .sentence:
                    LockSentenceWord(word: entry)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(LexaColor.glass.opacity(0.6)))
                }
            }
            ScaledWidget(width: 76, height: 76, scale: Self.lockScale) {
                LockCircularWord(word: entry)
                    .background(Circle().fill(LexaColor.glass.opacity(0.6)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Seçili tasarımın adı ve sayfa noktaları.
    private func pager<Design: Identifiable & Equatable>(_ designs: [Design], selection: Binding<Design>,
                                                         title: KeyPath<Design, String>) -> some View {
        VStack(spacing: 8) {
            Text(selection.wrappedValue[keyPath: title])
                .font(LexaFont.ui(14, weight: .bold))
                .foregroundStyle(LexaColor.accentInk)
            HStack(spacing: 4) {
                ForEach(designs) { design in
                    let selected = design == selection.wrappedValue
                    Button {
                        withAnimation(LexaMotion.base) { selection.wrappedValue = design }
                    } label: {
                        Capsule()
                            .fill(selected ? LexaColor.accent : LexaColor.ink.opacity(0.25))
                            .frame(width: selected ? 18 : 7, height: 7)
                            .frame(width: 22, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.text("%@ tasarımı", design[keyPath: title]))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }
}

/// Widget görünümünü gerçek ölçüsünde çizip ölçekler (küçük resim / büyütülmüş önizleme).
struct ScaledWidget<Content: View>: View {
    let width: CGFloat
    let height: CGFloat
    let scale: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(width: width, height: height)
            .scaleEffect(scale)
            .frame(width: width * scale, height: height * scale)
    }
}

/// Mevcut kilit ekranı dikdörtgen tasarımının uygulama içi karşılığı (widget hedefindeki görünümle aynı düzen).
struct LockClassicPreview: View {
    let word: WidgetSnapshot.Entry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(word.word).font(.custom("Newsreader", fixedSize: 20).weight(.bold)).lineLimit(1).minimumScaleFactor(0.6)
            if let ipa = word.ipa, !ipa.isEmpty {
                Text(ipa).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
            }
            Text(word.meaning).font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 8).padding(.vertical, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(LexaColor.glass.opacity(0.6)))
    }
}

#if DEBUG
/// Ekran görüntüsü için tasarım galerisi (yalnızca Debug):
///     -lexaDemo widgets -lexaWidgetGallery minimal|card|bold|sentence|classic|lock
struct WidgetDesignGallery: View {
    let page: String
    let word: WidgetSnapshot.Entry

    var body: some View {
        if let design = WidgetDesign(rawValue: page) {
            VStack(spacing: 14) {
                Text(design.title).font(LexaFont.display(24)).foregroundStyle(LexaColor.ink)
                WidgetDesignPreview(design: design, word: word, size: .small)
                WidgetDesignPreview(design: design, word: word, size: .medium)
                if design != .classic {
                    WidgetDesignPreview(design: design, word: word, size: .large)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LexaColor.bg.ignoresSafeArea())
        } else {
            VStack(spacing: 18) {
                Text("9:41").font(.system(size: 84, weight: .bold, design: .rounded)).foregroundStyle(.white)
                ForEach(LockWidgetDesign.allCases) { design in
                    VStack(spacing: 4) {
                        ScaledWidget(width: 170, height: 76, scale: 1.6) {
                            switch design {
                            case .classic: LockClassicPreview(word: word)
                            case .big: LockBigWord(word: word)
                            case .sentence: LockSentenceWord(word: word)
                            }
                        }
                        Text(design.title).font(LexaFont.ui(12)).foregroundStyle(.white.opacity(0.6))
                    }
                }
                HStack(spacing: 24) {
                    ScaledWidget(width: 76, height: 76, scale: 1.6) { LockCircularWord(word: word) }
                    Label("\(word.word) · \(word.meaning)", systemImage: "character.book.closed.fill")
                        .font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LinearGradient(colors: [Color(hex: 0x1D2B3A), Color(hex: 0x3B2A4A), Color(hex: 0x16181C)],
                                       startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            .environment(\.colorScheme, .dark)
        }
    }
}
#endif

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
