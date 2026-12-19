# SporTakip – Program JSON Şeması (v1.0)

Bu belge, ChatGPT tarafından üretilen antrenman programlarının uygulamaya
**import** edilebilmesi için kullanılan JSON formatını tanımlar.
Tam bir örnek: [`example_program.json`](example_program.json)

## Temel ilkeler

| Kavram | Açıklama |
|---|---|
| `exercise_id` | Hareketin **kalıcı** kimliği. Bütün geçmiş (ağırlık, rekor, grafik) bu kimlik üzerinden birleştirilir. Bir kez verildikten sonra değiştirilmemelidir. |
| `entry_id` | Hareketin programdaki **kaydının** kimliği. `exercise_id`'den ayrıdır; aynı hareket bir programda iki kez yer alabilir. Verilmezse `<gün id>_<exercise_id>` olarak üretilir. |
| `program_id` | Programın kalıcı kimliği. Güncellemede aynı kalmalıdır. |
| `program_version` | Her güncellemede artırılır. Eski versiyonlar uygulamada arşivlenir. |

* Eşleştirme **yalnızca** `exercise_id` ile yapılır. İsim benzerliği sadece uyarı olarak gösterilir.
* Ekipman varyasyonları **farklı** `exercise_id` almalıdır:
  `dumbbell_bench_press`, `barbell_bench_press`, `machine_chest_press` → ağırlık geçmişleri ayrı tutulur.
* Kimlik biçimi: küçük harf, rakam, `_`, `-`, `.`; harf veya rakamla başlar; en fazla 64 karakter.
* Antrenman geçmişi programdan bağımsız saklanır: program güncellense veya silinse bile geçmiş kayıtlar silinmez.

## Üst seviye alanlar

| Alan | Tip | Zorunlu | Açıklama |
|---|---|---|---|
| `schema_version` | string | ✓ | `"1.0"`. `1.x` sürümleri okunur; bilinmeyen alanlar uyarıyla yok sayılır. |
| `program_id` | string | ✓ | Kalıcı program kimliği. |
| `program_version` | int ≥ 1 | ✓ | Program versiyonu. |
| `name` | string | ✓ | Program adı. |
| `description` | string | | Açıklama. |
| `days_per_week` | `{min, max}` | | Haftalık gün aralığı (1–7). |
| `rotation` | string | | Yalnızca `"sequential"` (varsayılan). |
| `weight_unit` | string | | `"kg"` (varsayılan) veya `"lb"`. |
| `exercise_library` | dizi | | Alternatif hareketlerin tam tanımları (bkz. aşağı). |
| `workouts` | dizi | ✓ | En az bir antrenman günü. |

## `workouts[]`

| Alan | Tip | Zorunlu | Açıklama |
|---|---|---|---|
| `id` | string | ✓ | Gün kimliği (`A`, `B`, `C`, `push` …). Program içinde benzersiz. |
| `name` | string | | Gün adı (yoksa "Antrenman A"). |
| `notes` | string | | Not. |
| `exercises` | dizi | ✓ | Sıralı hareket listesi (dizi sırası = antrenman sırası). |

## `workouts[].exercises[]`

| Alan | Tip | Zorunlu | Açıklama |
|---|---|---|---|
| `exercise_id` | string | ✓ | Kalıcı hareket kimliği. |
| `entry_id` | string | | Programdaki kayıt kimliği. |
| `name` | string | ✓ | Görünen ad. |
| `sets` | int 1–20 | ✓ | Çalışma seti sayısı. |
| `warmup_sets` | int 0–10 | | Isınma seti sayısı (varsayılan 0). |
| `reps_min` / `reps_max` | int | ✓ | Hedef tekrar aralığı. Alternatif: `"reps": 10` veya `"reps": "8-12"`. |
| `rest_seconds` | int 0–900 | | Dinlenme süresi (yoksa 90, uyarıyla). |
| `target_rir` | sayı 0–10 | | Hedef RIR. |
| `muscle_group` | string | | Birincil kas grubu (haftalık set istatistiği için). |
| `secondary_muscles` | string[] | | İkincil kaslar. |
| `equipment` | string | | `barbell`, `dumbbell`, `machine`, `cable`, `smith_machine`, `kettlebell`, `bodyweight`, `band`, `other`. Yoksa `exercise_id`'den tahmin edilir. |
| `alternatives` | string[] | | Alternatif hareketlerin `exercise_id` listesi. Nesne biçimi de kabul edilir: `{"exercise_id": "...", "name": "..."}`. |
| `notes` | string | | Not (koltuk ayarı vb.). |

