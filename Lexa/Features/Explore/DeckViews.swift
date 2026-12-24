import SwiftUI

// MARK: - Koleksiyon

struct CollectionView: View {
    let kind: CollectionKind
    let viewModel: ExploreViewModel
    @State private var selectedFilter: LevelFilter = .all

    var body: some View {
        let allWords = viewModel.words(in: kind)
        let filters = viewModel.levelFilters(for: allWords)
        let hasCustom = filters.contains { $0.filter == .custom }
        let activeFilter: LevelFilter = (selectedFilter == .custom && !hasCustom) ? .all : selectedFilter
        let words = activeFilter == .all ? allWords : allWords.filter(activeFilter.matches)

        ScrollView {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                PageHeader(title: kind.title, subtitle: kind == .known && !allWords.isEmpty
                           ? L10n.text("Listeden çıkardığın kelimeler tekrar karşına çıkabilir.")
                           : kind.subtitle)

                if !allWords.isEmpty {
                    LevelFilterBar(filters: filters, selection: $selectedFilter)
                }

                Text(L10n.wordCount(words.count))
                    .font(LexaFont.ui(14, weight: .semibold))
                    .foregroundStyle(LexaColor.ink2)

                if allWords.isEmpty {
                    EmptyStateCard(title: L10n.text("Henüz kelime yok"), message: kind.emptyMessage)
                } else if words.isEmpty {
                    EmptyStateCard(
                        title: L10n.text("%@ seviyesinde henüz kelime yok", activeFilter.title),
                        message: L10n.text("Diğer seviyelerdeki kelimelerini görmek için Tümü’nü seçebilirsin."),
                        actionTitle: L10n.text("Tümünü göster"),
                        action: { withAnimation(LexaMotion.base) { selectedFilter = .all } }
                    )
                } else {
                    LazyVStack(spacing: LexaSpacing.s) {
                        ForEach(words) { word in
                            HStack(spacing: LexaSpacing.m) {
                                // Üç listede de aynı: kelimeye dokununca ayrıntı ekranı açılır.
                                // Kaldır / kaydet butonu bağlantının dışında kalır (iç içe buton yok).
                                NavigationLink(value: ExploreRoute.word(word.id)) {
                                    HStack(spacing: LexaSpacing.s) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(word.term).font(LexaFont.display(22)).foregroundStyle(LexaColor.ink)
                                            Text(word.meaning).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
                                        }
                                        .multilineTextAlignment(.leading)
                                        Spacer(minLength: 0)
                                        LevelTag(level: word.level)
                                            .fixedSize()
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(LexaColor.ink2)
                                            .accessibilityHidden(true)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(PressableStyle())
                                .accessibilityHint(L10n.text("Ayrıntıları görmek için dokun"))
                                CircleIconButton(
                                    symbol: kind == .saved ? "bookmark" : "minus.circle",
                                    label: kind.removalLabel(for: word),
                                    isOn: kind == .saved
                                ) {
                                    withAnimation(LexaMotion.base) { viewModel.remove(word, from: kind) }
                                }
                            }
                            .lexaCard(padding: 14, radius: LexaRadius.tile)
                        }
                    }
                }
            }
            .padding(.horizontal, LexaSpacing.gutter)
            .padding(.vertical, LexaSpacing.s)
        }
        .lexaScreenBackground()
        .onChange(of: hasCustom) { _, present in
            if !present, selectedFilter == .custom {
                selectedFilter = .all
            }
        }
    }
}

