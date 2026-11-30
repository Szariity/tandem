import Foundation
import SwiftUI
import TandemCore

/// Train state — library data + live workout session runtime (06 §4.2).
@Observable final class TrainStore {
    var ladders: [TDLadder] = []
    var exercises: [TDExercise] = []
    var states: [String: TDLadderState] = [:]
    var templates: [(id: String, name: String, slots: [(ladderID: String?, pinnedID: String?, sets: Int?, restSec: Int)])] = []
    var programDays: [(weekday: Int, templateID: String?, startTime: String?)] = []
    var equipment: Set<String> = TDGymData.defaultEquipment

    private(set) var repo: TrainRepository?

    init(repo: TrainRepository? = nil) {
        self.repo = repo
        reload()
    }

    func reload() {
        guard let repo else {
            let g = TDGymSeed.seed()
            ladders = g.ladders; exercises = g.exercises
            var st: [String: TDLadderState] = [:]
            for l in g.ladders {
                let lo = g.exercises.first(where: { $0.ladderID == l.id && $0.rung == l.defaultRung })?.lo ?? 5
                st[l.id] = TDLadderState(ladderID: l.id, rung: l.defaultRung, target: lo)
            }
            states = st
            return
        }
        let g = repo.load()
        ladders = g.ladders; exercises = g.exercises; states = g.states
        templates = g.templates; programDays = g.programDays
        equipment = repo.equipment
    }

    func rungs(of ladderID: String) -> [TDExercise] {
        exercises.filter { $0.ladderID == ladderID }.sorted { $0.rung < $1.rung }
    }
    func ladder(_ id: String) -> TDLadder? { ladders.first { $0.id == id } }
    func state(_ ladderID: String) -> TDLadderState? { states[ladderID] }
    func saveState(_ s: TDLadderState) { states[s.ladderID] = s; repo?.saveState(s) }
    func setEquipment(_ e: Set<String>) { equipment = e; repo?.equipment = e }

    // MARK: today

    /// Today's program day: template name + slot count, or nil for rest.
    func todayProgram() -> (templateID: String?, name: String, time: String?) {
        let wd = TLocalDate.today().weekdayMon()
        guard let d = programDays.first(where: { $0.weekday == wd }),
              let tid = d.templateID,
              let t = templates.first(where: { $0.id == tid })
        else { return (nil, "Rest day", nil) }
        return (tid, t.name, d.startTime)
    }

    /// Resolve a template to concrete slots at current levels.
    func slots(for templateID: String) -> [GymEngine.Slot] {
        guard let t = templates.first(where: { $0.id == templateID }) else { return [] }
        return t.slots.compactMap { s in
            guard let lid = s.ladderID, let l = ladder(lid) else { return nil }
            let rungs = rungs(of: lid)
            var st = states[lid] ?? TDLadderState(ladderID: lid, rung: l.defaultRung, target: rungs[l.defaultRung].lo)
            var idx = min(st.rung, rungs.count - 1)
            while idx > 0 && !rungs[idx].equipment.allSatisfy({ equipment.contains($0) }) { idx -= 1 }
            let ex = rungs[idx]
            return GymEngine.Slot(ladder: l, exercise: ex, sets: s.sets ?? st.sets,
                                  target: st.target, restSec: s.restSec)
        }
    }

    /// `area == nil` → full-body session.
    func generate(area: TDArea?, minutes: Int) -> [GymEngine.Slot] {
        GymEngine.generateWorkout(area: area, minutes: minutes, ladders: ladders,
                                  rungsOf: { self.rungs(of: $0) }, states: states,
                                  equipment: equipment,
                                  lastPerformed: { self.states[$0]?.lastPerformed })
    }

    func recent() -> [TrainRepository.SessionRow] { repo?.recentSessions() ?? [] }

    // MARK: session runtime

