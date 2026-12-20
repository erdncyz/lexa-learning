import SwiftUI

/// Tercih seçimi için alttan açılan sayfa.
struct PreferenceSheet: View {
    let viewModel: PreferencesViewModel
    let sheet: PreferencesViewModel.Sheet
    @State private var goalDraft: LearningGoal?
    @State private var examDraft: Exam?

    var body: some View {
        VStack(alignment: .leading, spacing: LexaSpacing.l) {
            Text(title)
                .font(LexaFont.ui(22, weight: .bold))
                .foregroundStyle(LexaColor.ink)
                .padding(.top, LexaSpacing.xl)
            ScrollView {
                VStack(spacing: LexaSpacing.s) { content }
                    .padding(.bottom, LexaSpacing.l)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, LexaSpacing.gutter)
        .background(PastelBackground())
        .presentationDetents(sheet == .level ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            goalDraft = viewModel.goal
            examDraft = viewModel.exam
        }
    }

    private var title: String {
        switch sheet {
        case .language: L10n.text("Öğrenme Dili")
        case .explanation: L10n.text("Açıklama Dili")
        case .level: L10n.text("Kelime Seviyesi")
        case .frequency: L10n.text("Kelime Değişim Sıklığı")
        case .goal: L10n.text("Öğrenme Amacı")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch sheet {
        case .language:
            ForEach(viewModel.languages) { lang in
                let busy = viewModel.preparingLanguage
                ChoiceCard(title: lang.name, subtitle: lang.nativeName, emoji: lang.flag, cardTint: lang.tint,
                           isSelected: viewModel.language == lang, isLoading: busy == lang) { viewModel.setLanguage(lang) }
                    .disabled(busy != nil && busy != lang)
            }
            if let failed = viewModel.failedLanguage {
                LanguageDownloadNotice(language: failed)
            }
        case .explanation:
            ForEach(ExplanationLanguage.allCases) { option in
                let available = option.isAvailable(for: viewModel.language)
                ChoiceCard(title: option.name, subtitle: option.nativeName, emoji: option.flag,
                           isSelected: viewModel.explanation == option) { viewModel.setExplanation(option) }
                    .disabled(!available)
                    .opacity(available ? 1 : 0.45)
            }
            if !ExplanationLanguage.en.isAvailable(for: viewModel.language) {
                Label(L10n.text("İngilizce öğrendiğin için açıklamalar Türkçe gösterilir."), systemImage: "lock")
                    .font(LexaFont.ui(13, weight: .semibold)).foregroundStyle(LexaColor.ink)
            }
            Label(L10n.text("Kelime anlamları, örnek çevirileri ve kullanım notları bu dilde gösterilir. İngilizce açıklaması henüz hazır olmayan kelimeler Türkçe kalır."), systemImage: "info.circle")
                .font(LexaFont.ui(13)).foregroundStyle(LexaColor.ink2)
        case .level:
            LevelGrid(levels: viewModel.levels, selection: viewModel.level) { viewModel.setLevel($0) }
            Label(L10n.text("Seviyendeki kelimelere “Biliyorum” dedikçe ilerlersin; hedef sayıya ulaşınca bir üst seviyeye otomatik geçersin."), systemImage: "info.circle")
                .font(LexaFont.ui(13)).foregroundStyle(LexaColor.ink2)
        case .frequency:
            ForEach(RefreshOption.allCases) { option in
                ChoiceCard(title: option.name, subtitle: option.subtitle, symbol: option.symbol, iconTint: option.tint,
                           isSelected: viewModel.refresh == option) { viewModel.setRefresh(option) }
            }
            Label(L10n.text("iOS, pil durumuna göre widget yenilemesini biraz geciktirebilir."), systemImage: "info.circle")
                .font(LexaFont.ui(13)).foregroundStyle(LexaColor.ink2)
        case .goal:
            GoalPicker(language: viewModel.language, goal: $goalDraft, exam: $examDraft)
            Button(L10n.text("Kaydet")) {
                if let goalDraft { viewModel.setGoal(goalDraft, exam: examDraft) }
            }
            .buttonStyle(.lexaPrimary)
            .disabled(goalDraft == nil || (goalDraft == .exam && examDraft == nil))
            .padding(.top, LexaSpacing.s)
        }
    }
}

/// 2 sütunlu seviye ızgarası (onboarding ve tercih sayfası ortak).
/// Seviyeler öğrenilen dile göre katalogdan gelir; sayı arttıkça ızgara uzar (sayfa kaydırılır).
struct LevelGrid: View {
    let levels: [Level]
    let selection: Level?
    let onSelect: (Level) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
            ForEach(levels) { level in
                let on = selection == level
                Button { onSelect(level) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(level.rawValue)
                            .font(LexaFont.ui(26, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        if level.name != level.rawValue {
                            Text(level.name)
                                .font(LexaFont.ui(15, weight: .semibold))
                                .lineLimit(2)
                                .minimumScaleFactor(0.8)
                        }
                    }
                    .foregroundStyle(LexaColor.ink)
                    .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
                    .padding(.horizontal, 16)
                    .background(RoundedRectangle(cornerRadius: LexaRadius.tile, style: .continuous).fill(level.tint.opacity(0.75)))
                    .overlay(RoundedRectangle(cornerRadius: LexaRadius.tile, style: .continuous).strokeBorder(on ? LexaColor.accent : LexaColor.glass.opacity(0.7), lineWidth: on ? 2.5 : 1))
                    .overlay(alignment: .topTrailing) {
                        if on { RadioMark(isOn: true).padding(10) }
                    }
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(level.name == level.rawValue ? level.rawValue : "\(level.rawValue), \(level.name)")
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
    }
}

/// Hedef + (sınavı olan dillerde) sınav seçimi.
struct GoalPicker: View {
    let language: LearningLanguage
    @Binding var goal: LearningGoal?
    @Binding var exam: Exam?

    var body: some View {
        VStack(spacing: LexaSpacing.s) {
            ForEach(LearningGoal.options(for: language)) { option in
                VStack(spacing: LexaSpacing.s) {
                    ChoiceCard(title: option.name, subtitle: option.subtitle, symbol: option.symbol, isSelected: goal == option) {
                        withAnimation(LexaMotion.base) { goal = option }
                    }
                    if option == .exam, goal == .exam {
                        examPanel
                    }
                }
            }
        }
    }

    private var examPanel: some View {
        VStack(alignment: .leading, spacing: LexaSpacing.s) {
            Text(L10n.text("Hangi sınava hazırlanıyorsun?")).font(LexaFont.ui(15, weight: .semibold)).foregroundStyle(LexaColor.ink)
            if exam == nil {
                Text(L10n.text("Devam etmek için bir sınav seç.")).font(LexaFont.ui(13)).foregroundStyle(LexaColor.ink2)
            }
            // Alt alta: “YDS / YÖKDİL” gibi uzun adlar dar sütunlara sığmaz.
            VStack(spacing: LexaSpacing.s) {
                ForEach(language.exams) { item in
                    let on = exam == item
                    Button { exam = item } label: {
                        HStack {
                            Text(item.name).font(LexaFont.ui(16, weight: .semibold))
                            Spacer()
                            RadioMark(isOn: on)
                        }
                        .foregroundStyle(LexaColor.ink)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 14).fill(LexaColor.glass.opacity(on ? 0.85 : 0.5)))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(on ? LexaColor.accent : LexaColor.glass.opacity(0.8), lineWidth: on ? 2 : 1))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                }
            }
        }
        .padding(.leading, LexaSpacing.l)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

/// Yeni bir dilin kelimeleri indirilemediğinde seçim listesinin altında gösterilir.
struct LanguageDownloadNotice: View {
    let language: LearningLanguage

    var body: some View {
        Label(L10n.text("%@ kelimeleri indirilemedi. İnternet bağlantını kontrol edip dile yeniden dokun.", language.name),
              systemImage: "wifi.exclamationmark")
            .font(LexaFont.ui(13, weight: .semibold))
            .foregroundStyle(LexaColor.dangerInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LexaColor.dangerSoft))
            .transition(.opacity)
    }
}

// MARK: - Profil avatarı

/// Profilde seçilebilen karakter: emoji, uygulama pastel tonlarından bir arka plan üstünde çizilir.
struct ProfileAvatar: Identifiable, Hashable {
    enum Category: String, CaseIterable, Identifiable {
        case animals, birds, sea, fantasy
        var id: String { rawValue }
        var title: String {
            switch self {
            case .animals: L10n.text("Sevimli Hayvanlar")
            case .birds: L10n.text("Kuşlar ve Böcekler")
            case .sea: L10n.text("Deniz Canlıları")
            case .fantasy: L10n.text("Maskotlar")
            }
        }
    }

    enum Tone: CaseIterable { case mint, blue, lavender, pink, peach, cream
        var color: Color {
            switch self {
            case .mint: LexaColor.mint
            case .blue: LexaColor.blue
            case .lavender: LexaColor.lavender
            case .pink: LexaColor.pink
            case .peach: LexaColor.peach
            case .cream: LexaColor.cream
            }
        }
    }

    let id: String
    let emoji: String
    let tone: Tone
    let category: Category

    var tint: Color { tone.color }

    static func find(_ id: String?) -> ProfileAvatar? {
        guard let id else { return nil }
        return all.first { $0.id == id }
    }

    static func options(in category: Category) -> [ProfileAvatar] {
        all.filter { $0.category == category }
    }

    static let all: [ProfileAvatar] = {
        let groups: [(Category, [(String, String)])] = [
            (.animals, [("cat", "🐱"), ("dog", "🐶"), ("fox", "🦊"), ("panda", "🐼"), ("koala", "🐨"), ("bear", "🐻"),
                        ("rabbit", "🐰"), ("tiger", "🐯"), ("lion", "🦁"), ("hamster", "🐹"), ("monkey", "🐵"), ("pig", "🐷"),
                        ("frog", "🐸"), ("cow", "🐮"), ("mouse", "🐭"), ("hedgehog", "🦔")]),
            (.birds, [("owl", "🦉"), ("penguin", "🐧"), ("chick", "🐥"), ("parrot", "🦜"), ("flamingo", "🦩"), ("swan", "🦢"),
                      ("bee", "🐝"), ("butterfly", "🦋"), ("ladybug", "🐞"), ("snail", "🐌"), ("turtle", "🐢"), ("sloth", "🦥")]),
            (.sea, [("octopus", "🐙"), ("whale", "🐳"), ("dolphin", "🐬"), ("fish", "🐠"), ("puffer", "🐡"), ("crab", "🦀"),
                    ("seal", "🦭"), ("shrimp", "🦐"), ("squid", "🦑"), ("otter", "🦦"), ("shark", "🦈"), ("jellyfish", "🪼")]),
            (.fantasy, [("unicorn", "🦄"), ("dragon", "🐲"), ("dino", "🦖"), ("alien", "👽"), ("robot", "🤖"), ("ghost", "👻"),
                        ("monster", "👾"), ("teddy", "🧸"), ("mushroom", "🍄"), ("cactus", "🌵"), ("star", "🌟"), ("rainbow", "🌈")]),
        ]
        var out: [ProfileAvatar] = []
        for (category, items) in groups {
            for (id, emoji) in items {
                out.append(ProfileAvatar(id: id, emoji: emoji, tone: Tone.allCases[out.count % Tone.allCases.count], category: category))
            }
        }
        return out
    }()
}

/// Seçili avatarı (yoksa varsayılan simge/baş harfi) daire içinde çizer.
struct AvatarBadge: View {
    let avatar: ProfileAvatar?
    var initial: String? = nil
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            if let avatar {
                Circle().fill(avatar.tint)
                Text(avatar.emoji).font(.system(size: size * 0.52))
            } else {
                Circle().fill(LexaColor.accentSoft.opacity(0.9))
                if let initial {
                    Text(initial).font(LexaFont.ui(size * 0.4, weight: .bold)).foregroundStyle(LexaColor.accent)
                } else {
                    Image(systemName: "person").font(.system(size: size * 0.375)).foregroundStyle(LexaColor.accent)
                }
            }
        }
        .overlay(Circle().strokeBorder(LexaColor.glass.opacity(0.8), lineWidth: 1))
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Profil avatarı seçimi: kategorilere ayrılmış 4 sütunlu ızgara.
struct AvatarPickerSheet: View {
    let selection: String?
    let onSelect: (String?) -> Void
    @Environment(\.dismiss) private var dismiss

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: LexaSpacing.l) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.text("Avatarını Seç"))
                    .font(LexaFont.ui(22, weight: .bold))
                    .foregroundStyle(LexaColor.ink)
                Text(L10n.text("Profilinde görünecek karakteri seç."))
                    .font(LexaFont.ui(14))
                    .foregroundStyle(LexaColor.ink2)
            }
            .padding(.top, LexaSpacing.xl)
            ScrollView {
                VStack(alignment: .leading, spacing: LexaSpacing.l) {
                    ForEach(ProfileAvatar.Category.allCases) { category in
                        VStack(alignment: .leading, spacing: LexaSpacing.s) {
                            SectionTitle(category.title)
                            LazyVGrid(columns: columns, spacing: 12) {
                                ForEach(ProfileAvatar.options(in: category)) { avatar in
                                    cell(avatar)
                                }
                            }
                        }
                    }
                    if selection != nil {
                        Button(L10n.text("Varsayılana Dön")) { choose(nil) }
                            .buttonStyle(.lexaSecondary)
                    }
                }
                .padding(.bottom, LexaSpacing.l)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, LexaSpacing.gutter)
        .background(PastelBackground())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func cell(_ avatar: ProfileAvatar) -> some View {
        let on = selection == avatar.id
        return Button { choose(avatar.id) } label: {
            Circle()
                .fill(avatar.tint)
                .aspectRatio(1, contentMode: .fit)
                .overlay(Text(avatar.emoji).font(.system(size: 48)).minimumScaleFactor(0.5).padding(10))
                .overlay(Circle().strokeBorder(on ? LexaColor.accent : LexaColor.glass.opacity(0.7), lineWidth: on ? 3 : 1))
                .overlay(alignment: .topTrailing) {
                    if on { RadioMark(isOn: true).offset(x: 2, y: -2) }
                }
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(Text(avatar.emoji))
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private func choose(_ id: String?) {
        onSelect(id)
        dismiss()
    }
}