private struct LevelFilterBar: View {
    let filters: [(filter: LevelFilter, count: Int)]
    @Binding var selection: LevelFilter

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: LexaSpacing.s) {
                ForEach(filters, id: \.filter.id) { item in
                    let isSelected = item.filter == selection
                    let isEmpty = item.filter != .all && item.count == 0
                    Button {
                        withAnimation(LexaMotion.fast) { selection = item.filter }
                    } label: {
                        HStack(spacing: 6) {
                            if item.filter != .all {
                                Circle()
                                    .fill(LexaColor.level(item.filter.level?.rawValue ?? ""))
                                    .frame(width: 6, height: 6)
                            }
                            Text(item.filter.title)
                                .font(LexaFont.ui(14, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(LexaColor.ink)
                            if item.filter == .all || item.count > 0 {
                                Text("\(item.count)")
                                    .font(LexaFont.ui(12, weight: .semibold))
                                    .foregroundStyle(isSelected ? LexaColor.accentInk : LexaColor.ink2)
                                    .contentTransition(.numericText())
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background {
                            Capsule()
                                .fill(isSelected
                                      ? (item.filter.level?.tint ?? LexaColor.accentSoft)
                                      : LexaColor.glass.opacity(0.55))
                        }
                        .overlay {
                            Capsule()
                                .strokeBorder(isSelected ? LexaColor.accent.opacity(0.65) : LexaColor.glass.opacity(0.85),
                                              lineWidth: isSelected ? 1.5 : 1)
                        }
                        .opacity(!isSelected && isEmpty ? 0.55 : 1)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                    .accessibilityLabel("\(item.filter.title), \(L10n.wordCount(item.count))")
                }
            }
            .padding(.horizontal, LexaSpacing.gutter)
            .padding(.vertical, 2)
        }
        .padding(.horizontal, -LexaSpacing.gutter)
    }
}

// MARK: - Kelime ayrıntısı

/// Kelimelerim / Öğreneceklerim / Bildiklerim listelerinden açılan kelime ayrıntısı.
/// Widget'ın gösterdiği her şeyi (kelime, telaffuz, anlam, seviye) ve kelime kartındaki
/// ek bilgileri (tür, örnek cümle, kullanım notu, eş anlamlılar) gösterir.
struct WordDetailView: View {
    let wordId: String
    let viewModel: ExploreViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                if let word = viewModel.word(id: wordId) {
                    PageHeader(title: L10n.text("Kelime Detayı"))
                    WordDetailCard(
                        word: word,
                        isSaved: viewModel.isSaved(word),
                        onSave: { viewModel.toggleSave(word) },
                        onSpeak: { viewModel.speak(word) }
                    )
                    DecisionButtons(status: viewModel.decision(for: word)) { decision in
                        withAnimation(LexaMotion.base) { viewModel.setDecision(decision, for: word) }
                    }
                } else {
                    PageHeader(title: L10n.text("Kelime Detayı"), subtitle: L10n.text("Bu kelime artık yok."))
                }
            }
            .padding(.horizontal, LexaSpacing.gutter)
            .padding(.top, LexaSpacing.s)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .lexaScreenBackground()
    }
}

struct WordDetailCard: View {
    let word: Word
    let isSaved: Bool
    let onSave: () -> Void
    let onSpeak: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(spacing: 0) {
                HStack(spacing: LexaSpacing.s) {
                    // Sınav etiketleri çoksa düğmeleri sıkıştırmak yerine kendi içinde kayar.
                    ScrollView(.horizontal) {
                        HStack(spacing: LexaSpacing.s) {
                            if word.level != nil || word.isCustom {
                                LevelTag(level: word.level)
                            }
                            ForEach(word.exams, id: \.self) { exam in
                                Text(exam.uppercased())
                                    .font(LexaFont.ui(12, weight: .semibold))
                                    .foregroundStyle(LexaColor.ink)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(LexaColor.glass.opacity(0.6)))
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                    .mask {
                        HStack(spacing: 0) {
                            Color.black
                            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 14)
                        }
                    }
                    WordShareButton(word: word)
                    CircleIconButton(symbol: "bookmark", label: isSaved ? L10n.text("Kelimelerim destesinden çıkar") : L10n.text("Kelimelerim destesine kaydet"), isOn: isSaved, action: onSave)
                }
                if let picture = word.picture {
                    WordPictureView(picture: picture, term: word.term)
                }
            }
            if let pos = word.pos, !pos.isEmpty {
                Text(L10n.text(pos)).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
            }
            Button(action: onSpeak) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(word.term)
                        .font(LexaFont.display(word.term.count > 10 ? 40 : 48))
                        .foregroundStyle(LexaColor.ink)
                        .multilineTextAlignment(.leading)
                        .minimumScaleFactor(0.6)
                        .lineLimit(2)
                    Image(systemName: "speaker.wave.2")
                        .font(.system(size: 15))
                        .foregroundStyle(LexaColor.ink2)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.text("%@, dinle", word.term))

