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

> Ücretsiz Apple hesabıyla yüklenen uygulamalar 7 gün sonra yeniden imzalanmalıdır (Xcode'dan tekrar Run).
> Veriler silinmez; yine de düzenli **yedek** almanı öneririm (Ayarlar → Yedek al).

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
- Klavye üstünde hızlı ±2,5 kg / ±1 tekrar butonları, "Sonraki" ile alanlar arası geçiş
- Başlangıç/bitiş saatleri; yarım kalan antrenmanı küçültüp sonra devam ettirme

**Progressive overload**
- Bütün çalışma setlerinde üst tekrar sınırına ulaşılınca ağırlık artırma önerisi — **"Uygula"ya basmadan uygulanmaz**
- Ekipmana göre artış adımı (Ayarlar'dan değiştirilebilir)
- Son kullanılan ağırlık yeni antrenmanda otomatik dolar
- Dambıl / makine / barbell varyasyonları farklı `exercise_id` ile ayrı geçmişe sahip
- Antrenman sonu özet: önceki antrenmana göre hacim/tekrar/ağırlık farkı ve yeni rekorlar

**Geçmiş ve istatistik**
- Günlük / haftalık / aylık geçmiş ve özetleri; geçmiş antrenmanları düzenleme
- Hareket bazlı grafik (en ağır set, tahmini 1RM, hacim, tekrar)
- Kişisel rekorlar ve ağırlığa göre tekrar rekorları
- Kas grubu başına haftalık çalışma seti, haftalık antrenman sayısı
- Ortalama antrenman süresi ve set arası dinlenme süresi
- Vücut ağırlığı ve bel çevresi takibi

**Veri**
- Cihazda kalıcı saklama (SwiftData), tamamen çevrimdışı
- Tam yedek alma / geri yükleme (geri yükleme öncesi otomatik güvenlik kopyası)
- ChatGPT için son N günün performans verisini dışa aktarma + hazır prompt
- Açık / koyu / sistem teması

## Mimari

```
SporTakip/
├── App/            Uygulama girişi, sekmeler
├── Core/           Saf Swift mantığı (UI ve veritabanından bağımsız, test edilebilir)
│   ├── ProgramSchema.swift   JSON şeması, doğrulayıcı, export
│   ├── Progression.swift     Progressive overload önerisi, karşılaştırma
│   ├── Rotation.swift        Sıralı rotasyon
│   ├── Metrics.swift         Hacim, 1RM, rekorlar, biçimlendirme
│   ├── BackupFormat.swift    Versiyonlu yedek ve performans export formatları
│   └── Equipment.swift
├── Models/         SwiftData modelleri
├── Services/       Import, antrenman, geçmiş, yedek, dinlenme sayacı
├── Features/       Ekranlar (Home, Workout, History, Stats, Programs, Body, Settings)
├── Components/     Ortak UI parçaları
└── Resources/      Varlıklar ve örnek program
```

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

Her push'ta GitHub Actions hem bu testleri hem de iOS Simulator derlemesini çalıştırır.
