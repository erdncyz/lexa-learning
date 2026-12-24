"""Kartlara fotoğraf, zıt anlamlı ve (Almanca/İspanyolca) eş anlamlı işler.

Kullanım:
    python3 tools/words/enrich.py            # ne değişeceğini raporlar, dosyalara dokunmaz
    python3 tools/words/enrich.py --write    # kelime dosyalarını, eski sürüm dosyasını ve uygulamadaki yedeği yazar

Kaynaklar (elle düzenlenen dosyalar bunlardır; kartlardaki `picture` ve `antonyms` her seferinde baştan üretilir):
    pictures/photos.json     İngilizce kavram -> {photo, credit, source}; `meaning` varsa yalnızca o Türkçe anlam
    antonyms/<dil>.txt       [tür] bölümleri altında: kelime | zıt, zıt    ("-" = zıt anlam işleme)
    synonyms/<dil>.txt       her satır bir eş anlam grubu; yalnızca eş anlamlısı olmayan kartlara işlenir

Fotoğraflar İngilizce kelimelere yazılır. Öbür dillerin kartı, İngilizce karşılığı ve Türkçe anlamı aynı olan
İngilizce kartın fotoğrafını alır; anlam tutmazsa kart fotoğrafsız kalır.
"""
import argparse, collections, pathlib, re, sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import wordset  # noqa: E402

HERE = pathlib.Path(__file__).resolve().parent
PER_CARD = 3
PARENS = re.compile(r"\([^)]*\)")


def glosses(meaning):
    """"ölçek; terazi (mutfak)" -> ["ölçek", "terazi"]"""
    parts = (PARENS.sub("", part).strip().lower() for part in re.split(r"[,;/]", meaning))
    return [part for part in parts if part]


def english_key(meaning):
    """İngilizce açıklamanın ilk karşılığı: "to run, to jog" -> "run"."""
    parts = glosses(meaning)
    return re.sub(r"^(to be|to|an|a|the) ", "", parts[0]) if parts else ""


def lines(path):
    if not path.exists():
        return
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if line and not line.startswith("#"):
            yield line


def load_antonyms(lang, by_term, problems):
    """(tür, kelime) -> zıtlar. Boş liste: bu karta zıt anlam işlenmez."""
    own, pos = {}, None
    for line in lines(HERE / f"antonyms/{lang}.txt"):
        if line.startswith("["):
            pos = line.strip("[]")
            continue
        term, _, values = line.partition(" | ")
        key = (pos, term.lower())
        if key in own:
            problems.append(f"antonyms/{lang}.txt: '{term}' iki kez")
        if not any(w["pos"] == pos for w in by_term.get(term.lower(), [])):
            problems.append(f"antonyms/{lang}.txt: '{term}' ({pos}) kartı yok")
        own[key] = [] if values.strip() == "-" else [v.strip() for v in values.split(",") if v.strip()]
    filled = collections.defaultdict(list)
    for (pos, term), values in own.items():
        source = next((w["term"] for w in by_term.get(term, []) if w["pos"] == pos), None)
        for value in values:
            key = (pos, value.lower())
            if source and key not in own and source not in filled[key]:
                filled[key].append(source)
    return {**filled, **own}


def load_synonyms(lang, by_term, problems):
    groups = {}
    for line in lines(HERE / f"synonyms/{lang}.txt"):
        members = [m.strip() for m in line.split(",") if m.strip()]
        for member in members:
            if member.lower() not in by_term:
                problems.append(f"synonyms/{lang}.txt: '{member}' kartı yok")
            if member.lower() in groups:
                problems.append(f"synonyms/{lang}.txt: '{member}' iki grupta")
            groups[member.lower()] = members
    return groups