            if let ipa = word.ipa, !ipa.isEmpty {
                Text(ipa).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
            }
            Text(word.meaning)
                .font(LexaFont.ui(20, weight: .semibold))
                .foregroundStyle(LexaColor.ink)
            if word.explanationMissing { ExplanationMissingNote() }

            if let example = word.example, !example.isEmpty {
                section(L10n.text("Örnek cümle")) {
                    Text("“\(example)”")
                        .font(LexaFont.displayItalic(19))
                        .foregroundStyle(LexaColor.ink)
                    if let tr = word.exampleTr, !tr.isEmpty {
                        Text(tr).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
                    }
                }
            }
            if let usage = word.usage, !usage.isEmpty {
                section(L10n.text("Kullanım notu")) {
                    Text(usage).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink)
                }
            }
            if !word.synonyms.isEmpty {
                section(L10n.text("Eş anlamlılar")) {
                    Text(word.synonyms.joined(separator: ", ")).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink)
                }
            }
            if !word.antonyms.isEmpty {
                section(L10n.text("Zıt anlamlılar")) {
                    Text(word.antonyms.joined(separator: ", ")).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lexaCard(padding: 20)
        .accessibilityElement(children: .contain)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased(with: AppLanguage.current.locale))
                .font(LexaFont.ui(12, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(LexaColor.accent)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, LexaSpacing.m)
    }
}

// MARK: - Yeni deste

struct NewDeckView: View {
    let viewModel: ExploreViewModel
    @State private var name = ""
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LexaSpacing.xl) {
                PageHeader(title: L10n.text("Yeni Deste Oluştur"), subtitle: L10n.text("Bir konu belirle ve kelime kartlarını bir araya getir."))
                FormField(label: L10n.text("Deste adı"), required: true) {
                    TextField(L10n.text("Örn. Fiiller"), text: $name)
                        .focused($focused)
                        .submitLabel(.done)
                        .onChange(of: name) { _, new in if new.count > 40 { name = String(new.prefix(40)) } }
                }
                Button(L10n.text("Desteyi Oluştur"), action: save)
                    .buttonStyle(.lexaPrimary)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, LexaSpacing.gutter)
            .padding(.vertical, LexaSpacing.s)
        }
        .lexaScreenBackground()
        .onAppear { focused = true }
    }

    private func save() {
        guard let id = viewModel.createDeck(named: name) else { return }
        viewModel.path.removeLast()
        viewModel.path.append(.deck(id))
    }
}

// MARK: - Deste detayı

struct DeckDetailView: View {
    let deckId: String
    let viewModel: ExploreViewModel
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                if let deck = viewModel.deck(deckId) {
                    let cards = viewModel.cards(of: deck)
                    PageHeader(title: deck.name, subtitle: cards.count == 1 ? L10n.text("flashcard.singular") : L10n.text("%@ kelime kartı", "\(cards.count)"))
                    if cards.isEmpty {
                        Text(L10n.text("Henüz kelime kartın yok"))
                            .font(LexaFont.ui(16)).foregroundStyle(LexaColor.ink2)
                            .frame(maxWidth: .infinity).padding(.vertical, 24)
                        NavigationLink(L10n.text("+ Kelime Kartı Ekle"), value: ExploreRoute.deckCard(deckId)).buttonStyle(.lexaPrimary)
                    } else {
                        VStack(spacing: LexaSpacing.s) {
                            NavigationLink(L10n.text("Kartlarla Çalış"), value: ExploreRoute.deckStudy(deckId)).buttonStyle(.lexaPrimary)
                            NavigationLink(L10n.text("+ Kelime Kartı Ekle"), value: ExploreRoute.deckCard(deckId)).buttonStyle(.lexaQuiet)
                        }
                        VStack(spacing: LexaSpacing.s) {
                            ForEach(cards) { word in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(word.term).font(LexaFont.display(22)).foregroundStyle(LexaColor.ink)
                                    Text(word.meaning).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .lexaCard(padding: 14, radius: LexaRadius.tile)
                            }
                        }
                    }
                    Button(L10n.text("Desteyi Sil"), role: .destructive) { confirmDelete = true }
                        .font(LexaFont.ui(15, weight: .semibold))
                        .foregroundStyle(LexaColor.danger)
                        .frame(maxWidth: .infinity)
                        .padding(.top, LexaSpacing.l)
                } else {
                    PageHeader(title: L10n.text("Deste"), subtitle: L10n.text("Bu deste artık yok."))
                }
            }
            .padding(.horizontal, LexaSpacing.gutter)
            .padding(.vertical, LexaSpacing.s)
        }
        .lexaScreenBackground()
        .confirmationDialog(L10n.text("Bu deste silinsin mi?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L10n.text("Sil"), role: .destructive) {
                viewModel.deleteDeck(deckId)
                viewModel.path.removeLast()
            }
        }
    }
}

