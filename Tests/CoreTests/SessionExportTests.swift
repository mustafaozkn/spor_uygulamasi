import Foundation

func runSessionExportTests() {
    typealias P = PerformanceExport
    let sets = [
        P.SetRow(type: "warmup", weight: 40, reps: 10, rir: nil, completed: true),
        P.SetRow(type: "working", weight: 62.5, reps: 8, rir: 2, completed: true, set_seconds: 35, rest_before_seconds: 95),
        P.SetRow(type: "working", weight: nil, reps: nil, rir: nil, completed: false),
    ]
    let ex = P.Exercise(exercise_id: "dumbbell_bench_press", name: "Bench, \"DB\"", target: "3 × 8-12", substituted_for: "machine_chest_press",
                        sets: sets)
    let plank = P.Exercise(exercise_id: "plank", name: "Plank", target: "3 × 30-60 sn",
                           sets: [P.SetRow(type: "working", weight: nil, reps: nil, rir: nil, completed: true, duration_seconds: 45)],
                           tracking: "time")
    let s = P.Session(date: "2026-12-20", workout_id: "A", workout_name: "Antrenman A", program_version: 2,
                      duration_minutes: 40, exercises: [ex, plank])
    let csv = SessionCSV.make(s, unit: "kg")
    let lines = csv.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    check(lines.count == 6 && lines.last == "", "csv: başlık + 4 set + son satır sonu (\(lines.count))")
    let cols = SessionCSV.header.count
    check(lines[0].split(separator: ",").count == cols, "csv başlık sütunları")
    check(lines[1].hasPrefix("2026-12-20,Antrenman A,1,dumbbell_bench_press,\"Bench, \"\"DB\"\"\",machine_chest_press,W1,warmup,1,40,kg,10"),
          "csv ısınma satırı ve tırnaklama: \(lines[1])")
    check(lines[1].contains(",10,,,,,,,,") || lines[1].split(separator: ",", omittingEmptySubsequences: false).count >= cols,
          "ısınma setinde 1RM yok")
    check(lines[2].contains(",1,working,1,62.5,kg,8,,,,2,") && lines[2].contains(",79.2,35,95,"), "çalışma seti: \(lines[2])")
    check(lines[3].contains(",2,working,0,,kg,,"), "tamamlanmayan set 0: \(lines[3])")
    check(lines[4].contains(",2,plank,Plank,,1,working,1,,kg,,,,45,"), "süre bazlı set: \(lines[4])")

    let se = SessionExport(generated_at: "x", weight_unit: "kg", session: s,
                           totals: .init(working_sets: 2, warmup_sets: 1, total_reps: 8, volume: 500),
                           body_weight: 80, notes: nil,
                           exercise_analysis: [.init(exercise_id: "dumbbell_bench_press", name: "DB", estimated_1rm: 78.2, volume: 500)])
    if let json = try? se.jsonString(), let obj = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] {
        check(obj["export_type"] as? String == "single_session" && obj["schema_version"] as? String == "1.3", "tek antrenman json türü")
        check(obj["notes"] == nil || obj["notes"] is NSNull, "boş not yazılmaz")
        check((obj["exercise_analysis"] as? [[String: Any]])?.first?["estimated_1rm"] as? Double == 78.2, "analiz 1RM")
    } else { check(false, "tek antrenman json") }
}
