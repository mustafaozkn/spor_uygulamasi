#if DEBUG
import Foundation
import SwiftData

/// Yalnızca DEBUG derlemesinde, `-SporTakipSmokeTest` argümanıyla açıldığında çalışır.
/// Temel akışları gerçek veritabanı üzerinde uçtan uca dener ve sonucu
/// Documents/smoke_result.txt dosyasına yazar (CI bu dosyayı okur).
enum SmokeTest {
    static let argument = "-SporTakipSmokeTest"

    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains(argument) }

    static func run(context: ModelContext) {
        var failures: [String] = []
        func check(_ c: Bool, _ m: String) { if !c { failures.append(m) } }

        do {
            // 1) Örnek program import
            try SampleProgram.install(context: context)
            let importer = ProgramImporter(context: context)
            guard let program = importer.program(withProgramId: "full_body_abc") else { throw Fail("program yok") }
            check(program.isActive, "program aktif değil")
            check(program.days.map(\.dayId) == ["A", "B", "C"], "günler hatalı: \(program.days.map(\.dayId))")
            check(program.nextDay?.dayId == "A", "ilk gün A değil")
            check(HistoryService.exercise("dumbbell_bench_press", context) != nil, "alternatif hareket kataloğa eklenmedi")

            // 2) A antrenmanı
            let service = WorkoutService(context: context)
            let dayA = program.days[0]
            let s1 = service.start(day: dayA)
            check(s1.exercises.count == dayA.exercises.count, "hareket sayısı uyuşmuyor")
            let legPress = s1.sortedExercises[0]
            check(legPress.sets.count == 4, "leg press 1 ısınma + 3 set olmalı, bulunan \(legPress.sets.count)")
            for se in s1.sortedExercises {
                for set in se.sortedSets where set.kind == .working {
                    set.weight = se === legPress ? 100 : 20
                    set.reps = se === legPress ? 12 : 9
                    _ = service.complete(set, previous: nil)
                }
            }
            check(s1.completedWorkingSets.count == dayA.exercises.reduce(0) { $0 + $1.sets }, "tamamlanan set sayısı")
            service.finish(s1)
            check(s1.isFinished, "antrenman bitmedi")
            check(legPress.sets.count == 3, "boş ısınma seti silinmedi")
            check(program.lastCompletedDayId == "A" && program.nextDay?.dayId == "B", "rotasyon A→B çalışmadı")

            // 3) B'yi başlat ve bitir → sıradaki C (hafta değişse de sıfırlanmaz)
            let s2 = service.start(day: program.nextDay!)
            if let first = s2.sortedExercises.first, let set = first.sortedSets.last {
                set.weight = 10; set.reps = 10; _ = service.complete(set, previous: nil)
            }
            service.finish(s2)
            check(program.nextDay?.dayId == "C", "rotasyon B→C çalışmadı")

            // 4) Tekrar A: önceki ağırlık hatırlanmalı, artış önerisi gelmeli ama otomatik uygulanmamalı
            let s3 = service.start(day: dayA)
            let lp3 = s3.sortedExercises[0]
            let working3 = lp3.sortedSets.filter { $0.kind == .working }
            check(working3.allSatisfy { $0.weight == 100 }, "son ağırlık doldurulmadı")
            let prev = HistoryService.lastPerformance(of: lp3.exerciseId, context, excluding: s3.uid)
            let advice = HistoryService.progressionAdvice(for: lp3, previous: prev)
            if case .increaseWeight(let from, let to) = advice.kind {
                check(from == 100 && to == 102.5, "öneri miktarı: \(from)→\(to)")
            } else {
                failures.append("artış önerisi yok: \(advice.message)")
            }
            check(working3.allSatisfy { $0.weight == 100 }, "öneri otomatik uygulandı")

            // 5) Alternatifle değiştirme: geçmiş ayrı exercise_id altında
            let chest = s3.sortedExercises[1]
            if let alt = HistoryService.exercise("dumbbell_bench_press", context) {
                service.replace(chest, with: alt)
                check(chest.exerciseId == "dumbbell_bench_press" && chest.replacedExerciseId == "machine_chest_press", "değiştirme hatalı")
                check(chest.sortedSets.filter { $0.kind == .working }.allSatisfy { $0.weight == nil }, "dambıl geçmişi makineden ayrı olmalı")
            }
            // Set ekle/sil ve sıralama
            let before = chest.sets.count
            let added = service.addSet(to: chest, kind: .working)
            check(chest.sets.count == before + 1, "set eklenmedi")
            service.delete(added)
            check(chest.sets.count == before, "set silinmedi")
            service.move(chest, by: -1)
            check(s3.sortedExercises.first?.uid == chest.uid, "sıra değişmedi")
            // Yarım kalan antrenman: bitirmeden aktif olarak kalmalı
            check(HistoryService.activeSession(context)?.uid == s3.uid, "yarım antrenman bulunamadı")
            service.discard(s3)

            // 6) Hatalı JSON: veri değişmemeli
            let sessionCount = HistoryService.allSessions(context).count
            let bad = ProgramSchema.validate(text: "{\"schema_version\":\"1.0\",\"program_id\":\"x\"}")
            check(!bad.isValid && !bad.errors.isEmpty, "hatalı JSON kabul edildi")

            // 7) Program güncelleme: yeni versiyon, geçmiş korunur, rotasyon korunur
            guard let url = Bundle.main.url(forResource: "sample_program", withExtension: "json"),
                  let text = try? String(contentsOf: url, encoding: .utf8),
                  var obj = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { throw Fail("örnek okunamadı") }
            obj["program_version"] = 2
            if var workouts = obj["workouts"] as? [[String: Any]] {
                workouts.removeLast() // C gününü kaldır
                obj["workouts"] = workouts
            }
            let v2Text = String(decoding: try JSONSerialization.data(withJSONObject: obj), as: UTF8.self)
            let v2 = ProgramSchema.validate(text: v2Text)
            guard let draft2 = v2.draft else { throw Fail("v2 geçersiz: \(v2.errors)") }
            try importer.apply(draft: draft2, sourceJSON: v2Text, mode: .update(programUID: program.uid), activate: true)
            check(program.versions.count == 2, "versiyon arşivlenmedi")
            check(program.currentVersion?.declaredVersion == 2, "güncel versiyon 2 değil")
            check(program.days.count == 2, "yeni versiyon gün sayısı")
            check(HistoryService.allSessions(context).count == sessionCount, "güncelleme geçmişi değiştirdi")
            check(program.nextDay?.dayId == "A", "C kaldırılınca sıra A'ya dönmeli (son: B)")
            check(HistoryService.performances(of: "leg_press", context).count == 1, "hareket geçmişi kayboldu")

            // 8) Export
            if let v = program.currentVersion {
                let json = ProgramExporter.json(for: v, context: context)
                check(ProgramSchema.validate(text: json).isValid, "export edilen JSON geçersiz")
            }
            let perf = PerformanceExporter.export(days: 30, context: context)
            check((try? JSONSerialization.jsonObject(with: Data(perf.utf8))) != nil, "performans export JSON değil")

            // 9) Yedek → geri yükleme
            context.insert(BodyMeasurement(bodyWeight: 82.5, waist: 94))
            try context.save()
            let backup = BackupService(context: context)
            let data = try backup.makeBackup()
            let file = try BackupFile.decode(data)
            let summary = try backup.restore(file)
            check(summary.sessions == 2 && summary.programs == 1 && summary.measurements == 1, "geri yükleme sayıları: \(summary)")
            let restored = ProgramImporter(context: context).program(withProgramId: "full_body_abc")
            check(restored?.versions.count == 2, "geri yüklenen versiyonlar")
            check(HistoryService.performances(of: "leg_press", context).first?.completedWorkingSets.count == 3, "geri yüklenen setler")
            check(HistoryService.lastUsedWeight(of: "leg_press", context) == 100, "geri yüklenen ağırlık")
        } catch {
            failures.append("hata: \(error)")
        }

        let result = failures.isEmpty ? "OK" : "FAIL\n" + failures.joined(separator: "\n")
        let url = URL.documentsDirectory.appending(path: "smoke_result.txt")
        try? result.write(to: url, atomically: true, encoding: .utf8)
        print("SMOKE_RESULT:", result)
    }

    struct Fail: Error, CustomStringConvertible {
        var description: String
        init(_ d: String) { description = d }
    }
}
#endif
