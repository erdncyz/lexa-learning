import SwiftUI
import TipKit

struct PracticeView: View {
    @State private var viewModel: PracticeViewModel
    private let router = AppRouter.shared

    init(app: AppState) {
        _viewModel = State(initialValue: PracticeViewModel(app: app))
    }

    var body: some View {
        ScrollViewReader { proxy in
            // Başlık, sekmeler ve (alıştırmalarda) bölüm başlığı sabit kalır; yalnızca altındaki içerik kayar.
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                VStack(alignment: .leading, spacing: LexaSpacing.l) {
                    ScreenTitle(title: L10n.text("Pratik"), lead: L10n.text("Her gün biraz daha ilerle."))
                    SegmentedTabs(options: [(.daily, L10n.text("Günlük Pratik")), (.drills, L10n.text("Alıştırmalar")), (.game, L10n.text("Oyun"))], selection: $viewModel.pane)
                    if viewModel.pane == .drills {
                        JourneyHeader(viewModel: viewModel)
                    }
                }
                .padding(.horizontal, LexaSpacing.gutter)
                .padding(.top, LexaSpacing.s)

                ScrollView {
                    VStack(alignment: .leading, spacing: LexaSpacing.l) {
                        switch viewModel.pane {
                        case .daily: DailyPracticePane(viewModel: viewModel)
                        case .drills: JourneyPane(viewModel: viewModel)
                        case .game: GamePane(viewModel: viewModel)
                        }
                    }
                    .padding(.horizontal, LexaSpacing.gutter)
                    .padding(.bottom, 32)
                }
                .scrollIndicators(.hidden)
            }
            // Günün kelimesi bildirimine basıldıysa: Günlük Pratik'i aç, bildirimin kelimesini göster ve karta kaydır.
            .onChange(of: router.showDailyWord, initial: true) { _, show in
                guard show else { return }
                viewModel.pane = .daily
                viewModel.openNotifiedDailyWord(id: router.dailyWordId)
                router.dailyWordId = nil
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(350))
                    withAnimation(LexaMotion.base) { proxy.scrollTo(DailyWordSection.anchor, anchor: .top) }
                    router.showDailyWord = false
                }
            }
            .onChange(of: viewModel.pane, initial: true) { _, pane in
                guard pane == .drills else { return }
                scrollToActiveStep(proxy)
            }
            .onChange(of: viewModel.journeyDone) { _, _ in
                guard viewModel.pane == .drills else { return }
                scrollToActiveStep(proxy)
            }
        }
        .lexaScreenBackground()
        .fullScreenCover(item: $viewModel.activeSession) { session in
            QuizSessionView(session: session, practice: viewModel)
        }
        .fullScreenCover(item: $viewModel.activeGame) { game in
            WordGameView(model: game)
        }
    }
    /// Alıştırma yolunda kalınan (açık) adımı ekranın ortasına getirir.
    private func scrollToActiveStep(_ proxy: ScrollViewProxy) {
        guard viewModel.journeyDone > 0 else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(100))
            withAnimation(LexaMotion.base) { proxy.scrollTo(JourneyPane.activeAnchor, anchor: .center) }
        }
    }
}

extension QuizSessionViewModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}

// MARK: - Günlük pratik

