"""Yayındaki kelime setinin ve dil/seviye kataloğunun ortak yardımcıları.

Düzen (Firebase Hosting, `hosting/`):
    catalog/v1.json        diller ve seviyeler (uygulama açılışta okur; sürüm gerekmez)
    words/v2/<dil>.json    her dilin kelimeleri (asıl kaynak; yolu katalogdaki `words` alanı)
    words/v1.json          1.0.5 ve öncesi için: yalnızca en/de/es ve A1–C2. `rebuild_legacy()` üretir,
                           elle düzenlenmez. Eski sürümler bilinmeyen dil/seviye görünce tüm dosyayı
                           okuyamadığı için yeni diller buraya asla girmez.

Uygulamadaki çevrimdışı yedeği (`Lexa/Resources/words.json`) `rebuild_bundle()` üretir: v1.json ile aynı
kartlar, ek olarak eski sürümlerin göstermediği `antonyms` ve `picture` alanları.
"""
import json, pathlib, re

ROOT = pathlib.Path(__file__).resolve().parents[2]
HOSTING = ROOT / "hosting"
CATALOG = HOSTING / "catalog/v1.json"
BUNDLED_CATALOG = ROOT / "Lexa/Resources/catalog.json"
WORDS_V2 = HOSTING / "words/v2"
LEGACY = HOSTING / "words/v1.json"
BUNDLED_WORDS = ROOT / "Lexa/Resources/words.json"

LEGACY_LANGS = ["en", "de", "es"]
LEGACY_LEVELS = {"A1", "A2", "B1", "B2", "C1", "C2"}
ORDER = ["id", "lang", "term", "meaning", "pos", "level", "example", "exampleTr", "ipa", "usage", "synonyms", "antonyms",
         "topics", "exams", "meaningEn", "exampleEn", "usageEn", "picture"]
# Bu alanları tools/words/enrich.py üretir. 1.0.6 ve öncesi okumaz; eski sürümlerin dosyasını büyütmesin.
ENRICHED = ("antonyms", "picture")
GAMES = {"slingshot", "basketball", "balloon", "penalty", "fruit", "hangman", "riddle", "listen", "sentence", "speak", "fast"}
EXAMS = {"ielts", "toefl", "yds"}
HEX = re.compile(r"#?[0-9A-Fa-f]{6}")
CODE = re.compile(r"[A-Za-z0-9_-]+")


def read_json(path):
    return json.loads(pathlib.Path(path).read_text(encoding="utf-8"))


def write_json(path, data):
    path = pathlib.Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def catalog():
    return read_json(CATALOG)


def language_codes():
    return [lang["code"] for lang in catalog()["languages"]]


def level_codes():
    return [level["code"] for level in catalog()["levels"]]


def lang_file(lang):
    for entry in catalog()["languages"]:
        if entry["code"] == lang and entry.get("words"):
            return HOSTING / entry["words"].strip("/")
    return WORDS_V2 / f"{lang}.json"


def ordered(word):
    return {k: word[k] for k in ORDER if k in word} | {k: v for k, v in word.items() if k not in ORDER}


def load_lang(lang):
    path = lang_file(lang)
    return read_json(path) if path.exists() else []


def save_lang(lang, words):
    write_json(lang_file(lang), [ordered(w) for w in words])


def load_all():
    words = []
    for lang in language_codes():
        words += load_lang(lang)
    return words


def legacy_cards():
    return [ordered(w) for lang in LEGACY_LANGS for w in load_lang(lang)
            if w.get("lang") == lang and w.get("level", "A1") in LEGACY_LEVELS]


def rebuild_legacy():
    """Eski sürümlerin okuduğu words/v1.json'ı v2 dosyalarından üretir (yalnızca en/de/es, A1–C2)."""
    legacy = [{k: v for k, v in w.items() if k not in ENRICHED} for w in legacy_cards()]
    write_json(LEGACY, legacy)
    return len(legacy)


def rebuild_bundle():
    """Uygulamadaki çevrimdışı yedeği (Lexa/Resources/words.json) v2 dosyalarından üretir."""
    bundle = legacy_cards()
    write_json(BUNDLED_WORDS, bundle)
    return len(bundle)


