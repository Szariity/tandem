import Foundation

/// Train domain — ladders, rungs, per-user state, adaptive engine (06-gym §2, §5).
public enum TDArea: String, Equatable, Codable, CaseIterable {
    case chest, back, shoulders, arms, legs, glutes, core, cardio, mobility
}
public enum TDMode: String, Equatable, Codable { case reps, repsEachSide = "reps_each_side", hold, holdEachSide = "hold_each_side", interval }

public struct TDExercise: Equatable, Identifiable {
    public var id: String
    public var ladderID: String
    public var rung: Int
    public var name: String
    public var mode: TDMode
    public var lo: Int
    public var hi: Int
    public var equipment: [String]
    public var cues: [String]
    public init(id: String, ladderID: String, rung: Int, name: String, mode: TDMode,
                lo: Int, hi: Int, equipment: [String] = [], cues: [String] = []) {
        self.id = id; self.ladderID = ladderID; self.rung = rung; self.name = name
        self.mode = mode; self.lo = lo; self.hi = hi; self.equipment = equipment; self.cues = cues
    }
    public var isHold: Bool { mode == .hold || mode == .holdEachSide }
    public var eachSide: Bool { mode == .repsEachSide || mode == .holdEachSide }
}

public struct TDLadder: Equatable, Identifiable {
    public var id: String
    public var name: String
    public var area: TDArea
    public var secondaryAreas: [TDArea]
    public var defaultRung: Int
    public var sortOrder: Int
    public var isSeed: Bool
    public init(id: String, name: String, area: TDArea, secondaryAreas: [TDArea] = [],
                defaultRung: Int = 0, sortOrder: Int = 0, isSeed: Bool = true) {
        self.id = id; self.name = name; self.area = area; self.secondaryAreas = secondaryAreas
        self.defaultRung = defaultRung; self.sortOrder = sortOrder; self.isSeed = isSeed
    }
}

/// Per-user adaptive state for one ladder (06 §5.1).
public struct TDLadderState: Equatable {
    public var ladderID: String
    public var rung: Int
    public var sets: Int          // 2–5
    public var target: Int        // reps or seconds
    public var hiBonus: Int
    public var easyStreak: Int
    public var struggleStreak: Int
    public var topStreak: Int
    public var lastPerformed: TLocalDate?
    public var locked: Bool
    public var suppressUntil: Int   // declined-change suppression counter (sessions)
    public init(ladderID: String, rung: Int, sets: Int = 3, target: Int, hiBonus: Int = 0,
                easyStreak: Int = 0, struggleStreak: Int = 0, topStreak: Int = 0,
                lastPerformed: TLocalDate? = nil, locked: Bool = false, suppressUntil: Int = 0) {
        self.ladderID = ladderID; self.rung = rung; self.sets = sets; self.target = target
        self.hiBonus = hiBonus; self.easyStreak = easyStreak; self.struggleStreak = struggleStreak
        self.topStreak = topStreak; self.lastPerformed = lastPerformed
        self.locked = locked; self.suppressUntil = suppressUntil
    }
}

public struct TDDecision: Equatable, Codable {
    public enum Kind: String, Codable { case moreReps = "more_reps", fewerReps = "fewer_reps",
        addSet = "add_set", removeSet = "remove_set", levelUp = "level_up",
        levelDown = "level_down", hold, deload, holdAtFloor = "hold_at_floor" }
    public var kind: Kind
    public var from: Int
    public var to: Int
    public var reason: String
    public init(_ kind: Kind, from: Int, to: Int, reason: String) {
        self.kind = kind; self.from = from; self.to = to; self.reason = reason
    }
}

public enum GymEngine {
    /// §5.2 step size.
    static func step(for rung: TDExercise) -> Int {
        if rung.isHold || rung.mode == .interval { return 5 }
        return rung.hi - rung.lo >= 10 ? 2 : 1
    }

