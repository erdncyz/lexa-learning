import SwiftUI
import TipKit

struct ExploreView: View {
    @State private var viewModel: ExploreViewModel
    @FocusState private var searchFocused: Bool

    init(app: AppState) {
        _viewModel = State(initialValue: ExploreViewModel(app: app))
    }

    var body: some View {
        NavigationStack(path: $viewModel.path) {
            ScrollView {
                VStack(alignment: .leading, spacing: LexaSpacing.xl) {
                    ScreenTitle(title: L10n.text("Keşfet"), lead: L10n.text("Kelimeleri keşfet, öğrendiklerini biriktir."))
                    SearchField(text: $viewModel.query, isFocused: $searchFocused, onClear: viewModel.clearSearch)
                    TipView(LexaTip.searchWords, arrowEdge: .top)

                    if viewModel.isSearching {
                        SearchResultsSection(viewModel: viewModel)
                    } else {
                        CollectionsSection(viewModel: viewModel)
                        DecksSection(viewModel: viewModel)
                        if !searchFocused { LexaBanner(placement: .explore) }
                    }
                }
                .padding(.horizontal, LexaSpacing.gutter)
                .padding(.top, LexaSpacing.s)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .lexaScreenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ExploreRoute.self) { route in
                destination(for: route)
                    .toolbar(.hidden, for: .navigationBar)
            }
            .onChange(of: viewModel.lang) { _, _ in viewModel.refreshSearch() }
            .onChange(of: viewModel.wordsVersion) { _, _ in viewModel.refreshSearch() }
            .onChange(of: viewModel.app.wordToOpen, initial: true) { _, id in
                guard let id else { return }
                viewModel.app.wordToOpen = nil
                searchFocused = false
                viewModel.path = [.word(id)]
            }
        }
    }

    @ViewBuilder
    private func destination(for route: ExploreRoute) -> some View {
        switch route {
        case .collection(let kind): CollectionView(kind: kind, viewModel: viewModel)
        case .word(let id): WordDetailView(wordId: id, viewModel: viewModel)
        case .newDeck: NewDeckView(viewModel: viewModel)
        case .deck(let id): DeckDetailView(deckId: id, viewModel: viewModel)
        case .deckCard(let id): DeckCardFormView(deckId: id, viewModel: viewModel)
        case .deckStudy(let id): DeckStudyView(deckId: id, viewModel: viewModel)
        }
    }
}

// MARK: - Bileşenler

struct SearchField: View {
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(LexaColor.ink2)
            TextField(L10n.text("Kelime ara"), text: $text)
                .font(LexaFont.ui(16))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused(isFocused)
            if !text.isEmpty {
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(LexaColor.ink2)
                }
                .accessibilityLabel(L10n.text("Aramayı temizle"))
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LexaColor.glass.opacity(0.55)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(LexaColor.glass.opacity(0.85)))
    }
}

private struct SearchResultsSection: View {
    let viewModel: ExploreViewModel

    var body: some View {
        LazyVStack(alignment: .leading, spacing: LexaSpacing.m) {
            if !viewModel.localResults.isEmpty || isRemoteFound {
                SectionTitle(L10n.text("Arama sonuçları"))
            }
            ForEach(viewModel.localResults) { word in
                SearchHitRow(word: word, isSaved: viewModel.isSaved(word), source: nil,
                             onSave: { viewModel.toggleSave(word) }, onSpeak: { viewModel.speak(word) })
            }
            switch viewModel.remote {
            case .idle:
                if viewModel.localResults.isEmpty {
                    SearchEmpty(title: L10n.text("Kelime bulunamadı"), message: L10n.text("En az iki harf yazarak ara."))
                }
            case .loading:
                HStack(spacing: 10) {
                    ProgressView()
                    Text(L10n.text("Sözlükte aranıyor…")).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            case .found(let word):
                SearchHitRow(word: word, isSaved: viewModel.isSaved(word), source: L10n.text("Çevrim içi sözlük"),
                             onSave: { viewModel.toggleSave(word) }, onSpeak: { viewModel.speak(word) })
            case .failed(let message):
                if viewModel.localResults.isEmpty {
                    SearchEmpty(title: L10n.text("Kelime bulunamadı"), message: message)
                }
            }
        }
        .animation(LexaMotion.base, value: viewModel.remote)
    }

    private var isRemoteFound: Bool {
        if case .found = viewModel.remote { return true }
        return false
    }
}

struct SearchHitRow: View {
    let word: Word
    let isSaved: Bool
    let source: String?
    let onSave: () -> Void
    let onSpeak: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: LexaSpacing.m) {
            VStack(alignment: .leading, spacing: 3) {
                Button(action: onSpeak) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(word.term).font(LexaFont.display(24)).foregroundStyle(LexaColor.ink)
                        if let ipa = word.ipa {
                            Text(ipa).font(LexaFont.ui(14)).foregroundStyle(LexaColor.ink2)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.text("%@, dinle", word.term))
                Text(word.meaning).font(LexaFont.ui(16, weight: .semibold)).foregroundStyle(LexaColor.ink)
                if let pos = word.pos {
                    Text(L10n.text(pos)).font(LexaFont.ui(13)).foregroundStyle(LexaColor.ink2)
                }
                if let example = word.example {
                    Text("“\(example)”").font(LexaFont.displayItalic(16)).foregroundStyle(LexaColor.ink2).padding(.top, 4)
                }
                if let source {
                    Text(source).font(LexaFont.ui(11, weight: .semibold)).foregroundStyle(LexaColor.accent).padding(.top, 4)
                }
            }
            Spacer(minLength: 0)
            CircleIconButton(symbol: "bookmark", label: isSaved ? L10n.text("%@ kelimesini Kelimelerim’den çıkar", word.term) : L10n.text("%@ kelimesini Kelimelerim’e kaydet", word.term), isOn: isSaved) {
                if !isSaved { LexaTip.searchWords.invalidate(reason: .actionPerformed) }
                onSave()
            }
        }
        .lexaCard(padding: 16, radius: LexaRadius.tile)
    }
}

