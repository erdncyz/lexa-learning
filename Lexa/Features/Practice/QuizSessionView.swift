import SwiftUI

/// Günlük pratik ve alıştırma ekranı (soru + sonuç).
struct QuizSessionView: View {
    let session: QuizSessionViewModel
    let practice: PracticeViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmLeave = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: LexaSpacing.l) {
                        if session.finished {
                            QuizResultView(session: session, streak: practice.streak)
                            KnownWordsOffer(session: session, practice: practice)
                        } else {
                            QuizProgress(session: session, streak: practice.streak)
                            question
                        }
                        LexaBanner(placement: session.finished ? .result : .quiz)
                    }
                    .padding(.horizontal, LexaSpacing.gutter)
                    .padding(.vertical, LexaSpacing.l)
                    .id("quizContent")
                }
                .scrollIndicators(.hidden)
                .onChange(of: session.index) { _, _ in proxy.scrollTo("quizContent", anchor: .top) }
                .onChange(of: session.finished) { _, _ in proxy.scrollTo("quizContent", anchor: .top) }
            }
            footer.padding(.top, LexaSpacing.m)
        }
        .lexaScreenBackground()
        .animation(LexaMotion.base, value: session.index)
        .animation(LexaMotion.base, value: session.finished)
        .confirmationDialog(leaveTitle, isPresented: $confirmLeave, titleVisibility: .visible) {
            Button(L10n.text("Çık"), role: .destructive) { dismiss() }
            Button(L10n.text("Devam et"), role: .cancel) {}
        } message: {
            Text(L10n.text("İlerlemen kaydedilmeyecek."))
        }
    }

    private var title: String {
        switch session.kind {
        case .daily: L10n.text("Günlük Pratik")
        case .drill(let step): L10n.text("Alıştırma %@", "\(step + 1)")
        case .relations(.synonym): L10n.text("Eş Anlamlılar")
        case .relations(.antonym): L10n.text("Zıt Anlamlılar")
        }
    }

    private var leaveTitle: String {
        session.kind == .daily ? L10n.text("Pratikten çıkmak istiyor musun?") : L10n.text("Alıştırmadan çıkmak istiyor musun?")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: LexaSpacing.m) {
            CircleIconButton(symbol: "chevron.left", label: L10n.text("Geri")) {
                if session.finished || (session.index == 0 && !session.canAdvance) {
                    dismiss()
                } else {
                    confirmLeave = true
                }
            }
            Text(title)
                .font(LexaFont.ui(30, weight: .bold))
                .foregroundStyle(LexaColor.ink)
        }
        .padding(.horizontal, LexaSpacing.gutter)
        .padding(.top, LexaSpacing.s)
    }

    @ViewBuilder
    private var question: some View {
        switch session.current {
        case .multipleChoice(let q):
            MultipleChoiceView(question: q, session: session) { practice.speak(q.prompt) }
        case .match(let q):
            MatchView(question: q, session: session)
        case nil:
            EmptyView()
        }
    }

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: LexaSpacing.s) {
            if session.finished {
                resultButtons
            } else {
                Button(session.nextLabel) { session.advance() }
                    .buttonStyle(.lexaPrimary)
                    .disabled(!session.canAdvance)
            }
        }
        .padding(.horizontal, LexaSpacing.gutter)
        .padding(.bottom, LexaSpacing.l)
    }

    @ViewBuilder
    private var resultButtons: some View {
        switch session.kind {
        case .daily:
            Button(L10n.text("Pratik Sayfasına Dön")) { dismiss() }.buttonStyle(.lexaPrimary)
        case .relations(let relation):
            Button(L10n.text("Yeni Tur")) {
                dismiss()
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(450))
                    practice.startRelations(relation)
                }
            }
            .buttonStyle(.lexaPrimary)
            Button(L10n.text("Pratik Sayfasına Dön")) { dismiss() }.buttonStyle(.lexaSecondary)
        case .drill(let step):
            if session.passed {
                if practice.canContinue(after: step) {
                    Button(L10n.text("%@. Adıma Geç", "\(step + 2)")) {
                        dismiss()
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(450))
                            practice.startDrill(step: step + 1)
                        }
                    }
                    .buttonStyle(.lexaPrimary)
                    Button(L10n.text("Alıştırmalara Dön")) { dismiss() }.buttonStyle(.lexaSecondary)
                } else {
                    Button(L10n.text("Alıştırmalara Dön")) { dismiss() }.buttonStyle(.lexaPrimary)
                }
            } else {
                Button(L10n.text("Tekrar Dene")) {
                    dismiss()
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(450))
                        practice.startDrill(step: step)
                    }
                }
                .buttonStyle(.lexaPrimary)
                Button(L10n.text("Alıştırmalara Dön")) { dismiss() }.buttonStyle(.lexaSecondary)
            }
        }
    }
}

