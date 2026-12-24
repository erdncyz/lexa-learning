"""LEXA kelime partisi kontrolü.

Kullanım:
    python3 tools/words/validate.py tools/words/batches/en-A1-01.json --lang en --level A1
    python3 tools/words/validate.py tools/words/batches/en-ACAD-01.json --lang en   # seviye kelimede

Kontroller: zorunlu alanlar dolu, tür/seviye geçerli, okunuş /…/ biçiminde,
parti içinde ve yayındaki sette (hosting/words/v2/<dil>.json) tekrar yok; dil ve seviye katalogda var.
Örnek cümlede kelimenin geçmemesi yalnızca uyarıdır (çekimli hâller olabilir).

İngilizce açıklamalar (meaningEn / usageEn / exampleEn):
    python3 tools/words/validate.py --explanations tools/words/en-explanations/sample.json
        kimlik -> alanlar dosyasını yayındaki setle karşılaştırır (kimlik eşleşmesi, boş alan).
    python3 tools/words/validate.py --coverage
        yayındaki setin kendisini denetler ve dil başına doluluk raporu verir.
Türkçe karakter ya da Türkçe sözcük içeren İngilizce değerler uyarı olarak raporlanır.

Fotoğraflar ve zıt anlamlılar (tools/words/enrich.py üretir):
    python3 tools/words/validate.py --enrichment

Dil/seviye kataloğu (hosting/catalog/v1.json) ve kelime dosyaları:
    python3 tools/words/validate.py --catalog
"""
import argparse, json, pathlib, re, sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import wordset  # noqa: E402

ROOT = wordset.ROOT
POS = {"isim", "fiil", "sıfat", "zarf", "edat", "bağlaç", "zamir", "ünlem", "ifade"}
LEVELS = set(wordset.level_codes())
REQUIRED = ["term", "meaning", "pos", "ipa", "example", "exampleTr", "usage"]
EXAMS = {"IELTS", "TOEFL", "YDS", "GRE", "SAT"}
EN_FIELDS = ["meaningEn", "exampleEn", "usageEn"]
QUOTED = re.compile(r"“[^”]*”|\"[^\"]*\"|«[^»]*»|\([^)]*\)")
TR_CHARS = re.compile(r"[çğıİşÇĞŞöüÖÜ]")
TR_WORDS = re.compile(r"(?<!['’])\b(ve|bir|için|ile|değil|olarak|demektir|kullanılır|anlamına|gibi|veya|çok|daha)\b", re.I)

def suspicious_turkish(value):
    """Tırnak ve parantez içindeki hedef dil alıntıları dışında Türkçe izi var mı?"""
    bare = QUOTED.sub(" ", value)
    hit = TR_CHARS.search(bare) or TR_WORDS.search(bare)
    return hit.group(0) if hit else None

def check_english(tag, w, lang, errors, warnings, source=None):
    """Bir kartın İngilizce açıklama alanlarını denetler. `source` verilirse (yayındaki kart)
    alanların gerekliliği ona göre belirlenir; verilmezse yalnızca mevcut alanlara bakılır."""
    present = [f for f in EN_FIELDS if f in w]
    if not present and source is None:
        return
    for f in present:
        if not isinstance(w[f], str) or not w[f].strip():
            errors.append(f"{tag}: '{f}' boş")
        elif w[f] != w[f].strip():
            errors.append(f"{tag}: '{f}' başında/sonunda boşluk var")
    base = source if source is not None else w
    if "meaningEn" not in w:
        errors.append(f"{tag}: 'meaningEn' yok (diğer İngilizce alanlar onsuz gösterilmez)")
    if lang == "en":
        if "exampleEn" in w:
            errors.append(f"{tag}: İngilizce kelimede 'exampleEn' olmamalı (örnek zaten İngilizce)")
    elif "exampleEn" not in w:
        errors.append(f"{tag}: 'exampleEn' yok")
    if str(base.get("usage", "")).strip() and "usageEn" not in w:
        errors.append(f"{tag}: 'usage' var ama 'usageEn' yok")
    if not str(base.get("usage", "")).strip() and "usageEn" in w:
        warnings.append(f"{tag}: Türkçe 'usage' yokken 'usageEn' var")
    for f in present:
        if isinstance(w[f], str):
            hit = suspicious_turkish(w[f])
            if hit:
                warnings.append(f"{tag}: '{f}' Türkçe olabilir ('{hit}'): {w[f][:70]}")
    if lang == "en" and isinstance(w.get("meaningEn"), str) and w["meaningEn"].strip().lower() == str(base.get("term", "")).lower():
        warnings.append(f"{tag}: 'meaningEn' kelimenin kendisi")

