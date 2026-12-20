import SwiftUI

/// Oyun sekmesinin üstündeki tablo kartı: bu haftaki puan ve sıra.
struct LeaderboardCard: View {
    let identity: Leaderboard.Identity?
    let action: () -> Void
    @State private var mine: (score: Int, rank: Int)?
    private let board = Leaderboard.shared

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(LinearGradient(colors: [Color(hex: 0xFFD866), Color(hex: 0xF5A623)], startPoint: .top, endPoint: .bottom))
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.text("Haftalık Liderlik Tablosu"))
                        .font(LexaFont.ui(17, weight: .semibold))
                        .foregroundStyle(LexaColor.ink)
                    Text(subtitle)
                        .font(LexaFont.ui(14))
                        .foregroundStyle(LexaColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(LexaColor.ink2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lexaCard(padding: 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .task(id: board.lastSubmission?.score) { await load() }
    }

    private var subtitle: String {
        if let mine {
            return L10n.text("Bu hafta %@ puan · %@. sıradasın", "\(mine.score)", "\(mine.rank)")
        }
        guard let identity else { return L10n.text("Puanlarını diğer oyuncularla karşılaştır") }
        let local = board.localScore(.week, uid: identity.uid)
        if !board.isJoined(identity.uid), local > 0 {
            return L10n.text("Bu hafta %@ puan topladın. Tabloya katıl!", "\(local)")
        }
        return L10n.text("Puanlarını diğer oyuncularla karşılaştır")
    }

    private func load() async {
        guard let identity, board.isJoined(identity.uid) else { mine = nil; return }
        if let result = try? await board.mine(.week, identity: identity) {
            mine = (result.entry.score, result.rank)
        }
    }
}

/// Liderlik tablosu: bu hafta / tüm zamanlar, ilk üç kürsüde, kendi sıran altta.
struct LeaderboardView: View {
    let identity: Leaderboard.Identity?
    @Environment(\.dismiss) private var dismiss
    @State private var period: Leaderboard.Period = .week
    @State private var entries: [Leaderboard.Entry] = []
    @State private var mine: (entry: Leaderboard.Entry, rank: Int)?
    @State private var state: LoadState = .loading
    @State private var joined = false
    @State private var working = false
    @State private var confirmLeave = false
    @State private var shareImage: Image?
    private let board = Leaderboard.shared

    enum LoadState: Equatable { case loading, loaded, failed }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: LexaSpacing.l) {
                    SegmentedTabs(options: Leaderboard.Period.allCases.map { ($0, $0.title) }, selection: $period)
                    if period == .week {
                        TimelineView(.periodic(from: .now, by: 60)) { context in
                            Label(L10n.text("Yeni hafta: %@", resetText(now: context.date)), systemImage: "clock")
                                .font(LexaFont.ui(13, weight: .medium))
                                .foregroundStyle(LexaColor.ink2)
                        }
                    }
                    if identity == nil {
                        // Tablo yalnız giriş yapanlara açık (Firestore kuralı).
                        guestCard
                    } else {
                        if !joined { joinCard }
                        content
                    }
                }
                .padding(.horizontal, LexaSpacing.gutter)
                .padding(.vertical, LexaSpacing.l)
            }
            .safeAreaInset(edge: .bottom) {
                if let mine, joined, !entries.contains(where: { $0.id == mine.entry.id }) {
                    LeaderRow(rank: mine.rank, entry: mine.entry, isMe: true)
                        .padding(.horizontal, LexaSpacing.gutter)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial)
                }
            }
            .background(LexaColor.bg.ignoresSafeArea())
            .navigationTitle(L10n.text("Liderlik Tablosu"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.text("Kapat")) { dismiss() }
                }
                if let shareImage, state == .loaded, !entries.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: shareImage,
                                  message: Text(LeaderboardShare.message(shareContent)),
                                  preview: SharePreview(L10n.text("LEXA Liderlik Tablosu"), image: shareImage)) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel(L10n.text("Tabloyu paylaş"))
                    }
                }
                if joined {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button(L10n.text("Tablodan çık"), systemImage: "person.crop.circle.badge.xmark", role: .destructive) { confirmLeave = true }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel(L10n.text("Seçenekler"))
                    }
                }
            }
            .confirmationDialog(L10n.text("Tablodan çıkılsın mı?"), isPresented: $confirmLeave, titleVisibility: .visible) {
                Button(L10n.text("Tablodan çık"), role: .destructive) { Task { await leave() } }
                Button(L10n.text("Vazgeç"), role: .cancel) {}
            } message: {
                Text(L10n.text("Adın ve puanların tablodan silinir. İstediğin zaman yeniden katılabilirsin."))
            }
            .task(id: period) { await load() }
            .onChange(of: state) { _, value in
                shareImage = value == .loaded && !entries.isEmpty ? LeaderboardShare.image(shareContent) : nil
            }
            .refreshable { await load() }
        }
        .onAppear { joined = identity.map { board.isJoined($0.uid) } ?? false }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading where entries.isEmpty:
            ProgressView().padding(.top, 40)
        case .failed:
            VStack(spacing: 10) {
                Image(systemName: "wifi.exclamationmark").font(.system(size: 30)).foregroundStyle(LexaColor.ink2)
                Text(L10n.text("Tablo yüklenemedi. İnternetini kontrol edip tekrar dene."))
                    .font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2).multilineTextAlignment(.center)
                Button(L10n.text("Tekrar dene")) { Task { await load() } }
                    .buttonStyle(.lexaPrimary)
            }
            .padding(.top, 30)
        default:
            if entries.isEmpty {
                VStack(spacing: 8) {
                    Text("🏆").font(.system(size: 44))
                    Text(L10n.text("Henüz kimse puan almadı. İlk sen ol!"))
                        .font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2).multilineTextAlignment(.center)
                }
                .padding(.top, 30)
            } else {
                Podium(entries: Array(entries.prefix(3)), myId: myId)
                VStack(spacing: 8) {
                    ForEach(Array(entries.enumerated()).dropFirst(3), id: \.element.id) { index, entry in
                        LeaderRow(rank: index + 1, entry: entry, isMe: entry.id == myId)
                    }
                }
            }
        }
    }

    private var myId: String? { joined ? identity?.uid : nil }

    private var guestCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(L10n.text("Tabloya bağlanılamadı"), systemImage: "wifi.exclamationmark")
                .font(LexaFont.ui(16, weight: .semibold))
                .foregroundStyle(LexaColor.ink)
            Text(L10n.text("İnternetini kontrol edip tabloyu yeniden aç."))
                .font(LexaFont.ui(14))
                .foregroundStyle(LexaColor.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lexaCard(padding: 16)
    }

    private var joinCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.text("Tabloya katıl"))
                .font(LexaFont.ui(17, weight: .semibold))
                .foregroundStyle(LexaColor.ink)
            Text(L10n.text("Katılınca adın, avatarın ve oyun puanların diğer Lexa oyuncularına görünür. İstediğin zaman çıkabilirsin."))
                .font(LexaFont.ui(14))
                .foregroundStyle(LexaColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
            if let identity, board.localScore(.week, uid: identity.uid) > 0 {
                Text(L10n.text("Bu haftaki %@ puanın da eklenecek.", "\(board.localScore(.week, uid: identity.uid))"))
                    .font(LexaFont.ui(14, weight: .semibold))
                    .foregroundStyle(LexaColor.accent)
            }
            Button {
                Task { await join() }
            } label: {
                if working { ProgressView().tint(LexaColor.onAccent) } else { Text(L10n.text("Tabloya katıl")) }
            }
            .buttonStyle(.lexaPrimary)
            .disabled(working)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lexaCard(padding: 16)
    }

    private func resetText(now: Date) -> String {
        let seconds = max(0, Int(Leaderboard.nextReset(after: now).timeIntervalSince(now)))
        let days = seconds / 86400, hours = (seconds % 86400) / 3600, minutes = (seconds % 3600) / 60
        if days > 0 { return L10n.text("%@g %@s", "\(days)", "\(hours)") }
        return L10n.text("%@s %@dk", "\(hours)", "\(minutes)")
    }

    private var shareContent: LeaderboardShare.Content {
        LeaderboardShare.Content(period: period, top: entries, mine: joined ? mine : nil)
    }

    private func load() async {
        guard identity != nil else { return }
        state = .loading
        #if DEBUG
        // QA: `-lexaBoardSample YES` tabloyu Firestore'a yazmadan örnek 50 oyuncuyla doldurur.
        if UserDefaults.standard.bool(forKey: "lexaBoardSample"), let identity {
            let sample = Self.sampleBoard(identity, period: period)
            entries = sample.entries
            mine = sample.mine
            joined = true
            state = .loaded
            return
        }
        #endif
        state = .loading
        do {
            guard let identity else { return }
            async let top = board.top(period, identity: identity)
            mine = try await board.mine(period, identity: identity)
            joined = board.isJoined(identity.uid)
            entries = try await top
            state = .loaded
        } catch {
            state = .failed
        }
    }

    #if DEBUG
    private static func sampleBoard(_ identity: Leaderboard.Identity, period: Leaderboard.Period) -> (entries: [Leaderboard.Entry], mine: (entry: Leaderboard.Entry, rank: Int)?) {
        let names = ["Zeynep", "Mert K.", "Elif", "Can", "Ayşe Nur", "Burak", "Selin", "Emre", "Deniz", "Ece",
                     "Kaan", "Melis", "Ozan", "Defne", "Arda", "İrem", "Berk", "Nehir", "Yusuf", "Lara"]
        let avatars: [String?] = ["fox", "owl", nil, "panda", "unicorn", "dino", nil, "cat", "whale", "rabbit",
                                  "robot", nil, "penguin", "koala", "octopus", "lion", nil, "bee", "tiger", "dolphin"]
        let top = period == .week ? 7840 : 48210
        let entries = (0..<50).map { i in
            Leaderboard.Entry(id: "sample-\(i)", name: names[i % names.count] + (i >= names.count ? " \(i / names.count + 1)" : ""),
                              avatar: avatars[i % avatars.count], score: max(25, top - i * i * 3 - i * 95))
        }
        let me = Leaderboard.Entry(id: identity.uid, name: identity.name, avatar: identity.avatar, score: 625)
        return (entries, (me, period == .week ? 63 : 214))
    }
    #endif

    private func join() async {
        guard let identity else { return }
        working = true
        defer { working = false }
        do {
            try await board.join(identity)
            joined = true
            await load()
        } catch {
            state = .failed
        }
    }

    private func leave() async {
        guard let identity else { return }
        working = true
        defer { working = false }
        do {
            try await board.leave(identity)
            joined = false
            mine = nil
            await load()
        } catch {
            state = .failed
        }
    }
}