// MARK: - Parçalar

private struct QuizProgress: View {
    let session: QuizSessionViewModel
    let streak: Int

    var body: some View {
        VStack(spacing: LexaSpacing.s) {
            HStack {
                Text(L10n.text("Soru %@ / %@", "\(session.index + 1)", "\(session.total)"))
                    .font(LexaFont.ui(15, weight: .semibold))
                    .foregroundStyle(LexaColor.ink)
                Spacer()
                if session.kind == .daily { StreakBadge(days: streak) }
            }
            StepProgressBar(value: session.progress)
        }
    }
}

private struct MultipleChoiceView: View {
    let question: QuizQuestion.MultipleChoice
    let session: QuizSessionViewModel
    let speak: () -> Void

    var body: some View {
        VStack(spacing: LexaSpacing.m) {
            Button(action: speak) {
                VStack(spacing: 6) {
                    if let relation = question.relation {
                        Label(relation.question, systemImage: relation.symbol)
                            .font(LexaFont.ui(15, weight: .semibold))
                            .foregroundStyle(LexaColor.accentInk)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(LexaColor.accentSoft.opacity(0.9)))
                            .padding(.bottom, 4)
                    }
                    Text(question.prompt)
                        .font(LexaFont.display(question.prompt.count > 12 ? 36 : 48, weight: .medium))
                        .foregroundStyle(LexaColor.ink)
                        .minimumScaleFactor(0.6)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    if question.speakable {
                        Image(systemName: "speaker.wave.2")
                            .font(.system(size: 14))
                            .foregroundStyle(LexaColor.ink2)
                    }
                    if session.picked != nil, let meaning = question.meanings[question.prompt] {
                        Text(meaning)
                            .font(LexaFont.ui(15, weight: .medium))
                            .foregroundStyle(LexaColor.ink2)
                            .multilineTextAlignment(.center)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 130)
                .lexaCard()
            }
            .buttonStyle(.plain)
            .disabled(!question.speakable)
            .accessibilityLabel((question.relation.map { $0.question + " " } ?? "") + question.prompt + (question.speakable ? L10n.text(", dinlemek için dokun") : ""))

            ForEach(Array(question.options.enumerated()), id: \.element) { index, option in
                QuizOptionButton(label: option, detail: session.picked == nil ? nil : question.meanings[option],
                                 state: optionState(index: index, option: option)) {
                    session.pick(index)
                }
            }

            if session.picked != nil {
                let ok = session.isPickedCorrect()
                Label(ok ? L10n.text("Harika, doğru cevap!") : L10n.text("Bir dahaki sefere!"), systemImage: ok ? "checkmark" : "xmark")
                    .font(LexaFont.ui(15, weight: .semibold))
                    .foregroundStyle(ok ? LexaColor.accent : LexaColor.danger)
                    .frame(maxWidth: .infinity)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14).fill((ok ? LexaColor.accentSoft : LexaColor.dangerSoft).opacity(0.8)))
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(LexaMotion.fast, value: session.picked)
    }