PHOTO_HOSTS = ("https://upload.wikimedia.org/", "https://thumb.wikimedia.org/")

def check_picture(tag, picture, errors):
    if not isinstance(picture, dict) or not isinstance(picture.get("photo"), str):
        errors.append(f"{tag}: 'picture' içinde 'photo' yok")
        return
    if not picture["photo"].startswith(PHOTO_HOSTS):
        errors.append(f"{tag}: fotoğraf Wikimedia adresi değil")
    if not picture.get("credit", "").strip():
        errors.append(f"{tag}: fotoğrafın 'credit' alanı yok")
    if not picture.get("source", "").startswith("https://commons.wikimedia.org/wiki/File:"):
        errors.append(f"{tag}: fotoğrafın 'source' sayfası yok")
    extra = set(picture) - {"photo", "credit", "source"}
    if extra:
        errors.append(f"{tag}: 'picture' içinde beklenmeyen alan {sorted(extra)}")

def check_enrichment():
    """Yayındaki kartların fotoğraf ve zıt anlamlılarını denetler, dil başına doluluk raporu verir."""
    errors, warnings, stats = [], [], {}
    for w in wordset.load_all():
        s = stats.setdefault(w["lang"], {"toplam": 0, "fotoğraf": 0, "eş": 0, "zıt": 0})
        s["toplam"] += 1
        s["eş"] += bool(w.get("synonyms"))
        if "picture" in w:
            check_picture(w["id"], w["picture"], errors)
            s["fotoğraf"] += 1
        if "antonyms" in w:
            s["zıt"] += 1
            lower = [str(a).strip().lower() for a in w["antonyms"]]
            if not lower or not all(lower) or len(set(lower)) != len(lower):
                errors.append(f"{w['id']}: 'antonyms' boş ya da tekrarlı")
            if w["term"].lower() in lower:
                errors.append(f"{w['id']}: kelime kendi zıt anlamlısı")
            both = set(lower) & {s.lower() for s in w.get("synonyms") or []}
            if both:
                errors.append(f"{w['id']}: hem eş hem zıt anlamlı {sorted(both)}")
    for lang, s in sorted(stats.items()):
        print(f"{lang}: {s['toplam']} kart · {s['fotoğraf']} fotoğraf · {s['eş']} eş anlamlı · {s['zıt']} zıt anlamlı")
    bundle = wordset.read_json(wordset.BUNDLED_WORDS)
    if bundle != wordset.legacy_cards():
        warnings.append("uygulamadaki yedek (Lexa/Resources/words.json) yayındakinden farklı; enrich.py --write yeniler")
    finish("Yayındaki set · fotoğraflar ve zıt anlamlılar", errors, warnings)

def finish(header, errors, warnings):
    print(header)
    for e in errors: print("HATA  ", e)
    for x in warnings: print("UYARI ", x)
    print("Sonuç:", "geçti" if not errors else f"{len(errors)} hata", f"· {len(warnings)} uyarı" if warnings else "")
    sys.exit(1 if errors else 0)

def check_explanations(path):
    """kimlik -> {meaningEn, usageEn, exampleEn} dosyasını yayındaki setle karşılaştırır."""
    live = {w["id"]: w for w in wordset.load_all()}
    data = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
    errors, warnings = [], []
    if not isinstance(data, dict):
        sys.exit("Açıklama dosyası kimlik -> alanlar sözlüğü olmalı.")
    for wid, fields in data.items():
        if wid not in live:
            errors.append(f"{wid}: yayındaki sette böyle bir kimlik yok")
            continue
        extra = set(fields) - set(EN_FIELDS)
        if extra:
            errors.append(f"{wid}: beklenmeyen alan {sorted(extra)}")
        check_english(wid, fields, live[wid]["lang"], errors, warnings, source=live[wid])
    finish(f"{len(data)} açıklama · {path}", errors, warnings)

