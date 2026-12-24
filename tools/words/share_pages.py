"""Paylaşılan kelime sayfalarını üretir: https://lexa-learning.web.app/k/<dil>/<kelime>

Kullanım:
    python3 tools/words/share_pages.py          # yalnızca değişen sayfaları yazar

`firebase deploy` öncesinde kendiliğinden çalışır (firebase.json › predeploy). Çıktı klasörü `hosting/k/`
git'e girmez. Uygulamadaki paylaşma düğmesi bu adresleri kullanır (Lexa/Core/Models/WordLink.swift);
`slug` iki yerde aynı sonucu vermelidir.

Sayfalar hazır dosyadır: WhatsApp gibi uygulamalar bağlantının önizlemesini (kelime, anlam, fotoğraf) JavaScript
çalıştırmadan okur. Aynı adrese düşen kelimeler ("carry on" / "carry-on") tek sayfada birlikte gösterilir.
"""
import collections, html, pathlib, re, sys, unicodedata, urllib.parse

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import wordset  # noqa: E402

SITE = "https://lexa-learning.web.app"
APP_ID = "6836081576"
STORE = f"https://apps.apple.com/app/id{APP_ID}"
OUT = wordset.HOSTING / "k"
SPELLED = {"ä": "ae", "ö": "oe", "ü": "ue", "ß": "ss", "ñ": "ny", "œ": "oe", "æ": "ae"}


def slug(text):
    """"die Größe" -> "die-groesse". WordLink.slug (Swift) ile aynı olmalıdır."""
    latin = "".join(SPELLED.get(c, c) for c in unicodedata.normalize("NFC", text.lower()))
    plain = "".join(c for c in unicodedata.normalize("NFD", latin) if not unicodedata.combining(c))
    return re.sub(r"[^a-z0-9]+", "-", plain).strip("-")


def app_link(word):
    """Uygulamanın açtığı adres: "de:die Größe" -> lexa://kelime/de:die%20Gr%C3%B6%C3%9Fe"""
    return "lexa://kelime/" + urllib.parse.quote(word["id"], safe=":")


def esc(text):
    return html.escape(str(text), quote=True)


PAGE = """<!DOCTYPE html>
<html lang="tr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title} · LEXA</title>
<meta name="description" content="{description}">
<meta name="robots" content="noindex">
{banner}<meta property="og:site_name" content="LEXA">
<meta property="og:type" content="website">
<meta property="og:title" content="{og_title}">
<meta property="og:description" content="{description}">
<meta property="og:image" content="{image}">
<meta property="og:url" content="{url}">
<meta name="twitter:card" content="summary">
<link rel="icon" href="/assets/icon-96.png">
<link rel="stylesheet" href="/word.css">
</head>
<body>
<a class="brand" href="/"><img src="/assets/icon-96.png" alt="" width="32" height="32">LEXA</a>
<main>
{body}
<p class="actions"><a class="button quiet" href="{store}">App Store’dan indir</a></p>
<p class="note">LEXA her gün yeni bir kelimeyi kilit ekranına getirir.</p>
</main>
<script>if(!/iPhone|iPad|iPod/.test(navigator.userAgent)&&!(/Mac/.test(navigator.userAgent)&&navigator.maxTouchPoints>1))document.documentElement.className="no-app"</script>
</body>
</html>
"""


def relation(label, words):
    return f'<p class="relation"><b>{label}:</b> {esc(", ".join(words))}</p>\n' if words else ""


def card(word):
    lang = word["lang"]
    picture = word.get("picture")
    figure = ""
    if picture:
        figure = (f'<figure><img src="{esc(picture["photo"])}" alt="">'
                  f'<figcaption><a href="{esc(picture["source"])}" rel="noopener">Foto: {esc(picture["credit"])}</a></figcaption></figure>\n')
    kind = " · ".join(filter(None, (word.get("pos"), word.get("level"))))
    example = ""
    if word.get("example"):
        example = f'<blockquote lang="{lang}">“{esc(word["example"])}”</blockquote>\n'
        if word.get("exampleTr"):
            example += f'<p class="translation">{esc(word["exampleTr"])}</p>\n'
    explained = f'<p class="english" lang="en">{esc(word["meaningEn"])}</p>\n' if word.get("meaningEn") else ""
    return (f'<article>\n{figure}<p class="kind">{esc(kind)}</p>\n<h1 lang="{lang}">{esc(word["term"])}</h1>\n'
            f'<p class="ipa">{esc(word.get("ipa", ""))}</p>\n<p class="meaning">{esc(word["meaning"])}</p>\n{explained}'
            f'{relation("Eş anlamlı", word.get("synonyms"))}{relation("Zıt anlamlı", word.get("antonyms"))}{example}'
            f'<p class="actions open"><a class="button" href="{app_link(word)}">LEXA’da aç</a></p>\n</article>')


def page(words, url):
    first = words[0]
    picture = first.get("picture") or {}
    terms = " / ".join(w["term"] for w in words)
    meaning = first["meaning"] if len(words) == 1 else " / ".join(w["meaning"] for w in words)
    return PAGE.format(
        title=esc(f"{terms} ne demek?"),
        og_title=esc(f"{terms}: {meaning}"),
        description=esc(f"“{first['example']}”" if first.get("example") else meaning),
        banner=f'<meta name="apple-itunes-app" content="app-id={APP_ID}, app-argument={app_link(first)}">\n',
        image=esc(picture.get("photo") or f"{SITE}/assets/logo.png"),
        url=url, store=STORE, body="\n".join(card(w) for w in words))


def missing_page():
    """Sayfası olmayan adresler (ör. sonradan kaldırılmış kelime) buraya düşer: firebase.json › rewrites."""
    return PAGE.format(
        title="Kelime bulunamadı", og_title="LEXA: her gün yeni bir kelime",
        description="Kelimeleri kilit ekranında öğren.", banner=f'<meta name="apple-itunes-app" content="app-id={APP_ID}">\n',
        image=f"{SITE}/assets/logo.png", url=f"{SITE}/k/", store=STORE,
        body='<article>\n<h1 class="small">Bu kelimenin sayfası yok</h1>\n'
             '<p class="translation">Bağlantı eskimiş olabilir. Kelimeyi LEXA’da arayabilirsin.</p>\n</article>')


def main():
    pages = {OUT / "index.html": missing_page()}
    for lang in wordset.language_codes():
        groups = collections.defaultdict(list)
        for word in wordset.load_lang(lang):
            name = slug(word["id"].split(":", 1)[1])
            if not name:
                sys.exit(f"{word['id']}: adres adı üretilemedi")
            groups[name].append(word)
        for name, words in groups.items():
            pages[OUT / lang / f"{name}.html"] = page(words, f"{SITE}/k/{lang}/{name}")

    existing = set(OUT.rglob("*.html")) if OUT.exists() else set()
    written = 0
    for path, text in pages.items():
        if path in existing and path.read_text(encoding="utf-8") == text:
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        written += 1
    stale = existing - set(pages)
    for path in stale:
        path.unlink()
    print(f"Paylaşım sayfaları: {len(pages)} sayfa · {written} yazıldı · {len(stale)} kaldırıldı")


if __name__ == "__main__":
    main()