def check_catalog(data=None):
    """Kataloğun uygulamanın beklediği biçimde olduğunu denetler. (hatalar, uyarılar) döner."""
    data = data if data is not None else catalog()
    errors, warnings = [], []
    levels = data.get("levels")
    languages = data.get("languages")
    if not isinstance(levels, list) or not levels:
        errors.append("'levels' boş ya da liste değil")
        levels = []
    if not isinstance(languages, list) or not languages:
        errors.append("'languages' boş ya da liste değil")
        languages = []

    level_set = set()
    for i, level in enumerate(levels, 1):
        code = level.get("code") if isinstance(level, dict) else None
        tag = f"seviye #{i} {code or '?'}"
        if not isinstance(code, str) or not CODE.fullmatch(code):
            errors.append(f"{tag}: 'code' geçersiz")
            continue
        if code in level_set:
            errors.append(f"{tag}: iki kez var")
        level_set.add(code)
        names = level.get("name") or {}
        for ui in ("tr", "en"):
            if not str(names.get(ui, "")).strip():
                warnings.append(f"{tag}: '{ui}' adı yok (kod gösterilir)")
        for key in ("tint", "tintDark", "color"):
            if key in level and not HEX.fullmatch(str(level[key])):
                errors.append(f"{tag}: '{key}' #RRGGBB olmalı")
        target = level.get("promotionTarget")
        if target is not None and (not isinstance(target, int) or target < 1):
            errors.append(f"{tag}: 'promotionTarget' pozitif tam sayı olmalı")

    lang_set = set()
    for i, lang in enumerate(languages, 1):
        code = lang.get("code") if isinstance(lang, dict) else None
        tag = f"dil #{i} {code or '?'}"
        if not isinstance(code, str) or not CODE.fullmatch(code):
            errors.append(f"{tag}: 'code' geçersiz")
            continue
        if code in lang_set:
            errors.append(f"{tag}: iki kez var")
        lang_set.add(code)
        names = lang.get("name") or {}
        for ui in ("tr", "en"):
            if not str(names.get(ui, "")).strip():
                errors.append(f"{tag}: '{ui}' adı yok")
        for key in ("nativeName", "flag", "speechCode"):
            if not str(lang.get(key, "")).strip():
                errors.append(f"{tag}: '{key}' yok")
        for key in ("tint", "tintDark"):
            if key in lang and not HEX.fullmatch(str(lang[key])):
                errors.append(f"{tag}: '{key}' #RRGGBB olmalı")
        own = lang.get("levels")
        if own is not None:
            unknown = [c for c in own if c not in level_set]
            if unknown:
                errors.append(f"{tag}: katalogda olmayan seviye {unknown}")
        default = lang.get("defaultLevel")
        if default is not None and default not in (own or level_set):
            errors.append(f"{tag}: 'defaultLevel' dilin seviyelerinde yok")
        bad_exams = [e for e in lang.get("exams", []) if str(e).lower() not in EXAMS]
        if bad_exams:
            errors.append(f"{tag}: tanınmayan sınav {bad_exams} (geçerli: {sorted(EXAMS)})")
        bad_games = [g for g in lang.get("hiddenGames", []) if g not in GAMES]
        if bad_games:
            errors.append(f"{tag}: tanınmayan oyun {bad_games}")
        alphabet = lang.get("alphabet")
        if alphabet is not None and not any(ch.isalpha() for ch in str(alphabet)) and "hangman" not in lang.get("hiddenGames", []):
            warnings.append(f"{tag}: alfabe boş; Harf Tahmini için 'hiddenGames'e \"hangman\" ekle")
        path = lang.get("words")
        if not path:
            errors.append(f"{tag}: 'words' (kelime dosyası yolu) yok")
        else:
            file = HOSTING / str(path).strip("/")
            if not file.exists():
                errors.append(f"{tag}: kelime dosyası yok: {file.relative_to(ROOT)}")
            else:
                words = read_json(file)
                wrong = [w.get("id") for w in words if w.get("lang") != code]
                if wrong:
                    errors.append(f"{tag}: dosyada başka dilin kelimesi var ({len(wrong)})")
                bad_level = sorted({w.get("level") for w in words if w.get("level") and w.get("level") not in level_set})
                if bad_level:
                    errors.append(f"{tag}: kelimelerde katalogda olmayan seviye {bad_level}")
                counts = {}
                for w in words:
                    counts[w.get("level", "-")] = counts.get(w.get("level", "-"), 0) + 1
                for lv in own or sorted(level_set):
                    if counts.get(lv, 0) < 15:
                        warnings.append(f"{tag}: {lv} seviyesinde {counts.get(lv, 0)} kelime (alıştırmalar komşu seviyelerle tamamlanır)")
        if lang.get("enabled") is False:
            warnings.append(f"{tag}: gizli (enabled: false)")
    return errors, warnings
