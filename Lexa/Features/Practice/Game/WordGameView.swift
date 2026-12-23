import GoogleMobileAds
import SpriteKit
import SwiftUI

/// Kelime oyunları: tam ekran SpriteKit sahnesi + üstte soru kartı ve göstergeler.
struct WordGameView: View {
    let model: WordGameModel
    @Environment(\.dismiss) private var dismiss
    @State private var scene: SKScene?
    @State private var confirmLeave = false
    @State private var isClosing = false
    /// Oyun açılırken hazır olan banner; oyun boyunca değişmez (geç gelen reklam ekranı kaydırmaz).
    @State private var banner: BannerView? = GameBannerCache.shared.readyBanner()

    var body: some View {
        VStack(spacing: 0) {
            game
            if let banner {
                // Reklam oyun alanının içinde değil, altında ayrı bir şeritte durur.
                PreloadedGameBanner(banner: banner)
                    .frame(width: AdSizeBanner.size.width, height: AdSizeBanner.size.height)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)
                    // Alt güvenli alanın bir kısmına iner; ana ekran çizgisinden yine de uzak kalır.
                    .padding(.bottom, -12)
                    .background {
                        Color(hex: 0xF5F7FA)
                            .overlay(alignment: .top) { Rectangle().fill(Color.black.opacity(0.08)).frame(height: 1) }
                            .ignoresSafeArea(edges: .bottom)
                    }
            }
        }
        .background(Color(hex: model.kind.backdrop).ignoresSafeArea())
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: model.feedback)
        .animation(.easeInOut(duration: 0.25), value: model.phase)
        .animation(.easeInOut(duration: 0.25), value: model.hasFiredOnce)
        // Çıkış sorusu açıkken göktaşı düşmesin, araba kapıya varmasın, tablo süresi işlemesin.
        // (`SpriteView`'in `isPaused` değeri sonradan değişince işlemiyor; sahne doğrudan durdurulur.)
        .onChange(of: confirmLeave) {
            guard !isClosing else { return }
            model.isPaused = confirmLeave
            scene?.isPaused = confirmLeave
        }
        .confirmationDialog(L10n.text("Oyundan çıkılsın mı?"), isPresented: $confirmLeave, titleVisibility: .visible) {
            Button(L10n.text("Çık"), role: .destructive) { close() }
            Button(L10n.text("Devam et"), role: .cancel) {}
        } message: {
            Text(L10n.text("Bu oyundaki puanın kaydedilmeyecek."))
        }
    }

    private var game: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                if model.kind.isPuzzle {
                    BoardBackdrop(kind: model.kind).ignoresSafeArea()
                } else {
                    Color(hex: model.kind.backdrop).ignoresSafeArea()
                }
                if let scene {
                    SpriteView(scene: scene, preferredFramesPerSecond: 60, options: [.ignoresSiblingOrder])
                        .ignoresSafeArea()
                }

                VStack(spacing: 10) {
                    topBar
                    if model.kind.isPuzzle {
                        PuzzleBoard(model: model)
                            .frame(maxWidth: 520)
                            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: model.round)
                    } else if model.kind == .bridge {
                        SentenceGapCard(model: model)
                    } else {
                        QuestionCard(model: model)
                    }
                    if !model.kind.isPuzzle, !model.hasFiredOnce, model.phase == .aiming {
                        AimHint(text: model.kind.hint)
                            .padding(.top, 6)
                            .transition(.opacity)
                    }
                    if !model.kind.isPuzzle { Spacer(minLength: 0) }
                }
                .padding(.horizontal, 14)
                .padding(.top, 4)
                .padding(.bottom, geo.safeAreaInsets.bottom + 4)

                if let feedback = model.feedback {
                    FeedbackBadge(feedback: feedback, kind: model.kind)
                        .padding(.top, feedbackTop(height: geo.size.height))
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                        .allowsHitTesting(false)
                }

                if model.phase == .finished {
                    Color.black.opacity(0.35).ignoresSafeArea().transition(.opacity)
                    GameResultCard(model: model, onReplay: { model.restart() }, onClose: close)
                        .padding(.horizontal, 24)
                        .frame(maxHeight: .infinity)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
            .onAppear {
                RewardedAds.shared.preload()
                guard scene == nil, !model.kind.isPuzzle else { return }
                let size = CGSize(width: geo.size.width, height: geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom)
                scene = Self.makeScene(model.kind, size: size, model: model,
                                       topReserved: geo.safeAreaInsets.top + 230,
                                       bottomInset: geo.safeAreaInsets.bottom)
            }
        }
    }

    /// Rozetin yeri: bulmacalarda kart ve seçenekler, rallide şerit tabelaları, gölette ve bahçede üst sıra görünür kalsın.
    private func feedbackTop(height: CGFloat) -> CGFloat {
        switch model.kind {
        case .rally: 316
        case .frog, .mole: 190
        // Kaybedilen tabloda açılan kelimelerin üstünü kapatmasın: ipucu düğmesinin yerinde durur.
        case .memory, .search: height - 92
        case let kind where kind.isPuzzle: height * 0.56
        default: 236
        }
    }

    private static func makeScene(_ kind: GameKind, size: CGSize, model: WordGameModel, topReserved: CGFloat, bottomInset: CGFloat) -> SKScene {
        switch kind {
        case .slingshot: SlingshotScene(size: size, model: model, topReserved: topReserved, bottomInset: bottomInset)
        case .basketball: BasketballScene(size: size, model: model, topReserved: topReserved, bottomInset: bottomInset)
        case .balloon: BalloonScene(size: size, model: model, topReserved: topReserved, bottomInset: bottomInset)
        case .penalty: PenaltyScene(size: size, model: model, topReserved: topReserved, bottomInset: bottomInset)
        case .fruit: FruitScene(size: size, model: model, topReserved: topReserved, bottomInset: bottomInset)
        case .fishing: FishingScene(size: size, model: model, topReserved: topReserved, bottomInset: bottomInset)
        case .space: SpaceScene(size: size, model: model, topReserved: topReserved, bottomInset: bottomInset)
        case .frog: FrogScene(size: size, model: model, topReserved: topReserved, bottomInset: bottomInset)
        case .rally: RallyScene(size: size, model: model, topReserved: topReserved, bottomInset: bottomInset)
        case .mole: MoleScene(size: size, model: model, topReserved: topReserved, bottomInset: bottomInset)
        case .tower: TowerScene(size: size, model: model, topReserved: topReserved, bottomInset: bottomInset)
        case .bridge: BridgeScene(size: size, model: model, topReserved: topReserved, bottomInset: bottomInset)
        case .hangman, .riddle, .listen, .sentence, .speak, .fast, .memory, .wheel, .search: SKScene(size: size)
        }
    }

    private func close() {
        isClosing = true
        model.cancel()
        scene?.isPaused = true
        dismiss()
        GameBannerCache.shared.preload()
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                if model.phase == .finished || model.score == 0 && !model.hasFiredOnce { close() } else { confirmLeave = true }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(Color(hex: 0x1D2230))
                    .frame(width: 38, height: 38)
                    .gamePill(radius: 19)
            }
            .accessibilityLabel(L10n.text("Kapat"))

            if !model.kind.isTimed { lives }

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Image(systemName: "star.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color(hex: 0xF5B400))
                Text("\(model.score)")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0x1D2230))
                    .contentTransition(.numericText(value: Double(model.score)))
                    .animation(.snappy, value: model.score)
            }
            .padding(.horizontal, 14)
            .frame(height: 38)
            .gamePill(radius: 19)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.text("Puan: %@", "\(model.score)"))
        }
    }
}

