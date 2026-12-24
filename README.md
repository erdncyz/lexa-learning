# LEXA — Widget ile kelime öğren

<img src="Lexa/Resources/Assets.xcassets/LexaLogo.imageset/lexa-logo.png" width="96" alt="LEXA logosu" />

LEXA, kelimeleri kilit ekranına ve ana ekrana taşıyan bir iOS kelime öğrenme uygulamasıdır. Kullanıcı öğrenmek istediği dili ve seviyesini seçer; uygulama seçilen sıklıkta yeni bir kelime gösterir, kısa pratiklerle tekrar ettirir.

- **Platform:** iOS 17+ (iPhone)
- **Teknoloji:** SwiftUI, MVVM, WidgetKit, TipKit, Firebase (Auth + Firestore + Cloud Messaging)
- **Diller:** İngilizce, Almanca, İspanyolca → anlamlar Türkçe
- **Tasarım kaynağı:** Open Design prototipi (`Figmada-Açma-Talebi`)

<p>
  <img src="docs/screenshots/landing.jpg" width="160" alt="Tanıtım: kilit ekranında yeni bir kelime" />
  <img src="docs/screenshots/onboarding.jpg" width="160" alt="Kurulum: öğrenilecek dili seç" />
  <img src="docs/screenshots/today.jpg" width="160" alt="Bugün: günün kelimesi" />
  <img src="docs/screenshots/explore.jpg" width="160" alt="Keşfet: kayıtlı kelimeler ve desteler" />
  <img src="docs/screenshots/practice.jpg" width="160" alt="Pratik: günlük pratik" />
  <img src="docs/screenshots/widgets.jpg" width="160" alt="Widget: kilit ekranı önizlemesi" />
</p>

---

## Özellikler

| Ekran | Ne yapar |
|---|---|
| **Tanıtım** | 4 slaytlık tanıtım + Giriş yap / Hesap oluştur / Hesapsız devam |
| **Kurulum (5 adım)** | Dil → Seviye (A1–C2) → Amaç (IELTS/TOEFL dahil) → Kelime sıklığı → Hatırlatıcı |
| **Bugün** | Günün kelimesi kartı; sağa kaydır = *Biliyorum*, sola = *Öğreneceğim*, yer imi, sesli okunuş |
| **Kelime kartı** | Kelimeyi anlatan Wikimedia fotoğrafı (fotoğrafı olan kelimelerde), örnek, eş ve zıt anlamlılar, paylaşma bağlantısı |
| **Keşfet** | Kelime arama (yerel + çevrim içi sözlük), Kelimelerim / Öğreneceklerim koleksiyonları, kendi destelerin ve flashcard çalışması |
| **Pratik** | *Günün Kelimesi* (bir gün fotoğraflı, ertesi gün fotoğrafsız kelime; kelimenin geçtiği Wikipedia makalesi) + 5 soruluk *Günlük Pratik* (seri takibi; biri eş, biri zıt anlam sorusu) + *Eş ve Zıt Anlam* turları (4 şık, 10 soru) + seviye kelime sayısına göre dinamik *Alıştırmalar* yolu (15 soru, geçme notu 12) + *Oyun*: 21 kelime oyunu (11 aksiyon, 8 bulmaca, 2 sesli) |
| **Widget’lar** | Kilit / ana ekran önizlemesi, widget ayarları, kurulum rehberi |
| **Profil** | Hesap, öğrenme tercihleri, bildirimler, yardım (SSS), hakkında |
| **Widget eklentisi** | Kilit ekranı (dikdörtgen, satır içi) ve ana ekran (küçük, orta) |

---

## Kurulum ve çalıştırma

Gereksinimler: Xcode 26+, Homebrew.

```bash
brew install xcodegen      # bir kez
xcodegen generate          # project.yml → Lexa.xcodeproj
open Lexa.xcodeproj        # "Lexa" şemasını seç, ⌘R
```

> `Lexa.xcodeproj` dosyası `project.yml`'den üretilir. Yeni dosya eklediğinde `xcodegen generate` komutunu tekrar çalıştır.

**Gerçek cihazda çalıştırmak için:** Xcode → *Signing & Capabilities* → her iki hedefte (Lexa, LexaWidget) kendi **Team**'ini seç. Widget'ın uygulamayla veri paylaşması `group.com.lexa-learning.app` App Group'una bağlıdır.

---

## Mimari

