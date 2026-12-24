"""Kontrolden geçen bir partiyi dilin yayındaki dosyasına (hosting/words/v2/<dil>.json) ekler.

Kullanım:
    python3 tools/words/merge.py tools/words/batches/en-A1-01.json --lang en --level A1
    python3 tools/words/merge.py tools/words/batches/en-ACAD-01.json --lang en   # seviye kelimede
Dil, katalogda (hosting/catalog/v1.json) olmalı. en/de/es için eski sürümlerin okuduğu
hosting/words/v1.json da yeniden üretilir. Sonra: python3 tools/words/enrich.py --write
(fotoğraf, zıt anlamlı ve uygulamadaki yedek) ve firebase deploy --only hosting
"""
import argparse, json, pathlib, subprocess, sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import wordset  # noqa: E402

ROOT = wordset.ROOT

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("batch")
    ap.add_argument("--lang", required=True)
    ap.add_argument("--level")
    a = ap.parse_args()

    level_args = ["--level", a.level] if a.level else []
    check = subprocess.run([sys.executable, "-I", str(ROOT / "tools/words/validate.py"), a.batch, "--lang", a.lang, *level_args])
    if check.returncode != 0:
        sys.exit("Parti kontrolden geçmedi; eklenmedi.")

    live = wordset.load_lang(a.lang)
    batch = json.loads(pathlib.Path(a.batch).read_text(encoding="utf-8"))
    for w in batch:
        entry = dict(w, id=w.get("id", f"{a.lang}:{w['term'].lower()}"), lang=a.lang, level=w.get("level", a.level))
        live.append({k: entry[k] for k in wordset.ORDER if k in entry})
    wordset.save_lang(a.lang, live)
    if a.lang in wordset.LEGACY_LANGS:
        wordset.rebuild_legacy()

    counts = {}
    for w in live:
        counts[w.get("level", "?")] = counts.get(w.get("level", "?"), 0) + 1
    print(f"Eklendi: {len(batch)} · {a.lang} seviye sayıları:", dict(sorted(counts.items())))

if __name__ == "__main__":
    main()