private struct DailyPracticePane: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var today = Date()
    let viewModel: PracticeViewModel

    var body: some View {
        VStack(spacing: LexaSpacing.l) {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                HStack {
                    Text(L10n.text("Günlük Pratik"))
                        .font(LexaFont.ui(19, weight: .semibold))
                        .foregroundStyle(LexaColor.ink)
                    Spacer()
                    StreakBadge(days: viewModel.streak)
                }
                WeekStrip(days: viewModel.week(for: today))

                if viewModel.isDoneToday {
                    Label(L10n.text("Bugünkü Pratik Tamamlandı"), systemImage: "checkmark")
                        .font(LexaFont.ui(16, weight: .semibold))
                        .foregroundStyle(LexaColor.accent)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Capsule().fill(LexaColor.accentSoft.opacity(0.7)))
                } else {
                    Text(viewModel.streak > 0 ? L10n.text("Serini korumak için bugünkü pratiği tamamla.") : L10n.text("Bugünkü pratiğini tamamla, serini başlat."))
                        .font(LexaFont.ui(15))
                        .foregroundStyle(LexaColor.ink2)
                    Button(L10n.text("Günlük Pratiğe Başla")) {
                        viewModel.startDaily()
                        if viewModel.activeSession != nil {
                            LexaTip.dailyPractice.invalidate(reason: .actionPerformed)
                        }
                    }
                    .buttonStyle(.lexaPrimary)
                }
            }
            .lexaCard(padding: 18)

            if viewModel.isDoneToday {
                VStack(alignment: .leading, spacing: LexaSpacing.m) {
                    HStack {
                        Text(L10n.text("Bugünkü Sonucun")).font(LexaFont.ui(18, weight: .semibold))
                        Spacer()
                        Image(systemName: "chart.bar").foregroundStyle(LexaColor.accent)
                    }
                    HStack(spacing: LexaSpacing.m) {
                        StatBox(value: "\(viewModel.todayScore ?? 0)/\(viewModel.dailyTotal)", caption: L10n.text("Doğru cevap"), tint: LexaColor.mint)
                        StatBox(value: viewModel.successRateText, caption: L10n.text("Başarı oranı"), tint: LexaColor.lavender)
                    }
                }
                .foregroundStyle(LexaColor.ink)
                .lexaCard(padding: 18)

                VStack(alignment: .leading, spacing: 6) {
                    Label(L10n.text("Yarın görüşürüz!"), systemImage: "sparkle")
                        .font(LexaFont.ui(17, weight: .semibold))
                        .foregroundStyle(LexaColor.ink)
                    Text(L10n.text("Yarın da pratiğini tamamlayarak serini devam ettirebilirsin."))
                        .font(LexaFont.ui(15))
                        .foregroundStyle(LexaColor.ink2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .lexaCard(padding: 18)
            } else {
                TipView(LexaTip.dailyPractice, arrowEdge: .top)
            }

            DailyWordSection(viewModel: viewModel)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { today = Date() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            today = Date()
        }
    }
}

/// Günün kelimesi: bildirim saatinde gelen kelime (widget kelimesinden bağımsız).
private struct DailyWordSection: View {
    static let anchor = "daily-word"
    let viewModel: PracticeViewModel

    private func decide(_ decision: TodayViewModel.Decision) {
        LexaTip.swipeWord.invalidate(reason: .actionPerformed)
        withAnimation(LexaMotion.base) { viewModel.decideDaily(decision) }
    }

    var body: some View {
        if let word = viewModel.dailyWord {
            VStack(alignment: .leading, spacing: LexaSpacing.m) {
                if let notice = viewModel.dailyWordNotice {
                    Label(notice, systemImage: "info.circle")
                        .font(LexaFont.ui(13, weight: .medium))
                        .foregroundStyle(LexaColor.ink2)
                }
                WordCard(word: word, label: L10n.text("GÜNÜN KELİMESİ"), isSaved: viewModel.isDailySaved, status: viewModel.dailyStatus,
                         onSave: viewModel.toggleDailySave, onSpeak: viewModel.speakDaily,
                         onSwipe: decide)
                    .id(word.id)
                    .transition(.opacity)
                DecisionButtons(status: viewModel.dailyStatus, decide: decide)
            }
            .id(Self.anchor)
        }
    }
}

struct WeekStrip: View {
    let days: [PracticeViewModel.WeekDay]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days) { day in
                VStack(spacing: 6) {
                    ZStack {
                        Circle().fill(day.isDone ? LexaColor.accent : LexaColor.glass.opacity(0.6))
                        if day.isToday && !day.isDone {
                            Circle().strokeBorder(LexaColor.accent, lineWidth: 2)
                        }
                        Text(String(day.dayNumber))
                            .font(LexaFont.ui(14, weight: day.isToday ? .bold : .semibold))
                            .foregroundStyle(day.isDone ? LexaColor.onAccent : day.isToday ? LexaColor.accent : LexaColor.ink)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if day.isDone {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(LexaColor.accent, LexaColor.onAccent)
                                .offset(x: 2, y: 2)
                        }
                    }
                    .frame(width: 32, height: 32)
                    Text(day.short)
                        .font(LexaFont.ui(12, weight: .semibold))
                        .foregroundStyle(LexaColor.ink2)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.short) \(day.dayNumber), " + (day.isDone ? L10n.text("pratik tamam") : day.isToday ? L10n.text("bugün") : L10n.text("boş")))
            }
        }
    }
}

