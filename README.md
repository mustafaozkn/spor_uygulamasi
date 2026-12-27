# SporTakip

Kişisel kullanım için, ChatGPT'nin hazırladığı antrenman programlarını **JSON ile içe aktaran**
iOS antrenman takip uygulaması. SwiftUI + SwiftData, internet gerektirmez.

## Xcode'da çalıştırma ve telefona yükleme

Gereksinimler: **Xcode 16 veya üzeri**, iOS 17+ iPhone.

1. Repoyu klonla ve `SporTakip.xcodeproj` dosyasını Xcode ile aç.
2. Sol panelde **SporTakip** projesine → **Signing & Capabilities** sekmesine git.
3. **Team** olarak kendi Apple ID'ni seç (ücretsiz hesap da olur).
   Bundle Identifier çakışma hatası alırsan `com.mustafaozkn.SporTakip` değerini benzersiz bir şeyle değiştir.
4. iPhone'u kabloyla bağla, üstteki cihaz menüsünden telefonunu seç ve **Run (⌘R)**.
5. İlk kurulumda telefonda: *Ayarlar → Genel → VPN ve Cihaz Yönetimi* → geliştirici sertifikasına güven.
   iOS 16+ için *Ayarlar → Gizlilik ve Güvenlik → Geliştirici Modu* açık olmalı.

6. Proje iki hedef içerir: **SporTakip** (uygulama) ve **RestTimerWidgetExtension** (kilit ekranı
   dinlenme sayacı). İkisinde de *Signing & Capabilities → Team* olarak aynı Apple ID'yi seç.
   Bundle ID'yi değiştirdiysen uzantınınkini de `<uygulama-id>.RestTimerWidget` yap.

7. **Apple Health (isteğe bağlı):** Uygulama hedefinde *Signing & Capabilities* altında **HealthKit**
   yetkisi `Config/SporTakip.entitlements` dosyasıyla tanımlıdır. Xcode imzalama sırasında bunu
   kendiliğinden ekler; "HealthKit capability" uyarısı çıkarsa *+ Capability → HealthKit* ile ekle.
   Uygulamada **Aktivite → profil simgesi → Apple Health verilerini kullan** ile okuma izni verilir.
   İzin verilmezse uygulama manuel kayıtlarla çalışır.