**MVVM + bileşen yapısı.** Her ekran bir `View` ve bir `ViewModel`'den oluşur; ortak arayüz parçaları `Components` altındadır.

```
Lexa/
├── App/
│   ├── LexaApp.swift         Giriş noktası, Firebase yapılandırması
│   ├── RootView.swift        Faz yönlendirme (tanıtım → kurulum → ana uygulama) + sekmeler
│   ├── AppState.swift        Tek doğruluk kaynağı: kullanıcı verisi, kalıcılık, senkron
│   └── DebugLaunch.swift     QA başlatma parametreleri (yalnızca Debug)
├── Core/
│   ├── DesignSystem/         Renk & font token'ları, pastel zemin, cam kart, buton stilleri
│   │   └── Components/       ChoiceCard, SegmentedTabs, SettingRow, StepProgressBar, LevelTag, Toast…
│   ├── Models/               Word, UserData, Deck, LearningOptions, QuizQuestion
│   └── Services/             AuthService, UserRepository, DictionaryService,
│                             WordRepository, Speech/Notification, WidgetBridge
├── Features/
│   ├── Landing/  Auth/  Onboarding/  Today/
│   └── Explore/  Practice/  Widgets/  Profile/
└── Resources/                words.json, catalog.json, fontlar, Assets, GoogleService-Info.plist
LexaWidget/                   WidgetKit eklentisi
Shared/                       Uygulama + widget ortak kodu (renkler, WidgetSnapshot)
```

| Katman | Sorumluluk |
|---|---|
| **View** | Yalnızca çizim ve kullanıcı etkileşimi |
| **ViewModel** (`@Observable`) | Ekran mantığı, doğrulama, akış |
| **AppState** | Kullanıcı verisi, yerel kayıt, Firestore senkronu, widget güncellemesi |
| **Services** | Dış dünya: Firebase, sözlük API'leri, bildirim, ses |

**Veri akışı:** Misafir kullanıcının verisi cihazda tutulur. Hesap açınca bu ilerleme Firestore'a taşınır (`users/{uid}`, kullanıcı başına tek doküman). Ardışık değişiklikler 1,5 sn içinde tek yazmada birleştirilir.

**Tasarım token'ları** prototipin `:root` değişkenlerinden alınmıştır (açık/koyu mod): ana renk `#14555C`, kelimeler için *Newsreader*, arayüz için *IBM Plex Sans*.

---

## Veri kaynakları

Hepsi ücretsizdir ve API anahtarı gerektirmez.