struct StatBox: View {
    let value: String
    let caption: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(LexaFont.display(28))
            Text(caption).font(LexaFont.ui(13)).foregroundStyle(LexaColor.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(tint.opacity(0.55)))
    }
}

// MARK: - Oyun

private struct GamePane: View {
    let viewModel: PracticeViewModel

    @State private var showLeaderboard = false

    var body: some View {
        VStack(alignment: .leading, spacing: LexaSpacing.s) {
            LeaderboardCard(identity: viewModel.leaderboardIdentity) { showLeaderboard = true }
                .padding(.bottom, LexaSpacing.xs)
            ForEach(GameKind.allCases) { kind in
                GameRow(kind: kind, best: viewModel.gameBest(kind)) { viewModel.requestGame(kind) }
                    .disabled(!viewModel.canPlayGame)
            }
        }
        // Oyun banner'ı oyun açılmadan yüklenir; reklam ayarı sonradan gelirse yeniden denenir.
        .task(id: LexaAds.shared.allows(.game)) { GameBannerCache.shared.preload() }
        .sheet(isPresented: $showLeaderboard) {
            LeaderboardView(identity: viewModel.leaderboardIdentity)
        }
        .sheet(item: Binding(get: { viewModel.namePromptGame }, set: { viewModel.namePromptGame = $0 })) { kind in
            NameSheet(initial: viewModel.displayName, beforeGame: true) { name in
                viewModel.saveName(name, then: kind)
            }
        }
        .task { await viewModel.prepareLeaderboard() }
    }
}

