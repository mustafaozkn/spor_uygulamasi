import Foundation

// Core/ klasöründeki saf mantığın testleri. Çalıştırmak için: ./Tests/run_core_tests.sh
var failures = 0
func check(_ c: Bool, _ m: String) { if !c { failures += 1; print("FAIL:", m) } else { print("ok:", m) } }

let sample = """
```json
{
  "schema_version": "1.0", "program_id": "full_body_abc", "program_version": 1,
  "name": "Full Body A-B-C", "description": "x", "days_per_week": {"min": 2, "max": 3},
  "rotation": "sequential", "weight_unit": "kg",
  "workouts": [
    {"id": "A", "name": "Antrenman A", "exercises": [
      {"exercise_id": "leg_press", "name": "Leg Press", "sets": 3, "reps_min": 10, "reps_max": 12, "rest_seconds": 120, "muscle_group": "Quadriceps"},
      {"exercise_id": "machine_chest_press", "name": "Chest Press (Machine)", "sets": 3, "reps_min": 8, "reps_max": 12, "rest_seconds": 120, "muscle_group": "Chest", "alternatives": ["dumbbell_bench_press", {"exercise_id":"barbell_bench_press","name":"Bench Press"}]}
    ]},
    {"id": "B", "name": "Antrenman B", "exercises": [
      {"exercise_id": "lat_pulldown", "name": "Lat Pulldown", "sets": 3, "reps": "8-12", "muscle_group": "Back", "foo": 1}
    ]}
  ]
}
```
"""
let r = ProgramSchema.validate(text: sample)
check(r.isValid, "sample valid \(r.errors)")
print(r.warnings.map(\.description))
if let d = r.draft {
  check(d.workouts.count == 2, "2 workouts")
  check(d.exerciseDefinitions.map(\.exerciseId) == ["leg_press","machine_chest_press","lat_pulldown","barbell_bench_press","dumbbell_bench_press"] || d.exerciseDefinitions.count == 5, "defs \(d.exerciseDefinitions.map(\.exerciseId))")
  let db = d.exerciseDefinitions.first { $0.exerciseId == "dumbbell_bench_press" }!
  check(db.name == "Dumbbell Bench Press" && db.equipment == .dumbbell && db.muscleGroup == "Chest", "alt humanized \(db)")
  let bb = d.exerciseDefinitions.first { $0.exerciseId == "barbell_bench_press" }!
  check(bb.name == "Bench Press" && bb.equipment == .barbell, "inline alt")
  check(d.workouts[1].exercises[0].repsMin == 8 && d.workouts[1].exercises[0].repsMax == 12 && d.workouts[1].exercises[0].restSeconds == 90, "reps string")
  check(d.workouts[0].exercises[1].entryId == "a_machine_chest_press", "entry id")
  check(d.workouts[0].exercises[1].equipment == .machine, "infer machine")
  let doc = ProgramDocument(draft: d)
  let json = try! doc.jsonString()
  let r2 = ProgramSchema.validate(text: json)
  check(r2.isValid && r2.draft!.workouts == d.workouts, "export roundtrip \(r2.errors)")
}

let bad = """
{"schema_version":"2.0","program_id":"Full Body","program_version":0,"workouts":[{"id":"A","exercises":[{"exercise_id":"x","sets":"a","reps_min":12,"reps_max":8}]}, {"id":"A","exercises":[]}]}
"""
let rb = ProgramSchema.validate(text: bad)
check(!rb.isValid, "bad invalid")
for e in rb.errors { print("  ", e) }
check(ProgramSchema.validate(text: "{ \"a\": ").errors.count == 1, "syntax error")

// Progression
let ps = [PerformedSet(weight: 30, reps: 12), PerformedSet(weight: 30, reps: 12), PerformedSet(weight: 30, reps: 12), PerformedSet(weight: 10, reps: 10, isWarmup: true)]
let a = Progression.advice(lastSets: ps, plannedSets: 3, repsMin: 8, repsMax: 12, increment: 2.5)
check(a.kind == .increaseWeight(from: 30, to: 32.5), "increase \(a)")
let a2 = Progression.advice(lastSets: Array(ps.prefix(2)), plannedSets: 3, repsMin: 8, repsMax: 12, increment: 2.5)
check({ if case .keepWeight = a2.kind { return true }; return false }(), "not all sets \(a2.message)")
let a3 = Progression.advice(lastSets: [PerformedSet(weight: 30, reps: 12), PerformedSet(weight: 30, reps: 10), PerformedSet(weight: 30, reps: 12)], plannedSets: 3, repsMin: 8, repsMax: 12, increment: 2.5)
check(a3.kind == .keepWeight(weight: 30, repsToGo: 2), "keep \(a3.message)")
let a4 = Progression.advice(lastSets: [PerformedSet(weight: 30, reps: 6)], plannedSets: 1, repsMin: 8, repsMax: 12, increment: 2.5)
check(a4.kind == .belowRange(weight: 30), "below")
// Rotation
check(Rotation.nextDayId(dayIds: ["A","B","C"], lastCompletedDayId: "B") == "C", "rot B->C")
check(Rotation.nextDayId(dayIds: ["A","B","C"], lastCompletedDayId: "C") == "A", "rot C->A")
check(Rotation.nextDayId(dayIds: ["A","B","C"], lastCompletedDayId: nil) == "A", "rot nil")
check(Rotation.nextDayId(dayIds: ["A","B"], lastCompletedDayId: "C") == "A", "rot removed day")
check(Rotation.lastCompletedValue(makingNext: "A", dayIds: ["A","B","C"]) == "C", "manual")
check(WeightFormat.string(32.5) == "32,5" && WeightFormat.string(30) == "30", "format")
check(WeightFormat.parse("32,5") == 32.5, "parse")
let pr = PersonalRecords.compute(sessions: [(Date(timeIntervalSince1970: 0), ps), (Date(timeIntervalSince1970: 100), [PerformedSet(weight: 35, reps: 6)])])
check(pr.heaviest?.weight == 35 && pr.mostReps?.reps == 12 && pr.bestSessionVolume?.value == 1080, "PR")
// backup roundtrip
let bf = BackupFile(exportedAt: Date(timeIntervalSince1970: 1000), exercises: [], programs: [], sessions: [], measurements: [.init(uid: UUID(), date: Date(timeIntervalSince1970: 5), bodyWeight: 80, waist: 90, note: "")])
let data = try! BackupFile.encoder().encode(bf)
check((try? BackupFile.decode(data))?.measurements.first?.bodyWeight == 80, "backup roundtrip")
check((try? BackupFile.decode(Data("{}".utf8))) == nil, "backup reject")
// v2 testleri (V2Tests.swift)
runV2Tests()
runEnergyTests()
runIllustrationTests()
runWeeklyReportTests()
runCatalogTests()
runEnergyFixTests()
runSessionExportTests()

// Örnek program dosyası geçerli olmalı
let samplePath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "SporTakip/Resources/sample_program.json"
if let sampleText = try? String(contentsOfFile: samplePath, encoding: .utf8) {
  let sr = ProgramSchema.validate(text: sampleText)
  check(sr.isValid && sr.warnings.isEmpty, "sample_program.json valid \(sr.errors) \(sr.warnings)")
} else { check(false, "sample_program.json okunamadı: \(samplePath)") }

print(failures == 0 ? "ALL PASSED" : "\(failures) FAILURES")
exit(failures == 0 ? 0 : 1)