| Kaynak | Nerede | Not |
|---|---|---|
| Dil/seviye kataloğu — [`lexa-learning.web.app/catalog/v1.json`](https://lexa-learning.web.app/catalog/v1.json) (Firebase Hosting) | Tüm ekranlar | Açılışta indirilir (ETag). İnternet yokken cihazdaki kopya, o da yoksa uygulamadaki yedek (`Lexa/Resources/catalog.json`) |
| Kelime seti — `lexa-learning.web.app/words/v2/<dil>.json` (Firebase Hosting) | Bugün, Pratik, Widget | Her dil ayrı dosya. Açılışta etkin dil ve daha önce indirilen diller tazelenir; yeni dil seçilince o anda indirilir. İnternet yokken cihazdaki kopya, o da yoksa uygulamadaki yedek (`Lexa/Resources/words.json`) kullanılır |
| Eski kelime seti — [`words/v1.json`](https://lexa-learning.web.app/words/v1.json) | 1.0.5 (13) ve öncesi | Yalnızca en/de/es ve A1–C2. Araçlar v2 dosyalarından üretir; elle düzenlenmez |
| [Free Dictionary API](https://dictionaryapi.dev/) | Keşfet araması (İngilizce) | Okunuş, kelime türü, örnek cümle; ~0,4 sn |
| [MyMemory](https://mymemory.translated.net/) | Keşfet araması (EN/DE/ES → TR) | Anonim kota günde ~5.000 karakter |
| [Wikimedia Commons](https://commons.wikimedia.org/) | Kelime kartı, paylaşım sayfası | Fotoğrafın adresi, çeken kişi ve lisans kartın `picture` alanındadır. Fotoğraf kaynağından yüklenir, cihazda saklanır; yüklenemezse kart fotoğrafsız görünür |
| [Wikipedia](https://www.mediawiki.org/wiki/API:Search) | Günün kelimesi → makale | Kelime, öğrenilen dildeki Wikipedia’da aranır (İngilizcede önce Simple English). Sonuç cihazda saklanır; uygun makale yoksa satır gizlenir |
| [Kaikki.org](https://kaikki.org/) | — | Gerçek zamanlı API değil; ileride `words.json`'ı büyütmek için |

**Kelime ekleme ve düzeltme**

1. Yeni kelimeleri [örnek dosyadaki](tools/words/batches/en-daily-01.json) gibi ayrı bir JSON dosyasına yaz. Her kartta seviyeyi belirt. Örnek cümle kısa, günlük hayattan ve o kelimeye özel olsun; “Hier geht es um …” gibi her kelimeye uyan kalıp cümle yazma. Türkçe anlamların ilki, örnekte geçen anlam olsun.
2. Örneğin yeni bir İngilizce dosyası için `python3 tools/words/merge.py tools/words/batches/en-daily-02.json --lang en` çalıştır. Araç zorunlu alanları ve tekrarları kontrol eder, ardından kartlara kimlik verip onları dilin dosyasına (`hosting/words/v2/en.json`) ekler; en/de/es için eski sürümlerin okuduğu `hosting/words/v1.json`'ı da yeniden üretir. Mevcut kartı düzeltirken `v2/<dil>.json` dosyasında kimliğini koruyarak düzenle.
3. `python3 tools/words/enrich.py --write` çalıştır. Fotoğrafları, eş ve zıt anlamlıları kartlara işler; `words/v1.json`'ı ve uygulamadaki çevrimdışı yedeği (`Lexa/Resources/words.json`) yeniden üretir. `--write` olmadan yalnızca ne değişeceğini gösterir.
4. `python3 tools/words/validate.py --enrichment` ile denetle.
5. Yayına almak için `firebase deploy --only hosting` çalıştır. Kullanıcılar yeni seti bir sonraki çevrim içi açılışta alır. Uygulama içindeki yedek ise yeni sürümle dağıtılır. Kartlara yeni alan ekleyen bir uygulama sürümünden (ör. fotoğraf, zıt anlam) **önce** hosting’i yayınla: uygulama açılışta sunucudaki kelimeleri alır, sunucu eskiyse fotoğraflar ve zıt anlamlılar görünmez.

Kartlardaki `picture` ve `antonyms` alanlarını elle düzenleme; `enrich.py` onları şu dosyalardan üretir:

| Dosya (`tools/words/`) | İçerik |
|---|---|
| `pictures/photos.json` | İngilizce kelimenin Commons fotoğrafı, çeken kişi ve lisans |
| `antonyms/<dil>.txt` | Zıt anlamlılar, kelime türüne göre bölümlü |
| `synonyms/de.txt`, `synonyms/es.txt` | Eş anlam grupları; yalnızca eş anlamlısı olmayan kartlara işlenir |

**Paylaşım bağlantıları**

Karttaki paylaş düğmesi `lexa-learning.web.app/k/<dil>/<kelime>` adresini gönderir (ör. `/k/en/wane`). Sayfaları `tools/words/share_pages.py` üretir; `firebase deploy` bu betiği kendiliğinden çalıştırır. Çıktı klasörü `hosting/k/` git’e girmez. Sayfadaki “LEXA’da aç” düğmesi `lexa://kelime/<kart kimliği>` bağlantısıyla kelimeyi uygulamada açar. Adresi `share_pages.py` içindeki `slug` ile `WordLink.swift` içindeki `slug` aynı kuralla üretir; birini değiştirirsen öbürünü de değiştir.

**Yeni dil ya da seviye ekleme (sürüm gerekmez)**

Diller ve seviyeler `hosting/catalog/v1.json` dosyasından gelir. 1.0.5 (13) sonrasındaki sürümler bu dosyayı açılışta okur; 1.0.5 ve öncesi okumaz, yalnızca `words/v1.json` ile en/de/es görür.

Yayındaki diller:

| Dil | Kod | Kelime | Seviyeler | Sınav hedefi | Yayın |
|---|---|---|---|---|---|
| İngilizce | `en` | 8.250 | A1–C2 | IELTS, TOEFL, YDS | ilk sürümden beri |
| Almanca | `de` | 7.769 | A1–C2 | — | ilk sürümden beri |
| İspanyolca | `es` | 6.308 | A1–C2 | — | ilk sürümden beri |
| Fransızca | `fr` | 4.515 (A1 691, A2 1.088, B1 1.546, B2 888, C1 266, C2 36) | A1–C2 | — | 20 Aralık 2026, yalnızca Hosting; 3.228 kelime [Lexique 3](http://www.lexique.org/) sıklık listesinden (`fr-lexique-*.json`) |

Adım adım (Fransızca böyle eklendi):

1. **Kataloğa dili ekle.** `hosting/catalog/v1.json` içindeki `languages` listesine:
   ```json
   {
    "code": "fr", "name": {"tr": "Fransızca", "en": "French"}, "nativeName": "Français", "flag": "🇫🇷",
    "tint": "#B8D3EE", "speechCode": "fr-FR",
    "levels": ["A1", "A2", "B1", "B2", "C1", "C2"], "defaultLevel": "B1",
    "alphabet": "abcdefghijklmnopqrstuvwxyz",
    "words": "words/v2/fr.json"
   }
   ```
   İsteğe bağlı alanlar: `exams` (sınav hedefi; `ielts`, `toefl`, `yds`), `hiddenGames` (o dilde gizlenecek oyunlar, ör. alfabesi olmayan diller için harfle oynanan `["hangman", "wheel", "search"]`), `enabled: false` (listede gösterme; seçmiş kullanıcılar kullanmaya devam eder), `minBuild` (en düşük uygulama derlemesi). `alphabet` Harf Tahmini klavyesidir; aksanlı harfler (é, ç…) yazılmaz, oyunda aksansız hâlleriyle eşleşir.
2. **Kelimeleri seviye başına bir dosyaya yaz:** `tools/words/batches/<dil>-<seviye>-01.json` (ör. `fr-A1-01.json`). Her kartta `term` (isimler artikeliyle: "la voiture"), `meaning`, `pos`, `level`, `example`, `exampleTr`, `ipa`, `usage`, `synonyms`, `topics` ve İngilizce açıklama için `meaningEn`, `exampleEn`, `usageEn` olmalı. Örnek: [`fr-A1-01.json`](tools/words/batches/fr-A1-01.json). Her seviyede en az 15 kelime olsun (alıştırmalar daha azında komşu seviyelerle tamamlanır).
3. **Her dosyayı denetle:** `python3 tools/words/validate.py tools/words/batches/fr-A1-01.json --lang fr --level A1`. "örnek cümlede kelime görünmüyor" uyarısı artikel ya da çekim farkından geliyorsa sorun değildir; hatalar düzeltilmeden ekleme yapılmaz.
4. **Seviyeler arası tekrarı temizle.** Aynı kelime iki seviyede olmasın; olursa uygun olan seviyede bırak (Fransızcada 7 kelime A2'de bırakılıp B1'den çıkarıldı). `merge.py` yayındaki tekrarları zaten reddeder, bu yüzden dosyaları kolaydan zora sırayla ekle.
5. **Ekle:** her seviye için `python3 tools/words/merge.py tools/words/batches/fr-A1-01.json --lang fr --level A1`. Kartlar `hosting/words/v2/fr.json`'a yazılır; yeni diller `words/v1.json`'a girmez.
6. **Kataloğu ve dosyaları denetle:** `python3 tools/words/validate.py --catalog`. Hata varsa yayına alma. "uygulamadaki yedek farklı" uyarısı normaldir (bkz. 9).
7. **Simülatörde dene (yayına almadan):** `hosting` klasörünü yerelde sun ve Debug derlemeyi bu adreslerle başlat:
   ```bash
   cd hosting && python3 -m http.server 8765 --bind 127.0.0.1
   ```
   ```bash
   xcrun simctl launch booted com.lexa-learning.app -lexaOnboarding 0 -lexaCatalogURL http://localhost:8765/catalog/v1.json -lexaWordsHost http://localhost:8765/
   ```
   Dil listesinde yeni dil çıkmalı, seçince kelimeleri inmeli; seviye adımı, Bugün kartı ve Günlük Pratik o dilin kelimeleriyle açılmalı. Önceki denemelerin önbelleği karışmasın diye uygulamayı silip yeniden kurmak en temizi.
8. **Yayına al:** `firebase deploy --only hosting`. Sonra doğrula:
   ```bash
   curl -s https://lexa-learning.web.app/catalog/v1.json | python3 -c "import json,sys; print([l['code'] for l in json.load(sys.stdin)['languages']])"
   ```
9. **Sonraki uygulama sürümünde** yayındaki kataloğu uygulamaya kopyala (internetsiz ilk açılışta da yeni dil listede olsun):
   ```bash
   cp hosting/catalog/v1.json Lexa/Resources/catalog.json
   ```

Seviye eklemek için `levels` listesine bir kayıt ekle (sıra kolaydan zora) ve dilin `levels` listesine kodunu yaz:
```json
{"code": "N5", "name": {"tr": "Başlangıç", "en": "Beginner"}, "tint": "#BAE4D6", "tintDark": "#1F3D35", "color": "#2F6F62", "promotionTarget": 150}
```
`tint`/`tintDark` seviye kutusunun açık/koyu zeminidir, `color` seviye noktası ve widget vurgusudur, `promotionTarget` bir üst seviyeye geçmek için gereken “Biliyorum” sayısıdır. Renk verilmezse uygulama pastel tonlardan birini seçer.

Kurallar:
- Var olan bir dilin ya da seviyenin `code` değerini değiştirme ve silme; kullanıcıların ilerlemesi bu kodlara bağlıdır. Dili gizlemek için `enabled: false` kullan.
- Yeni diller ve yeni seviyeler `words/v1.json`'a girmez: eski sürümler bilinmeyen bir dil ya da seviye görünce dosyanın tamamını okuyamaz. Araçlar bunu kendiliğinden uygular.
- Kelimesi indirilemeyen dil seçilemez (kartın altında uyarı çıkar); başka cihazda seçilmişse Bugün ekranında “Tekrar dene” gösterilir.

Katalogun yapısı değişirse `catalog/v2.json` olarak yayınla; eski uygulama sürümleri `v1`'i okumaya devam eder.

Arama önce yerel listeye bakar; tam eşleşme yoksa 400 ms sonra iki API'ye paralel istek atar ve sonucu önbelleğe alır.

---

## Firebase

Proje: **lexa-learning** · Plan: **Spark (ücretsiz)**

| Servis | Durum |
|---|---|
| Authentication — e-posta/şifre | ✅ Açık |
| Cloud Firestore — `(default)`, `eur3` | ✅ Oluşturuldu |
| Güvenlik kuralları (`firestore.rules`) | ✅ Yüklendi ve test edildi |

Kurallar: kullanıcı yalnızca kendi `users/{uid}` dokümanını okuyup yazabilir; izin listesinde olmayan alanlar reddedilir.

Kuralları değiştirdikten sonra yüklemek için:

```bash
firebase login
firebase deploy --only firestore,auth --project lexa-learning
```

---

## Firebase Cloud Messaging

Profil → Bildirimler → LEXA duyuruları bu cihaza özeldir. Ayrı izin istenmez: iOS bildirim izni verilmişse ve kullanıcı bu ayara hiç dokunmadıysa duyurular otomatik açılır (günün kelimesi kapalı olsa da). Elle kapatılan tercih korunur. Günün kelimesi hatırlatıcısı cihazda zamanlanmaya devam eder. Duyurular açılınca APNs kaydı alınır, uygulama Firebase Messaging’e kaydolur ve `lexa_announcements` konusuna abone olur. Giriş yapmış kullanıcıda kurulum kimliği (FID) `users/{uid}.pushInstallations` alanına yazılır; kişiye özel bildirim bu kimlikle gönderilir.

- Apple uygulama kimliği `com.lexa-learning.app` için Push Notifications açık olmalı. [Firebase Cloud Messaging ayarlarında](https://console.firebase.google.com/project/lexa-learning/settings/cloudmessaging) iOS uygulamasının test ve üretim ortamlarına uygun APNs kimlik doğrulama anahtarını kontrol et. Özel anahtarı depoya ekleme.
- Duyurular için Firebase konsolunda hedef olarak `lexa_announcements` konusunu seç. Konu herkese açıktır. Kişisel veri gönderme.
- Bildirimde özel veri alanı olarak `route` anahtarına `daily_word` değeri verirsen dokunulduğunda Pratik içindeki günün kelimesi açılır. Diğer bildirimler uygulamayı açar.
- Teslimatı doğrulamak için önce yalnızca test cihazını hedefle. Simülatörde `simctl push` ile yapılan test, Firebase ve APNs bağlantısını sınamaz.

## AdMob

### Kullanıcıya göre reklamlar

[Firestore → users](https://console.firebase.google.com/project/lexa-learning/firestore/databases/-default-/data/~2Fusers) içinde kullanıcının profilini aç. `displayName` ile adı kontrol et. Aynı isimde birden fazla kişi varsa Authentication ekranındaki UID ile doğrula. Aynı belgedeki `adsEnabled` alanını Boolean olarak değiştir. `false` tüm reklamları kapatır. `true` genel ayarlarda açık olan alanlara izin verir. Sunucudan doğrulanmamış veya geçersiz değer reklam açmaz.

Geçiş sırasında mevcut hesaplara `false` yazıldı. Yeni sürüm profil kaydında bu alanı korur. Yeni hesaplarda profil oluşturulduğunda alan otomatik olarak `true` ile başlatılır. Eski sürüm belgeyi tamamen değiştirirse veya alan silinirse yeni sürüm, geçişten önce açılan hesaplara `false`, sonrakilere `true` yazar.

Misafirin ilk güncellemede cihazda misafir kaydı varsa reklamlar kapalı kalır. Yeni misafirlerde açıktır. Bu değer cihazda saklanır ve uygulama verileri silindiğinde sıfırlanır.

### Genel reklam ayarları

[Firestore → config → ads](https://console.firebase.google.com/project/lexa-learning/firestore/databases/-default-/data/~2Fconfig~2Fads) belgesindeki alanları düzenleyip kaydet. Değişiklikler uygulama açıkken dinlenir. Belge yoksa veya sunucudan doğrulanamazsa reklam gösterilmez.

| Alan | Tür | Başlangıç | Kontrol ettiği alan |
|---|---|---|---|
| `enabled` | Boolean | true | Genel izin. Kapalıyken diğer seçimler saklanır ve hiçbir reklam istenmez. |
| `today_enabled` | Boolean | true | Bugün |
| `explore_enabled` | Boolean | true | Keşfet |
| `quiz_enabled` | Boolean | true | Soru ekranı |
| `result_enabled` | Boolean | true | Günlük pratik ve alıştırma sonuçları |
| `app_open_enabled` | Boolean | true | Açılış |
| `app_open_every` | Number | 3 | Kaç açılışta bir reklam deneneceği |
| `app_open_daily_limit` | Number | 1 | Cihaz başına günlük en fazla açılış reklamı |

Sayı alanlarına pozitif tam sayı gir. Örneğin aralık 3 ve sınır 2 ise uygulama 3. ve 6. açılışlarda reklam göstermeyi dener. Atlanan gösterimler günlük sınırdan düşmez. Eksik veya geçersiz sayı açılış reklamını kapatır. Ayar değişikliği sayacı sıfırlamaz. Açılmış bir tam ekran reklam kendiliğinden kapanmaz.

Misafirler de bu belgeyi okuyabilir. Belgeye özel bilgi ekleme. Uygulama istemcilerinin yazma ve koleksiyonu listeleme izni yoktur.

Bugün ve Keşfet ekranlarının sonunda, soruların altında ve pratik sonuçlarında 320 × 50 banner kullanılır. Arama sırasında Keşfet reklamı gizlenir. Soru geçişlerinde aynı banner korunur. Reklam sığmazsa veya yüklenemezse alan kapatılır.

Sayaç cihazın yerel gününe göre sıfırlanır. Arka plandan dönüş sayılır. İzin penceresi ve sekme değişimi sayılmaz. Uygulama reklamı bir önceki açılışta yüklemeye çalışır. Pratiğe dönerken veya başka bir pencere açıkken reklam atlanır. Soğuk başlangıçta açılış ekranı en fazla 1,5 saniye reklam bekler. AdMob’da açılış reklamının videosu ve sabit sıklık sınırı kapalıdır.

`GADApplicationIdentifier` ve yerleşim kimlikleri `project.yml` ile `Lexa/Info.plist` içinde bulunur. Debug yalnızca Google’ın test birimlerini kullanır. Profil ekranındaki gizlilik seçenekleri Google UMP gerektirdiğinde görünür. App Store geliştirici sitesi kökündeki `hosting/app-ads.txt` dosyasını sonraki dağıtımlarda koru.

Sonuç ekranını Debug derlemesinde açmak için `-lexaDemo practice -lexaResult YES` kullan. Yayın öncesinde AdMob’daki uygulama doğrulamasını, reklam sunumu durumunu, gizlilik politikasını ve App Store Connect veri beyanlarını kontrol et.

## Test

### Demo modu (yalnızca Debug derleme)

Uygulamayı örnek verilerle doğrudan istenen ekranda açar:

```bash
xcrun simctl launch booted com.lexa-learning.app -lexaDemo today      # today | explore | practice | drills | done | widgets | profile
xcrun simctl launch booted com.lexa-learning.app -lexaOnboarding 0    # kurulum akışı
```

`done` → bugünkü pratiği tamamlanmış hâliyle açar.

Eş ya da zıt anlam turunu açmak için `-lexaRelations synonym|antonym` ekle; `-lexaPick right|wrong` ilk soruyu cevaplar:

```bash
xcrun simctl launch booted com.lexa-learning.app -lexaDemo practice -lexaRelations synonym -lexaPick right
```

Bir oyunu doğrudan açmak için:

```bash
xcrun simctl launch booted com.lexa-learning.app -lexaDemo game -lexaPlay YES -lexaGame fishing
```

| Bölüm | Oyun kodları (`GameKind`) |
|---|---|
| Aksiyon | `fishing`, `space`, `frog`, `rally`, `mole`, `tower`, `slingshot`, `basketball`, `balloon`, `penalty`, `fruit` |
| Kelime bulmacaları | `memory`, `wheel`, `search`, `bridge`, `hangman`, `riddle`, `sentence`, `fast` |
| Dinle ve konuş | `listen`, `speak` |

### TipKit ipuçları

Yeni bir simülatörde Bugün’de kartı kaydır, Keşfet’te aradığın bir kelimeyi kaydet ve Pratik’te günlük testi başlat. Her ipucu kendi ekranında bir kez görünür ve ilgili işlemi yapınca veya çarpıya dokununca kapanır. Uygulamayı yeniden açtığında ve arayüz dilini değiştirdiğinde ipuçlarının tekrarlanmadığını kontrol et. Gösterim geçmişi cihazda tutulur ve demo modu bu geçmişi sıfırlamaz.

### Elle test edilmesi gerekenler

- [ ] Hesap oluştur → Firestore'da `users/{uid}` dokümanı oluşuyor mu?
- [ ] Misafirken kaydedilen kelimeler hesap açınca korunuyor mu?
- [ ] Çıkış yap → tekrar giriş → veriler geri geliyor mu?
- [ ] Şifre sıfırlama e-postası geliyor mu?
- [ ] Günlük pratik: 5 soru, sonuç ekranı, seri artışı
- [ ] Kelime kartı: paylaş, kaydet ve dinle düğmeleri dokununca çalışıyor; kart yana kayıyor, sayfa kartın üstünden de aşağı kayıyor mu?
- [ ] Günün kelimesi: fotoğraf (fotoğrafı olan kelimede), makale bağlantısı, paylaşılan bağlantı WhatsApp’ta önizlemeyle görünüyor ve “LEXA’da aç” kelimeyi açıyor mu?
- [ ] Alıştırma: 12+ doğruda sonraki adım açılıyor mu, 11 ve altında "Tekrar Dene"
- [ ] Keşfet araması: yerel sonuç, çevrim içi sonuç, internet kapalıyken hata mesajı
- [ ] Bildirim izni: ver / reddet / Ayarlar'dan geri aç
- [ ] Widget: kilit ekranı ve ana ekrana ekle, seçilen sıklıkta kelime değişiyor mu?
- [ ] Koyu mod ve büyük yazı boyutu (Dynamic Type)

---

## Açık konular

- **Destek e-postası:** `lexalearning01@gmail.com` (`Lexa/Features/Profile/SettingsScreens.swift` ve Firebase Hosting sayfaları).
- **Kelime listesi:** 26.842 kart (İngilizce 8.250, Almanca 7.769, İspanyolca 6.308, Fransızca 4.515); yeni paketler `tools/words/merge.py` ile eklenebilir.
- **MyMemory kotası:** Kullanıcı sayısı artarsa `de=<e-posta>` parametresiyle günlük kota 50.000 karaktere çıkarılabilir.

---

## Lisanslar

- Yazı tipleri: [Newsreader](https://fonts.google.com/specimen/Newsreader), [IBM Plex Sans](https://fonts.google.com/specimen/IBM+Plex+Sans) — SIL Open Font License (`Lexa/Resources/Fonts/OFL-*.txt`)
- Sözlük verileri: Free Dictionary API, MyMemory
- Kelime fotoğrafları: Wikimedia Commons; çeken kişi ve lisans her kartta yazar