/// Oyun listesinde bir satır: küçük sahne, ad, açıklama ve rekor.
private struct GameRow: View {
    let kind: GameKind
    let best: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                GameTile(kind: kind)
                VStack(alignment: .leading, spacing: 4) {
                    Text(kind.title)
                        .font(LexaFont.ui(17, weight: .semibold))
                        .foregroundStyle(LexaColor.ink)
                    Text(kind.summary)
                        .font(LexaFont.ui(14))
                        .foregroundStyle(LexaColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                    if best > 0 {
                        Label(L10n.text("Rekor: %@", "\(best)"), systemImage: "trophy.fill")
                            .font(LexaFont.ui(12, weight: .semibold))
                            .foregroundStyle(LexaColor.accent)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(LexaColor.accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lexaCard(padding: 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Oyunun küçük resmi: kendi arka plan rengi üstünde oyunun nesnesi.
private struct GameTile: View {
    let kind: GameKind

    var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            switch kind {
            case .basketball:
                Image(uiImage: GameArt.backboard(CGSize(width: 50, height: 34))).resizable().frame(width: 44, height: 30).offset(y: -14)
                Image(uiImage: GameArt.hoop(width: 30)).resizable().scaledToFit().frame(width: 30).offset(y: 6)
                Image(uiImage: GameArt.basketball(26)).resizable().frame(width: 22, height: 22).offset(x: 16, y: 20)
            case .balloon:
                Image(uiImage: GameArt.balloon(0xF0435A, width: 34)).resizable().scaledToFit().frame(width: 26).offset(x: -12, y: -4)
                Image(uiImage: GameArt.balloon(0x3B8BEB, width: 34)).resizable().scaledToFit().frame(width: 30).offset(x: 10, y: 4)
                Image(uiImage: GameArt.dart).resizable().scaledToFit().frame(height: 26).rotationEffect(.degrees(30)).offset(x: -10, y: 22)
            case .penalty:
                Image(uiImage: GameArt.goal(CGSize(width: 60, height: 32))).resizable().frame(width: 56, height: 30).offset(y: -12)
                Image(uiImage: GameArt.soccerBall(28)).resizable().frame(width: 24, height: 24).offset(y: 18)
            case .fruit:
                Image(uiImage: GameArt.fruit(.apple, width: 30)).resizable().scaledToFit().frame(width: 24).offset(x: -10, y: -16)
                Image(uiImage: GameArt.fruit(.orange, width: 30)).resizable().scaledToFit().frame(width: 22).offset(x: 12, y: -6)
                Image(uiImage: GameArt.basket(width: 56)).resizable().scaledToFit().frame(width: 48).offset(y: 18)
            case .hangman:
                HStack(spacing: 3) {
                    ForEach(["L", " ", "X"], id: \.self) { letter in
                        Text(letter)
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(Color(hex: 0x1D2230))
                            .frame(width: 16, height: 20)
                            .background(RoundedRectangle(cornerRadius: 4).fill(.white))
                            .overlay(alignment: .bottom) { Capsule().fill(Color(hex: 0x1D2230)).frame(height: 2) }
                    }
                }
                .offset(y: 14)
                Image(uiImage: GameArt.balloon(0xF0435A, width: 30)).resizable().scaledToFit().frame(width: 18).offset(x: -12, y: -16)
                Image(uiImage: GameArt.balloon(0x3B8BEB, width: 30)).resizable().scaledToFit().frame(width: 18).offset(x: 10, y: -18)
            case .riddle:
                Text("?")
                    .font(.system(size: 44, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: Color(hex: 0x6A3FB8), radius: 0, x: 0, y: 3)
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color(hex: 0xFFE066))
                    .offset(x: 20, y: -20)
            case .listen:
                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.white)
                    .offset(y: -8)
                Text("abc")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0x1D2230))
                    .padding(.horizontal, 6)
                    .background(Capsule().fill(.white))
                    .offset(y: 20)
            case .sentence:
                VStack(spacing: 4) {
                    HStack(spacing: 3) { tileChip("I"); tileChip("am") }
                    HStack(spacing: 3) { tileChip("here") }
                }
            case .speak:
                Image(systemName: "mic.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(.white)
                Image(systemName: "waveform")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
                    .offset(x: 20, y: -18)
            case .fast:
                Image(systemName: "timer")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(.white)
                    .offset(y: -6)
                HStack(spacing: 4) {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color(hex: 0xF0435A))
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(hex: 0x3EAF58))
                }
                .font(.system(size: 14, weight: .bold))
                .padding(3)
                .background(Capsule().fill(.white))
                .offset(y: 22)
            case .slingshot:
                Image(uiImage: GameArt.slingshot).resizable().scaledToFit().frame(height: 42).offset(x: -14, y: 10)
                Image(uiImage: GameArt.hedgehog).resizable().frame(width: 20, height: 20).offset(x: -14, y: -14)
                Image(uiImage: GameArt.crate(40)).resizable().frame(width: 18, height: 18).offset(x: 16, y: 22)
                Image(uiImage: GameArt.creature(0)).resizable().scaledToFit().frame(width: 24).offset(x: 16, y: 3)
            }
        }
        .frame(width: 72, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityHidden(true)
    }

    private var colors: [Color] {
        switch kind {
        case .basketball: [Color(hex: 0xFCE3C6), Color(hex: 0xE7B47A)]
        case .balloon: [Color(hex: 0x8FCBF3), Color(hex: 0xDDF1FC)]
        case .penalty: [Color(hex: 0x86CC6E), Color(hex: 0x4FA43C)]
        case .fruit: [Color(hex: 0xDFF3C8), Color(hex: 0xA9D98A)]
        case .slingshot: [Color(hex: 0x7FC2F0), Color(hex: 0xD8EFFB)]
        case .hangman: [Color(hex: 0xFFE7A8), Color(hex: 0xF6C455)]
        case .riddle: [Color(hex: 0xB79BF0), Color(hex: 0x8C6AD8)]
        case .listen: [Color(hex: 0x7FD3C8), Color(hex: 0x3FA79A)]
        case .sentence: [Color(hex: 0xFFD3B8), Color(hex: 0xF29E6B)]
        case .speak: [Color(hex: 0x9FD27A), Color(hex: 0x5FAE3E)]
        case .fast: [Color(hex: 0xFF9A8B), Color(hex: 0xE8556B)]
        }
    }

    private func tileChip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .foregroundStyle(Color(hex: 0x1D2230))
            .padding(.horizontal, 5)
            .frame(height: 18)
            .background(RoundedRectangle(cornerRadius: 4).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color(hex: 0x1D2230), lineWidth: 1.2))
    }
}

