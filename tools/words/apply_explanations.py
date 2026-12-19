"""İngilizce açıklama dosyalarını (kimlik -> meaningEn / usageEn / exampleEn) kelime setine işler.

Kullanım:
    python3 tools/words/apply_explanations.py                # en-explanations/ altındaki tüm dosyalar
    python3 tools/words/apply_explanations.py dosya.json ... # yalnızca verilen dosyalar
Hem yayındaki seti (hosting/words/v1.json) hem uygulamadaki yedeği (Lexa/Resources/words.json)
yazar; mevcut alanlara ve kelime sırasına dokunmaz. Sonra: firebase deploy --only hosting
"""
import json, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
LIVE = ROOT / "hosting/words/v1.json"
BUNDLED = ROOT / "Lexa/Resources/words.json"
SOURCES = ROOT / "tools/words/en-explanations"
EN_FIELDS = ["meaningEn", "exampleEn", "usageEn"]

def main():
    files = [pathlib.Path(p) for p in sys.argv[1:]] or sorted(SOURCES.glob("*.json"))
    live = json.loads(LIVE.read_text(encoding="utf-8"))
    by_id = {w["id"]: w for w in live}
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
    text = json.dumps(live, ensure_ascii=False, indent=1) + "\n"
    LIVE.write_text(text, encoding="utf-8")
    BUNDLED.write_text(text, encoding="utf-8")
    for u in unknown: print("BİLİNMEYEN KİMLİK", u)
    print(f"{len(files)} dosya · {applied} kart işlendi · {len(unknown)} bilinmeyen kimlik")

if __name__ == "__main__":
    main()