// MARK: - Kart ekleme

struct DeckCardFormView: View {
    let deckId: String
    let viewModel: ExploreViewModel
    @State private var draft = CardDraft()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LexaSpacing.l) {
                PageHeader(title: L10n.text("Kelime Kartı Ekle"), subtitle: L10n.text("%@ destesine ekleniyor.", viewModel.deck(deckId)?.name ?? ""))
                FormField(label: L10n.text("Kelime"), required: true) {
                    TextField(L10n.text("Örn. run"), text: $draft.word)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                FormField(label: L10n.text("Türkçe anlamı"), required: true) {
                    TextField(L10n.text("Örn. koşmak"), text: $draft.meaning)
                }
                FormField(label: L10n.text("Kelime türü"), required: false) {
                    Picker(L10n.text("Kelime türü"), selection: $draft.pos) {
                        Text(L10n.text("Seçilmedi")).tag("")
                        ForEach(CardDraft.partsOfSpeech, id: \.self) { Text(L10n.text($0)).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .tint(LexaColor.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                FormField(label: L10n.text("Örnek cümle"), required: false) {
                    TextField(L10n.text("Kelimeyi bir cümlede kullan"), text: $draft.example, axis: .vertical).lineLimit(2...4)
                }
                FormField(label: L10n.text("Cümlenin Türkçesi"), required: false) {
                    TextField(L10n.text("Cümlenin Türkçe karşılığı"), text: $draft.exampleTr, axis: .vertical).lineLimit(2...4)
                }
                CardPreview(draft: draft)
                Button(L10n.text("Kartı Kaydet")) {
                    viewModel.addCard(to: deckId, draft: draft)
                    dismiss()
                }
                .buttonStyle(.lexaPrimary)
                .disabled(!draft.isReady)
            }
            .padding(.horizontal, LexaSpacing.gutter)
            .padding(.vertical, LexaSpacing.s)
        }
        .scrollDismissesKeyboard(.interactively)
        .lexaScreenBackground()
    }
}

struct FormField<Content: View>: View {
    let label: String
    let required: Bool
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(LexaFont.ui(15, weight: .semibold)).foregroundStyle(LexaColor.ink)
                Spacer()
                Text(required ? L10n.text("Zorunlu") : L10n.text("İsteğe bağlı")).font(LexaFont.ui(12)).foregroundStyle(LexaColor.ink2)
            }
            content
                .font(LexaFont.ui(16))
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(minHeight: 50)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LexaColor.glass.opacity(0.6)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(LexaColor.glass.opacity(0.9)))
        }
    }
}

private struct CardPreview: View {
    let draft: CardDraft