// MARK: - Alıştırma yolu

/// Alıştırma yolunun üstünde sabit duran başlık: seviye, bulunulan bölüm ve öğrenilen kelimeler.
private struct JourneyHeader: View {
    let viewModel: PracticeViewModel

    var body: some View {
        let unit = viewModel.currentUnit
        let steps = viewModel.unitSteps(unit)
        let doneInUnit = min(max(0, viewModel.journeyDone - steps.lowerBound), steps.count)
        let levelColor = LexaColor.level(viewModel.journeyTagColor)

        VStack(alignment: .leading, spacing: LexaSpacing.s) {
            HStack(alignment: .center) {
                Text(L10n.text("Alıştırmalar"))
                    .font(LexaFont.ui(19, weight: .semibold))
                    .foregroundStyle(LexaColor.ink)
                Spacer()
                HStack(spacing: 6) {
                    Text(viewModel.journeyTag).font(LexaFont.ui(12, weight: .bold))
                    Text(viewModel.journeyTagName).font(LexaFont.ui(12, weight: .medium))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(levelColor))
            }

            HStack(spacing: LexaSpacing.m) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(L10n.text("Bölüm %@", "\(unit + 1)"))
                            .font(LexaFont.ui(15, weight: .semibold))
                            .foregroundStyle(LexaColor.ink)
                        Spacer()
                        Text(L10n.text("%@ / %@ adım", "\(doneInUnit)", "\(steps.count)"))
                            .font(LexaFont.ui(13, weight: .medium))
                            .foregroundStyle(LexaColor.ink2)
                            .monospacedDigit()
                    }
                    ProgressTrack(value: steps.isEmpty ? 0 : Double(doneInUnit) / Double(steps.count))
                }
                Divider().frame(height: 34)
                VStack(spacing: 0) {
                    Text("\(viewModel.learnedWordCount)")
                        .font(LexaFont.display(20))
                        .foregroundStyle(LexaColor.accent)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(L10n.text("kelime"))
                        .font(LexaFont.ui(11, weight: .medium))
                        .foregroundStyle(LexaColor.ink2)
                }
                .frame(minWidth: 48)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LexaColor.glass.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(LexaColor.glass.opacity(0.9), lineWidth: 1))
        }
    }
}

private struct ProgressTrack: View {
    let value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(LexaColor.accentSoft)
                Capsule()
                    .fill(LinearGradient(colors: [LexaColor.accent.opacity(0.75), LexaColor.accent], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(value > 0 ? 8 : 0, geo.size.width * value))
            }
        }
        .frame(height: 8)
        .animation(LexaMotion.base, value: value)
    }
}

private struct JourneyPane: View {
    let viewModel: PracticeViewModel

    static let activeAnchor = "journey-active-step"
    static let unitTints: [Color] = [LexaColor.mint, LexaColor.lavender, LexaColor.peach, LexaColor.blue, LexaColor.pink, LexaColor.cream]

    var body: some View {
        let done = viewModel.journeyDone
        let unitCount = viewModel.unitCount
        // Açılmış bölümler ve bir sonraki (kilitli) bölüm gösterilir; gerisi bölüm bitirildikçe gelir.
        let visibleUnits = min(viewModel.currentUnit + 2, unitCount)

        VStack(spacing: LexaSpacing.l) {
            ForEach(0..<visibleUnits, id: \.self) { unit in
                let steps = viewModel.unitSteps(unit)
                let tint = Self.unitTints[unit % Self.unitTints.count]
                VStack(spacing: LexaSpacing.s) {
                    UnitBanner(unit: unit, steps: steps, done: done, tint: tint)
                    UnitPath(steps: steps, done: done, tint: tint) { step in
                        viewModel.startDrill(step: step)
                    }
                    .opacity(steps.lowerBound > done ? 0.6 : 1)
                }
            }

            if visibleUnits < unitCount {
                Label(L10n.text("Sonraki bölümler, bu bölümü bitirdikçe açılır."), systemImage: "sparkles")
                    .font(LexaFont.ui(13, weight: .medium))
                    .foregroundStyle(LexaColor.ink2)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, LexaSpacing.s)
            } else if done >= viewModel.journeyCount {
                VStack(spacing: 6) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(LexaColor.accent)
                    Text(L10n.text("Bu seviyedeki tüm alıştırmaları bitirdin!"))
                        .font(LexaFont.ui(15, weight: .semibold))
                        .foregroundStyle(LexaColor.ink)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .lexaCard(padding: 18)
            }
        }
        .padding(.top, LexaSpacing.xs)
    }
}