    private func optionState(index: Int, option: String) -> QuizOptionButton.State {
        guard let picked = session.picked else { return .idle }
        if option == question.answer { return .correct }
        if index == picked { return .wrong }
        return .dimmed
    }
}

struct QuizOptionButton: View {
    enum State { case idle, correct, wrong, dimmed }

    let label: String
    /// Seçeneğin altında küçük yazıyla gösterilen açıklama (eş/zıt anlam sorusunda cevaptan sonra anlamı).
    var detail: String? = nil
    let state: State
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Spacer(minLength: 24)
                VStack(spacing: 1) {
                    Text(label)
                        .font(LexaFont.ui(17, weight: .semibold))
                    if let detail {
                        Text(detail)
                            .font(LexaFont.ui(13))
                            .lineLimit(2)
                    }
                }
                .multilineTextAlignment(.center)
                .padding(.vertical, detail == nil ? 0 : 6)
                Spacer(minLength: 0)
                Group {
                    switch state {
                    case .correct: Image(systemName: "checkmark")
                    case .wrong: Image(systemName: "xmark")
                    default: Color.clear
                    }
                }
                .frame(width: 24)
            }
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(stroke, lineWidth: state == .idle || state == .dimmed ? 1 : 2))
        }
        .buttonStyle(PressableStyle())
        .disabled(state != .idle)
        .opacity(state == .dimmed ? 0.6 : 1)
        .accessibilityValue(state == .correct ? L10n.text("doğru cevap") : state == .wrong ? L10n.text("yanlış") : "")
    }

    private var fill: Color {
        switch state {
        case .correct: LexaColor.accentSoft.opacity(0.9)
        case .wrong: LexaColor.dangerSoft.opacity(0.9)
        default: LexaColor.glass.opacity(0.55)
        }
    }

    private var stroke: Color {
        switch state {
        case .correct: LexaColor.accent
        case .wrong: LexaColor.danger
        default: LexaColor.glass.opacity(0.8)
        }
    }

    private var foreground: Color {
        switch state {
        case .wrong: LexaColor.dangerInk
        case .correct: LexaColor.accentInk
        default: LexaColor.ink
        }
    }
}

private struct MatchView: View {
    let question: QuizQuestion.Match
    let session: QuizSessionViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: LexaSpacing.l) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.text("Kelimeyi anlamıyla eşleştir"))
                    .font(LexaFont.ui(19, weight: .semibold))
                    .foregroundStyle(LexaColor.ink)
                Text(L10n.text("Önce kelimeyi, sonra anlamı seç."))
                    .font(LexaFont.ui(15))
                    .foregroundStyle(LexaColor.ink2)
            }
            HStack(alignment: .top, spacing: LexaSpacing.m) {
                column(title: L10n.text("Kelime")) {
                    ForEach(question.pairs.indices, id: \.self) { i in
                        MatchChip(
                            label: question.pairs[i].0,
                            isDone: session.matched.contains(i),
                            isPicked: session.wordPick == i,
                            isMiss: session.flash?.word == i,
                            serif: true
                        ) { session.selectWord(i) }
                    }
                }
                column(title: L10n.text("Anlam")) {
                    ForEach(question.meaningOrder.indices, id: \.self) { position in
                        let pairIndex = question.meaningOrder[position]
                        MatchChip(
                            label: question.pairs[pairIndex].1,
                            isDone: session.matched.contains(pairIndex),
                            isPicked: false,
                            isMiss: session.flash?.meaning == position,
                            serif: false
                        ) { session.selectMeaning(at: position) }
                        .disabled(session.wordPick == nil)
                    }
                }
            }
            if let hint = session.matchHint {
                Text(hint)
                    .font(LexaFont.ui(15, weight: .medium))
                    .foregroundStyle(session.flash != nil ? LexaColor.danger : LexaColor.ink2)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .animation(LexaMotion.fast, value: session.matched)
        .animation(LexaMotion.fast, value: session.flash)
    }

    private func column<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: LexaSpacing.s) {
            Text(title)
                .font(LexaFont.ui(13, weight: .semibold))
                .foregroundStyle(LexaColor.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
            content()
        }
        .frame(maxWidth: .infinity)
    }
}