extension WordGameView {
    /// Üst çubuktaki canlar (süreli oyunda gösterilmez).
    var lives: some View {
        HStack(spacing: 3) {
            ForEach(0..<WordGameModel.maxLives, id: \.self) { i in
                Image(systemName: i < model.lives ? "heart.fill" : "heart")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(i < model.lives ? Color(hex: 0xF0435A) : Color(hex: 0x9AA3AD))
                    .scaleEffect(i < model.lives ? 1 : 0.85)
                    .animation(.spring(response: 0.3, dampingFraction: 0.5), value: model.lives)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .gamePill(radius: 19)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("%@ can", "\(model.lives)"))
    }
}

// MARK: - Soru kartı

private struct QuestionCard: View {
    let model: WordGameModel

    var body: some View {
        if let q = model.current {
            VStack(spacing: 6) {
                HStack {
                    Text(L10n.text("SORU %@/%@", "\(model.index + 1)", "\(model.total)"))
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(Color(hex: 0x6B7380))
                    Spacer()
                    if model.kind.usesShots { ShotDots(left: model.shotsLeft) }
                }
                HStack(spacing: 8) {
                    Text(q.prompt)
                        .font(LexaFont.display(28))
                        .foregroundStyle(Color(hex: 0x1D2230))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                    if q.isForward {
                        Button(action: model.speakPrompt) {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(Color(hex: 0x3B7FE0)))
                        }
                        .accessibilityLabel(L10n.text("%@, dinle", q.prompt))
                    }
                    SaveWordButton(saved: model.isCurrentSaved, action: model.toggleSaveCurrent)
                }
                .frame(maxWidth: .infinity)
                Text(model.kind.instruction(forward: q.isForward))
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x4A525C))
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(hex: 0xEFE7D2))
                        Capsule().fill(Color(hex: 0xF2C230))
                            .frame(width: geo.size.width * max(0.04, model.progress))
                    }
                }
                .frame(height: 6)
                .padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: 520)
            .gamePill(radius: 20)
            .id(model.index)
            .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity))
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: model.index)
        }
    }
}

