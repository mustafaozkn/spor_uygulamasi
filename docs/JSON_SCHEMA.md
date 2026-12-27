# SporTakip – Program JSON Şeması (v1.1)

Bu belge, ChatGPT tarafından üretilen antrenman programlarının uygulamaya
**import** edilebilmesi için kullanılan JSON formatını tanımlar.
Tam bir örnek: [`example_program.json`](example_program.json)

> **Sürüm 1.1** yalnızca isteğe bağlı alanlar ekler. `schema_version: "1.0"` dosyaları
> aynen kabul edilir ve aynı sonucu verir; 1.1 alanları verilmezse varsayılanlar kullanılır.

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
| `schema_version` | string | ✓ | `"1.1"` (veya `"1.0"`). `1.x` sürümleri okunur; bilinmeyen alanlar uyarıyla yok sayılır. |
| `program_id` | string | ✓ | Kalıcı program kimliği. |
| `program_version` | int ≥ 1 | ✓ | Program versiyonu. |
| `name` | string | ✓ | Program adı. |
| `description` | string | | Açıklama. |
| `days_per_week` | `{min, max}` | | Haftalık gün aralığı (1–7). |
| `rotation` | string | | Yalnızca `"sequential"` (varsayılan). |
| `weight_unit` | string | | `"kg"` (varsayılan) veya `"lb"`. `target_weight` bu birimdedir; uygulama içeride kg saklar. |
| `category` | string | | **1.1.** `"gym"` (varsayılan, ana program) veya `"home"` (ev rutini). Ev rutinleri aktif program olmaz ve ana A-B-C rotasyonunu etkilemez. |
| `routine_type` | string | | **1.1.** Ev rutini türü: `core`, `stretching`, `mobility`, `other`. |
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
| `reps_min` / `reps_max` | int | ✓* | Hedef tekrar aralığı. Alternatif: `"reps": 10` veya `"reps": "8-12"`. *Süre bazlı harekette gerekmez. |
| `tracking` | string | | **1.1.** `"reps"` (varsayılan) veya `"time"` (plank, esneme vb.). Süre alanları verilip tekrar verilmezse otomatik `"time"`. |
| `duration_seconds_min` / `duration_seconds_max` | int | ✓** | **1.1.** Süre bazlı hareketin hedef süresi (sn). Tek değer için `duration_seconds`. **`tracking: "time"` ise zorunlu. |
| `per_side` | bool | | **1.1.** `true` ise sol ve sağ tekrarlar ayrı girilir (tek kol/bacak hareketleri). İlerleme önerisinde zayıf taraf esas alınır. |
| `target_weight` | sayı | | **1.1.** Hedef/başlangıç ağırlığı (`weight_unit` biriminde). Yalnızca o hareketin geçmişi yoksa ilk ağırlık olarak önerilir; geçmiş varsa son kullanılan ağırlık önceliklidir. |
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
  Ön izlemede eski ve yeni versiyon arasındaki **farklar** (eklenen/kaldırılan/değişen gün ve
  hareketler, set-tekrar, dinlenme, RIR, hedef ağırlık, ekipman, sıra) listelenir.
* Program güncellemesi **geçmiş antrenmanları değiştirmez**; programdan çıkarılan hareketlerin
  geçmişi `exercise_id` altında korunur.

## Ev rutinleri (1.1)

