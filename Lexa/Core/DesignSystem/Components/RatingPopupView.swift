import StoreKit
import SwiftUI

/// RootView üzerinde puanlama penceresini barındıran katman.
struct RatingPopupHost: View {
    let app: AppState
    let prompt: AppRatingPrompt
    @Environment(\.requestReview) private var requestReview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            if prompt.isPresented {
                Color(hex: 0x14171C)
                    .opacity(scheme == .dark ? 0.62 : 0.28)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture {
                        prompt.dismissWithoutRating()
                    }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(L10n.text("Puanlama penceresini kapat"))

                ViewThatFits(in: .vertical) {
                    popupCard
                    ScrollView {
                        popupCard
                            .padding(.vertical, LexaSpacing.l)
                    }
                    .scrollIndicators(.hidden)
                }
                .padding(.horizontal, LexaSpacing.gutter)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.92).combined(with: .opacity))
                .zIndex(1)
            }
        }
        .animation(LexaMotion.spring, value: prompt.isPresented)
    }

    private var popupCard: some View {
        RatingPopupCard(
            onSubmit: { stars in
                prompt.submitRating(stars)
                requestReview()
                app.showToast(ToastMessage(
                    title: L10n.text("Değerlendirmen için teşekkürler!"),
                    detail: L10n.text("LEXA’yı desteklediğin için sağ ol."),
                    symbol: "star.fill",
                    tone: .mint,
                    duration: 2.5
                ))
            },
            onDismiss: {
                prompt.dismissWithoutRating()
            }
        )
    }
}

/// LEXA cam kart tasarım diline uygun uygulama puanlama penceresi.
struct RatingPopupCard: View {
    let onSubmit: (Int) -> Void
    let onDismiss: () -> Void