/// Sorudaki kelimeyi Kelimelerim'e kaydeder / çıkarır.
private struct SaveWordButton: View {
    let saved: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: saved ? "bookmark.fill" : "bookmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(saved ? .white : Color(hex: 0x1D2230))
                .frame(width: 32, height: 32)
                .background(Circle().fill(saved ? Color(hex: 0xF2A100) : Color(hex: 0xF1EEE6)))
                .overlay(Circle().strokeBorder(saved ? Color.clear : Color(hex: 0x1D2230).opacity(0.25), lineWidth: 1.5))
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PressableStyle())
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: saved)
        .accessibilityLabel(saved ? L10n.text("Kelimelerim’den çıkar") : L10n.text("Kelimelerim’e kaydet"))
    }
}

private struct ShotDots: View {
    let left: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<WordGameModel.shotsPerQuestion, id: \.self) { i in
                Circle()
                    .fill(i < left ? Color(hex: 0x9C6A3A) : Color(hex: 0xD9D2C3))
                    .frame(width: 8, height: 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("%@ atış kaldı", "\(left)"))
    }
}

private struct AimHint: View {
    let text: String
    @State private var pulled = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "hand.point.up.left.fill")
                .font(.system(size: 18, weight: .bold))
                .offset(x: pulled ? -10 : 4, y: pulled ? 6 : 0)
            Text(text)
                .font(.system(size: 14, weight: .bold, design: .rounded))
        }
        .foregroundStyle(Color(hex: 0x1D2230))
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .gamePill(radius: 16)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulled = true }
        }
    }
}

private struct FeedbackBadge: View {
    let feedback: WordGameModel.Feedback
    let kind: GameKind

    /// Bir şeyin vurulmadığı oyunlarda "hedef" denmez.
    private var wrongTitle: String {
        switch kind {
        case .fishing, .frog, .rally, .tower, .bridge: L10n.text("Yanlış cevap")
        default: L10n.text("Yanlış hedef")
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            switch feedback {
            case .correct(let points):
                Label(kind.isBoard ? L10n.text("Hepsini buldun!") : L10n.text("Harika! Doğru"), systemImage: "checkmark.circle.fill")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0x1F8F45))
                Text("+\(points)")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x4A525C))
            case .wrong(let answer):
                Label(wrongTitle, systemImage: "xmark.circle.fill")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0xD63B40))
                Text(L10n.text("Doğrusu: %@", answer))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x4A525C))
            case .missed:
                Label(L10n.text("Iskaladın!"), systemImage: "heart.slash.fill")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0xD63B40))
                Text(L10n.text("Bir can gitti, tekrar dene"))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x4A525C))
            case .escaped(let answer):
                Label(L10n.text("Kaçırdın!"), systemImage: "wind")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0xD9701A))
                Text(L10n.text("Doğrusu: %@", answer))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x4A525C))
            case .notSolved(let answer):
                Label(L10n.text("Bilemedin"), systemImage: "xmark.circle.fill")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0xD63B40))
                Text(L10n.text("Doğrusu: %@", answer))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x4A525C))
            case .boardLost:
                Label(kind == .search ? L10n.text("Süre doldu!") : L10n.text("Deneme hakkın bitti"), systemImage: "heart.slash.fill")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0xD63B40))
                Text(L10n.text("Kalanlara bir göz at"))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x4A525C))
            case .outOfShots(let answer):
                Label(L10n.text("Iskaladın!"), systemImage: "heart.slash.fill")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0xD9701A))
                Text(L10n.text("Doğrusu: %@", answer))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x4A525C))
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .gamePill(radius: 18)
    }
}

// MARK: - Sonuç

private struct GameResultCard: View {
    let model: WordGameModel
    let onReplay: () -> Void
    let onClose: () -> Void
    @State private var showBoard = false

