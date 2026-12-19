# SporTakip – Günlük Aktivite ve Enerji Modülü (Plan)

**Amaç:** Kullanıcının o gün beslenme yoluyla kaç kalori alması gerektiğini tahmin etmek.

Günlük ekranın en üstünde üç değer gösterilir:

1. **Tahmini toplam enerji harcaması (TDEE)**
2. **Hedeflenen kalori açığı** (kas kazanımı hedefinde fazlası)
3. **Bugün tüketilmesi önerilen kalori**

Tüm enerji değerleri **tahminidir** ve arayüzde, dışa aktarımda ve yedekte bu şekilde etiketlenir.

## Mimari

| Katman | Dosya | Görev |
|---|---|---|
| Core (saf Swift, Linux'ta test edilir) | `Core/Energy.swift` | Profil tipleri, MET tablosu, Mifflin-St Jeor BMR, net MET, adım enerjisi, kuvvet antrenmanı tahmini, Apple Health antrenmanı eşleştirme, günlük enerji hesabı, kalori hedefi, 2-4 haftalık eğilim değerlendirmesi |
| Core | `Core/BackupFormat.swift` | Yedek formatı v3 (profil, manuel adım, aktiviteler); v1 ve v2 dosyaları okunmaya devam eder |
| SwiftData | `Models/ActivityModels.swift` | `UserProfile`, `DailyActivity` (Apple Health önbelleği), `ManualStepEntry`, `ManualActivity` |
| Servis | `Services/HealthKitService.swift` | İsteğe bağlı, **salt okunur** HealthKit erişimi |
| Servis | `Services/ActivityService.swift` | Manuel adım/aktivite CRUD, bitirilen antrenmanlardan aktivite kaydı, profil |
| Servis | `Services/EnergyCalculationService.swift` | SwiftData'dan gün girdisini kurar; geçmiş ortalama, haftalık ortalama, hedef ve eğilim |
| Arayüz | `Features/Activity/*` | Günlük ekran, aktivite ekleme, profil, istatistikler |

### Migrasyon

* Yeni entity'ler (`UserProfile`, `DailyActivity`, `ManualStepEntry`, `ManualActivity`) `AppSchema.models` listesine eklenir.
* Bütün alanlar varsayılanlı veya opsiyoneldir, böylece SwiftData hafif migrasyonu uygular.
* Mevcut tablolara dokunulmaz.
* CI, eski sürümle (b04bf69) oluşturulmuş gerçek veritabanını yeni sürümle açar. Ardından eski verilerin korunduğunu ve profilin oluşturulduğunu doğrular.

### Gizlilik

* HealthKit yalnızca **okuma** izni ister ve Apple Health'e hiçbir şey yazmaz.
* Sağlık verisi cihazdan **hiçbir servise gönderilmez**. Uygulamanın ağ erişimi yoktur.
* ChatGPT dışa aktarımında aktivite ve sağlık verileri **ayrı bir anahtarla** isteğe bağlıdır ve varsayılan olarak kapalıdır. Kullanıcı metni kendisi kopyalar.
* Yedeğe yalnızca kullanıcının girdiği veriler (profil, manuel adım, aktiviteler) yazılır. Apple Health önbelleği yedeklenmez.

## Enerji modeli

### Bileşenler

| Bileşen | Kaynak (öncelik sırasıyla) |
|---|---|
| Dinlenme enerjisi (REE) | 1. Apple Health dinlenme enerjisi: tam gün ve BMR'nin %80-125'i arasında ise kullanılır. 2. Bugün için son günlerin Apple Health dinlenme ortalaması kullanılır. 3. Hiçbiri yoksa Mifflin-St Jeor BMR kullanılır. |
| Günlük hareket | 1. Apple Health aktif enerjisi, Health antrenmanlarının enerjisi çıkarılarak. 2. Adım sayısı ve günlük yaşam payı (masa başı %10, hareketli iş %20 × BMR). 3. Profil aktivite seviyesi. |
| Manuel adımlar | Net yürüme enerjisi ≈ 0,5 kcal/kg/km. Adım uzunluğu = boy × 0,415. |
| Sporlar | Apple Health antrenmanı ölçülen değer olarak alınır. Manuel aktivite **net** MET ile hesaplanır: (MET − 1) × kg × saat. |
| Kuvvet antrenmanı | Set, dinlenme ve diğer süreler ayrı MET'lerle hesaplanır. Ölçüm yoksa toplam süre ve yoğunluk kullanılır. **Kaldırılan hacim kullanılmaz.** |
| TEF | Diğer bileşenlerin toplamının %10'u |

### Mükerrer sayım kuralları

1. **Health aktif enerjisi kullanıldığında**, adımlar ve Health'te kayıtlı antrenmanlar zaten bu değerin içindedir ve ayrıca eklenmez.
2. **Health antrenmanı ile manuel aktivite eşleşirse** (zaman çakışması %50'den fazla, ya da saat yoksa aynı gün, aynı tür ve benzer süre), manuel kayıt *"Apple Health'le eşleşti – tekrar sayılmadı"* olarak hariç tutulur. Her Health antrenmanı en fazla bir kayıtla eşleşir.
3. **"Saat/telefon üzerimdeydi" işaretli aktivite**, Health yönteminde aktif enerjiye dahil sayılır. Adım yönteminde ise o aktivitenin ima ettiği adımlar Health adımlarından düşülür.
4. **Manuel adımlar** yalnızca telefonun kaydetmediği hareketi temsil eder. Aynı gün telefonsuz yapılan bir sporun ima ettiği adımlar (örn. voleybol ≈ 25 adım/dk) manuel adımlardan düşülür.
5. **MET enerjisi net olarak eklenir** (MET − 1). BMR zaten dinlenme payını içerir.
6. **Profil aktivite katsayısı egzersizi içermez**, egzersiz ayrı eklenir. Antrenman süresi günlük yaşam payından düşülür.
7. **Planlanan bir aktivite**, aynı gün aynı türde gerçekleşen bir aktivite varsa sayılmaz.

### Tamamlanmamış gün (bugün)

Hesap yalnızca o ana kadarki aktiviteye dayanmaz. Gün sonu öngörülür:

* **REE:** tam gün.
* **Günlük hareket:** max(şimdiye kadar, son 14 tam günün ortalaması). Geçmiş yoksa profil tahmini kullanılır.
* **Sporlar:** yapılanlar ve planlananlar.
* "Şimdiye kadar" değeri ayrıca gösterilir.

Gelecek günler için yalnızca planlanan aktivitelerle öngörü yapılır. Geçmiş günler gerçekleşen veriyle hesaplanır.

### Eksik veri

Eksik veri **sıfır kabul edilmez**. Health değeri olmayan gün "veri yok" olarak işaretlenir ve bir sonraki yönteme düşülür. Kullanılan yöntem ekranda gösterilir.

## Kalori hedefi

```
önerilen = TDEE − hedef açığı − tahmin güvenlik payı + onaylanmış eğilim düzeltmesi
```

* **Hedef açığı:**
  * Yağ kaybı: min(500, %20 × TDEE)
  * Yağ azaltıp kas kazanımı: min(300, %10)
  * Koruma: 0
  * Kas kazanımı: −min(300, %10), yani fazla
* **Güvenlik payı:** Ölçülmemiş (tahmini) spor kalorisinin %25'i, en fazla 200 kcal. Egzersiz kalorilerinin tamamı hedefe eklenmez.
* **Alt sınır:** max(BMR, erkek 1500 / kadın 1200).
* **Toplam açık:** TDEE'nin %25'ini aşamaz.
* Sonuç 10'a yuvarlanır.
* Haftalık ortalama TDEE ve haftalık ortalama kalori hedefi gösterilir.

## 2-4 haftalık eğilim değerlendirmesi

* **Veri:**
  * Kilo: ölçümler ve Apple Health
  * Bel çevresi
  * Antrenman performansı: hareket başına tahmini 1RM, dönemin ilk ve ikinci yarısı karşılaştırılır
* **En az şart:** 14 günlük kilo aralığı ve 4 tartım. Aksi halde "yetersiz veri" denir ve **hiçbir değişiklik yapılmaz**.
* **Kilo eğilimi:** Doğrusal regresyonla haftalık % değişim hesaplanır ve hedef aralığıyla karşılaştırılır:
  * Yağ kaybı: −1,0 … −0,25
  * Rekompozisyon: −0,5 … +0,1
  * Koruma: ±0,25
  * Kas kazanımı: +0,1 … +0,5
* **Destekleyici sinyaller:** Bel azalırken kilo sabitse rekompozisyon başarılı sayılır. Açıkta performans düşüyorsa açık azaltılır.
* **Öneri:**
  * ±100-150 kcal önerilir.
  * **Yalnızca kullanıcı onaylarsa** uygulanır.
  * Son düzeltmeden en az 14 gün geçmiş olmalıdır.
  * Toplam düzeltme ±500 kcal ile sınırlıdır.

## Aşamalar

1. Core: `Energy.swift` ve birim testleri. Testler mükerrer kcal, eksik Health verisi, manuel adım, geçmiş tarihli aktivite, bugün öngörüsü, hedef sınırları ve eğilimi kapsar.
2. SwiftData modelleri ve profil başlangıç değeri (30, E, 177 cm, 80 kg, 93 cm, masa başı, haftada 2-3 gün, yağ azaltıp kas kazanımı).
3. Servisler: HealthKit (salt okunur, isteğe bağlı), Activity, EnergyCalculation. Antrenman bitince otomatik aktivite kaydı oluşur.
4. Arayüz: Aktivite sekmesi, profil, aktivite ekleme ve istatistikler.
5. Yedek v3 ve ChatGPT dışa aktarımı (performans JSON 1.2).
6. Entegrasyon ve migrasyon testleri, ardından CI.