    public struct SessionResult {
        public var hit: Bool          // every set reached target
        public var ratio: Double      // achieved / planned
        public var rating: String     // easy | good | hard | failed
        public var manualSwap: String // none | easier | harder
        public var today: TLocalDate
        public init(hit: Bool, ratio: Double, rating: String, manualSwap: String, today: TLocalDate) {
            self.hit = hit; self.ratio = ratio; self.rating = rating
            self.manualSwap = manualSwap; self.today = today
        }
    }

    /// §5.3 — first matching rule wins; mutates state, returns the decision for "Next time".
    public static func progress(state s: inout TDLadderState, rungs: [TDExercise],
                                equipmentAvailable: (TDExercise) -> Bool,
                                result r: SessionResult) -> TDDecision {
        let cur = rungs[s.rung]
        let step = step(for: cur)
        let hi = cur.hi + s.hiBonus
        func clamp(_ v: Int) -> Int { min(hi, max(cur.lo, v)) }
        if s.locked { return TDDecision(.hold, from: s.target, to: s.target, reason: "Level locked by you") }
        if s.suppressUntil > 0 { s.suppressUntil -= 1 }

        // rule 2 — returning after a break
        if let last = s.lastPerformed {
            let gap = r.today.toDate().timeIntervalSince(last.toDate()) / 86400
            if gap > 60 && s.rung > 0 {
                s.rung -= 1
                let low = rungs[s.rung]
                s.target = (low.lo + low.hi) / 2; resetStreaks(&s)
                return TDDecision(.deload, from: s.rung + 1, to: s.rung,
                                  reason: "Back after a long break — easing in on \(low.name)")
            }
            if gap > 21 {
                s.lastPerformed = r.today
                return TDDecision(.hold, from: s.target, to: s.target,
                                  reason: "Back after a break — same level, lighter target today")
            }
        }
        s.lastPerformed = r.today

        // rules 3–4 — manual swaps kept to the end
        if r.manualSwap == "harder" && s.rung + 1 < rungs.count {
            s.rung += 1; s.target = rungs[s.rung].lo; resetStreaks(&s)
            return TDDecision(.levelUp, from: s.rung - 1, to: s.rung,
                              reason: "You reached for the harder variation → moving to \(rungs[s.rung].name)")
        }
        if r.manualSwap == "easier" && s.rung > 0 {
            s.rung -= 1
            let low = rungs[s.rung]
            s.target = low.hi - 2 * Self.step(for: low); resetStreaks(&s)
            return TDDecision(.levelDown, from: s.rung + 1, to: s.rung,
                              reason: "You stepped down mid-workout → staying on \(low.name)")
        }

        switch r.rating {
        case "easy" where r.hit:
            s.easyStreak += 1
            s.target = clamp(s.target + 2 * step)
            if s.easyStreak >= 2 && s.target >= (cur.lo + hi) / 2 {
                return levelUp(&s, rungs: rungs, equipmentAvailable: equipmentAvailable, step: step,
                               reason: "Easy two sessions in a row → moving to \(rungs[min(s.rung+1, rungs.count-1)].name)")
            }
            return TDDecision(.moreReps, from: s.target - 2 * step, to: s.target,
                              reason: "All sets hit and it felt easy → \(s.sets) × \(s.target) next time")
        case "good" where r.hit:
            let atTop = s.target == hi
            s.target = clamp(s.target + step)
            s.easyStreak = 0; s.struggleStreak = 0
            if atTop { s.topStreak += 1 } else { s.topStreak = 0 }
            if s.topStreak >= 2 {
                return levelUp(&s, rungs: rungs, equipmentAvailable: equipmentAvailable, step: step,
                               reason: "Topping out the range repeatedly → next rung")
            }
            return TDDecision(.moreReps, from: s.target - step, to: s.target,
                              reason: "All sets hit and it felt good → \(s.sets) × \(s.target) next time")
        case "good":
            return TDDecision(.hold, from: s.target, to: s.target, reason: "Repeat until all sets reach the target")
        case "hard":
            s.easyStreak = 0; s.topStreak = 0
            if r.hit { return TDDecision(.hold, from: s.target, to: s.target, reason: "All sets hit but hard — holding here") }
            s.struggleStreak += 1
            if r.ratio < 0.8 { s.target = clamp(s.target - step) }
            if s.struggleStreak >= 2 && s.target == cur.lo {
                return levelDown(&s, rungs: rungs, step: step,
                                 reason: "Struggling at the bottom of the range → back a rung")
            }
            return TDDecision(.fewerReps, from: s.target + step, to: s.target, reason: "Missed the target — easing back a step")
        default: // failed
            s.easyStreak = 0; s.topStreak = 0
            s.struggleStreak += 1
            s.target = clamp(s.target - 2 * step)
            if s.struggleStreak >= 2 && s.target == cur.lo {
                return levelDown(&s, rungs: rungs, step: step,
                                 reason: "Missed the target twice at the lowest reps → back a rung")
            }
            return TDDecision(.fewerReps, from: s.target + 2 * step, to: s.target,
                              reason: "Couldn't finish — dropping the target")
        }
    }