def check_coverage():
    """Yayındaki setteki İngilizce açıklamaları denetler, dil başına doluluk raporu verir."""
    errors, warnings, stats = [], [], {}
    for w in wordset.load_all():
        s = stats.setdefault(w["lang"], {"toplam": 0, "dolu": 0})
        s["toplam"] += 1
        if any(f in w for f in EN_FIELDS):
            check_english(w["id"], w, w["lang"], errors, warnings, source=w)
        if str(w.get("meaningEn", "")).strip():
            s["dolu"] += 1
    for lang, s in sorted(stats.items()):
        print(f"{lang}: {s['dolu']} dolu · {s['toplam'] - s['dolu']} eksik · {s['toplam']} toplam")
    finish("Yayındaki set · İngilizce açıklamalar", errors, warnings)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("batch", nargs="?")
    ap.add_argument("--lang")
    ap.add_argument("--explanations", metavar="DOSYA", help="kimlik -> İngilizce alanlar dosyasını denetle")
    ap.add_argument("--coverage", action="store_true", help="yayındaki setin İngilizce açıklamalarını denetle")
    ap.add_argument("--enrichment", action="store_true", help="fotoğrafları ve zıt anlamlıları denetle")
    ap.add_argument("--catalog", action="store_true", help="dil/seviye kataloğunu ve kelime dosyalarını denetle")
    ap.add_argument("--level", choices=sorted(LEVELS), help="Partideki tüm kelimelerin seviyesi; yoksa her kelimede 'level' olmalı")
    a = ap.parse_args()
    if a.explanations:
        return check_explanations(a.explanations)
    if a.coverage:
        return check_coverage()
    if a.enrichment:
        return check_enrichment()
    if a.catalog:
        errors, warnings = wordset.check_catalog()
        app_copy = wordset.read_json(wordset.BUNDLED_CATALOG) if wordset.BUNDLED_CATALOG.exists() else None
        if app_copy is not None and app_copy != wordset.catalog():
            warnings.append("uygulamadaki yedek (Lexa/Resources/catalog.json) yayındakinden farklı; sonraki sürümde kopyala")
        finish(f"Katalog · {len(wordset.language_codes())} dil · {len(LEVELS)} seviye", errors, warnings)
    if a.lang and a.lang not in wordset.language_codes():
        sys.exit(f"'{a.lang}' katalogda yok. Önce hosting/catalog/v1.json'a dili ekle.")
    if not a.batch or not a.lang:
        ap.error("parti dosyası ve --lang gerekli")

    batch = json.loads(pathlib.Path(a.batch).read_text(encoding="utf-8"))
    live = set()
    for entry in wordset.load_all():
        live.update((entry["id"], f"{entry['lang']}:{entry['term'].lower()}"))
    errors, warnings, seen = [], [], set()

    for i, w in enumerate(batch, 1):
        tag = f"#{i} {w.get('term', '?')}"
        for f in REQUIRED:
            if not str(w.get(f, "")).strip():
                errors.append(f"{tag}: '{f}' boş")
        level = w.get("level", a.level)
        if level not in LEVELS:
            errors.append(f"{tag}: seviye yok ya da geçersiz '{level}'")
        bad_exams = set(w.get("exams", [])) - EXAMS
        if bad_exams:
            errors.append(f"{tag}: geçersiz sınav etiketi {sorted(bad_exams)}")
        generated = [f for f in wordset.ENRICHED if f in w]
        if generated:
            errors.append(f"{tag}: {generated} partide olmamalı (tools/words/enrich.py üretir)")
        if w.get("pos") not in POS:
            errors.append(f"{tag}: geçersiz tür '{w.get('pos')}'")
        ipa = w.get("ipa", "")
        if not re.fullmatch(r"/[^/\s][^/]*/", ipa) or re.search(r"[ɹ͡.]", ipa):
            errors.append(f"{tag}: okunuş biçimi '{ipa}' (sözlük yazımı bekleniyor, ör. /ˈbrekfəst/)")
        wid = f"{a.lang}:{w.get('term', '').lower()}"
        # Artikeli düzeltilen kartların eski kimliği kullanıcı ilerlemesini korur.
        stable_id = w.get("id", wid)
        if not isinstance(stable_id, str) or not stable_id.startswith(a.lang + ":") or not stable_id.split(":", 1)[1].strip():
            errors.append(f"{tag}: geçersiz kart kimliği")
            continue
        keys = {wid, stable_id}
        if keys & seen:
            errors.append(f"{tag}: partide iki kez var")
        if keys & live:
            errors.append(f"{tag}: yayındaki sette zaten var")
        seen.update(keys)
        stem = w.get("term", "").lower()[:4]
        if stem and stem not in w.get("example", "").lower():
            warnings.append(f"{tag}: örnek cümlede kelime görünmüyor")
        check_english(tag, w, a.lang, errors, warnings)

    print(f"{len(batch)} kelime · {a.lang} {a.level or 'seviye kelimede'}")
    for e in errors: print("HATA  ", e)
    for x in warnings: print("UYARI ", x)
    print("Sonuç:", "geçti" if not errors else f"{len(errors)} hata")
    sys.exit(1 if errors else 0)

if __name__ == "__main__":
    main()