struct MatchChip: View {
    let label: String
    let isDone: Bool
    let isPicked: Bool
    let isMiss: Bool
    let serif: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if isDone { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
                Text(label)
                    .font(serif ? LexaFont.display(19, weight: .medium) : LexaFont.ui(15, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isMiss ? LexaColor.dangerInk : isDone ? LexaColor.accentInk : LexaColor.ink)
            .frame(maxWidth: .infinity, minHeight: 56)
            .padding(.horizontal, 8)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(stroke, lineWidth: isPicked || isMiss ? 2 : 1))
        }
        .buttonStyle(PressableStyle())
        .disabled(isDone)
        .accessibilityAddTraits(isPicked ? [.isSelected] : [])
    }

    private var fill: Color {
        if isMiss { return LexaColor.dangerSoft.opacity(0.9) }
        if isDone { return LexaColor.accentSoft.opacity(0.85) }
        if isPicked { return LexaColor.glass.opacity(0.85) }
        return LexaColor.glass.opacity(0.5)
    }

    private var stroke: Color {
        if isMiss { return LexaColor.danger }
        if isPicked { return LexaColor.accent }
        return LexaColor.glass.opacity(0.8)
    }
}

private struct QuizResultView: View {
    let session: QuizSessionViewModel
    let streak: Int