    /// §5.4.1 — level up: next available rung, else +set, else raise personal hi.
    private static func levelUp(_ s: inout TDLadderState, rungs: [TDExercise],
                                equipmentAvailable: (TDExercise) -> Bool, step: Int, reason: String) -> TDDecision {
        for i in (s.rung + 1)..<rungs.count where equipmentAvailable(rungs[i]) {
            let prev = s.rung
            s.rung = i; s.target = rungs[i].lo; s.hiBonus = 0; resetStreaks(&s)
            return TDDecision(.levelUp, from: prev, to: i, reason: reason)
        }
        if s.sets < 5 {
            s.sets += 1
            let t = max(rungs[s.rung].lo, s.target - 2 * step)
            s.target = t; resetStreaks(&s)
            return TDDecision(.addSet, from: s.sets - 1, to: s.sets,
                              reason: "Top rung already — adding a set instead")
        }
        s.hiBonus += 2 * step; resetStreaks(&s)
        return TDDecision(.moreReps, from: s.target, to: s.target + s.hiBonus,
                          reason: "Top rung maxed — extending your personal range")
    }

    /// §5.4.2 — level down: previous rung at hi − 2 steps, else −set, else hold_at_floor.
    private static func levelDown(_ s: inout TDLadderState, rungs: [TDExercise], step: Int, reason: String) -> TDDecision {
        if s.rung > 0 {
            let prev = s.rung
            s.rung -= 1
            let low = rungs[s.rung]
            s.target = low.hi - 2 * self.step(for: low); s.hiBonus = 0; resetStreaks(&s)
            return TDDecision(.levelDown, from: prev, to: s.rung, reason: reason)
        }
        if s.sets > 2 {
            s.sets -= 1; resetStreaks(&s)
            return TDDecision(.removeSet, from: s.sets + 1, to: s.sets,
                              reason: "Lowest rung — trimming a set to rebuild momentum")
        }
        return TDDecision(.holdAtFloor, from: s.target, to: s.target,
                          reason: "At the floor — keep showing up, it counts")
    }

    private static func resetStreaks(_ s: inout TDLadderState) {
        s.easyStreak = 0; s.struggleStreak = 0; s.topStreak = 0
    }

    // MARK: - Workout generator (§3.4)

    public struct Slot: Equatable {
        public var ladder: TDLadder
        public var exercise: TDExercise
        public var sets: Int
        public var target: Int
        public var restSec: Int
        public init(ladder: TDLadder, exercise: TDExercise, sets: Int, target: Int, restSec: Int) {
            self.ladder = ladder; self.exercise = exercise; self.sets = sets
            self.target = target; self.restSec = restSec
        }
    }

