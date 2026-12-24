import SwiftUI
import TipKit

struct TodayView: View {
    @State private var viewModel: TodayViewModel
    @Environment(\.scenePhase) private var scenePhase

    init(app: AppState) {
        _viewModel = State(initialValue: TodayViewModel(app: app))
    }

    private func decide(_ decision: TodayViewModel.Decision) {
        LexaTip.swipeWord.invalidate(reason: .actionPerformed)
        withAnimation(LexaMotion.base) { viewModel.decide(decision) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                header
                if viewModel.needsWords {
                    if viewModel.isDownloadingWords {
                        EmptyStateCard(
                            title: L10n.text("%@ kelimeleri hazırlanıyor…", viewModel.languageName),
                            message: L10n.text("Kelimeler bir kez indirilir, sonra internetsiz de çalışır.")
                        )
                        .overlay(alignment: .topTrailing) {
                            ProgressView().tint(LexaColor.accent).padding(LexaSpacing.l)
                        }
                    } else {
                        EmptyStateCard(
                            title: L10n.text("%@ kelimeleri indirilemedi", viewModel.languageName),
                            message: L10n.text("İnternet bağlantını kontrol edip tekrar dene."),
                            actionTitle: L10n.text("Tekrar dene"),
                            action: viewModel.retryWords
                        )
                    }
                } else if let word = viewModel.word {
                    TipView(LexaTip.swipeWord, arrowEdge: .bottom)
                    WordCard(word: word, isSaved: viewModel.isSaved, status: viewModel.status,
                             onSave: viewModel.toggleSave, onSpeak: viewModel.speak,
                             onSwipe: decide)
                        .id(word.id)
                        .transition(.opacity)
                    DecisionButtons(status: viewModel.status, decide: decide)
                } else if let exam = viewModel.exam {
                    EmptyStateCard(
                        title: L10n.text("%@ (%@) paketi tamamlandı!", exam.name, viewModel.level.rawValue),
                        message: L10n.text("Genel kelimelere dönebilir veya bir sonraki seviyeye geçebilirsin."),
                        actionTitle: viewModel.nextAvailableLevel.map { L10n.text("%@ · %@ paketine geç", exam.name, $0.rawValue) } ?? L10n.text("Genel kelimelere dön"),
                        action: {
                            withAnimation(LexaMotion.base) {
                                if viewModel.nextAvailableLevel != nil {
                                    viewModel.advanceToNextLevel()
                                } else {
                                    viewModel.switchToGeneralPool()
                                }
                            }
                        },
                        secondaryActionTitle: viewModel.nextAvailableLevel != nil ? L10n.text("Genel kelimelere dön") : nil,
                        secondaryAction: viewModel.nextAvailableLevel != nil ? {
                            withAnimation(LexaMotion.base) { viewModel.switchToGeneralPool() }
                        } : nil
                    )
                } else {
                    EmptyStateCard(
                        title: L10n.text("Tüm kelimeleri biliyorsun."),
                        message: L10n.text("Tekrar etmek için Bildiklerim’den kelime çıkarabilir veya Profil’den seviyeni değiştirebilirsin."),
                        actionTitle: viewModel.nextAvailableLevel.map { L10n.text("%@ seviyesine geç", $0.rawValue) },
                        action: viewModel.nextAvailableLevel == nil ? nil : {
                            withAnimation(LexaMotion.base) { viewModel.advanceToNextLevel() }
                        }
                    )
                }
                WidgetSetupLink(action: viewModel.openWidgets)
                LexaBanner(placement: .today)
            }
            .padding(.horizontal, LexaSpacing.gutter)
            .padding(.top, LexaSpacing.s)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .lexaScreenBackground()
        .onAppear { viewModel.refresh() }
        .onChange(of: viewModel.syncSignature) { _, _ in viewModel.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { viewModel.refresh() }
        }
        .task(id: viewModel.nextRefreshDate) {
            guard let target = viewModel.nextRefreshDate else { return }
            let delay = target.timeIntervalSinceNow
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay + 0.2))
            }
            guard !Task.isCancelled else { return }
            viewModel.refresh()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(viewModel.dateText)
                    .font(LexaFont.ui(13, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(LexaColor.ink2)
                Spacer()
                HStack(spacing: 6) {
                    Text(viewModel.flag)
                    Text(viewModel.chipText).font(LexaFont.ui(14, weight: .semibold))
                }
                .foregroundStyle(LexaColor.ink)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(LexaColor.glass.opacity(0.65)))
            }
            ScreenTitle(title: L10n.text("Bugün"))
            if let progress = viewModel.levelProgress {
                LevelProgressCard(progress: progress) {
                    withAnimation(LexaMotion.base) { viewModel.advanceToNextLevel() }
                }
                .padding(.top, LexaSpacing.s)
            }
        }
    }
}