> Ücretsiz Apple hesabıyla yüklenen uygulamalar 7 gün sonra yeniden imzalanmalıdır (Xcode'dan tekrar Run).
> Veriler silinmez; yine de düzenli **yedek** almanı öneririm (Antrenman veya Aktivite ekranındaki ⚙︎ → Yedek al).

## Özellikler

**Program yönetimi**
- JSON dosyası seçerek veya metin yapıştırarak program içe aktarma; kaydetmeden önce ön izleme
- Ayrıntılı doğrulama (hata konumu + Türkçe açıklama); hata varsa hiçbir veri değişmez
- Yeni program olarak kaydetme veya mevcut programı güncelleme (yeni versiyon, eskisi arşivlenir)
- Versiyon geçmişi, her versiyonun orijinal JSON'u, JSON dışa aktarma
- Birden fazla program, aktif program seçimi, arşivleme

**Antrenman ekranı**
- Sıradaki günü tek dokunuşla başlatma (sıralı A → B → C rotasyonu, haftaya bağlı değil)
- Planlanan set/tekrar/dinlenme/RIR hedefleri, önceki antrenmanın değerleri her set satırında
- Ağırlık, tekrar, isteğe bağlı RIR; ısınma ve çalışma setleri ayrı
- Set tamamlayınca dinlenme sayacı otomatik başlar (−15 / +15 / Atla), arka planda bildirim
- Set ekleme/silme (kaydırarak), hareket sırasını değiştirme, alternatif hareketle değiştirme
- Yerleşik hareket kütüphanesi (164 hareket, internet gerekmez): Türkçe veya İngilizce arama ("barfiks", "lat çekiş", "göğüs dambıl", "leg curl"); alternatif seçerken aynı hareket kalıbından benzer hareket önerileri
- Klavye üstünde hızlı ± ağırlık (hareketin adımı veya kullanılabilir ağırlık listesi) / ±1 tekrar
- Süre bazlı (plank vb.) ve taraf bazlı (sol/sağ) setler
- İsteğe bağlı **set başlatma** (Ayarlar): set numarasına dokun → gerçek set, dinlenme ve geçiş süresi ölçülür
- Tekrar/ağırlık asla kullanıcı yerine doldurulmaz; eksik alan gösterilir
- Dinlenme sayacı uygulama kapatılıp açılsa da devam eder; kilit ekranında ve Dynamic Island'da **Live Activity**
- Alternatif hareket seçildiğinde o ana kadar yapılan setler eski hareketin geçmişinde kalır
- Başlangıç/bitiş saatleri; yarım kalan antrenmanı küçültüp sonra devam ettirme

**Progressive overload**
- Tekrar aralığı, hedef RIR, son performans ve son antrenmanların eğilimine göre **artır / koru / azalt**
  önerisi ve "Neden?" gerekçeleri — **"Uygula"ya basmadan uygulanmaz**
- Ekipmana göre artış adımı (Ayarlar, kg ve lb için ayrı); harekete özel adım ve **kullanılabilir ağırlık listesi**

**Ekipman profili** (hareket menüsü → Ekipman ayarları)
- Koltuk/makine ayarı (antrenman ekranında görünür), dambıl başına / toplam ağırlık
- Ekipman ve form notları, harekete özel artış adımı, salondaki ağırlık kademeleri
- Son kullanılan ağırlık yeni antrenmanda otomatik dolar
- Dambıl / makine / barbell varyasyonları farklı `exercise_id` ile ayrı geçmişe sahip
- Antrenman sonu özet: önceki antrenmana göre hacim/tekrar/ağırlık farkı ve yeni rekorlar

**Geçmiş ve istatistik**
- Günlük / haftalık / aylık geçmiş ve özetleri; geçmiş antrenmanları düzenleme
- Hareket bazlı grafik (en ağır set, tahmini 1RM, hacim, tekrar)
- Kişisel rekorlar ve ağırlığa göre tekrar rekorları
- Kas grubu başına haftalık **doğrudan ve dolaylı** set, haftalık antrenman sayısı
- Planlanan / tamamlanan / atlanan set karşılaştırması
- Antrenman süre dağılımı: ölçülen set, dinlenme ve geçiş süreleri; ölçülmeyen aralıklar ayrı gösterilir
- Vücut ağırlığı (7 günlük hareketli ortalama) ve bel çevresi; haftalık / aylık değişim

**Ev rutinleri**
- Core, esneme, hareketlilik rutinleri (uygulama içinde oluşturma veya JSON `category: "home"`)
- Süre ve tekrar bazlı hareketler; ana A-B-C rotasyonunu ve aktif programı etkilemez

**Günlük aktivite ve enerji** (Aktivite sekmesi)

Amaç, o gün beslenmeyle alınması gereken kaloriyi tahmin etmektir. Ekranın üstünde üç değer durur:
**tüketilmesi önerilen kalori**, **tahmini toplam harcama** ve **hedef açık**.

- Profil: yaş, cinsiyet, boy, kilo, bel, meslek (masa başı / hareketli), günlük hareket seviyesi,
  haftalık spor günü ve hedef (yağ kaybı / yağ azaltırken kas kazanımı / koruma / kas kazanımı).
- Apple Health (isteğe bağlı, **yalnızca okuma**):
  - Okunanlar: adım, mesafe, aktif ve dinlenme enerjisi, antrenmanlar, kilo, uyku.
  - Uygulama açılınca son 14 gün yenilenir; geçmiş günler gerektiğinde okunur.
  - Eksik veri sıfır sayılmaz.
- Manuel tahmini adımlar:
  - Hızlı ekleme +500, +1000, +2000; özel miktar; yürüme süresinden tahmin.
  - Düzenlenebilir ve silinebilir.
  - Health adımlarından ayrı gösterilir; toplam = Health + manuel.
- Manuel spor kaydı:
  - Türler: voleybol, halı saha, basketbol, yürüyüş, koşu, bisiklet, yüzme, tenis, core, esneme, diğer.
  - Alanlar: süre, yoğunluk, isteğe bağlı saat, not, favoriler ve hızlı süreler.
  - Bugün veya ileri bir gün için **planlanan** aktivite eklenebilir.
- Bitirilen SporTakip antrenmanı otomatik enerji kaydı olur.
  - Hesap süre, ölçülen set/dinlenme süresi, RIR ve kiloya dayanır; kaldırılan hacim kullanılmaz.
  - Kcal elle düzeltilebilir.
- Enerji: dinlenme enerjisi + günlük hareket + net MET ile aktiviteler + TEF. Bütün değerler **tahminidir**;
  Apple Health değerleri de cihazın tahmini olarak etiketlenir ("ölçülen" denmez).
  - Dinlenme: Mifflin-St Jeor her zaman ayrıca hesaplanır. Apple Health değeri yalnızca tam ve gün bittikten
    sonra okunmuş günlerde kullanılır; bugün için en az 3 böyle günün ortalaması alınır. Eksikse formül kullanılır,
    belirgin fark (≥ %10) kullanıcıya gösterilir.
  - "Nasıl hesaplandı?" ekranı bütün değerleri, kaynaklarını ve formülleri sayılarıyla gösterir.
- **Mükerrer sayım yok:**
  - Health aktif enerjisi kullanılıyorsa adımlar ve Health antrenmanları ayrıca eklenmez.
  - Health antrenmanıyla saatleri çakışan manuel kayıt "tekrar sayılmadı" olarak işaretlenir.
  - Saatli aktivitelerde, aynı saatlerde Apple Health'te kayıtlı aktif enerji düşülür (saatlik veri).
  - Saatleri çakışan manuel aktiviteler (ör. yürüyüş + ağırlık antrenmanı) ortak süreyi bir kez sayar.
- Manuel adımlar spora kendiliğinden sayılmaz: kullanıcı **günlük hareketlilik** ya da **spor aktivitesi** seçer;
  isteğe bağlı saat girilirse Health antrenmanları ve aktivitelerle karşılaştırılır. Adım toplamı Apple Health +
  manuel adımlardır.
- Gün bitmediyse hesap yalnızca o ana kadarki aktiviteye dayanmaz: o ana kadarki hareket + kalan uyanık saatler
  için son 14 tam günün ortalaması, planlanan sporlar eklenerek **gün sonuna öngörülür**. Telefonun/saatin
  kaydedemediği gündelik hareket için bir pay eklenir.
- Kalori hedefi: ölçülü açık (yağ kaybı %20 / en fazla 500, rekompozisyon %10 / en fazla 300).
  - Tahmini spor kalorisinin bir kısmı hedefe eklenmez.
  - Toplam açık sınırı: rekompozisyon %15, yağ kaybı %25. Alt sınır: rekompozisyonda BMR × 1,1.
  - Haftalık ortalama harcama ve hedef gösterilir.
- 2-4 haftalık **kilo, bel ve antrenman performansı** eğilimi:
  - Hedefe göre ±100-150 kcal önerilir.
  - **Yalnızca onaylarsan** uygulanır. Veri yetersizse hiçbir değişiklik yapılmaz.
- **Haftalık enerji raporu** (Aktivite → Haftalık enerji raporu):
  - Geçmiş haftalar arasında gezilebilir; yalnızca tamamlanmış günler analiz edilir.
  - Ortalama günlük harcama ve dağılımı (dinlenme, günlük hareket, spor, TEF), en yüksek/düşük gün.
  - Antrenman ve dinlenme günlerinin ortalama harcaması, adım ve aktivite süreleri, önceki haftayla fark.
  - Kilo ve bel değişimi, 2-4 haftalık eğilim yorumu.
  - Gelecek hafta için önerilen günlük alım; veri yeterliyse antrenman ve dinlenme günü için ayrı.
  - Az veri varsa önceki hafta da hesaba katılır; rapor metin olarak paylaşılabilir/kopyalanabilir.
- İstatistikler (7/30/90 gün):
  - Adımlar (Health/manuel) ve günlük ortalama
  - Tahmini harcama ve hedef
  - Antrenman ve dinlenme günleri, türe göre süre
  - Kilo ve bel değişimi, haftalık ortalama enerji
- **Tüm enerji değerleri tahminidir.** Apple Health'e hiçbir şey yazılmaz ve sağlık verisi hiçbir yere gönderilmez.

**Veri**
- Cihazda kalıcı saklama (SwiftData), tamamen çevrimdışı
- Tam yedek alma / geri yükleme (geri yükleme öncesi otomatik güvenlik kopyası)
- ChatGPT için son N günün performans verisini dışa aktarma + hazır prompt
  (isteğe bağlı olarak profil, günlük adım/aktivite, tahmini enerji ve kalori hedefi; varsayılan kapalı)
- Tek antrenman dışa aktarma: Geçmiş → antrenman → **Dışa aktar** (veya satıra uzun bas / sağa kaydır,
  ya da antrenman bitiş özetinden). ChatGPT analiz metni, JSON veya set bazlı CSV tablo
- Yedek formatı v3: profil, manuel adım ve aktiviteler dahil (Apple Health önbelleği yedeğe yazılmaz)
- Açık / koyu / sistem teması, kg / lb birimi (veri her zaman kg saklanır)
- Kaydetme hataları kullanıcıya bildirilir

## Mimari

```
SporTakip/
├── App/            Uygulama girişi, sekmeler
├── Core/           Saf Swift mantığı (UI ve veritabanından bağımsız, test edilebilir)
│   ├── ProgramSchema.swift   JSON şeması, doğrulayıcı, export
│   ├── Progression.swift     Karşılaştırma, rekor yardımcıları
│   ├── ProgressionEngine.swift  Artır / koru / azalt karar motoru
│   ├── Units.swift           kg/lb, kullanılabilir ağırlıklar
│   ├── Analytics.swift       Süre dağılımı, hareketli ortalama, kas setleri, plan uyumu
│   ├── ProgramDiff.swift     Program versiyonları arası fark
│   ├── Rotation.swift        Sıralı rotasyon
│   ├── Metrics.swift         Hacim, 1RM, rekorlar, biçimlendirme
│   ├── BackupFormat.swift    Versiyonlu yedek ve performans export formatları
│   ├── Energy.swift          BMR, MET, mükerrer sayım kuralları, günlük enerji, kalori hedefi, eğilim
│   └── Equipment.swift
├── Models/         SwiftData modelleri (ActivityModels.swift: profil, Health önbelleği, manuel adım/aktivite)
├── Services/       Import, antrenman, geçmiş, yedek, dinlenme sayacı,
│                   HealthKitService (salt okunur), ActivityService, EnergyCalculationService
├── Features/       Ekranlar (Home, Activity, Workout, History, Stats, Programs, Body, Settings)
├── Components/     Ortak UI parçaları
└── Resources/      Varlıklar ve örnek program
Shared/             Uygulama ve widget'ın ortak kodu (Live Activity tanımı)
RestTimerWidget/    Kilit ekranı / Dynamic Island dinlenme sayacı (WidgetKit uzantısı)
```

Yeni model alanlarının hepsi varsayılan değerli veya isteğe bağlıdır; SwiftData eski veritabanını
otomatik (hafif) migrasyonla açar. Geliştirme planı: [`docs/DEVELOPMENT_PLAN.md`](docs/DEVELOPMENT_PLAN.md),
aktivite ve enerji modülü: [`docs/ACTIVITY_ENERGY_PLAN.md`](docs/ACTIVITY_ENERGY_PLAN.md).

Veri modeli üç katmanı birbirinden ayırır:

| Katman | Model | Görev |
|---|---|---|
| Exercise | `Exercise` | Kalıcı hareket kimliği (`exercise_id`) ve özellikleri |
| Workout Template | `Program` → `ProgramVersion` → `WorkoutDay` → `TemplateExercise` | İçe aktarılan program; her güncelleme yeni versiyon |
| Workout Session | `WorkoutSession` → `SessionExercise` → `SetEntry` | Gerçekte yapılan antrenman; şablona bağlı değildir, gerekli bilgileri kopyalar |

Böylece program 20 kez değişse de bir hareketin altı ay önceki ağırlıkları `exercise_id` üzerinden görülebilir.

## JSON şeması

Ayrıntılar: [`docs/JSON_SCHEMA.md`](docs/JSON_SCHEMA.md) · Örnek: [`docs/example_program.json`](docs/example_program.json)

Uygulama içinde: **Programlar → JSON şeması ve ChatGPT promptu** veya **Ayarlar → ChatGPT**.

## Testler

`Tests/CoreTests` klasöründeki testler, `Core/` altındaki saf mantığı (şema doğrulama, rotasyon,
progresyon, rekorlar, yedek formatı) doğrular. macOS veya Linux'ta Swift ile:

```bash
./Tests/run_core_tests.sh
```

Her push'ta GitHub Actions:

1. Çekirdek birim testlerini çalıştırır,
2. Uygulamayı (widget uzantısıyla) iOS Simulator için derler,
3. **Migrasyon testi:** şema v1'li eski sürümü kurup gerçek veritabanına veri yazar, yeni sürümü
   üzerine kurar ve verinin eksiksiz okunduğunu doğrular (`-SporTakipMigrationCheck`),
4. **Entegrasyon testleri:** bellek içi veritabanında; hareket değişiminde ve program güncellemesinde
   geçmişin korunması, otomatik doldurma yapılmaması, ev rutini izolasyonu, kg/lb, ekipman profili,
   süre ölçümü, dinlenme sayacı kalıcılığı, yedek v2 ve dışa aktarım (`-SporTakipSmokeTest`).