Core, esneme ve hareketlilik rutinleri `"category": "home"` ile tanımlanır veya uygulamada
*Programlar → Ev rutini oluştur* ile hazırlanır (uygulama aynı JSON'u üretip aynı doğrulamadan geçirir).

```json
{
  "schema_version": "1.1", "program_id": "home_core", "program_version": 1,
  "name": "Akşam core", "category": "home", "routine_type": "core",
  "workouts": [ { "id": "R", "name": "Akşam core", "exercises": [
    { "exercise_id": "plank", "name": "Plank", "sets": 3, "tracking": "time",
      "duration_seconds_min": 30, "duration_seconds_max": 60, "rest_seconds": 30, "equipment": "bodyweight" },
    { "exercise_id": "dead_bug", "name": "Dead Bug", "sets": 2, "reps_min": 8, "reps_max": 12,
      "per_side": true, "rest_seconds": 30, "equipment": "bodyweight" }
  ] } ]
}
```

## Rotasyon

`"rotation": "sequential"` – takvimden bağımsız sıralı ilerleme. Son tamamlanan gün `B` ise
sıradaki gün `C`'dir; hafta değişince sıra sıfırlanmaz. Programdaki gün sırası `workouts` dizisinin sırasıdır.

## Sürümleme kuralları (genişletme)

* Yeni **isteğe bağlı** alanlar `1.x` içinde eklenebilir; eski uygulamalar bunları uyarıyla yok sayar.
  (1.1: `category`, `routine_type`, `tracking`, `duration_seconds*`, `per_side`, `target_weight`.)
* Zorunlu alan eklemek veya anlam değiştirmek `2.0` gerektirir; uygulama desteklemediği ana sürümü reddeder.

## Performans dışa aktarımı (ChatGPT'ye gönderim)

Ayarlar → ChatGPT → *Performans verilerimi dışa aktar* seçeneği şu yapıda bir JSON üretir
(`schema_version` 1.3; ağırlıklar Ayarlar'daki birimde, `weight_unit` alanında belirtilir):

```json
{
  "export_type": "performance_summary",
  "schema_version": "1.3",
  "period_days": 30,
  "weight_unit": "kg",
  "active_program": { "...": "program şeması ile aynı" },
  "next_workout_id": "C",
  "sessions": [
    { "date": "2026-12-15", "workout_id": "A", "category": "gym", "duration_minutes": 46,
      "started_at": "2026-12-15T18:02:11Z", "ended_at": "2026-12-15T18:48:40Z",
      "planned_sets": 15, "completed_sets": 14, "skipped_sets": 1,
      "timing": { "total_seconds": 2789, "measured_set_seconds": 610, "measured_rest_seconds": 1320,
                  "measured_transition_seconds": 400, "unmeasured_gap_seconds": 180, "pause_seconds": 0,
                  "measured_set_count": 13, "measured_rest_count": 9, "average_rest_seconds": 147 },
      "exercises": [ { "exercise_id": "machine_chest_press", "target": "3 × 8-12", "tracking": "reps",
                       "planned_sets": 3, "skipped_sets": 0,
                       "equipment": { "type": "machine", "load_mode": "total", "seat_settings": "Koltuk 4",
                                      "increment": 2.5, "available_weights": [20, 25, 30, 35] },
                       "sets": [ { "type": "working", "weight": 30, "reps": 12, "rir": 2, "completed": true,
                                   "started_at": "...", "completed_at": "...",
                                   "set_seconds": 41, "rest_before_seconds": 120 } ] } ] }
  ],
  "exercise_summaries": [ { "exercise_id": "machine_chest_press", "last_weight": 30,
                            "progression_decision": "increase", "suggested_weight": 32.5,
                            "progression_note": "Ağırlığı artır: 30 kg → 32,5 kg",
                            "progression_reasons": ["Son antrenmanda bütün çalışma setlerinde üst sınıra (12) ulaştın."] } ],
  "body_measurements": [ { "date": "2026-12-14", "body_weight": 82.4, "waist_cm": 94 } ]
}
```

* `set_seconds`, `rest_before_seconds` ve `timing.measured_*` yalnızca **set başlatma** ile gerçekten
  ölçülen süreleri içerir. Ölçülmeyen aralıklar `unmeasured_gap_seconds` alanında ayrı tutulur;
  eski kayıtlar için tahmini değer ölçüm gibi gösterilmez.
* `skipped_sets`: programda planlanıp yapılmayan çalışma setleri.

### Tek antrenman dışa aktarımı (`export_type: "single_session"`)

Geçmiş → antrenman → **Dışa aktar** ile tek bir antrenman üç biçimde alınır:

* **ChatGPT ile analiz:** analiz isteği + aşağıdaki JSON.
* **JSON:** `session` (yukarıdaki `sessions[]` öğesiyle aynı yapı), `totals`
  (`working_sets`, `warmup_sets`, `total_reps`, `volume`), `body_weight` (o güne kadarki son ölçüm),
  `notes` ve hareket başına `exercise_analysis[]`:
  `best_set`, `estimated_1rm` (Epley), `volume`, `previous_date`, `previous_sets`,
  `previous_estimated_1rm`, `previous_volume` (bu antrenmandan **önceki** son kayıt),
  `prior_best_estimated_1rm`, `is_estimated_1rm_record`, `next_suggestion`, `next_decision`,
  `next_suggested_weight` (bu antrenman dahil son kayıtlara göre öneri).
* **CSV:** her satır bir set. Sütunlar: `date, workout, exercise_order, exercise_id, exercise,
  substituted_for, set_no (W1 = ısınma), set_type, completed (1/0), weight, weight_unit, reps,
  reps_left, reps_right, duration_seconds, rir, estimated_1rm, set_seconds, rest_before_seconds, target`.
  Ayırıcı virgül, ondalık nokta.

Sağlık verisi (adım, enerji) tek antrenman dışa aktarımına eklenmez.

### Aktivite ve enerji bölümü (1.2+, isteğe bağlı)

Ayarlar → ChatGPT → **Aktivite ve enerji verilerini ekle** açıksa dışa aktarıma şu alanlar eklenir.
Bu seçenek varsayılan olarak kapalıdır. Uygulama veriyi hiçbir yere göndermez; metni kullanıcı kopyalar.

```json
{
  "profile": { "age": 30, "sex": "male", "height_cm": 177, "weight_kg": 80, "waist_cm": 93,
               "occupation": "desk", "activity_level": "sedentary", "training_days_per_week": "2-3",
               "goal": "recomp", "bmr_kcal": 1761, "approved_calorie_adjustment": 0 },
  "daily_activity": [
    { "date": "2026-12-18", "day_complete": true,
      "health_steps": 6200, "manual_steps_estimated": 1500, "total_steps_estimated": 7700,
      "health_active_energy_kcal": 310, "health_resting_energy_kcal": 1740, "sleep_hours": 7.1,
      "activities": [ { "type": "volleyball", "name": "Voleybol", "minutes": 90, "intensity": "moderate",
                        "kcal": 360, "kcal_source": "estimated", "counted": "counted", "start_time": "19:00" } ],
      "energy_method": "health", "estimated_tdee_kcal": 2740, "calorie_target_kcal": 2420,
      "target_deficit_kcal": 320, "body_weight_kg": 80.2, "waist_cm": 92.5 }
  ],
  "weekly_averages": [ { "week_start": "2026-12-14", "days_with_data": 7, "avg_total_steps": 7400,
                         "avg_estimated_tdee_kcal": 2610, "avg_calorie_target_kcal": 2330,
                         "training_days": 4, "activity_minutes": 310 } ],
  "energy_model": { "note": "Tüm enerji değerleri tahminidir...", "data_sources": ["..."], "rules": ["..."],
                    "trend": "Kilo eğilimi: haftada -0.20 kg ..." }
}
```

* **`health_*`** alanları Apple Health'in (iPhone/Apple Watch) kendi tahminleridir; doğrudan ölçülmüş kalori değildir. Veri yoksa alan **yazılmaz**, sıfır değildir.
* **`manual_steps_estimated`:** Kullanıcının telefonsuz hareket için girdiği tahmini adımlar.
* **`kcal_source`:** `health_estimate` Apple Health'in tahminidir, `estimated` uygulamanın tahminidir (1.3'ten önce `measured` yazılıyordu).
* **`counted`** şu değerlerden birini alır:
  * `counted`: Hesaba katıldı.
  * `included_in_health_active_energy`: Apple Health aktif enerjisinin içinde, ayrıca eklenmedi.
  * `excluded_duplicate_or_not_done`: Health antrenmanıyla eşleştiği ya da plan yapılmadığı için sayılmadı.
  * `planned_projection`: Bugün için planlanan aktivite, gün sonu öngörüsüne katıldı.
  * `inside_other_activity`: "Spor aktivitesi" olarak işaretlenen manuel adımlar; enerjisi o günkü spor kaydının içinde.
* **`day_complete: false`:** Gün henüz bitmemiştir. Bu durumda `estimated_tdee_kcal` gün sonu öngörüsüdür.