    struct LiveExercise: Identifiable {
        var id = UUID().uuidString
        var ladder: TDLadder
        var exercise: TDExercise      // current (swappable) rung
        var originalRung: Int
        var setsPlanned: Int
        var target: Int
        var restSec: Int
        var actuals: [Int] = []
        var rating: String? = nil
        var manualSwap: String = "none"
        var decision: TDDecision? = nil
        var proposed: TDLadderState? = nil   // engine's suggested next state — committed on Save
        var declined = false
        /// "Last: 12, 12, 10" — actuals from this exercise's previous session.
        var lastHint: String? = nil
        /// Warm-up guidance for heavier rep work — display only, not a logged set.
        var warmupTarget: Int? = nil
        /// Best actual ever logged before this session — for live PR flags.
        var bestEver: Int? = nil
    }

    struct LiveSession {
        var id = UUID().uuidString
        var title: String
        var source: String            // program | tile | template
        var templateID: String?
        var startedAt = Date()
        var exercises: [LiveExercise]
        var idx = 0
    }

    var session: LiveSession?
    /// Set when a workout is started from outside Train (Home) — Train opens the player on appear.
    var wantsPlayer = false

    /// Session length estimate, rounded to 5 minutes.
    static func estMinutes(_ slots: [GymEngine.Slot]) -> Int {
        let sec = slots.reduce(0.0) { $0 + GymEngine.slotSeconds($1) }
        return max(5, Int((sec / 60 / 5).rounded()) * 5)
    }

    func start(title: String, source: String, templateID: String?, slots: [GymEngine.Slot]) {
        session = LiveSession(title: title, source: source, templateID: templateID,
                              exercises: slots.map { slot in
            var ex = LiveExercise(ladder: slot.ladder, exercise: slot.exercise, originalRung: slot.exercise.rung,
                                  setsPlanned: slot.sets, target: slot.target, restSec: slot.restSec)
            // progressive-overload memory: what you did last time + your all-time
            // best, so today's target has context; heavier rep work gets a warm-up hint.
            let last = repo?.lastSets(exerciseID: slot.exercise.id) ?? []
            if !last.isEmpty {
                ex.lastHint = "Last: " + last.map(String.init).joined(separator: ", ")
            }
            if !slot.exercise.isHold && slot.target >= 8 {
                ex.warmupTarget = max(4, slot.target / 2)
            }
            ex.bestEver = repo?.bestSet(exerciseID: slot.exercise.id)
            return ex
        })
        persist(status: "in_progress")
    }

    /// Log a set — returns true when it's a new all-time best (≥ target AND > bestEver).
    @discardableResult
    func logSet(_ actual: Int) -> Bool {
        guard var s = session, s.idx < s.exercises.count else { return false }
        var ex = s.exercises[s.idx]
        ex.actuals.append(actual)
        let isPR = actual >= ex.target && (ex.bestEver.map { actual > $0 } ?? true)
        if isPR { ex.bestEver = actual }
        s.exercises[s.idx] = ex
        session = s
        repo?.logSet(id: UUID().uuidString, sessionExerciseID: ex.id,
                     setIdx: ex.actuals.count - 1, target: ex.target, actual: actual,
                     doneAt: Int64(Date().timeIntervalSince1970))
        return isPR
    }

    /// Mid-exercise rung swap (§4.2.5) — applies to remaining sets.
    func swap(harder: Bool) {
        guard var s = session, s.idx < s.exercises.count else { return }
        var ex = s.exercises[s.idx]
        let rungs = rungs(of: ex.ladder.id)
        let newIdx = harder ? ex.exercise.rung + 1 : ex.exercise.rung - 1
        guard newIdx >= 0, newIdx < rungs.count else { return }
        ex.exercise = rungs[newIdx]
        ex.manualSwap = harder ? "harder" : "easier"
        s.exercises[s.idx] = ex
        session = s
    }

    func rateExercise(_ rating: String) {
        guard var s = session, s.idx < s.exercises.count else { return }
        s.exercises[s.idx].rating = rating
        session = s
    }

    func nextExercise() {
        guard var s = session else { return }
        finishExercise(&s.exercises[s.idx])
        s.idx += 1
        if s.idx >= s.exercises.count { return } // caller shows finish screen
        session = s
        persist(status: "in_progress")
    }

    var sessionDone: Bool { session.map { $0.idx >= $0.exercises.count } ?? true }