/// İlk üç: ortada birinci, yanlarda ikinci ve üçüncü.
private struct Podium: View {
    let entries: [Leaderboard.Entry]
    let myId: String?

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            ForEach([1, 0, 2], id: \.self) { index in
                if entries.indices.contains(index) {
                    column(rank: index + 1, entry: entries[index])
                } else {
                    Color.clear.frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.top, 8)
    }

    private func column(rank: Int, entry: Leaderboard.Entry) -> some View {
        let colors: [UInt32] = [0xF5B82E, 0xAEB8C4, 0xD08A4E]
        let heights: [CGFloat] = [96, 72, 56]
        return VStack(spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                AvatarBadge(avatar: ProfileAvatar.find(entry.avatar), initial: String(entry.name.prefix(1)).uppercased(), size: rank == 1 ? 64 : 52)
                    .overlay(Circle().strokeBorder(Color(hex: colors[rank - 1]), lineWidth: 3))
                Text("\(rank)")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color(hex: colors[rank - 1])))
                    .offset(x: 4, y: 4)
            }
            Text(entry.name)
                .font(LexaFont.ui(14, weight: .semibold))
                .foregroundStyle(LexaColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if entry.id == myId {
                Text(L10n.text("Sen"))
                    .font(LexaFont.ui(11, weight: .bold))
                    .foregroundStyle(LexaColor.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(LexaColor.accentSoft))
            }
            Text("\(entry.score)")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(LexaColor.accent)
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: colors[rank - 1]).opacity(0.55), Color(hex: colors[rank - 1]).opacity(0.25)], startPoint: .top, endPoint: .bottom))
                .frame(height: heights[rank - 1])
                .overlay(alignment: .top) {
                    Image(systemName: rank == 1 ? "crown.fill" : "medal.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Color(hex: colors[rank - 1]))
                        .padding(.top, 10)
                }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("%@. %@, %@ puan", "\(rank)", entry.name, "\(entry.score)"))
    }
}

private struct LeaderRow: View {
    let rank: Int
    let entry: Leaderboard.Entry
    let isMe: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text("\(rank)")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(LexaColor.ink2)
                .frame(minWidth: 28)
            AvatarBadge(avatar: ProfileAvatar.find(entry.avatar), initial: String(entry.name.prefix(1)).uppercased(), size: 36)
            Text(isMe ? L10n.text("%@ (sen)", entry.name) : entry.name)
                .font(LexaFont.ui(15, weight: isMe ? .semibold : .regular))
                .foregroundStyle(LexaColor.ink)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text("\(entry.score)")
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(LexaColor.accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(isMe ? LexaColor.accentSoft : LexaColor.surface))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(isMe ? LexaColor.accent.opacity(0.4) : LexaColor.line.opacity(0.5), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}
