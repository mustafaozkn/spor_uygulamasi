# SporTakip – Geliştirme Planı v2

Mevcut SwiftUI + SwiftData mimarisi korunur. Her aşama ayrı commit olarak eklenir ve CI'da
(Core testleri + iOS derlemesi + simülatör entegrasyon testleri + migrasyon testi) doğrulanır.

## Mevcut durum analizi (tespit edilen sorunlar)

| Alan | Sorun |
|---|---|
| Alternatif hareket | `WorkoutService.replace` exercise_id'yi yerinde değiştiriyor → tamamlanmış setler yeni hareketin geçmişine geçiyor. |
| Otomatik değer | `complete()` boş tekrarı önceki değer/`reps_min` ile dolduruyor → kullanıcı girmediği veriyi kaydediyor. |
| Kaydetme | Her yerde `try? context.save()` → hatalar sessizce yutuluyor. |
| Birim | Birim yalnızca programda var; arayüz "kg" sabit. |
| Dinlenme sayacı | Bellekte; uygulama kapanınca kayboluyor. |
| Süreler | "Ortalama dinlenme" set tamamlama aralıklarından hesaplanıyor (set süresi dahil) → ölçüm gibi gösterilen tahmin. |

## Veri modeli ve migrasyon stratejisi

* Yeni alanların hepsi **varsayılan değerli veya opsiyonel** → SwiftData hafif (lightweight) migrasyonu
  otomatik uygular, mevcut kayıtlar korunur. Yeni entity yok; ekipman profili `Exercise` üzerinde.
* Ağırlıklar veritabanında **her zaman kg** saklanır (mevcut veriler zaten kg). Arayüz seçilen birimde
  (kg/lb) gösterir ve girişi kg'a çevirir. Program JSON'undaki `weight_unit` yalnızca JSON içindeki
  ağırlık değerlerinin birimini belirtir.
* CI'da **gerçek migrasyon testi**: önceki sürüm (b04bf69) simülatöre kurulup veri üretilir, yeni sürüm
  üzerine kurulur ve verilerin eksiksiz okunduğu doğrulanır.
* Yedek formatı v2: yeni alanlar opsiyonel; v1 yedekleri okunmaya devam eder.
* JSON şeması 1.1: yeni alanlar opsiyonel; 1.0 dosyaları değişmeden çalışır.

| Model | Yeni alanlar |
|---|---|
| `Exercise` | `incrementOverride`, `availableWeights`, `seatSettings`, `loadModeRaw`, `formNotes` |
| `Program` | `category` (gym/home), `routineType` |
| `TemplateExercise` | `trackingRaw` (reps/time), `perSide`, `durationMin/Max`, `targetWeight` |
| `WorkoutSession` | `category` |
| `SessionExercise` | `trackingRaw`, `perSide`, `durationMin/Max`, `targetWeight`, `loadModeRaw`, `equipmentSnapshot` |
| `SetEntry` | `startedAt`, `durationSeconds`, `repsLeft`, `repsRight` |

## Aşamalar

### Aşama 1 – Veri bütünlüğü
1. **Alternatif hareket:** Tamamlanmış set varsa hareket ikiye bölünür. Eski kayıt tamamlanan setlerle eski
   exercise_id altında kalır; kalan planlı setler yeni exercise_id ile yeni kayıt olur. Planlanan set sayısı
   ikisine paylaştırılır, böylece plan/tamamlanan karşılaştırması bozulmaz.
2. **Otomatik değer yok:** Tekrar (veya süre) girilmeden set tamamlanmaz. Ağırlıklı ekipmanda ağırlık
   da zorunlu. "Önceki" hücresine dokunarak kopyalama açık bir kullanıcı eylemi olarak kalır.
3. **Kaydetme hataları:** `Persistence.save` merkezi fonksiyonu; hata `SaveErrorCenter` ile kök ekranda
   uyarı olarak gösterilir.
4. **kg/lb:** `Units` modülü (Core), Ayarlar'da birim seçimi, bütün gösterim/giriş noktaları çevrilir.
   Artış adımları birime göre ayrı saklanır (kg: 2,5 · lb: 5).
5. **Dinlenme sayacı kalıcılığı:** Bitiş zamanı UserDefaults'a yazılır, açılışta geri yüklenir.

### Aşama 2 – Antrenman süreleri
* `SetEntry.startedAt` + `completedAt`. Ayarlarda isteğe bağlı **"Set başlatma"**: açıkken set
  numarasına dokunmak seti başlatır (dinlenme sayacı durur).
* `SessionTiming` (Core): set süresi, gerçek dinlenme (aynı hareket), hareket geçişi (farklı hareket),
  ölçülmemiş aralıklar, molalar (>15 dk) ve diğer süre **ayrı** hesaplanır. Set başlangıcı olmayan
  aralıklar "ölçülmedi" olarak gösterilir; tahmin edilip ölçüm gibi sunulmaz.