    private var title: String {
        if model.kind.isTimed { return L10n.text("Süre doldu!") }
        if model.lives <= 0 { return L10n.text("Canların bitti!") }
        if model.correctCount == model.total, model.lives > 0 {
            return model.kind.isShooting ? L10n.text("Kusursuz atış!") : L10n.text("Kusursuz oyun!")
        }
        return L10n.text("Oyun bitti!")
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: -10) {
                ForEach(0..<3, id: \.self) { i in
                    Image(uiImage: GameArt.creature(i, dizzy: model.lives <= 0 && i == 1))
                        .resizable()
                        .scaledToFit()
                        .frame(width: i == 1 ? 74 : 58)
                        .offset(y: i == 1 ? -6 : 4)
                }
            }
            Text(title)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: 0x1D2230))
            if model.isNewBest, model.score > 0 {
                Label(L10n.text("Yeni rekor!"), systemImage: "trophy.fill")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0x8A5A00))
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Capsule().fill(Color(hex: 0xFFE89A)))
            }
            HStack(spacing: 10) {
                stat(value: "\(model.score)", caption: L10n.text("Puan"), tint: 0xFFF1C2)
                stat(value: "\(model.correctCount)/\(model.answeredCount)", caption: L10n.text("Doğru"), tint: 0xD9F3E1)
                stat(value: "\(model.best)", caption: L10n.text("Rekor"), tint: 0xE4DBFA)
            }
            VStack(spacing: 10) {
                if model.canRevive, RewardedAds.shared.isAvailable {
                    ReviveButton(model: model)
                }
                Button(action: onReplay) {
                    Label(L10n.text("Tekrar Oyna"), systemImage: "arrow.clockwise")
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0x3EAF58)))
                        .overlay(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(Color(hex: 0x2A8A40), lineWidth: 2)
                        }
                }
                .buttonStyle(PressableStyle())
                if model.leaderboardIdentity != nil {
                    leaderboardButton
                }
                Button(action: onClose) {
                    Text(L10n.text("Pratiğe Dön"))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: 0x1D2230))
                        .frame(maxWidth: .infinity, minHeight: 46)
                }
                .buttonStyle(PressableStyle())
            }
        }
        .padding(22)
        .frame(maxWidth: 420)
        .gamePill(radius: 28)
        .sheet(isPresented: $showBoard) {
            LeaderboardView(identity: model.leaderboardIdentity)
        }
    }

    /// Tabloya katıldıysa eklenen puanı, katılmadıysa daveti gösterir.
    private var leaderboardButton: some View {
        let submission = Leaderboard.shared.lastSubmission
        let caption: String
        if let submission, submission.joined, model.score > 0 {
            caption = L10n.text("+%@ puan haftalık tabloya eklendi", "\(submission.score)")
        } else {
            caption = L10n.text("Liderlik tablosunu gör")
        }
        return Button { showBoard = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "trophy.fill").foregroundStyle(Color(hex: 0xF5A623))
                Text(caption)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x1D2230))
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(hex: 0x6B7380))
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0xFFF4D6)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xF5C451), lineWidth: 1.5))
        }
        .buttonStyle(PressableStyle())
    }

    private func stat(value: String, caption: String, tint: UInt32) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: 0x1D2230))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(caption)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: 0x4A525C))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: tint)))
    }
}

/// "Reklam izle, +1 can": ödüllü reklam bitince 1 canla sıradaki sorudan devam edilir.
private struct ReviveButton: View {
    let model: WordGameModel
    @State private var failed = false
    private let ads = RewardedAds.shared

    var body: some View {
        Button {
            failed = false
            ads.present { earned in
                if earned { model.revive() } else { failed = true }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: ads.isReady ? "play.rectangle.fill" : "hourglass")
                    .font(.system(size: 18, weight: .bold))
                VStack(alignment: .leading, spacing: 0) {
                    Text(L10n.text("Reklam izle, +1 can"))
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                    Text(ads.isReady ? L10n.text("Kaldığın yerden devam et") : L10n.text("Reklam hazırlanıyor…"))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .opacity(0.85)
                }
                Spacer(minLength: 0)
                Image(systemName: "heart.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Color(hex: 0xFFD6DC))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0xF0435A)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(hex: 0xC42A3F), lineWidth: 2))
            .opacity(ads.isReady ? 1 : 0.6)
        }
        .buttonStyle(PressableStyle())
        .disabled(!ads.isReady || ads.isPresenting)
        .onAppear { ads.preload() }
        if failed {
            Text(L10n.text("Reklam tamamlanmadı, can verilmedi."))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(hex: 0xD63B40))
        }
    }
}

// MARK: - Stil

extension View {
    /// Oyun HUD'undaki beyaz, koyu kenarlı kartlar.
    func gamePill(radius: CGFloat) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Color.white)
                .shadow(color: .black.opacity(0.18), radius: 0, y: 3)
                .overlay {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(Color(hex: 0x1D2230), lineWidth: 2.5)
                }
        }
    }
}
