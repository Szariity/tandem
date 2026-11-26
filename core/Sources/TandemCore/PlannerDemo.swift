import Foundation

/// Planner demo seed — tasks, projects, events, one weekday time block.
public struct TDPlanDemoData {
    public var projects: [TDProject] = []
    public var items: [TDItem] = []
    public init() {}
}

public enum TDPlanDemo {
    public static let ns = TDDemo.ns

    public static func seed(today: TLocalDate = .today()) -> TDPlanDemoData {
        var d = TDPlanDemoData()
        let p = ns + ".proj."
        d.projects = [
            TDProject(id: p + "work", name: "Work", color: "info", defaultImportant: true, sortOrder: 1),
            TDProject(id: p + "personal", name: "Personal", color: "money", sortOrder: 2),
            TDProject(id: p + "home", name: "Home", color: "warning", sortOrder: 3),
        ]
        let i = ns + ".item."
        var n = 0
        func t(_ id: String, _ title: String, kind: TDItemKind = .task, imp: Bool = false,
               urgO: Bool? = nil, due: Int? = nil, sched: Int? = nil, time: String? = nil,
               dur: Int? = nil, est: Int? = nil, proj: String? = nil, status: String = "open",
               rrule: String? = nil, allDay: Bool = false, notes: String = "", order: Double = 0) -> TDItem {
            n += 1
            return TDItem(id: i + id, kind: kind, title: title, notes: notes,
                          projectID: proj.map { p + $0 }, important: imp, urgentOverride: urgO,
                          dueDate: due.map { today.addDays($0) },
                          scheduledDate: sched.map { today.addDays($0) },
                          startTime: time, durationMin: dur, estimateMin: est, allDay: allDay,
                          rrule: rrule, seriesStart: rrule == nil ? nil : today.addDays(-30),
                          status: status, sortOrder: order)
        }

        d.items = [
            // Q1 — important + urgent
            t("licence", "Renew car licence", imp: true, due: 1, proj: "personal", order: 1),
            t("report", "Q4 budget review for Mint", imp: true, sched: 0, time: "14:00", dur: 90, est: 90, proj: "work", order: 2),
            t("mom", "Call mom re: weekend", imp: true, due: -1, proj: "personal", order: 3),
            // Q2 — important, not urgent
            t("cv", "Update CV", imp: true, due: 9, order: 4),
            t("dentist-checkup", "Book dental checkup", imp: true, order: 5),
            t("swift-charts", "Learn Swift Charts properly", imp: true, sched: 3, time: "19:00", dur: 60, order: 6),
            // Q3 — urgent, not important
            t("parcel", "Return Takealot parcel", urgO: nil, due: 0, order: 7),
            t("fridge", "Empty the fridge before Wednesday", due: 2, order: 8),
            t("admin", "Reply to SARS eFiling notice", urgO: false, due: 1, proj: "personal", order: 9),
            // Q4 — neither
            t("garage", "Sort the garage", due: 12, order: 10),
            t("photos", "Cull 2024 photo library", order: 11),
            // inbox — no dates
            t("idea", "App idea: plant watering tracker", order: 20),
            t("books", "Ask Pieter about the book he recommended", order: 21),
            t("hose", "Garden hose connector is leaking", order: 22),
            // done
            t("done1", "Submit Mint timesheet", imp: true, due: -2, proj: "work", status: "done", order: 30),
            t("done2", "Pay Eskom prepaid", due: -1, status: "done", order: 31),
            // events
            t("standup", "Team standup", kind: .event, sched: 0, time: "09:00", dur: 30, rrule: "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR", order: 40),
            t("dentist", "Dentist — Dr Naidoo", kind: .event, sched: 0, time: "15:00", dur: 60, notes: "Sandton, level 3", order: 41),
            t("braai", "Braai at Stefan's", kind: .event, sched: 3, time: "13:00", dur: 240, order: 42),
            t("anniv", "Anniversary dinner", kind: .event, imp: false, sched: 8, time: "19:00", dur: 150, order: 43),
            // time blocks
            t("work-block", "Work", kind: .block, sched: 0, time: "08:00", dur: 540, rrule: "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR", order: 50),
            t("deep", "Deep work", kind: .block, sched: 0, time: "10:00", dur: 120, rrule: "FREQ=WEEKLY;BYDAY=TU,TH", order: 51),
        ]
        return d
    }
}