* Antrenman özeti ve geçmiş detayında süre dağılımı.

### Aşama 3 – Progressive overload motoru
* `ProgressionEngine` (Core): hedef aralık, hedef RIR, son antrenman, son 4 antrenmanın tahmini 1RM eğilimi
  ve eksik setler değerlendirilir → **artır / koru / azalt** + önerilen ağırlık + gerekçe listesi.
* Ağırlık, hareketin kullanılabilir ağırlık listesine veya artış adımına göre yuvarlanır.
* Kartta öneri + "Neden?" açıklaması; ağırlık yalnızca "Uygula" ile değişir.

### Aşama 4 – Ekipman profili
* Hareket bazlı artış adımı, kullanılabilir ağırlık listesi (aralık oluşturucu ile), koltuk ayarı,
  dambıl başına / toplam ağırlık, ekipman ve form notları.
* Antrenman kartında koltuk ayarı tek satır; ayarlar hareket menüsünden açılır.
* Dambıl başına modunda hacim ×2 hesaplanır (antrenman anındaki mod kayda kopyalanır).

### Aşama 5 – İstatistikler
* `BodyStats` (Core): 7 günlük hareketli ortalama, haftalık/aylık değişim (kilo ve bel).
* `MuscleStats` (Core): doğrudan setler (birincil kas) ve dolaylı katkı (ikincil kas × 0,5) ayrı.
* Planlanan / tamamlanan / atlanan set karşılaştırması (haftalık ve antrenman bazında).

### Aşama 6 – JSON sistemi (şema 1.1)
* Yeni opsiyonel alanlar: `category`, `routine_type`, `tracking` (`reps`/`time`), `per_side`,
  `duration_seconds_min/max` (veya `duration_seconds`), `target_weight`.
* `ProgramDiff` (Core): güncelleme ön izlemesinde gün/hareket ekleme-çıkarma-taşıma ve parametre
  değişiklikleri.
* Performans export 1.1: set başlangıç/bitiş, set süresi, ölçülen dinlenme, süre dağılımı, ekipman
  ayarları, atlanan setler.

### Aşama 7 – Ev antrenmanları
* `category: "home"` programlar: Core / Esneme / Hareketlilik rutinleri. Uygulama içi rutin oluşturucu
  (JSON gerekmez) ve JSON import.
* Ana sayfada ayrı "Ev rutinleri" bölümü. Ev rutinleri aktif spor programını ve A-B-C rotasyonunu
  **etkilemez**.
* Süre bazlı setlerde kronometre (set başlat → bitir) veya elle saniye girişi; taraf bazlı tekrarlarda Sol/Sağ alanları.

### Aşama 8 – Live Activities
* Widget Extension hedefi (`RestTimerWidget`) + ortak `RestActivityAttributes`.
* Kilit ekranı ve Dynamic Island'da geri sayım (`Text(timerInterval:)`). Uygulama arka plandayken de doğru akar.
* Ayarlardan kapatılabilir.

## Testler

| Tür | Kapsam |
|---|---|
| Core birim testleri (Linux + CI) | Mevcut testler aynen + Units, ProgressionEngine, SessionTiming, BodyStats, MuscleStats, ProgramDiff, şema 1.1 ve 1.0 uyumluluğu, yedek v1/v2 |
| Entegrasyon (simülatör, bellek içi veritabanı) | Alternatif değişiminde geçmişin korunması, program güncellemesinde geçmişin korunması, otomatik tekrar kaydı olmaması, ev rutini/rotasyon bağımsızlığı, birim dönüşümü, ekipman profili, süre ölçümü, sayaç kalıcılığı, yedek/geri yükleme, export |
| Migrasyon (simülatör, gerçek veritabanı) | Önceki sürümün verisi yeni sürümde eksiksiz okunur ve kullanılabilir |

## Durum

Bütün aşamalar uygulandı. CI'da (macOS 15, iOS Simulator) doğrulananlar:

| Kontrol | Nasıl |
|---|---|
| Çekirdek birim testleri (eski + v2) | `Tests/run_core_tests.sh` |
| Uygulama + Live Activity uzantısı derlemesi | `xcodebuild`, `.appex` gömülü mü kontrolü |
| Gerçek veritabanı migrasyonu | Şema v1'li sürüm (b04bf69) kurulup veri yazılır → yeni sürüm üzerine kurulur → `-SporTakipMigrationCheck` |
| 11 entegrasyon senaryosu | Bellek içi veritabanı, `-SporTakipSmokeTest` |

Otomatik doğrulanamayanlar (cihazda elle denenmeli): ekranların görünümü, Live Activity'nin kilit
ekranı / Dynamic Island görünümü (simülatörde widget derlenir ama ekranda doğrulanmaz), bildirimler.