/// Her bölümün başındaki renkli şerit.
private struct UnitBanner: View {
    let unit: Int
    let steps: Range<Int>
    let done: Int
    let tint: Color

    var body: some View {
        let isDone = done >= steps.upperBound
        let isLocked = done < steps.lowerBound
        let words = steps.count * PracticeViewModel.wordsPerStep

        HStack(spacing: LexaSpacing.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.text("BÖLÜM %@", "\(unit + 1)"))
                    .font(LexaFont.ui(11, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(LexaColor.ink2)
                Text(L10n.text("Adım %@–%@", "\(steps.lowerBound + 1)", "\(steps.upperBound)"))
                    .font(LexaFont.display(20))
                    .foregroundStyle(LexaColor.ink)
                Text(L10n.text("%@ yeni kelime", "\(words)"))
                    .font(LexaFont.ui(13))
                    .foregroundStyle(LexaColor.ink2)
            }
            Spacer()
            Image(systemName: isDone ? "checkmark.seal.fill" : isLocked ? "lock.fill" : "flag.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(isDone ? LexaColor.accent : LexaColor.ink2)
                .frame(width: 44, height: 44)
                .background(Circle().fill(LexaColor.glass.opacity(0.75)))
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LinearGradient(colors: [tint, tint.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LexaColor.glass.opacity(0.7), lineWidth: 1))
        .opacity(isLocked ? 0.75 : 1)
        .accessibilityElement(children: .combine)
    }
}

/// Bir bölümün zikzak yolu.
private struct UnitPath: View {
    let steps: Range<Int>
    let done: Int
    let tint: Color
    let start: (Int) -> Void

    private let rowHeight: CGFloat = 104
    private let topInset: CGFloat = 52

    var body: some View {
        let count = steps.count
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .topLeading) {
                // Geçilen kısımlar dolu, kalan kısımlar kesikli çizgi.
                segments(width: width, completed: false)
                    .stroke(LexaColor.ink3.opacity(0.3), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 9]))
                segments(width: width, completed: true)
                    .stroke(LexaColor.accent.opacity(0.55), style: StrokeStyle(lineWidth: 4, lineCap: .round))

                ForEach(steps, id: \.self) { step in
                    JourneyNode(
                        number: step + 1,
                        status: PracticeViewModel.status(of: step, done: done),
                        isMilestone: step == steps.upperBound - 1,
                        tint: tint
                    ) {
                        start(step)
                    }
                    .position(point(step - steps.lowerBound, width: width))
                }
            }
        }
        .frame(height: rowHeight * CGFloat(max(0, count - 1)) + topInset + 48)
        // `.position` ile yerleşen düğümlere verilen id'ler tüm yolun çerçevesine çözülüyor;
        // bu yüzden kaydırma hedefi, açık adımın hizasında normal yerleşimli görünmez bir çapa.
        .overlay(alignment: .top) {
            if steps.contains(done) {
                Color.clear
                    .frame(height: 80)
                    .id(JourneyPane.activeAnchor)
                    .padding(.top, rowHeight * CGFloat(done - steps.lowerBound))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    private func segments(width: CGFloat, completed: Bool) -> Path {
        Path { path in
            for i in 0..<max(0, steps.count - 1) {
                // Bir parça, başladığı adım tamamlandıysa "geçilmiş" sayılır.
                guard (steps.lowerBound + i < done) == completed else { continue }
                let a = point(i, width: width)
                let b = point(i + 1, width: width)
                path.move(to: a)
                path.addCurve(to: b, control1: CGPoint(x: a.x, y: a.y + rowHeight * 0.6), control2: CGPoint(x: b.x, y: b.y - rowHeight * 0.4))
            }
        }
    }

    private func point(_ i: Int, width: CGFloat) -> CGPoint {
        CGPoint(x: width * PracticeViewModel.journeyX(i), y: topInset + CGFloat(i) * rowHeight)
    }
}

private struct JourneyNode: View {
    let number: Int
    let status: PracticeViewModel.StepStatus
    let isMilestone: Bool
    let tint: Color
    let action: () -> Void

    @State private var pulse = false

    private var size: CGFloat { status == .active ? 74 : 64 }
    private var face: Color { status == .locked ? LexaColor.surface2 : tint }

    var body: some View {
        Button(action: action) {
            ZStack {
                if status == .active {
                    Circle()
                        .strokeBorder(LexaColor.accent.opacity(0.35), lineWidth: 3)
                        .frame(width: size + 18, height: size + 18)
                        .scaleEffect(pulse ? 1.12 : 0.94)
                        .opacity(pulse ? 0 : 1)
                }
                // Alttaki koyu katman, düğüme basılabilir bir "kabartma" görünümü verir.
                Circle()
                    .fill(face)
                    .overlay(Circle().fill(.black.opacity(status == .locked ? 0.08 : 0.16)))
                    .frame(width: size, height: size)
                    .offset(y: 5)
                Circle()
                    .fill(LinearGradient(colors: [face.opacity(0.75), face], startPoint: .top, endPoint: .bottom))
                    .background(Circle().fill(LexaColor.glass))
                    .overlay(Circle().strokeBorder(LexaColor.glass.opacity(0.85), lineWidth: status == .active ? 3 : 1.5))
                    .overlay(alignment: .top) {
                        // Üstte hafif bir parlama.
                        Capsule()
                            .fill(.white.opacity(status == .locked ? 0.15 : 0.35))
                            .frame(width: size * 0.42, height: 6)
                            .padding(.top, 9)
                    }
                    .frame(width: size, height: size)
                label
            }
            .frame(width: size + 18, height: size + 18)
            .overlay(alignment: .bottomTrailing) { badge.offset(x: -6, y: -4) }
            .overlay(alignment: .top) {
                if status == .active {
                    StartBubble().offset(y: -30)
                }
            }
        }
        .buttonStyle(PressableStyle())
        .disabled(status == .locked)
        .onAppear {
            guard status == .active else { return }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { pulse = true }
        }
        .accessibilityLabel(L10n.text("Adım %@, %@", "\(number)", status == .done ? L10n.text("tamamlandı") : status == .active ? L10n.text("açık adım") : L10n.text("kilitli")))
    }

    @ViewBuilder private var label: some View {
        if isMilestone {
            Image(systemName: "trophy.fill")
                .font(.system(size: status == .active ? 26 : 22, weight: .semibold))
                .foregroundStyle(status == .locked ? LexaColor.ink3.opacity(0.6) : LexaColor.ink)
        } else {
            Text("\(number)")
                .font(LexaFont.display(status == .active ? 28 : 24))
                .foregroundStyle(status == .locked ? LexaColor.ink3.opacity(0.6) : LexaColor.ink)
        }
    }

    @ViewBuilder private var badge: some View {
        switch status {
        case .done:
            Image(systemName: "checkmark")
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(LexaColor.onAccent)
                .frame(width: 22, height: 22)
                .background(Circle().fill(LexaColor.accent))
                .overlay(Circle().strokeBorder(LexaColor.glass, lineWidth: 2))
        case .locked:
            Image(systemName: "lock.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(LexaColor.ink2)
                .frame(width: 20, height: 20)
                .background(Circle().fill(LexaColor.glass))
        case .active:
            EmptyView()
        }
    }
}

/// Açık adımın üstünde duran "Başla" balonu.
private struct StartBubble: View {
    var body: some View {
        VStack(spacing: -1) {
            Text(L10n.text("Başla"))
                .font(LexaFont.ui(13, weight: .bold))
                .foregroundStyle(LexaColor.onAccent)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(Capsule().fill(LexaColor.accent))
            Triangle()
                .fill(LexaColor.accent)
                .frame(width: 12, height: 6)
        }
        .fixedSize()
        .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
        .allowsHitTesting(false)
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.closeSubpath()
        }
    }
}

#Preview {
    PracticeView(app: .preview)
}
