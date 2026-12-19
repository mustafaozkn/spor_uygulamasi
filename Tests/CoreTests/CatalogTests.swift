import Foundation

func runCatalogTests() {
    let all = ExerciseCatalog.all
    check(all.count >= 150, "katalog boyutu \(all.count)")
    check(Set(all.map(\.id)).count == all.count, "katalog kimlikleri benzersiz")
    check(all.allSatisfy { !$0.nameTR.isEmpty && !$0.nameEN.isEmpty && !$0.pattern.isEmpty }, "katalog alanları dolu")
    func first(_ q: String) -> String? { ExerciseCatalog.search(q).first?.id }
    func has(_ q: String, _ id: String, top: Int = 5) -> Bool { ExerciseCatalog.search(q, limit: top).contains { $0.id == id } }
    check(first("barfiks") == "pull_up", "barfiks → pull_up (\(first("barfiks") ?? "-"))")
    check(first("Şınav") == "push_up", "şınav → push_up")
    check(first("sinav") == "push_up", "sinav (aksansız) → push_up")
    check(has("lat çek", "lat_pulldown"), "lat çek")
    check(has("LAT PULLDOWN", "lat_pulldown", top: 1), "büyük harf İngilizce")
    check(has("göğüs dambıl", "dumbbell_bench_press", top: 10), "göğüs dambıl")
    check(has("dumbell press", "dumbbell_bench_press", top: 10), "yanlış yazım dumbell")
    check(has("yana açış", "dumbbell_lateral_raise"), "yana açış")
    check(has("arka kol halat", "rope_triceps_pushdown"), "arka kol halat")
    check(has("bulgar", "dumbbell_bulgarian_split_squat"), "bulgar")
    check(has("İç bacak", "hip_adduction_machine"), "İç bacak (İ)")
    check(has("kürek", "seated_cable_row", top: 10), "kürek")
    check(ExerciseCatalog.search("xyzqq").isEmpty, "anlamsız sorgu boş")
    check(ExerciseCatalog.search("").count == all.count, "boş sorgu tümü")
    // Program kimlikleri kütüphanede
    for id in ["machine_chest_press", "lat_pulldown", "leg_press", "dumbbell_one_arm_row", "triceps_pushdown",
               "cable_face_pull", "machine_hip_thrust", "assisted_pull_up_machine", "seated_leg_curl"] {
        check(ExerciseCatalog.entry(id) != nil, "katalogda \(id)")
    }
    // Benzer hareketler
    let sim = ExerciseCatalog.similar(toId: "machine_chest_press", muscleGroup: "Chest").map(\.id)
    check(sim.first.map { ExerciseCatalog.entry($0)?.pattern == "horizontal_push" } == true, "benzer: aynı kalıp önce \(sim)")
    check(sim.contains("dumbbell_bench_press") && !sim.contains("machine_chest_press"), "benzer içerik")
    let simUnknown = ExerciseCatalog.similar(toId: "my_weird_leg_press_variant", muscleGroup: "Quadriceps")
    check(!simUnknown.isEmpty, "bilinmeyen kimlik için benzer")
    // Kullanıcının kendi hareketi: Türkçe arama İngilizce adlı kaydı bulur
    check(ExerciseSearch.matches(query: "göğüs press", name: "Machine Chest Press", exerciseId: "machine_chest_press", muscleGroup: "Chest") > 0, "kendi hareketi TR")
    check(ExerciseSearch.matches(query: "bacak pres", name: "Leg Press", exerciseId: "leg_press") > 0, "bacak pres")
    check(ExerciseSearch.matches(query: "barfiks", name: "Leg Press", exerciseId: "leg_press") == 0, "eşleşmeyen")
    check(ExerciseSearch.matches(query: "benim", name: "Benim Hareketim", exerciseId: "benim_hareketim") > 0, "katalog dışı")
}
