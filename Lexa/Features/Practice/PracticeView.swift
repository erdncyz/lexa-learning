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
            ScrollView {
                VStack(alignment: .leading, spacing: LexaSpacing.l) {
                    ScreenTitle(title: L10n.text("Pratik"), lead: L10n.text("Her gün biraz daha ilerle."))
                    SegmentedTabs(options: [(.daily, L10n.text("Günlük Pratik")), (.drills, L10n.text("Alıştırmalar"))], selection: $viewModel.pane)

                    switch viewModel.pane {
                    case .daily: DailyPracticePane(viewModel: viewModel)
                    case .drills: JourneyPane(viewModel: viewModel)
                    }
                }
                .padding(.horizontal, LexaSpacing.gutter)
                .padding(.top, LexaSpacing.s)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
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

// MARK: - Alıştırma yolu

private struct JourneyPane: View {
    let viewModel: PracticeViewModel
    private let tints: [Color] = [LexaColor.pink, LexaColor.cream, LexaColor.lavender, LexaColor.mint, LexaColor.blue]
    private let rowHeight: CGFloat = 108

    static let activeAnchor = "journey-active-step"

    var body: some View {
        // Havuz ve adım sayıları ekran çizimi başına yalnızca bir kez hesaplanır.
        let count = viewModel.journeyCount
        let done = min(viewModel.journeyDone, count)

        VStack(alignment: .leading, spacing: LexaSpacing.s) {
            HStack {
                Text(L10n.text("Alıştırmalar")).font(LexaFont.ui(19, weight: .semibold))
                Spacer()
                Text(L10n.text("%@ / %@ tamamlandı", "\(done)", "\(count)"))
                    .font(LexaFont.ui(13, weight: .semibold))
                    .foregroundStyle(LexaColor.accent)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(LexaColor.accentSoft.opacity(0.8)))
            }
            .foregroundStyle(LexaColor.ink)
            Text(L10n.text("Kendi hızında ilerle, her adımda yeni kelimeler öğren."))
                .font(LexaFont.ui(15))
                .foregroundStyle(LexaColor.ink2)

            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .topLeading) {
                    Path { path in
                        for i in 0..<max(0, count - 1) {
                            let a = point(i, width: width)
                            let b = point(i + 1, width: width)
                            path.move(to: a)
                            path.addCurve(to: b, control1: CGPoint(x: a.x, y: a.y + rowHeight * 0.6), control2: CGPoint(x: b.x, y: b.y - rowHeight * 0.4))
                        }
                    }
                    .stroke(LexaColor.ink3.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

                    ForEach(0..<count, id: \.self) { step in
                        JourneyNode(
                            number: step + 1,
                            status: PracticeViewModel.status(of: step, done: done),
                            tint: tints[step % tints.count]
                        ) {
                            viewModel.startDrill(step: step)
                        }
                        .position(point(step, width: width))
                    }
                }
            }
            .frame(height: rowHeight * CGFloat(max(0, count - 1)) + 80)
            // `.position` ile yerleşen düğümlere verilen id'ler tüm yolun çerçevesine çözülüyor;
            // bu yüzden kaydırma hedefi, açık adımın hizasında normal yerleşimli görünmez bir çapa.
            .overlay(alignment: .top) {
                Color.clear
                    .frame(height: 80)
                    .id(Self.activeAnchor)
                    .padding(.top, rowHeight * CGFloat(min(done, max(0, count - 1))))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .padding(.top, LexaSpacing.s)
        }
    }

    private func point(_ i: Int, width: CGFloat) -> CGPoint {
        CGPoint(x: width * PracticeViewModel.journeyX(i), y: 40 + CGFloat(i) * rowHeight)
    }
}

private struct JourneyNode: View {
    let number: Int
    let status: PracticeViewModel.StepStatus
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomTrailing) {
                Text("\(number)")
                    .font(LexaFont.display(24))
                    .foregroundStyle(LexaColor.ink)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(tint.opacity(status == .locked ? 0.55 : 0.95)))
                    .overlay(Circle().strokeBorder(LexaColor.glass.opacity(0.9), lineWidth: status == .active ? 4 : 1.5))
                    .shadow(color: .black.opacity(status == .active ? 0.15 : 0.05), radius: status == .active ? 10 : 4, y: 3)
                if status != .active {
                    Image(systemName: status == .done ? "checkmark" : "lock.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(status == .done ? LexaColor.onAccent : LexaColor.ink2)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(status == .done ? LexaColor.accent : LexaColor.glass))
                }
            }
        }
        .buttonStyle(PressableStyle())
        .disabled(status == .locked)
        .accessibilityLabel(L10n.text("Adım %@, %@", "\(number)", status == .done ? L10n.text("tamamlandı") : status == .active ? L10n.text("açık adım") : L10n.text("kilitli")))
    }
}

#Preview {
    PracticeView(app: .preview)
}
