import ActivityKit
import Foundation
import SwiftUI
import TandemCore

/// Focus session runtime — state fully derived from timestamps, ticks drive transitions.
@Observable final class FocusStore {
    struct Session {
        var id: String
        var title: String
        var itemID: String?
        var projectID: String?
        var budgetMin: Int
        var plan: [TDSegment]
        var segmentIndex: Int
        var segmentStartedAt: Date
        var startedAt: Date
        var pausedAt: Date?
        var accumulatedPauseSec: Int
        var segmentLogs: [(idx: Int, outcome: String, pauseSec: Int, extendedBreak: Bool)] = []
    }

    var session: Session? {
        didSet {
            if session == nil { ticker?.invalidate(); ticker = nil; showTimer = false; endActivity() }
            else if oldValue == nil { armTicker() }
            else { updateActivity() }
        }
    }
    var profile = TDFocusProfile()
    /// Full-screen timer visibility — owned here so the session survives leaving the screen.
    var showTimer = false

    private(set) var repo: FocusRepository?
    private var ticker: Timer?
    private var activity: Activity<TimerActivityAttributes>?

    init(repo: FocusRepository?) {
        self.repo = repo
        profile = repo?.profile ?? TDFocusProfile()
        // kill orphaned activities left by a killed app
        Task {
            for a in Activity<TimerActivityAttributes>.activities {
                await a.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    // MARK: Live Activity — the countdown follows onto the lock screen

    private func startActivity(_ s: Session) {
        guard #available(iOS 16.2, *), ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = TimerActivityAttributes.ContentState(
            endDate: s.segmentStartedAt.addingTimeInterval(TimeInterval(s.plan[0].seconds)),
            title: s.title, kind: s.plan[0].kind.rawValue, paused: false)
        activity = try? Activity.request(attributes: TimerActivityAttributes(),
                                         content: ActivityContent(state: state, staleDate: nil))
    }

    private func updateActivity() {
        guard let a = activity, let s = session else { return }
        let seg = s.plan[s.segmentIndex]
        let end = s.segmentStartedAt.addingTimeInterval(TimeInterval(seg.seconds + s.accumulatedPauseSec))
        let state = TimerActivityAttributes.ContentState(
            endDate: end, title: s.title, kind: seg.kind.rawValue, paused: s.pausedAt != nil)
        Task { await a.update(ActivityContent(state: state, staleDate: nil)) }
    }

    private func endActivity() {
        guard let a = activity else { return }
        let state = TimerActivityAttributes.ContentState(
            endDate: Date(), title: session?.title ?? "Focus session", kind: "done", paused: false)
        activity = nil
        Task { await a.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .after(Date().addingTimeInterval(4))) }
    }

    /// Store-side ticking — segment transitions must never mutate state during a view update.
    private func armTicker() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.advance(at: Date())
        }
    }

    var running: Bool { session != nil }
    var currentSegment: TDSegment? {
        guard let s = session, s.segmentIndex < s.plan.count else { return nil }
        return s.plan[s.segmentIndex]
    }
    var paused: Bool { session?.pausedAt != nil }

    // MARK: start / plan

    /// Engine preview for the home button ("2×~27 min focus, 5-min breaks").
    func preview(budgetMin: Int) -> String {
        let plan = FocusEngine.planSession(budgetMin: budgetMin, profile: profile)
        let focuses = plan.filter { $0.kind == .focus }
        let n = focuses.count
        guard n > 0 else { return "" }
        let avg = focuses.map(\.seconds).reduce(0, +) / n / 60
        let breaks = plan.filter { $0.kind != .focus }
        let bDesc = breaks.isEmpty ? "no breaks"
            : "\(breaks.count) break\(breaks.count == 1 ? "" : "s") (\(breaks[0].seconds / 60) min)"
        return n == 1 ? "one \(avg)-minute focus" : "\(n)×~\(avg) min focus · \(bDesc)"
    }

    func start(budgetMin: Int, title: String, itemID: String? = nil, projectID: String? = nil) {
        guard session == nil else { return }   // a running session is never replaced — stop it first
        let B = min(480, max(10, budgetMin))
        let plan = FocusEngine.planSession(budgetMin: B, profile: profile)
        let now = Date()
        let s = Session(id: UUID().uuidString, title: title, itemID: itemID,
                        projectID: projectID, budgetMin: B, plan: plan,
                        segmentIndex: 0, segmentStartedAt: now, startedAt: now,
                        pausedAt: nil, accumulatedPauseSec: 0)
        session = s
        persist()
        startActivity(s)
    }

    // MARK: timing (FOC-5)

    /// Seconds remaining in the (virtually fast-forwarded) current segment — pure, safe in view bodies.
    func remaining(at now: Date) -> Int {
        guard let s = session else { return 0 }
        var idx = s.segmentIndex
        var segStart = s.segmentStartedAt
        var accPause = s.accumulatedPauseSec
        while idx < s.plan.count {
            let seg = s.plan[idx]
            if s.pausedAt == nil && now >= segStart.addingTimeInterval(TimeInterval(seg.seconds + accPause)) {
                idx += 1
                if idx >= s.plan.count { return 0 }
                segStart = segStart.addingTimeInterval(TimeInterval(seg.seconds + accPause)); accPause = 0
            } else {
                let pauseSec = accPause + (s.pausedAt.map { Int(now.timeIntervalSince($0)) } ?? 0)
                return max(0, seg.seconds - (Int(now.timeIntervalSince(segStart)) - pauseSec))
            }
        }
        return 0
    }

    /// Advance through elapsed segments, logging each — call from view `onChange`, not during render.
    func advance(at now: Date) {
        guard var s = session else { return }
        fastForward(&s, at: now)
        if session != nil { session = s }
    }

    private func fastForward(_ s: inout Session, at now: Date) {
        guard s.pausedAt == nil else { return }   // paused: time stands still
        var moved = false
        while s.segmentIndex < s.plan.count {
            let seg = s.plan[s.segmentIndex]
            let end = s.segmentStartedAt.addingTimeInterval(TimeInterval(seg.seconds + s.accumulatedPauseSec))
            if now >= end {
                logEnded(&s, seg: seg, outcome: "completed", endAt: end)
                s.segmentIndex += 1
                if s.segmentIndex >= s.plan.count { break }
                s.segmentStartedAt = end
                s.accumulatedPauseSec = 0
                moved = true
            } else { break }
        }
        if s.segmentIndex >= s.plan.count {
            finish(&s, at: s.plan.isEmpty ? now : segmentEndTimes(s).last ?? now, rating: nil)
            session = nil
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else if moved {
            persist(s)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()   // segment-switch cue
        }
    }

    private func segmentEndTimes(_ s: Session) -> [Date] {
        var t = s.startedAt, out: [Date] = []
        for seg in s.plan { t = t.addingTimeInterval(TimeInterval(seg.seconds)); out.append(t) }
        return out
    }

    // MARK: controls

    func pause() {
        guard var s = session, s.pausedAt == nil else { return }
        s.pausedAt = Date(); session = s; persist(s)
    }

    func resume() {
        guard var s = session, let p = s.pausedAt else { return }
        s.accumulatedPauseSec += Int(Date().timeIntervalSince(p))
        s.pausedAt = nil; session = s; persist(s)
    }

    /// End the current segment now → next.
    func skip() {
        guard var s = session else { return }
        let seg = s.plan[s.segmentIndex]
        let now = Date()
        let pauseSec = s.accumulatedPauseSec + (s.pausedAt.map { Int(now.timeIntervalSince($0)) } ?? 0)
        let elapsed = Int(now.timeIntervalSince(s.segmentStartedAt)) - pauseSec
        let outcome = seg.kind == .focus ? (elapsed >= seg.seconds - 30 ? "completed" : "ended-early") : "skipped"
        logEnded(&s, seg: seg, outcome: outcome, endAt: now)
        s.segmentIndex += 1
        s.accumulatedPauseSec = 0; s.pausedAt = nil
        if s.segmentIndex >= s.plan.count { finish(&s, at: now, rating: nil); session = nil; return }
        s.segmentStartedAt = now
        session = s; persist(s)
    }

    func extendBreak() {
        guard var s = session, s.plan[s.segmentIndex].kind != .focus else { return }
        s.plan[s.segmentIndex].seconds += 120
        s.segmentLogs.append((idx: s.segmentIndex, outcome: "extended", pauseSec: 0, extendedBreak: true))
        session = s; persist(s)
    }

    func stop() {
        guard var s = session else { return }
        let seg = s.plan[s.segmentIndex]
        let now = Date()
        let pauseSec = s.accumulatedPauseSec + (s.pausedAt.map { Int(now.timeIntervalSince($0)) } ?? 0)
        let elapsed = Int(now.timeIntervalSince(s.segmentStartedAt)) - pauseSec
        logEnded(&s, seg: seg, outcome: elapsed >= seg.seconds - 30 ? "completed" : "ended-early", endAt: now)
        finish(&s, at: now, rating: nil)
        session = nil
    }

    func rate(_ rating: String) {
        guard var s = session else { return }
        finish(&s, at: Date(), rating: rating)
        session = nil
    }

    // MARK: internals

    private func logEnded(_ s: inout Session, seg: TDSegment, outcome: String, endAt: Date) {
        let pauseSec = s.accumulatedPauseSec + (s.pausedAt.map { Int(endAt.timeIntervalSince($0)) } ?? 0)
        let actual = max(0, Int(endAt.timeIntervalSince(s.segmentStartedAt)) - pauseSec)
        s.segmentLogs.append((idx: s.segmentIndex, outcome: outcome, pauseSec: pauseSec, extendedBreak: false))
        repo?.logSegment(sessionID: s.id, idx: s.segmentIndex, type: seg.kind.rawValue,
                         plannedSec: seg.seconds, actualSec: actual,
                         startedAt: Int64(s.segmentStartedAt.timeIntervalSince1970),
                         endedAt: Int64(endAt.timeIntervalSince1970),
                         pauseSec: pauseSec, outcome: outcome,
                         itemID: s.itemID, projectID: s.projectID)
    }

    private func finish(_ s: inout Session, at end: Date, rating: String?) {
        persist(s, status: "done", endedAt: end, rating: rating)
        // adapt profile (§5)
        var p = profile
        let focusLogs = s.segmentLogs.filter { segIsFocus(s, $0.idx) }
        let clean = focusLogs.filter { $0.outcome == "completed" && $0.pauseSec <= 60 }.count
        let broken = focusLogs.count - clean
        let skipped = s.segmentLogs.filter { $0.outcome == "skipped" }.count
        let extended = s.segmentLogs.filter { $0.extendedBreak }.count
        let breakCount = s.plan.filter { $0.kind != .focus }.count
        FocusEngine.updateProfile(&p, cleanFocus: clean, brokenFocus: broken,
                                  breaksSkipped: skipped, breaksExtended: extended,
                                  breakCount: breakCount, rating: rating,
                                  alreadySteppedToday: false)
        profile = p
        repo?.profile = p
    }

    private func segIsFocus(_ s: Session, _ idx: Int) -> Bool {
        idx < s.plan.count && s.plan[idx].kind == .focus
    }

    private func persist(_ s: Session? = nil, status: String = "running", endedAt: Date? = nil, rating: String? = nil) {
        guard let s = s ?? session else { return }
        repo?.saveSession(id: s.id, itemID: s.itemID, projectID: s.projectID, title: s.title,
                          budgetMin: s.budgetMin, plan: s.plan, status: status,
                          startedAt: Int64(s.startedAt.timeIntervalSince1970),
                          endedAt: endedAt.map { Int64($0.timeIntervalSince1970) },
                          segmentIndex: s.segmentIndex,
                          segmentStartedAt: Int64(s.segmentStartedAt.timeIntervalSince1970),
                          pausedAt: s.pausedAt.map { Int64($0.timeIntervalSince1970) },
                          accumulatedPauseSec: s.accumulatedPauseSec, rating: rating)
    }

    // stats passthrough
    func dayStats(_ days: Int) -> [FocusRepository.DayStat] { repo?.stats(days: days) ?? [] }
    func recent() -> [(id: String, title: String, sec: Int, rating: String?)] { repo?.recentSessions() ?? [] }
}
