"""İngilizce açıklama dosyalarını (kimlik -> meaningEn / usageEn / exampleEn) kelime setine işler.

Kullanım:
    python3 tools/words/apply_explanations.py                # en-explanations/ altındaki tüm dosyalar
    python3 tools/words/apply_explanations.py dosya.json ... # yalnızca verilen dosyalar
Dillerin yayındaki dosyalarını (hosting/words/v2/<dil>.json), eski sürümlerin okuduğu
hosting/words/v1.json'ı ve uygulamadaki yedeği (Lexa/Resources/words.json) yazar; mevcut alanlara
ve kelime sırasına dokunmaz. Sonra: firebase deploy --only hosting
"""
import json, pathlib, sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import wordset  # noqa: E402

ROOT = wordset.ROOT
SOURCES = ROOT / "tools/words/en-explanations"
EN_FIELDS = ["meaningEn", "exampleEn", "usageEn"]

def main():
    files = [pathlib.Path(p) for p in sys.argv[1:]] or sorted(SOURCES.glob("*.json"))
    sets = {lang: wordset.load_lang(lang) for lang in wordset.language_codes()}
    by_id = {w["id"]: w for words in sets.values() for w in words}
    applied, unknown = 0, []
    for path in files:
        for wid, fields in json.loads(path.read_text(encoding="utf-8")).items():
            word = by_id.get(wid)
            if word is None:
                unknown.append(f"{path.name}: {wid}")
                continue
            for f in EN_FIELDS:
                word.pop(f, None)
            for f in EN_FIELDS:  # sabit sıra: İngilizce alanlar kartın sonunda
                value = str(fields.get(f, "")).strip()
                if not value or (f == "exampleEn" and word["lang"] == "en"):
                    continue
                if f == "usageEn" and not str(word.get("usage", "")).strip():
                    continue
                word[f] = value
            applied += 1
    for lang, words in sets.items():
        if words:
            wordset.save_lang(lang, words)
    wordset.rebuild_legacy()
    # Uygulamadaki yedek, eski tek dosyayla aynı içeriği taşır (en/de/es).
    wordset.BUNDLED_WORDS.write_text(wordset.LEGACY.read_text(encoding="utf-8"), encoding="utf-8")
    for u in unknown: print("BİLİNMEYEN KİMLİK", u)
    print(f"{len(files)} dosya · {applied} kart işlendi · {len(unknown)} bilinmeyen kimlik")

if __name__ == "__main__":
    main()