    var body: some View {
        VStack(alignment: .leading, spacing: LexaSpacing.s) {
            SectionTitle(L10n.text("Kart ön izlemesi"))
            VStack(alignment: .leading, spacing: 4) {
                if !draft.pos.isEmpty {
                    Text(L10n.text(draft.pos.lowercased(with: Locale(identifier: "tr")))).font(LexaFont.ui(14)).foregroundStyle(LexaColor.ink2)
                }
                Text(draft.word.isEmpty ? L10n.text("Kelime") : draft.word)
                    .font(LexaFont.display(32))
                    .foregroundStyle(draft.word.isEmpty ? LexaColor.ink2.opacity(0.6) : LexaColor.ink)
                Text(draft.meaning.isEmpty ? L10n.text("Türkçe anlamı") : draft.meaning)
                    .font(LexaFont.ui(17, weight: .semibold))
                    .foregroundStyle(draft.meaning.isEmpty ? LexaColor.ink2.opacity(0.6) : LexaColor.ink)
                if !draft.example.isEmpty {
                    Text("“\(draft.example)”").font(LexaFont.displayItalic(17)).foregroundStyle(LexaColor.ink).padding(.top, 6)
                }
                if !draft.exampleTr.isEmpty {
                    Text(draft.exampleTr).font(LexaFont.ui(14)).foregroundStyle(LexaColor.ink2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lexaCard()
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Kartlarla çalış

struct DeckStudyView: View {
    let deckId: String
    let viewModel: ExploreViewModel
    @State private var index = 0
    @State private var showBack = false

    var body: some View {
        let cards = viewModel.deck(deckId).map(viewModel.cards(of:)) ?? []
        VStack(alignment: .leading, spacing: LexaSpacing.l) {
            PageHeader(title: viewModel.deck(deckId)?.name ?? L10n.text("Kartlarla Çalış"), subtitle: cards.isEmpty ? L10n.text("0 kelime kartı") : "\(index + 1) / \(cards.count)")
            if cards.indices.contains(index) {
                FlipCard(word: cards[index], showBack: showBack)
                    .onTapGesture {
                        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { showBack.toggle() }
                    }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(L10n.text("Çevirmek için dokun"))
                HStack(spacing: LexaSpacing.m) {
                    Button(L10n.text("Önceki")) { step(-1) }.buttonStyle(.lexaSecondary).disabled(index == 0)
                    Button(L10n.text("Sonraki")) { step(1) }.buttonStyle(.lexaPrimary).disabled(index >= cards.count - 1)
                }
            }
            Spacer()
        }
        .padding(.horizontal, LexaSpacing.gutter)
        .padding(.vertical, LexaSpacing.s)
        .lexaScreenBackground()
    }

    private func step(_ delta: Int) {
        showBack = false
        withAnimation(LexaMotion.base) { index += delta }
    }
}

struct FlipCard: View {
    let word: Word
    let showBack: Bool

    var body: some View {
        ZStack {
            face {
                VStack(spacing: LexaSpacing.m) {
                    if let pos = word.pos { Text(L10n.text(pos)).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2) }
                    Text(word.term).font(LexaFont.display(44)).foregroundStyle(LexaColor.ink).multilineTextAlignment(.center)
                    Label(L10n.text("Çevirmek için dokun"), systemImage: "arrow.triangle.2.circlepath")
                        .font(LexaFont.ui(13)).foregroundStyle(LexaColor.ink2)
                }
            }
            .opacity(showBack ? 0 : 1)

            face {
                VStack(spacing: LexaSpacing.m) {
                    Text(word.meaning).font(LexaFont.ui(26, weight: .semibold)).foregroundStyle(LexaColor.ink)
                    if let ex = word.example { Text(ex).font(LexaFont.displayItalic(18)).foregroundStyle(LexaColor.ink) }
                    if let tr = word.exampleTr { Text(tr).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2) }
                }
                .multilineTextAlignment(.center)
            }
            .rotation3DEffect(.degrees(180), axis: (0, 1, 0))
            .opacity(showBack ? 1 : 0)
        }
        .rotation3DEffect(.degrees(showBack ? 180 : 0), axis: (0, 1, 0), perspective: 0.5)
    }

    private func face<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        content()
            .padding(24)
            .frame(maxWidth: .infinity, minHeight: 320)
            .lexaCard(radius: 26)
    }
}