class Pictures:
    def __init__(self, english):
        self.photos = {k.lower(): v for k, v in wordset.read_json(HERE / "pictures/photos.json").items()}
        self.english = {w["term"].lower(): w for w in english}

    def photo(self, key, word):
        entry = self.photos.get(key)
        if not entry:
            return {}
        only = entry.get("meaning")
        if only and glosses(word["meaning"])[0] != only:
            return {}
        return {k: entry[k] for k in ("photo", "credit", "source")}

    def picture(self, word):
        if word["lang"] == "en":
            key = word["term"].lower()
        else:
            key = english_key(word.get("meaningEn", ""))
            card = self.english.get(key)
            same = bool(card) and self.same_meaning(word, card)
            # İngilizce kartı olmayan (ya da fotoğrafı yalnızca bir anlama ait olan) kavramlar.
            loose = key in self.photos and (not card or "meaning" in self.photos[key])
            if not same and not (loose and word["pos"] == "isim"):
                return None
        return self.photo(key, word) or None

    @staticmethod
    def same_meaning(word, card):
        mine, theirs = glosses(word["meaning"]), glosses(card["meaning"])
        return word["pos"] == card["pos"] and bool(mine and theirs) and (mine[0] in theirs or theirs[0] in mine)


def enrich(lang, words, pictures, problems):
    by_term = collections.defaultdict(list)
    for w in words:
        by_term[w["term"].lower()].append(w)
    antonyms = load_antonyms(lang, by_term, problems)
    synonyms = load_synonyms(lang, by_term, problems)
    stats = collections.Counter()
    result = []
    for word in words:
        card = {k: v for k, v in word.items() if k not in ("antonyms", "picture")}
        term = card["term"].lower()

        group = [m for m in synonyms.get(term, []) if m.lower() != term]
        # Eş anlamlısı daha önce buradan işlenmişse yenilenir; elle yazılmış olana dokunulmaz.
        if group and set(card.get("synonyms") or []) <= set(group):
            card["synonyms"] = group[:PER_CARD]
            stats["eş anlamlı işlenen"] += 1

        same = {s.lower() for s in card.get("synonyms") or []}
        opposite = antonyms.get((card["pos"], term), [])
        clash = [a for a in opposite if a.lower() in same]
        if clash:
            problems.append(f"{card['id']}: {clash} hem eş hem zıt anlamlı")
        opposite = [a for a in opposite if a.lower() not in same][:PER_CARD]
        if opposite:
            card["antonyms"] = opposite
            stats["zıt anlamlı"] += 1

        picture = pictures.picture(card)
        if picture:
            card["picture"] = picture
            stats["fotoğraf"] += 1
        stats["değişen kart"] += wordset.ordered(card) != wordset.ordered(word)
        result.append(card)
    stats["eş anlamlısı olan"] = sum(bool(w.get("synonyms")) for w in result)
    return result, stats


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--write", action="store_true", help="sonucu dosyalara yaz")
    a = ap.parse_args()

    problems = []
    sets = {lang: wordset.load_lang(lang) for lang in wordset.language_codes()}
    pictures = Pictures(sets.get("en", []))
    for lang, words in sets.items():
        sets[lang], stats = enrich(lang, words, pictures, problems)
        print(f"{lang}: {len(words)} kart · " + " · ".join(f"{k} {v}" for k, v in stats.items()))
    known = set(pictures.english) | {english_key(w.get("meaningEn", "")) for lang, ws in sets.items() if lang != "en" for w in ws}
    unused = sorted(set(pictures.photos) - known)
    if unused:
        print(f"Kartı olmayan {len(unused)} fotoğraf kelimesi:", ", ".join(unused))
    for problem in problems:
        print("HATA  ", problem)
    if problems:
        sys.exit(f"{len(problems)} sorun var; dosyalar yazılmadı.")
    if a.write:
        for lang, words in sets.items():
            wordset.save_lang(lang, words)
        wordset.rebuild_legacy()
        wordset.rebuild_bundle()
        print("Yazıldı: hosting/words ve Lexa/Resources/words.json")
    else:
        print("Deneme çalıştırması; yazmak için --write ekle.")


if __name__ == "__main__":
    main()