    /// Engine pass on the finished exercise — computes hit/ratio + decision (§5).
    private func finishExercise(_ ex: inout LiveExercise) {
        let rungs = rungs(of: ex.ladder.id)
        let planned = ex.target * ex.setsPlanned
        let done = ex.actuals.reduce(0, +)
        let hit = ex.actuals.count >= ex.setsPlanned && ex.actuals.allSatisfy { $0 >= ex.target }
        let rating = ex.rating ?? suggested(ex)
        var st = states[ex.ladder.id] ?? TDLadderState(ladderID: ex.ladder.id,
                                                     rung: ex.originalRung, target: ex.target)
        let result = GymEngine.SessionResult(hit: hit, ratio: planned > 0 ? Double(done) / Double(planned) : 0,
                                             rating: rating, manualSwap: ex.manualSwap, today: TLocalDate.today())
        ex.decision = GymEngine.progress(state: &st, rungs: rungs,
                                         equipmentAvailable: { e in e.equipment.allSatisfy { equipment.contains($0) } },
                                         result: result)
        ex.rating = rating
        ex.proposed = st        // proposed, not committed — user can decline on the finish screen
    }

    /// §4.2.6 — default rating suggestion from set performance.
    func suggested(_ ex: LiveExercise) -> String {
        if ex.actuals.contains(where: { $0 < Int(Double(ex.target) * 0.6) }) { return "failed" }
        if ex.actuals.contains(where: { $0 < ex.target }) { return "hard" }
        return "good"
    }

    /// Commit proposed states unless declined (§5.4.3 — decline suppresses the suggestion for 2 sessions).
    func applyDecisions(declined: Set<String>) {
        guard var s = session else { return }
        for i in s.exercises.indices {
            var ex = s.exercises[i]
            if declined.contains(ex.id) {
                ex.declined = true
                if var st = states[ex.ladder.id] {
                    st.lastPerformed = ex.proposed?.lastPerformed ?? st.lastPerformed
                    st.suppressUntil = 2
                    states[ex.ladder.id] = st; repo?.saveState(st)
                }
            } else if let p = ex.proposed {
                states[ex.ladder.id] = p; repo?.saveState(p)
            }
            persistExercise(ex)
            s.exercises[i] = ex
        }
        session = s
    }

    func finishSession(rating: String?, notes: String?) {
        guard let s = session else { return }
        persist(status: "completed", endedAt: Date(), rating: rating, notes: notes)
        session = nil
    }

    func discardSession() {
        guard let s = session else { return }
        repo?.saveSession(id: s.id, date: TLocalDate.today(), source: s.source,
                          templateID: s.templateID, title: s.title,
                          startedAt: Int64(s.startedAt.timeIntervalSince1970),
                          endedAt: Int64(Date().timeIntervalSince1970),
                          status: "discarded", rating: nil, notes: nil, planJSON: "[]")
        session = nil
    }

    private func persist(status: String, endedAt: Date? = nil, rating: String? = nil, notes: String? = nil) {
        guard let s = session else { return }
        repo?.saveSession(id: s.id, date: TLocalDate.today(), source: s.source,
                          templateID: s.templateID, title: s.title,
                          startedAt: Int64(s.startedAt.timeIntervalSince1970),
                          endedAt: endedAt.map { Int64($0.timeIntervalSince1970) },
                          status: status, rating: rating, notes: notes,
                          planJSON: (try? String(data: JSONEncoder().encode(s.exercises.map(\.exercise.id)), encoding: .utf8)) ?? "[]")
    }

    private func persistExercise(_ ex: LiveExercise) {
        let dj = ex.decision.flatMap { try? String(data: JSONEncoder().encode($0), encoding: .utf8) } ?? nil
        repo?.saveSessionExercise(id: ex.id, sessionID: session?.id ?? "", ladderID: ex.ladder.id,
                                  exerciseID: ex.exercise.id, idx: session?.idx ?? 0, target: ex.target,
                                  setsPlanned: ex.setsPlanned, rating: ex.rating,
                                  manualSwap: ex.manualSwap, decisionJSON: dj, declined: ex.declined)
    }
}
