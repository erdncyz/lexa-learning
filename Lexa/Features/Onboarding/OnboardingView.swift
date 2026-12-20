import SwiftUI

struct OnboardingView: View {
    @State private var viewModel: OnboardingViewModel

    init(app: AppState) {
        _viewModel = State(initialValue: OnboardingViewModel(app: app))
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: LexaSpacing.xl) {
                    stepContent
                        .id(viewModel.step)
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                }
                .padding(.horizontal, LexaSpacing.gutter)
                .padding(.top, 40)
                .padding(.bottom, LexaSpacing.l)
            }
            .scrollIndicators(.hidden)
            footer
        }
        .background(PastelBackground())
        .animation(LexaMotion.base, value: viewModel.step)
        .sheet(isPresented: $viewModel.showTimePicker) {
            TimeWheelSheet(time: viewModel.notifyTime) { viewModel.setNotifyTime($0) }
        }
    }

    private var topBar: some View {
        HStack(spacing: LexaSpacing.m) {
            Button(action: viewModel.back) {
                Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold)).foregroundStyle(LexaColor.ink)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(L10n.text("Geri"))
            StepProgressBar(value: viewModel.progress)
            Text("\(viewModel.stepNumber)/\(viewModel.stepCount)")
                .font(LexaFont.ui(14, weight: .semibold))
                .foregroundStyle(LexaColor.ink2)
                .monospacedDigit()
        }
        .padding(.horizontal, LexaSpacing.l)
        .padding(.top, LexaSpacing.s)
    }

    @ViewBuilder
    private var stepContent: some View {
        switch viewModel.step {
        case .language:
            StepHeader(title: L10n.text("Hangi dili öğrenmek istersin?"), subtitle: L10n.text("Bir dil seç, yeni kelimeler keşfetmeye başlayalım."))
            VStack(spacing: LexaSpacing.m) {
                ForEach(viewModel.languages) { lang in
                    let busy = viewModel.preparingLanguage
                    ChoiceCard(title: lang.name, subtitle: lang.nativeName, emoji: lang.flag, cardTint: lang.tint,
                               isSelected: viewModel.language == lang, isLoading: busy == lang) { viewModel.selectLanguage(lang) }
                        .disabled(busy != nil && busy != lang)
                }
                if let failed = viewModel.failedLanguage {
                    LanguageDownloadNotice(language: failed)
                }
            }
            VStack(alignment: .leading, spacing: LexaSpacing.s) {
                Text(L10n.text("Açıklamalar hangi dilde olsun?"))
                    .font(LexaFont.ui(19, weight: .semibold)).foregroundStyle(LexaColor.ink)
                Text(L10n.text("Kelime anlamları ve açıklamalar bu dilde gösterilir. Daha sonra profilinden değiştirebilirsin."))
                    .font(LexaFont.ui(14)).foregroundStyle(LexaColor.ink2)
                HStack(spacing: LexaSpacing.m) {
                    ForEach(ExplanationLanguage.allCases) { option in
                        let available = option.isAvailable(for: viewModel.language)
                        ExplanationChoice(option: option, isSelected: viewModel.explanation == option) {
                            viewModel.selectExplanation(option)
                        }
                        .disabled(!available)
                        .opacity(available ? 1 : 0.45)
                    }
                }
                .padding(.top, 4)
                if !ExplanationLanguage.en.isAvailable(for: viewModel.language) {
                    Label(L10n.text("İngilizce öğrendiğin için açıklamalar Türkçe gösterilir."), systemImage: "lock")
                        .font(LexaFont.ui(13, weight: .semibold)).foregroundStyle(LexaColor.ink)
                }
            }

        case .level:
            StepHeader(title: L10n.text("Bu dilde seviyen nedir?"), subtitle: L10n.text("Sana uygun kelimelerle başlayalım. Seviyeni daha sonra değiştirebilirsin."))
            LevelGrid(levels: viewModel.levels, selection: viewModel.level) { viewModel.selectLevel($0) }
            Label(L10n.text("Seviyendeki kelimelere “Biliyorum” dedikçe ilerlersin; hedef sayıya ulaşınca bir üst seviyeye otomatik geçersin."), systemImage: "info.circle")
                .font(LexaFont.ui(13)).foregroundStyle(LexaColor.ink2)

        case .goal:
            StepHeader(title: L10n.text("Ne için öğreniyorsun?"), subtitle: L10n.text("Hedefine uygun kelimelerle öğrenme deneyimini kişiselleştirelim."))
            GoalPicker(
                language: viewModel.app.data.effectiveLang,
                goal: Binding(get: { viewModel.goal }, set: { if let g = $0 { viewModel.selectGoal(g) } }),
                exam: Binding(get: { viewModel.exam }, set: { if let e = $0 { viewModel.selectExam(e) } })
            )

        case .frequency:
            StepHeader(title: L10n.text("Kelimeler ne sıklıkla değişsin?"), subtitle: L10n.text("Yeni kelimelerle ne kadar sık karşılaşmak istediğini seç."))
            VStack(spacing: LexaSpacing.m) {
                ForEach(RefreshOption.allCases) { option in
                    ChoiceCard(title: option.name, subtitle: option.subtitle, symbol: option.symbol, iconTint: option.tint,
                               isSelected: viewModel.refresh == option) { viewModel.selectRefresh(option) }
                }
            }
            Label(L10n.text("Kelimeler, ana ekran ve kilit ekranında seçtiğin sıklıkta yenilenir."), systemImage: "info.circle")
                .font(LexaFont.ui(14)).foregroundStyle(LexaColor.ink2)

        case .notify:
            StepHeader(title: L10n.text("Hatırlatıcı ister misin?"), subtitle: L10n.text("Seçtiğin saatte günün kelimesini gönderelim. İstediğin zaman kapatabilirsin."))
            NotificationPreview(word: viewModel.previewWord)
            VStack(alignment: .leading, spacing: LexaSpacing.s) {
                Text(L10n.text("Hatırlatma saati")).font(LexaFont.ui(19, weight: .semibold)).foregroundStyle(LexaColor.ink)
                Button { viewModel.showTimePicker = true } label: {
                    HStack(spacing: LexaSpacing.m) {
                        Image(systemName: "clock").foregroundStyle(LexaColor.accent)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(LexaColor.mint.opacity(0.7)))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(L10n.text("Her gün")).font(LexaFont.ui(13, weight: .semibold)).foregroundStyle(LexaColor.ink)
                            Text(viewModel.app.data.notifyTimeText).font(LexaFont.ui(17, weight: .bold)).foregroundStyle(LexaColor.accent)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(LexaColor.ink2)
                    }
                    .lexaCard(padding: 14, radius: LexaRadius.tile)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(L10n.text("Hatırlatma saati, her gün %@", viewModel.app.data.notifyTimeText))
            }
        }
    }

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: LexaSpacing.s) {
            if viewModel.step == .notify {
                Button(L10n.text("Bildirimlere izin ver")) { Task { await viewModel.allowNotifications() } }
                    .buttonStyle(.lexaPrimary)
                Button(L10n.text("Şimdi değil"), action: viewModel.skipNotifications)
                    .buttonStyle(LexaButtonStyle(kind: .ghost))
            } else {
                Button(L10n.text("Devam et"), action: viewModel.next)
                    .buttonStyle(.lexaPrimary)
                    .disabled(!viewModel.canContinue)
            }
        }
        .padding(.horizontal, LexaSpacing.gutter)
        .padding(.bottom, LexaSpacing.l)
    }
}