/// Seviyedeki ilerleme: kaç kelimeye “Biliyorum” denildi ve bir üst seviyeye ne kaldı.
struct LevelProgressCard: View {
    let progress: LevelProgress
    let onAdvance: () -> Void

    @State private var shownFraction: Double = 0
    @Environment(\.colorScheme) private var colorScheme

    private var isDark: Bool { colorScheme == .dark }
    private var trackColor: Color { isDark ? Color.white.opacity(0.12) : LexaColor.ink.opacity(0.08) }

    private var levelColor: Color { LexaColor.level(progress.level.rawValue) }
    private var nextColor: Color { LexaColor.level((progress.next ?? progress.level).rawValue) }
    private var percent: Int { Int((progress.fraction * 100).rounded()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                badge
                VStack(alignment: .leading, spacing: 1) {
                    Text(progress.level.name)
                        .font(LexaFont.display(17))
                        .foregroundStyle(LexaColor.ink)
                        .lineLimit(1)
                    Text(L10n.text("%@ / %@ kelime", "\(min(progress.known, progress.target))", "\(progress.target)"))
                        .font(LexaFont.ui(12, weight: .medium))
                        .foregroundStyle(LexaColor.ink2)
                        .monospacedDigit()
                }
                Spacer(minLength: 8)
                Text("\(percent)%")
                    .font(LexaFont.ui(15, weight: .bold))
                    .foregroundStyle(accentColor)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            HStack(spacing: 8) {
                bar
                if let next = progress.next { nextChip(next) }
            }
            footer
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(background)
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.85).delay(0.15)) { shownFraction = progress.fraction }
        }
        .onChange(of: progress.fraction) { _, value in
            withAnimation(LexaMotion.spring) { shownFraction = value }
        }
    }

    /// Seviye rengi koyu zeminde soluk kalmasın diye aydınlatılır.
    private var accentColor: Color {
        guard isDark else { return levelColor }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(levelColor).getRed(&r, green: &g, blue: &b, alpha: &a)
        let k: CGFloat = 0.45
        return Color(red: r + (1 - r) * k, green: g + (1 - g) * k, blue: b + (1 - b) * k)
    }

    private var badge: some View {
        Text(progress.level.rawValue)
            .font(LexaFont.ui(13, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 34, height: 34)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(LinearGradient(colors: [levelColor.opacity(0.8), levelColor], startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .accessibilityHidden(true)
    }

    private func nextChip(_ next: Level) -> some View {
        HStack(spacing: 3) {
            Image(systemName: progress.isReached ? "lock.open.fill" : "lock.fill")
                .font(.system(size: 8, weight: .bold))
            Text(next.rawValue)
                .font(LexaFont.ui(11, weight: .bold))
        }
        .foregroundStyle(progress.isReached ? AnyShapeStyle(accentColor) : AnyShapeStyle(LexaColor.ink2))
        .accessibilityHidden(true)
    }

    private var bar: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(trackColor)
                Capsule()
                    .fill(LinearGradient(colors: [accentColor, isDark ? accentColor : nextColor], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, proxy.size.width * shownFraction))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }

    private var background: some View {
        let shape = RoundedRectangle(cornerRadius: LexaRadius.tile, style: .continuous)
        return shape
            .fill(.ultraThinMaterial)
            .overlay {
                shape.fill(LinearGradient(colors: [levelColor.opacity(isDark ? 0.20 : 0.10), levelColor.opacity(isDark ? 0.06 : 0.02)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay {
                shape.strokeBorder(isDark ? Color.white.opacity(0.10) : LexaColor.glass.opacity(0.7), lineWidth: 1)
            }
            .shadow(color: Color(hex: 0x14171C).opacity(isDark ? 0.25 : 0.06), radius: 10, y: 4)
    }

    @ViewBuilder
    private var footer: some View {
        if let next = progress.next {
            if progress.isReached {
                Button(action: onAdvance) {
                    Label(L10n.text("%@ seviyesine geç", next.rawValue), systemImage: "arrow.up.circle.fill")
                        .font(LexaFont.ui(14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(LinearGradient(colors: [levelColor, nextColor], startPoint: .leading, endPoint: .trailing)))
                }
                .buttonStyle(.plain)
            } else {
                footerNote(L10n.text("%@ kelimeye daha “Biliyorum” dediğinde %@ seviyesine geçersin.", "\(progress.target - progress.known)", next.rawValue),
                           symbol: "sparkles")
            }
        } else {
            footerNote(L10n.text("En üst seviyedesin. Kelimeleri bildikçe ilerlemen burada görünür."), symbol: "crown.fill")
        }
    }

    private func footerNote(_ text: String, symbol: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(accentColor)
            Text(text)
                .font(LexaFont.ui(12))
                .foregroundStyle(LexaColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// İngilizce açıklama seçiliyken açıklaması henüz olmayan kelimede gösterilen not.
struct ExplanationMissingNote: View {
    var body: some View {
        Label(L10n.text("Bu kelimenin İngilizce açıklaması henüz yok; Türkçe gösteriliyor."), systemImage: "info.circle")
            .font(LexaFont.ui(12)).foregroundStyle(LexaColor.ink2)
    }
}

/// Kaydırılabilir kelime kartı: sağa = Biliyorum, sola = Öğreneceğim.
struct WordCard: View {
    let word: Word
    /// Bugün'de widget kelimesi, Pratik'te günün kelimesi. Günün kelimesinde makale de gösterilir.
    var isDaily = false
    let isSaved: Bool
    let status: TodayViewModel.Decision?
    let onSave: () -> Void
    let onSpeak: () -> Void
    let onSwipe: (TodayViewModel.Decision) -> Void

    @State private var drag: CGFloat = 0
    /// Hareketin yönü ilk kımıldanışta belirlenir: yataysa kart, dikeyse sayfa kayar.
    @State private var isHorizontal: Bool?
    @GestureState private var isTouching = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(spacing: 0) {
                HStack {
                    Text(isDaily ? L10n.text("GÜNÜN KELİMESİ") : L10n.text("WIDGET KELİMEN"))
                        .font(LexaFont.ui(12, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(LexaColor.accent)
                    Spacer()
                    WordShareButton(word: word, isDaily: isDaily)
                    CircleIconButton(symbol: "bookmark", label: isSaved ? L10n.text("Kelimelerim destesinden çıkar") : L10n.text("Kelimelerim destesine kaydet"), isOn: isSaved, action: onSave)
                }
                if let picture = word.picture {
                    WordPictureView(picture: picture, term: word.term)
                }
            }
            if let pos = word.pos {
                Text(L10n.text(pos)).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
            }
            Button(action: onSpeak) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(word.term)
                        .font(LexaFont.display(word.term.count > 10 ? 40 : 48))
                        .foregroundStyle(LexaColor.ink)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Image(systemName: "speaker.wave.2")
                        .font(.system(size: 15))
                        .foregroundStyle(LexaColor.ink2)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.text("%@, dinle", word.term))

            if let ipa = word.ipa {
                Text(ipa).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
            }
            Text(word.meaning)
                .font(LexaFont.ui(20, weight: .semibold))
                .foregroundStyle(LexaColor.ink)
            if word.explanationMissing { ExplanationMissingNote() }
            WordRelationLines(word: word)
            if let example = word.example {
                VStack(alignment: .leading, spacing: 6) {
                    Text("“\(example)”")
                        .font(LexaFont.displayItalic(19))
                        .foregroundStyle(LexaColor.ink)
                    if let tr = word.exampleTr {
                        Text(tr).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
                    }
                }
                .padding(.top, LexaSpacing.m)
            }
            if isDaily { WordArticleRow(word: word, isCardMoving: isHorizontal != nil) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lexaCard(padding: 20)
        .overlay(alignment: .top) { stamp }
        .offset(x: drag)
        .rotationEffect(.degrees(Double(drag) / 40))
        // `.gesture` sayfanın dikey kaymasını engelliyor; kart ekranı kapladığında altındakilere ulaşılamıyordu.
        .simultaneousGesture(
            DragGesture(minimumDistance: 20)
                .updating($isTouching) { _, state, _ in state = true }
                .onChanged { value in
                    let horizontal = isHorizontal ?? (abs(value.translation.width) > abs(value.translation.height))
                    isHorizontal = horizontal
                    if horizontal { drag = value.translation.width }
                }
                .onEnded { value in
                    if isHorizontal == true {
                        if value.translation.width > 110 { onSwipe(.known) }
                        if value.translation.width < -110 { onSwipe(.learn) }
                    }
                    settle()
                }
        )
        // Sayfa kaymaya başlayınca hareket `onEnded` gelmeden kesilebilir; kart o zaman da yerine döner.
        .onChange(of: isTouching) { _, touching in
            if !touching { settle() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: L10n.text("Biliyorum")) { onSwipe(.known) }
        .accessibilityAction(named: L10n.text("Öğreneceğim")) { onSwipe(.learn) }
    }

    private func settle() {
        withAnimation(LexaMotion.spring) { drag = 0 }
        // Yön bir tur sonra silinir: parmak bir düğmenin üstünde kalktıysa düğme kartın kaydırıldığını hâlâ görür.
        Task { isHorizontal = nil }
    }

    @ViewBuilder
    private var stamp: some View {
        if abs(drag) > 40 {
            Text(drag > 0 ? L10n.text("Biliyorum") : L10n.text("Öğreneceğim"))
                .font(LexaFont.ui(15, weight: .bold))
                .foregroundStyle(LexaColor.accent)
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(Capsule().fill(drag > 0 ? LexaColor.mint : LexaColor.lavender))
                .padding(.top, -14)
                .transition(.opacity)
        }
    }
}

struct DecisionButtons: View {
    let status: TodayViewModel.Decision?
    let decide: (TodayViewModel.Decision) -> Void

    var body: some View {
        HStack(spacing: LexaSpacing.m) {
            button(.learn, title: L10n.text("Öğreneceğim"), symbol: "book", tint: LexaColor.lavender)
            button(.known, title: L10n.text("Biliyorum"), symbol: "checkmark.circle", tint: LexaColor.mint)
        }
    }

    private func button(_ kind: TodayViewModel.Decision, title: String, symbol: String, tint: Color) -> some View {
        let on = status == kind
        return Button { decide(kind) } label: {
            Label(title, systemImage: on ? "\(symbol).fill" : symbol)
                .font(LexaFont.ui(16, weight: .semibold))
                .foregroundStyle(on ? LexaColor.accentInk : LexaColor.ink)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(on ? tint : LexaColor.glass.opacity(0.5)))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? LexaColor.accent.opacity(0.4) : LexaColor.glass.opacity(0.8)))
                .scaleEffect(on ? 1.02 : 1)
                .animation(LexaMotion.spring, value: on)
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .sensoryFeedback(.selection, trigger: on)
    }
}

struct WidgetSetupLink: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: LexaSpacing.m) {
                Image(systemName: "iphone")
                    .font(.system(size: 17))
                    .foregroundStyle(LexaColor.ink)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12).fill(LexaColor.glass.opacity(0.7)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.text("Widget'ını kur")).font(LexaFont.ui(16, weight: .semibold)).foregroundStyle(LexaColor.ink)
                    Text(L10n.text("Kelimeleri kilit ekranında ve ana ekranda gör.")).font(LexaFont.ui(14)).foregroundStyle(LexaColor.ink2)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(LexaColor.ink2)
            }
            .lexaCard(padding: 14, radius: LexaRadius.tile)
        }
        .buttonStyle(PressableStyle())
    }
}

#Preview {
    TodayView(app: .preview)
}
