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
                if let word = viewModel.word {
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
    /// Kartın üst etiketi: Bugün'de widget kelimesi, Pratik'te günün kelimesi.
    var label = L10n.text("WIDGET KELİMEN")
    let isSaved: Bool
    let status: TodayViewModel.Decision?
    let onSave: () -> Void
    let onSpeak: () -> Void
    let onSwipe: (TodayViewModel.Decision) -> Void

    @State private var drag: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(LexaFont.ui(12, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(LexaColor.accent)
                Spacer()
                CircleIconButton(symbol: "bookmark", label: isSaved ? L10n.text("Kelimelerim destesinden çıkar") : L10n.text("Kelimelerim destesine kaydet"), isOn: isSaved, action: onSave)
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
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lexaCard(padding: 20)
        .overlay(alignment: .top) { stamp }
        .offset(x: drag)
        .rotationEffect(.degrees(Double(drag) / 40))
        .gesture(
            DragGesture(minimumDistance: 20)
                .onChanged { drag = $0.translation.width }
                .onEnded { value in
                    if value.translation.width > 110 { onSwipe(.known) }
                    if value.translation.width < -110 { onSwipe(.learn) }
                    withAnimation(LexaMotion.spring) { drag = 0 }
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: L10n.text("Biliyorum")) { onSwipe(.known) }
        .accessibilityAction(named: L10n.text("Öğreneceğim")) { onSwipe(.learn) }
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