    /// Seconds one slot costs: sets × (work + rest). Reps ≈ 3s each; each-side doubles the work.
    public static func slotSeconds(_ s: Slot) -> Double {
        let timedMode = s.exercise.isHold || s.exercise.mode == .interval
        let work = Double(s.target) * (timedMode ? 1 : 3) * (s.exercise.eachSide ? 2 : 1)
        return Double(s.sets) * (work + Double(s.restSec))
    }

    /// Builds a session that actually fills `minutes`: ladders are added (primary area first,
    /// then ladders that hit it secondarily, least-recently-trained first) until the time
    /// budget is used. Longer sessions also get an extra set per exercise, short ones one fewer.
    /// `area == nil` → full body: one ladder per area, round-robin.
    public static func generateWorkout(area: TDArea?, minutes: Int,
                                       ladders: [TDLadder], rungsOf: (String) -> [TDExercise],
                                       states: [String: TDLadderState],
                                       equipment: Set<String>,
                                       lastPerformed: @escaping (String) -> TLocalDate?) -> [Slot] {
        func usable(_ l: TDLadder) -> Bool {
            rungsOf(l.id).contains { r in r.equipment.allSatisfy { equipment.contains($0) } }
        }
        let never = TLocalDate(year: 2000, month: 1, day: 1)
        let byRecency: (TDLadder, TDLadder) -> Bool = { a, b in
            let la = lastPerformed(a.id) ?? never, lb = lastPerformed(b.id) ?? never
            return la == lb ? a.sortOrder < b.sortOrder : la < lb
        }
        var cands: [TDLadder] = []
        if let area {
            cands = ladders.filter { $0.area == area && usable($0) }.sorted(by: byRecency)
                + ladders.filter { $0.area != area && $0.secondaryAreas.contains(area) && usable($0) }.sorted(by: byRecency)
        } else {
            let order: [TDArea] = [.legs, .chest, .back, .core, .shoulders, .glutes, .arms]
            var pools = order.map { a in ladders.filter { $0.area == a && usable($0) }.sorted(by: byRecency) }
            var added = true
            while added {
                added = false
                for i in pools.indices where !pools[i].isEmpty {
                    cands.append(pools[i].removeFirst())
                    added = true
                }
            }
        }
        // Duration honesty: the budget is the full session, transitions included.
        // Fewer exercises is better than fake volume — hypertrophy needs real sets.
        let maxSlots = minutes <= 10 ? 3 : minutes <= 20 ? 6 : 10
        let budget = Double(minutes * 60)
        var used = 0.0
        var slots: [Slot] = []
        for l in cands {
            let rungs = rungsOf(l.id)
            guard !rungs.isEmpty else { continue }
            let def = min(l.defaultRung, rungs.count - 1)
            let st = states[l.id] ?? TDLadderState(ladderID: l.id, rung: def, target: rungs[def].lo)
            // current rung, stepping down until the equipment is available
            var idx = min(st.rung, rungs.count - 1)
            while idx > 0 && !rungs[idx].equipment.allSatisfy({ equipment.contains($0) }) { idx -= 1 }
            let ex = rungs[idx]
            let rest = ex.mode == .interval ? 30 : (ex.isHold || ex.lo <= 8) ? 75 : 60
            // Long sessions buy their extra volume on the FIRST exercises (compounds up
            // front get the +1 set); short sessions trim sets, never below 2.
            let setDelta = minutes >= 30 && slots.count < 3 ? 1 : minutes <= 10 ? -1 : 0
            let slot = Slot(ladder: l, exercise: ex,
                            sets: min(5, max(2, st.sets + setDelta)),
                            target: max(st.target, ex.lo), restSec: minutes <= 10 ? min(rest, 45) : rest)
            let cost = slotSeconds(slot) + 20   // +20s setup/transition per exercise
            if !slots.isEmpty && used + cost > budget { break }
            slots.append(slot)
            used += cost
            if slots.count >= maxSlots { break }
        }
        return slots
    }
}
