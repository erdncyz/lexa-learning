import SwiftUI

/// Liderlik tablosunun paylaşılan görseli: LEXA markası, oyuncunun sırası, ilk üç ve indirme çağrısı.
enum LeaderboardShare {
    /// App Store sayfası. Ülke kodu yok: bağlantıyı açan kişi kendi ülkesinin mağazasına gider.
    static let link = URL(string: "https://apps.apple.com/app/id6836081576")!

    struct Content {
        let period: Leaderboard.Period
        let top: [Leaderboard.Entry]
        let mine: (entry: Leaderboard.Entry, rank: Int)?
    }

    @MainActor
    static func image(_ content: Content) -> Image? {
        let renderer = ImageRenderer(content: ShareCard(content: content).environment(\.colorScheme, .light))
        renderer.scale = 3
        guard let ui = renderer.uiImage else { return nil }
        #if DEBUG
        try? ui.pngData()?.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("lexa-share.png"))
        #endif
        return Image(uiImage: ui)
    }

    static func message(_ content: Content) -> String {
        let place = content.period == .week ? L10n.text("bu haftaki") : L10n.text("tüm zamanlar")
        if let mine = content.mine {
            return L10n.text("LEXA kelime oyunlarında %@ liderlik tablosunda %@. sıradayım (%@ puan)! Sen de oyna, beni geç: %@",
                             place, "\(mine.rank)", "\(mine.entry.score)", link.absoluteString)
        }
        return L10n.text("LEXA ile oyun oynayarak İngilizce kelime öğren, liderlik tablosuna gir: %@", link.absoluteString)
    }
}

private struct ShareCard: View {
    let content: LeaderboardShare.Content

    private let ink = Color(hex: 0x13212B)
    private let teal = Color(hex: 0x16585E)

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(spacing: 18) {
                hero
                podiumList
            }
            .padding(22)
            footer
        }
        .frame(width: 360)
        .background(
            LinearGradient(colors: [Color(hex: 0xFFF7E6), Color(hex: 0xEAF4F1)], startPoint: .top, endPoint: .bottom)
        )
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image("LexaLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text("LEXA")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(content.period == .week ? L10n.text("Haftalık Liderlik Tablosu") : L10n.text("Tüm Zamanlar Liderlik Tablosu"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            Spacer(minLength: 0)
            Image(systemName: "trophy.fill")
                .font(.system(size: 26))
                .foregroundStyle(Color(hex: 0xFFD866))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(teal)
    }

    @ViewBuilder
    private var hero: some View {
        if let mine = content.mine {
            VStack(spacing: 6) {
                AvatarBadge(avatar: ProfileAvatar.find(mine.entry.avatar), initial: String(mine.entry.name.prefix(1)).uppercased(), size: 68)
                Text(mine.entry.name)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(ink)
                Text(L10n.text("%@. sıradayım", "\(mine.rank)"))
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(teal)
                Text(L10n.text("%@ puan", mine.entry.score.formatted()))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ink.opacity(0.7))
            }
        } else {
            Text(L10n.text("Bu haftanın liderleri"))
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundStyle(teal)
        }
    }

    private var podiumList: some View {
        VStack(spacing: 8) {
            ForEach(Array(content.top.prefix(3).enumerated()), id: \.element.id) { index, entry in
                HStack(spacing: 10) {
                    Text(["🥇", "🥈", "🥉"][index]).font(.system(size: 22))
                    AvatarBadge(avatar: ProfileAvatar.find(entry.avatar), initial: String(entry.name.prefix(1)).uppercased(), size: 30)
                    Text(entry.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(ink)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(entry.score.formatted())
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(teal)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.85)))
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 4) {
            Text(L10n.text("Oyun oynayarak kelime öğren!"))
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.white)
            Label(L10n.text("App Store'dan LEXA'yı indir"), systemImage: "apple.logo")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(hex: 0xFFD866))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(teal)
    }
}