/// İlk adımdaki açıklama dili seçeneği (yan yana iki küçük kart).
private struct ExplanationChoice: View {
    let option: ExplanationLanguage
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: LexaSpacing.s) {
                Text(option.flag).font(.system(size: 22))
                Text(option.nativeName).font(LexaFont.ui(16, weight: .semibold)).foregroundStyle(LexaColor.ink)
                Spacer(minLength: 0)
                RadioMark(isOn: isSelected)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: LexaRadius.tile, style: .continuous).fill(LexaColor.glass.opacity(isSelected ? 0.85 : 0.5)))
            .overlay(RoundedRectangle(cornerRadius: LexaRadius.tile, style: .continuous).strokeBorder(isSelected ? LexaColor.accent : LexaColor.glass.opacity(0.8), lineWidth: isSelected ? 2 : 1))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(option.name)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

private struct StepHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(LexaFont.ui(30, weight: .bold))
                .foregroundStyle(LexaColor.ink)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle).font(LexaFont.ui(16)).foregroundStyle(LexaColor.ink2)
        }
    }
}

private struct NotificationPreview: View {
    let word: Word

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("L").font(LexaFont.ui(13, weight: .bold)).foregroundStyle(LexaColor.onAccent)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7).fill(LexaColor.accent))
                Text("Lexa").font(LexaFont.ui(15, weight: .semibold))
                Spacer()
                Text(L10n.text("şimdi")).font(LexaFont.ui(13)).foregroundStyle(LexaColor.ink2)
            }
            (Text(L10n.text("Günün kelimesi: ")) + Text(word.term).bold())
                .font(LexaFont.ui(16))
            Text(word.meaning).font(LexaFont.ui(14)).foregroundStyle(LexaColor.ink2)
        }
        .foregroundStyle(LexaColor.ink)
        .lexaCard(padding: 16, radius: LexaRadius.tile)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.text("Bildirim örneği. Günün kelimesi: %@, %@", word.term, word.meaning))
    }
}

/// Saat seçici (iOS çark görünümü).
struct TimeWheelSheet: View {
    @State var time: Date
    let onSave: (Date) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: LexaSpacing.l) {
            Text(L10n.text("Hatırlatma saati")).font(LexaFont.ui(20, weight: .bold)).padding(.top, LexaSpacing.xl)
            DatePicker(L10n.text("Saat"), selection: $time, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .environment(\.locale, AppLanguage.current.locale)
            Button(L10n.text("Kaydet")) {
                onSave(time)
                dismiss()
            }
            .buttonStyle(.lexaPrimary)
        }
        .padding(.horizontal, LexaSpacing.gutter)
        .presentationDetents([.height(380)])
        .presentationDragIndicator(.visible)
    }
}