## `exercise_library[]`

Alternatif olarak listelenen ama programda ana hareket olmayan hareketlerin
isim/ekipman/kas grubu bilgisini vermek için kullanılır.

```json
{ "exercise_id": "dumbbell_bench_press", "name": "Dumbbell Bench Press", "muscle_group": "Chest", "equipment": "dumbbell" }
```

Tanım verilmezse isim `exercise_id`'den üretilir (`dumbbell_bench_press` → "Dumbbell Bench Press")
ve kas grubu ana hareketten devralınır.

## Doğrulama ve hata yönetimi

* Bütün hatalar tek seferde, JSON konumu ile listelenir. Örnek:
  `workouts[0].exercises[2].reps_max: reps_max (8) reps_min (12) değerinden küçük olamaz.`
* Hata varsa **hiçbir veri değiştirilmez**.
* Kayıt tek bir işlemde yapılır; kaydetme sırasında hata olursa değişiklikler geri alınır.
* ChatGPT çıktısındaki ```` ```json ```` blokları ve JSON dışı metin otomatik temizlenir.
* Bilinmeyen alanlar uyarı olarak gösterilir ve yok sayılır (ileriye dönük uyumluluk).

## Import seçenekleri

* **Yeni program olarak kaydet** – aynı `program_id` varsa yeni kimlik (`_2`) üretilir.
* **Mevcut programı güncelle** – yeni versiyon oluşturulur, eski versiyon arşivlenir;
  rotasyon (sıradaki gün) korunur. Aynı `program_id` bulunursa bu seçenek otomatik seçilir.

## Rotasyon

`"rotation": "sequential"` – takvimden bağımsız sıralı ilerleme. Son tamamlanan gün `B` ise
sıradaki gün `C`'dir; hafta değişince sıra sıfırlanmaz. Programdaki gün sırası `workouts` dizisinin sırasıdır.

## Sürümleme kuralları (genişletme)

* Yeni **isteğe bağlı** alanlar `1.x` içinde eklenebilir; eski uygulamalar bunları uyarıyla yok sayar.
* Zorunlu alan eklemek veya anlam değiştirmek `2.0` gerektirir; uygulama desteklemediği ana sürümü reddeder.

## Performans dışa aktarımı (ChatGPT'ye gönderim)

Ayarlar → ChatGPT → *Performans verilerimi dışa aktar* seçeneği şu yapıda bir JSON üretir:

```json
{
  "export_type": "performance_summary",
  "schema_version": "1.0",
  "period_days": 30,
  "active_program": { "...": "program şeması ile aynı" },
  "next_workout_id": "C",
  "sessions": [
    { "date": "2026-12-15", "workout_id": "A", "duration_minutes": 46,
      "exercises": [ { "exercise_id": "machine_chest_press", "target": "3x8-12",
                       "sets": [ { "type": "working", "weight": 30, "reps": 12, "rir": 2 } ] } ] }
  ],
  "exercise_summaries": [ { "exercise_id": "machine_chest_press", "last_weight": 30, "progression_note": "..." } ],
  "body_measurements": [ { "date": "2026-12-14", "body_weight": 82.4, "waist_cm": 94 } ]
}
```
