import SwiftUI

/// Kelimeyi anlatan fotoğraf. Yüklenirken pastel bir zemin yer tutar; fotoğraf gelmezse (ör. internet yokken) alan kapanır.
/// Kapalıyken yer kaplamasın diye üstündeki satırla aralıksız bir yığına konur; çevresindeki boşluğu kendisi verir.
struct WordPictureView: View {
    let picture: WordPicture
    let term: String

    @Environment(\.scenePhase) private var scenePhase
    @State private var photo: UIImage?
    /// `photo`nun ait olduğu adres: kart başka kelimeye geçince eski fotoğraf kalmaz.
    @State private var shown: String?
    @State private var failed = false

    var body: some View {
        // İçi boşalsa da kendisi yerinde kalır; uygulamaya dönüldüğünde fotoğrafı yeniden dener.
        ZStack {
            if !failed {
                PictureBanner {
                    ZStack {
                        PictureBackdrop(term: term)
                        if let photo {
                            PhotoView(image: photo).transition(.opacity)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: LexaRadius.control, style: .continuous))
                    // Kırpma yalnızca görüntüyü keser: taşan süs daireleri ve fotoğraflar üstteki düğmelerin dokunuşunu almasın.
                    .allowsHitTesting(false)
                    .contentShape(.accessibility, Rectangle())
                    .accessibilityElement()
                    .accessibilityLabel(L10n.text("%@ kelimesini anlatan resim", term))
                    .accessibilityAddTraits(.isImage)
                    .overlay(alignment: .bottomTrailing) {
                        if photo != nil { PhotoCredit(picture: picture) }
                    }
                }
                .padding(.top, 10)
                .padding(.bottom, 4)
            }
        }
        .task(id: picture.photo) {
            if shown != picture.photo {
                shown = picture.photo
                photo = nil
                failed = false
            }
            if photo == nil { await load() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, failed { Task { await load() } }
        }
    }

    private func load() async {
        guard let url = picture.photoURL else {
            failed = true
            return
        }
        if let ready = WordPhotoLoader.cached(url) {
            photo = ready
            failed = false
            return
        }
        let image = await WordPhotoLoader.image(at: url)
        guard !Task.isCancelled, shown == picture.photo else { return }
        withAnimation(LexaMotion.base) {
            photo = image
            failed = image == nil
        }
    }
}

/// Genişliğin tamamını kaplar; yükseklik genişliğe göre büyür ama iPad'de kartı doldurmaz.
private struct PictureBanner: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 180)).width
        return CGSize(width: width, height: min(width * 0.55, 280).rounded())
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews { view.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}

/// Pastel zemin; rengi kelimeye göre değişir ama aynı kelimede hep aynıdır.
private struct PictureBackdrop: View {
    let term: String

    private static let tones: [(Color, Color)] = [
        (LexaColor.mint, LexaColor.blue), (LexaColor.lavender, LexaColor.pink), (LexaColor.cream, LexaColor.peach),
        (LexaColor.blue, LexaColor.lavender), (LexaColor.pink, LexaColor.cream), (LexaColor.peach, LexaColor.mint)
    ]

    var body: some View {
        let tone = Self.tones[term.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % Self.tones.count]
        LinearGradient(colors: [tone.0, tone.1], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(alignment: .topTrailing) {
                Circle().fill(LexaColor.glass.opacity(0.35)).frame(width: 150).offset(x: 44, y: -62)
            }
            .overlay(alignment: .bottomLeading) {
                Circle().fill(LexaColor.glass.opacity(0.28)).frame(width: 120).offset(x: -36, y: 52)
            }
    }
}

/// Fotoğraf çerçeveyi doldurur; doldurmak büyük bir bölümünü kesecekse bulanık bir zemin üzerinde bütün gösterilir.
private struct PhotoView: View {
    let image: UIImage

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.size.width / max(proxy.size.height, 1)
            let own = image.size.width / max(image.size.height, 1)
            let fills = min(frame / own, own / frame) >= 0.72
            ZStack {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .blur(radius: fills ? 0 : 20, opaque: true)
                    .overlay(Color.black.opacity(fills ? 0 : 0.18))
                if !fills {
                    Image(uiImage: image).resizable().scaledToFit()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
            .clipped()
        }
    }
}

/// Fotoğrafın sahibi ve lisansı; dokununca Wikimedia Commons sayfası açılır.
private struct PhotoCredit: View {
    let picture: WordPicture

    var body: some View {
        if let credit = picture.credit {
            if let source = picture.sourceURL {
                Link(destination: source) { label(credit) }
                    .accessibilityHint(L10n.text("Fotoğrafın kaynağını açar"))
            } else {
                label(credit)
            }
        }
    }

    private func label(_ credit: String) -> some View {
        Text(L10n.text("Foto: %@", credit))
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.white)
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(.black.opacity(0.45)))
            .padding(8)
            .frame(maxWidth: 340, alignment: .trailing)
            .contentShape(Rectangle())
    }
}

/// Eş ve zıt anlamlılar, kart üzerinde kısa satırlar hâlinde.
struct WordRelationLines: View {
    let word: Word

    var body: some View {
        if !word.synonyms.isEmpty || !word.antonyms.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(WordRelation.allCases, id: \.self) { relation in
                    line(relation, word.related(by: relation))
                }
            }
            .padding(.top, 4)
        }
    }

    @ViewBuilder
    private func line(_ relation: WordRelation, _ words: [String]) -> some View {
        if !words.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: relation.symbol).font(.system(size: 12)).foregroundStyle(LexaColor.accent).accessibilityHidden(true)
                (Text(relation.title + ": ").font(LexaFont.ui(14, weight: .semibold)).foregroundColor(LexaColor.ink2)
                    + Text(words.prefix(3).joined(separator: ", ")).font(LexaFont.ui(14)).foregroundColor(LexaColor.ink))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        WordPictureView(picture: WordPicture(
            photo: "https://thumb.wikimedia.org/wikipedia/commons/thumb/d/d1/Kotwica_SS_Pozna%C5%84.JPG/960px-Kotwica_SS_Pozna%C5%84.JPG",
            credit: "Radomil · CC BY-SA 3.0",
            source: "https://commons.wikimedia.org/wiki/File:Kotwica_SS_Pozna%C5%84.JPG"), term: "anchor")
        WordPictureView(picture: WordPicture(photo: "https://example.invalid/yok.jpg"), term: "sofa")
    }
    .padding(40)
}
