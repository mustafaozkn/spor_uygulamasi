#if DEBUG
import Foundation
import SwiftData

/// Demo modu için gerçekçi örnek veri: 3 haftalık antrenman, Apple Health önbelleği, aktiviteler, ölçümler.
@MainActor
enum DemoData {
    static let baseWeights: [String: Double] = [
        "leg_press": 100, "machine_chest_press": 35, "seated_cable_row": 40, "seated_leg_curl": 30,
        "dumbbell_lateral_raise": 6, "triceps_pushdown": 20, "dumbbell_romanian_deadlift": 16, "lat_pulldown": 45,
        "dumbbell_incline_press": 14, "leg_extension": 35, "cable_face_pull": 15, "dumbbell_biceps_curl": 10,
        "dumbbell_goblet_squat": 18, "machine_shoulder_press": 25, "machine_chest_supported_row": 35,
        "machine_hip_thrust": 50, "cable_overhead_triceps_extension": 15, "dumbbell_hammer_curl": 10,
    ]

    static func seed(_ ctx: ModelContext, now: Date = .now) {
        let cal = ActivityDay.calendar
        try? SampleProgram.install(context: ctx)
        guard let program = ProgramImporter(context: ctx).program(withProgramId: "full_body_abc") else { return }
        let profile = ActivityService.profile(ctx)
        profile.healthKitEnabled = true
        profile.favoriteKinds = [.volleyball, .walking, .core, .stretching]
        let service = WorkoutService(context: ctx)
        let activity = ActivityService(context: ctx)

        // Antrenmanlar: son 3 hafta, Pzt/Prş/Cmt (bugün hariç)
        var week = 0
        for offset in stride(from: -21, through: -1, by: 1) {
            let day = ActivityDay.add(offset, to: now)
            let weekday = cal.component(.weekday, from: day)   // 1 = Pazar
            guard [2, 5, 7].contains(weekday), let next = program.nextDay else { continue }
            week = (offset + 21) / 7
            let start = cal.date(bySettingHour: 18, minute: 30, second: 0, of: day)!
            let s = service.start(day: next)
            s.startedAt = start
            var t = start.addingTimeInterval(240)
            for se in s.sortedExercises {
                let base = baseWeights[se.exerciseId] ?? 20
                let w = base + Double(week) * (base >= 30 ? 2.5 : 1)
                for set in se.sortedSets {
                    if set.kind == .warmup { set.weight = w * 0.6; set.reps = 10 }
                    else { set.weight = w; set.reps = [12, 11, 10][min(set.order, 2)]; set.rir = 2 }
                    service.startSet(set, at: t)
                    _ = service.complete(set, at: t.addingTimeInterval(set.kind == .warmup ? 30 : 42))
                    t = t.addingTimeInterval(set.kind == .warmup ? 75 : 130)
                }
                t = t.addingTimeInterval(60)
            }
            service.finish(s, at: t.addingTimeInterval(120))
        }

        // Apple Health önbelleği (21 gün + bugün kısmi)
        for offset in -21...0 {
            let day = ActivityDay.add(offset, to: now)
            let weekday = cal.component(.weekday, from: day)
            let row = HealthKitService.row(for: ActivityDay.key(day), date: day, context: ctx)
            let wave = Double((offset * 37 + 100) % 9)
            if offset == 0 {
                row.hkSteps = 4850; row.hkActiveEnergy = 210; row.hkRestingEnergy = 1010
                row.hkDistanceKm = 3.6
            } else {
                row.hkSteps = 5200 + wave * 520
                row.hkActiveEnergy = 260 + wave * 24
                row.hkRestingEnergy = 1745 + wave * 4
                row.hkDistanceKm = (row.hkSteps ?? 0) * 0.00073
                row.hkSleepHours = 6.5 + wave / 9
            }
            // Çarşamba voleybol (Apple Watch kaydı)
            if weekday == 4, offset < 0 {
                let st = cal.date(bySettingHour: 19, minute: 0, second: 0, of: day)!
                row.hkWorkouts = [HKWorkoutInfo(id: "demo-\(offset)", kind: .volleyball, name: "Voleybol",
                                                start: st, end: st.addingTimeInterval(5400), activeKcal: 340, source: "Apple Watch")]
                row.hkActiveEnergy = (row.hkActiveEnergy ?? 0) + 340
                row.hkSteps = (row.hkSteps ?? 0) + 2200
            }
            row.lastSyncedAt = now
        }

        // Manuel kayıtlar
        for offset in [-12, -9, -5, -2] {
            activity.addActivity(kind: .core, on: ActivityDay.add(offset, to: now), minutes: 15, intensity: .moderate)
        }
        activity.addActivity(kind: .stretching, on: ActivityDay.add(-1, to: now), minutes: 20, intensity: .light)
        activity.addSteps(1500, on: ActivityDay.add(-3, to: now), source: .duration, minutes: 15, note: "Telefonsuz yürüyüş")
        activity.addSteps(1000, on: now, source: .quick, note: "Ofiste dolaşma")
        let evening = cal.date(bySettingHour: 19, minute: 30, second: 0, of: now)!
        activity.addActivity(kind: .volleyball, on: now, minutes: 90, intensity: .moderate, startTime: evening, isPlanned: true,
                             note: "Akşam maçı")

        // Ölçümler: kilo yavaş düşüyor, bel azalıyor
        for (i, offset) in stride(from: -27, through: 0, by: 3).enumerated() {
            let d = cal.date(bySettingHour: 8, minute: 0, second: 0, of: ActivityDay.add(offset, to: now))!
            let weight = 81.2 - Double(i) * 0.12 + (i % 2 == 0 ? 0.1 : -0.05)
            ctx.insert(BodyMeasurement(date: d, bodyWeight: (weight * 10).rounded() / 10, waist: i % 3 == 0 ? 93.4 - Double(i) * 0.15 : nil))
        }
        try? ctx.save()
    }

    /// Canlı antrenman ekranı için yarım kalmış bir antrenman
    static func liveSession(_ ctx: ModelContext, now: Date = .now) -> WorkoutSession? {
        guard let program = ProgramImporter(context: ctx).program(withProgramId: "full_body_abc"), let day = program.nextDay else { return nil }
        let service = WorkoutService(context: ctx)
        let s = service.start(day: day)
        s.startedAt = now.addingTimeInterval(-14 * 60)
        var t = s.startedAt.addingTimeInterval(120)
        if let first = s.sortedExercises.first {
            for set in first.sortedSets.prefix(3) {
                let base = (baseWeights[first.exerciseId] ?? 20) + 7.5
                set.weight = set.kind == .warmup ? (base * 0.6 / 2.5).rounded() * 2.5 : (set.weight ?? base)
                set.reps = set.kind == .warmup ? 10 : 12
                set.rir = set.kind == .warmup ? nil : 2
                service.startSet(set, at: t)
                _ = service.complete(set, at: t.addingTimeInterval(40))
                t = t.addingTimeInterval(140)
            }
        }
        try? ctx.save()
        return s
    }
}
#endif