    @State private var selectedStars = 0
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: LexaSpacing.m) {
                emblem

                VStack(spacing: 6) {
                    Text(L10n.text("DENEYİMİN"))
                        .font(LexaFont.ui(11, weight: .bold))
                        .tracking(1.3)
                        .foregroundStyle(LexaColor.accent)

                    Text(L10n.text("LEXA’yı sevdin mi?"))
                        .font(LexaFont.ui(23, weight: .bold, relativeTo: .title2))
                        .foregroundStyle(LexaColor.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)

                    Text(L10n.text("Kısa bir puanlaman yeni kelimeleri daha fazla kişiye ulaştırmamıza yardımcı olur."))
                        .font(LexaFont.ui(15))
                        .foregroundStyle(LexaColor.ink2)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, LexaSpacing.xs)

                starTray

                Text(feedbackCaption)
                    .font(LexaFont.ui(selectedStars > 0 ? 14 : 13, weight: selectedStars > 0 ? .semibold : .medium))
                    .foregroundStyle(selectedStars > 0 ? LexaColor.accent : LexaColor.ink2.opacity(0.85))
                    .frame(minHeight: 20)
                    .multilineTextAlignment(.center)
                    .animation(LexaMotion.fast, value: selectedStars)

                VStack(spacing: LexaSpacing.s) {
                    Button(L10n.text("Puanla")) {
                        guard selectedStars > 0 else { return }
                        onSubmit(selectedStars)
                    }
                    .buttonStyle(.lexaPrimary)
                    .disabled(selectedStars == 0)

                    Button(L10n.text("Daha Sonra"), action: onDismiss)
                        .font(LexaFont.ui(15, weight: .semibold))
                        .foregroundStyle(LexaColor.ink2)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .contentShape(Capsule())
                        .buttonStyle(PressableStyle())
                }
                .padding(.top, LexaSpacing.xs)
            }
            .padding(.top, 26)
            .padding(.horizontal, 22)
            .padding(.bottom, 16)
        }
        .frame(maxWidth: 344)
        .background { cardSurface }
        .overlay(alignment: .topTrailing) {
            closeButton
                .padding(14)
        }
        .sensoryFeedback(.selection, trigger: selectedStars)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private var emblem: some View {
        ZStack(alignment: .bottomTrailing) {
            Image("LexaLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(LexaColor.glass.opacity(0.85), lineWidth: 1)
                }
                .shadow(color: Color(hex: 0x14171C).opacity(scheme == .dark ? 0.35 : 0.12), radius: 12, y: 6)

            Image(systemName: "star.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(starGold)
                .frame(width: 22, height: 22)
                .background(Circle().fill(LexaColor.surface))
                .overlay(Circle().strokeBorder(LexaColor.glass.opacity(0.9), lineWidth: 1.5))
                .shadow(color: Color(hex: 0x14171C).opacity(0.12), radius: 4, y: 2)
                .offset(x: 5, y: 5)
        }
        .padding(.bottom, 4)
        .accessibilityHidden(true)
    }

    private var starTray: some View {
        HStack(spacing: 4) {
            ForEach(1...5, id: \.self) { index in
                let filled = index <= selectedStars
                let active = index == selectedStars
                Button {
                    withAnimation(LexaMotion.spring) {
                        selectedStars = index
                    }
                } label: {
                    Image(systemName: filled ? "star.fill" : "star")
                        .font(.system(size: 27, weight: .medium))
                        .foregroundStyle(filled ? starGold : LexaColor.ink2.opacity(0.35))
                        .shadow(color: filled ? starGold.opacity(scheme == .dark ? 0.35 : 0.25) : .clear, radius: 6, y: 2)
                        .scaleEffect(active ? 1.16 : (filled ? 1.04 : 1.0))
                        .frame(width: 46, height: 46)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(index == 1 ? L10n.text("rating.star.singular") : L10n.text("%@ yıldız", "\(index)"))
                .accessibilityAddTraits(filled ? [.isSelected] : [])
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LexaColor.glass.opacity(scheme == .dark ? 0.42 : 0.62))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    selectedStars > 0 ? starGold.opacity(scheme == .dark ? 0.5 : 0.4) : LexaColor.glass.opacity(0.85),
                    lineWidth: 1
                )
        }
        .animation(LexaMotion.fast, value: selectedStars > 0)
    }

    private var closeButton: some View {
        Button(action: onDismiss) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(LexaColor.ink2)
                .frame(width: 32, height: 32)
                .background(Circle().fill(LexaColor.glass.opacity(scheme == .dark ? 0.55 : 0.72)))
                .overlay(Circle().strokeBorder(LexaColor.glass.opacity(0.85), lineWidth: 1))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(L10n.text("Puanlama penceresini kapat"))
    }

    private var cardSurface: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return ZStack {
            shape.fill(.regularMaterial)

            // LEXA pastel ışık geçişi (kartın üst ve alt köşelerinde yumuşak doku).
            ZStack {
                RadialGradient(
                    colors: [LexaColor.pink.opacity(scheme == .dark ? 0.35 : 0.45), .clear],
                    center: .topLeading, startRadius: 8, endRadius: 220
                )
                RadialGradient(
                    colors: [LexaColor.cream.opacity(scheme == .dark ? 0.28 : 0.55), .clear],
                    center: .topTrailing, startRadius: 8, endRadius: 210
                )
                RadialGradient(
                    colors: [LexaColor.mint.opacity(scheme == .dark ? 0.32 : 0.42), .clear],
                    center: .bottomTrailing, startRadius: 10, endRadius: 240
                )
            }
            .clipShape(shape)

            shape.fill(LexaColor.glass.opacity(scheme == .dark ? 0.52 : 0.58))
        }
        .overlay {
            shape.strokeBorder(LexaColor.glass.opacity(scheme == .dark ? 0.42 : 0.85), lineWidth: 1)
        }
        .shadow(
            color: Color(hex: 0x14171C).opacity(scheme == .dark ? 0.48 : 0.14),
            radius: 28, y: 14
        )
    }

    private var starGold: Color {
        scheme == .dark ? Color(hex: 0xEBC56A) : Color(hex: 0xD4941E)
    }

    private var feedbackCaption: String {
        switch selectedStars {
        case 1: L10n.text("Geliştirmemiz gerekenler var")
        case 2: L10n.text("Daha iyi olabilir")
        case 3: L10n.text("İyi gidiyor")
        case 4: L10n.text("Çok beğendim")
        case 5: L10n.text("Harika, bayıldım!")
        default: L10n.text("Puanlamak için yıldızlara dokun")
        }
    }
}

#Preview("Açık Mod") {
    ZStack {
        TodayView(app: .preview)
        Color(hex: 0x14171C).opacity(0.28).ignoresSafeArea()
        RatingPopupCard(onSubmit: { _ in }, onDismiss: {})
            .padding(.horizontal, LexaSpacing.gutter)
    }
}

#Preview("Koyu Mod") {
    ZStack {
        TodayView(app: .preview)
        Color(hex: 0x14171C).opacity(0.62).ignoresSafeArea()
        RatingPopupCard(onSubmit: { _ in }, onDismiss: {})
            .padding(.horizontal, LexaSpacing.gutter)
    }
    .preferredColorScheme(.dark)
}