    var body: some View {
        VStack(spacing: LexaSpacing.l) {
            Image(systemName: session.passed ? "checkmark" : "arrow.counterclockwise")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(LexaColor.accent)
                .frame(width: 88, height: 88)
                .background(Circle().fill(LexaColor.glass.opacity(0.7)))
                .padding(.top, 24)

            Text(title)
                .font(LexaFont.ui(24, weight: .bold))
                .multilineTextAlignment(.center)
                .foregroundStyle(LexaColor.ink)

            if session.kind == .daily {
                Text(L10n.text("Bugün de kelimelerini pekiştirdin."))
                    .font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
                HStack(spacing: LexaSpacing.m) {
                    StatBox(value: "\(session.total)", caption: L10n.text("soru tamamlandı"), tint: LexaColor.mint)
                    StatBox(value: "\(session.correct)", caption: L10n.text("doğru cevap"), tint: LexaColor.lavender)
                }
                StreakBadge(days: streak)
            } else {
                let wrong = session.total - session.correct
                let rate = session.total == 0 ? 0 : Int((Double(session.correct) / Double(session.total) * 100).rounded())
                HStack(spacing: LexaSpacing.s) {
                    StatBox(value: "\(session.correct)", caption: L10n.text("doğru cevap"), tint: LexaColor.mint)
                    StatBox(value: "\(wrong)", caption: L10n.text("yanlış cevap"), tint: LexaColor.pink)
                    StatBox(value: L10n.percent(rate), caption: L10n.text("başarı oranı"), tint: LexaColor.lavender)
                }
                Text(cheer)
                    .font(LexaFont.ui(15, weight: .medium))
                    .foregroundStyle(session.passed ? LexaColor.accent : LexaColor.ink2)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var title: String {
        switch session.kind {
        case .daily: L10n.text("Günlük pratiğini tamamladın!")
        case .relations(.synonym): L10n.text("Eş anlam turunu tamamladın!")
        case .relations(.antonym): L10n.text("Zıt anlam turunu tamamladın!")
        case .drill(let step): session.passed ? L10n.text("Alıştırma %@ Tamamlandı!", "\(step + 1)") : L10n.text("Çok Yaklaştın!")
        }
    }

    private var cheer: String {
        if case .relations = session.kind {
            return session.correct * 10 >= session.total * 8
                ? L10n.text("Harika! Kelimeler arasındaki bağları çok iyi kuruyorsun.")
                : L10n.text("Yeni turda başka kelimeler gelir. Bir tur daha dene!")
        }
        switch session.drillOutcome {
        case .unlockedNext:
            return L10n.text("Harika! Bir sonraki adımın kilidi açıldı.")
        case .completedJourney:
            return L10n.text("Tebrikler! Bu seviyedeki tüm alıştırmaları tamamladın.")
        case .replayed:
            return L10n.text("Harika tekrar! Bu adımı başarıyla tamamladın.")
        case .failed:
            let need = max(1, QuizSessionViewModel.drillPassMark - session.correct)
            return L10n.text("Geçmek için %@ doğru daha gerekiyor. Tekrar dene!", "\(need)")
        }
    }
}

/// Sonuç ekranı: doğru bilinen kelimeleri "Biliyorum" olarak işaretleme önerisi.
private struct KnownWordsOffer: View {
    let session: QuizSessionViewModel
    let practice: PracticeViewModel
    @State private var candidates: [Word] = []
    @State private var selection: Set<String> = []
    @State private var loaded = false

    var body: some View {
        // Boş içerikte de `onAppear` çalışsın diye `Group` yerine kapsayıcı.
        VStack(spacing: 0) {
            switch session.knownOffer {
            case .pending:
                if !candidates.isEmpty { offer }
            case .added(let count):
                Label(count == 1 ? L10n.text("1 kelime bildiklerine eklendi") : L10n.text("%@ kelime bildiklerine eklendi", "\(count)"), systemImage: "checkmark.circle")
                    .font(LexaFont.ui(15, weight: .semibold))
                    .foregroundStyle(LexaColor.accent)
                    .frame(maxWidth: .infinity)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(LexaColor.accentSoft.opacity(0.8)))
                    .transition(.opacity)
            case .skipped:
                EmptyView()
            }
        }
        .animation(LexaMotion.base, value: session.knownOffer)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            candidates = practice.knownCandidates(in: session)
            selection = Set(candidates.map(\.id))
        }
    }

    private var offer: some View {
        VStack(alignment: .leading, spacing: LexaSpacing.m) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.text("Bu kelimeleri biliyor musun?"))
                    .font(LexaFont.ui(19, weight: .semibold))
                    .foregroundStyle(LexaColor.ink)
                Text(L10n.text("Doğru bildiklerini Biliyorum olarak işaretle; bir daha soru olarak gelmezler."))
                    .font(LexaFont.ui(14))
                    .foregroundStyle(LexaColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: LexaSpacing.s) {
                ForEach(candidates) { word in
                    row(word)
                }
            }
            Button(selection.isEmpty ? L10n.text("Bildiklerime ekle") : L10n.text("Bildiklerime ekle (%@)", "\(selection.count)")) {
                let chosen = candidates.filter { selection.contains($0.id) }
                practice.markKnown(chosen, in: session)
            }
            .buttonStyle(.lexaPrimary)
            .disabled(selection.isEmpty)
            Button(L10n.text("Şimdi değil")) { session.knownOffer = .skipped }
                .buttonStyle(.lexaSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lexaCard()
    }

    private func row(_ word: Word) -> some View {
        let isOn = selection.contains(word.id)
        return Button {
            if isOn { selection.remove(word.id) } else { selection.insert(word.id) }
        } label: {
            HStack(spacing: LexaSpacing.m) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(isOn ? LexaColor.accent : LexaColor.ink2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(word.term)
                        .font(LexaFont.display(19, weight: .medium))
                        .foregroundStyle(LexaColor.ink)
                    Text(word.meaning)
                        .font(LexaFont.ui(14))
                        .foregroundStyle(LexaColor.ink2)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LexaColor.glass.opacity(isOn ? 0.75 : 0.4)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
        .accessibilityLabel("\(word.term), \(word.meaning)")
    }
}
