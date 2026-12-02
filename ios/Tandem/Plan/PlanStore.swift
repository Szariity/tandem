import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import TandemCore

/// Observable Plan state — repository-backed, write-through (same pattern as MoneyStore).
@Observable final class PlanStore {
    var items: [TDItem] = []
    var projects: [TDProject] = []
    var ext: [TDExtEvent] = []
    var toast: String?

    private(set) var repo: PlanRepository?

    init(repo: PlanRepository? = nil) {
        self.repo = repo
        reload()
    }

    func reload() {
        guard let repo else {
            let d = TDPlanDemo.seed()
            items = d.items; projects = d.projects
            return
        }
        let d = repo.load()
        items = d.items; projects = d.projects
        ext = repo.loadExternal()
    }

    func reloadExternal() { ext = repo?.loadExternal() ?? [] }

    /// Imported calendar events landing on `date` (timed + all-day).
    func ext(on date: TLocalDate) -> [TDExtEvent] {
        ext.filter { $0.date == date }.sorted { ($0.start) < ($1.start) }
    }

    func resetDemo() {
        try? repo?.resetDemo()
        reload()
    }

    /// Refresh demo items only (tandem.demo.* ids) — real items untouched.
    func refreshDemo() {
        try? repo?.refreshDemo()
        reload()
    }

    // MARK: queries

    func project(_ id: String?) -> TDProject? { projects.first { $0.id == id } }

    /// Open tasks/events/blocks scheduled on `date` — includes recurring occurrences.
    func items(on date: TLocalDate) -> [TDItem] {
        items.filter { i in
            guard i.status == "open" else { return false }
            if i.scheduledDate == date { return true }
            if let r = i.rrule, i.scheduledDate != nil,
               TDRecurrence.occursOn(rrule: r, seriesStart: i.seriesStart, date: date) {
                // a spawned occurrence row owns this date — don't double-render
                return !items.contains { $0.seriesID == i.id && $0.occurrenceDate == date }
            }
            return false
        }.sorted { ($0.startTime ?? "99") < ($1.startTime ?? "99") }
    }

    /// Items due on a date (for dots/bills strip).
    func due(on date: TLocalDate) -> [TDItem] {
        items.filter { $0.status == "open" && $0.dueDate == date }
    }

    func overdue(today: TLocalDate) -> [TDItem] {
        items.filter { i in
            guard i.status == "open", i.kind == .task,
                  let d = i.dueDate ?? i.scheduledDate else { return false }
            return d < today
        }
    }

    var inbox: [TDItem] { items.filter { $0.status == "open" && $0.isInbox } }

    func quadrant(_ i: TDItem, today: TLocalDate) -> TDDQuadrant {
        PlannerCalc.quadrant(i, today: today)
    }

    func tasksSorted(_ list: [TDItem], today: TLocalDate) -> [TDItem] {
        list.sorted(by: PlannerCalc.taskOrder(today: today))
    }

    func scope(_ s: PlanScope, today: TLocalDate) -> [TDItem] {
        let open = items.filter { $0.status == "open" && $0.kind == .task }
        switch s {
        case .today:
            return open.filter {
                let u = PlannerCalc.urgent($0, today: today)
                return $0.scheduledDate == today || $0.dueDate == today || u
            }
        case .week:
            let end = today.addDays(7)
            return open.filter {
                let d = $0.dueDate ?? $0.scheduledDate
                return d != nil && d! <= end
            }
        case .all: return open
        }
    }

    enum PlanScope: String, CaseIterable {
        case today = "Today", week = "This week", all = "All open"
    }

    // MARK: mutations

    func save(_ item: TDItem) {
        if let idx = items.firstIndex(where: { $0.id == item.id }) { items[idx] = item }
        else { items.append(item) }
        repo?.saveItem(item)
    }

    func complete(_ item: TDItem, on date: TLocalDate = .today()) {
        if item.rrule != nil {
            // Completing a recurring item spawns a done occurrence for that
            // date — the parent series stays open and recurs onward.
            var child = item
            child.id = UUID().uuidString
            child.status = "done"
            child.rrule = nil; child.seriesStart = nil
            child.seriesID = item.id; child.occurrenceDate = date
            child.scheduledDate = date; child.dueDate = nil
            save(child)
        } else {
            var i = item; i.status = "done"
            save(i)
        }
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    func reopen(_ item: TDItem) {
        var i = item; i.status = "open"
        save(i)
    }

    @discardableResult
    func delete(_ item: TDItem) -> Bool {
        items.removeAll { $0.id == item.id }
        return repo?.softDelete("item", id: item.id) ?? true
    }

    func schedule(_ item: TDItem, date: TLocalDate) {
        var i = item; i.scheduledDate = date
        save(i)
    }

    func moveToQuadrant(_ item: TDItem, _ q: TDDQuadrant, today: TLocalDate) {
        var i = item
        switch q {
        case .q1: i.important = true; setUrgent(&i, true, today: today)
        case .q2: i.important = true; setUrgent(&i, false, today: today)
        case .q3: i.important = false; setUrgent(&i, true, today: today)
        case .q4: i.important = false; setUrgent(&i, false, today: today)
        }
        save(i)
    }

    /// Set urgentOverride only when it differs from the derived value (§3.3.3).
    private func setUrgent(_ i: inout TDItem, _ target: Bool, today: TLocalDate) {
        var probe = i; probe.urgentOverride = nil
        let derived = PlannerCalc.urgent(probe, today: today)
        i.urgentOverride = (derived == target) ? nil : target
    }
}