private struct SearchEmpty: View {
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 22)).foregroundStyle(LexaColor.ink2)
            Text(title).font(LexaFont.ui(17, weight: .semibold)).foregroundStyle(LexaColor.ink)
            Text(message).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}

private struct CollectionsSection: View {
    let viewModel: ExploreViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: LexaSpacing.m) {
            SectionTitle(L10n.text("Koleksiyonlarım")) {
                HStack(spacing: 5) {
                    Text(viewModel.lang.flag)
                    Text(viewModel.lang.name)
                        .font(LexaFont.ui(13, weight: .semibold))
                        .foregroundStyle(LexaColor.ink2)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(LexaColor.glass.opacity(0.6)))
            }
            VStack(spacing: LexaSpacing.s) {
                CollectionTile(kind: .saved, count: viewModel.words(in: .saved).count, symbol: "bookmark", tint: LexaColor.lavender)
                CollectionTile(kind: .toLearn, count: viewModel.words(in: .toLearn).count, symbol: "book", tint: LexaColor.peach)
                CollectionTile(kind: .known, count: viewModel.words(in: .known).count, symbol: "checkmark.circle", tint: LexaColor.mint)
            }
        }
    }
}

private struct CollectionTile: View {
    let kind: CollectionKind
    let count: Int
    let symbol: String
    let tint: Color

    var body: some View {
        NavigationLink(value: ExploreRoute.collection(kind)) {
            HStack(spacing: LexaSpacing.m) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(LexaColor.accentInk)
                    .frame(width: 42, height: 42)
                    .background(RoundedRectangle(cornerRadius: 14).fill(tint))
                VStack(alignment: .leading, spacing: 3) {
                    Text(kind.title).font(LexaFont.ui(17, weight: .semibold)).foregroundStyle(LexaColor.ink)
                    Text(kind.subtitle).font(LexaFont.ui(13)).foregroundStyle(LexaColor.ink2)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text("\(count)")
                    .font(LexaFont.display(24))
                    .foregroundStyle(LexaColor.ink)
                    .contentTransition(.numericText())
                    .fixedSize()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(LexaColor.ink2)
            }
            .multilineTextAlignment(.leading)
            .lexaCard(padding: 14, radius: LexaRadius.tile, tint: tint)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(kind.title + ", " + L10n.wordCount(count))
    }
}

private struct DecksSection: View {
    let viewModel: ExploreViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: LexaSpacing.m) {
            SectionTitle(L10n.text("Destelerim")) {
                NavigationLink(L10n.text("+ Yeni deste"), value: ExploreRoute.newDeck)
                    .font(LexaFont.ui(15, weight: .semibold))
                    .foregroundStyle(LexaColor.ink)
            }
            if viewModel.decks.isEmpty {
                VStack(alignment: .leading, spacing: LexaSpacing.s) {
                    Text(L10n.text("Henüz bir desten yok")).font(LexaFont.ui(18, weight: .semibold)).foregroundStyle(LexaColor.ink)
                    Text(L10n.text("Kelimelerini konularına göre grupla ve flashcard'larla çalış.")).font(LexaFont.ui(15)).foregroundStyle(LexaColor.ink2)
                    NavigationLink(L10n.text("İlk desteni oluştur"), value: ExploreRoute.newDeck)
                        .buttonStyle(.lexaPrimary)
                        .padding(.top, LexaSpacing.s)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .lexaCard()
            } else {
                VStack(spacing: LexaSpacing.s) {
                    ForEach(viewModel.decks) { deck in
                        NavigationLink(value: ExploreRoute.deck(deck.id)) {
                            HStack(spacing: LexaSpacing.m) {
                                Image(systemName: "square.stack.3d.up")
                                    .foregroundStyle(LexaColor.accent)
                                    .frame(width: 38, height: 38)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(LexaColor.glass.opacity(0.8)))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(deck.name).font(LexaFont.ui(16, weight: .semibold)).foregroundStyle(LexaColor.ink)
                                    Text(L10n.wordCount(deck.wordIds.count)).font(LexaFont.ui(13)).foregroundStyle(LexaColor.ink2)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(LexaColor.ink2)
                            }
                            .lexaCard(padding: 12, radius: LexaRadius.tile)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
        }
    }
}

#Preview {
    ExploreView(app: .preview)
}
