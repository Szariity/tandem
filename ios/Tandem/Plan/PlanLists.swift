import SwiftUI
import TandemCore

// MARK: - Inbox (04-planner §4.3)

struct PlanInboxView: View {
    @Environment(PlanStore.self) private var store
    var openForm: (ItemFormRequest) -> Void
    @State private var quickAdd = ""
    @State private var smart: Smart = .inbox

    enum Smart: String, CaseIterable {
        case inbox = "Inbox", today = "Today", upcoming = "Upcoming",
             overdue = "Overdue", done = "Completed", all = "All"
    }

    var body: some View {
        let today = TLocalDate.today()
        VStack(spacing: 0) {
            HStack {
                TDMenuChip(options: Smart.allCases, label: { $0.rawValue },
                           selection: $smart, accent: TDC.plan)
                Spacer()
                Text("\(rows(today: today).count) item\(rows(today: today).count == 1 ? "" : "s")")
                    .font(.system(size: 11)).foregroundStyle(TDC.text3)
            }
            .padding(.horizontal, 20).padding(.vertical, 6)

            List {
                ForEach(rows(today: today)) { i in
                    inboxRow(i, today: today)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 3, leading: 20, bottom: 3, trailing: 20))
                        .swipeActions(edge: .leading) {
                            Button { store.complete(i) } label: { Label("Done", systemImage: "checkmark") }
                                .tint(TDC.positive)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) { store.delete(i) } label: { Label("Delete", systemImage: "trash") }
                            Button { store.schedule(i, date: today.addDays(1)) } label: { Label("Tomorrow", systemImage: "calendar") }
                                .tint(TDC.plan)
                        }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)

            // quick-add pinned at bottom (NL parse comes with 07; plain title for now)
            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill").font(.system(size: 20)).foregroundStyle(TDC.plan)
                TextField("Quick add — title", text: $quickAdd)
                    .font(.system(size: 14)).foregroundStyle(TDC.text)
                    .onSubmit(addQuick)
                if !quickAdd.isEmpty {
                    Button("Add", action: addQuick)
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(TDC.plan)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(TDC.hairline, lineWidth: 1))
            .padding(.horizontal, 14).padding(.bottom, 128)
        }
    }

    private func rows(today: TLocalDate) -> [TDItem] {
        let open = store.items.filter { $0.kind == .task }
        switch smart {
        case .inbox: return store.inbox
        case .today: return store.tasksSorted(open.filter { $0.status == "open" && ($0.scheduledDate == today || $0.dueDate == today) }, today: today)
        case .upcoming:
            let end = today.addDays(14)
            return open.filter { $0.status == "open" && (($0.dueDate ?? $0.scheduledDate).map { $0 > today && $0 <= end } ?? false) }
                .sorted { ($0.dueDate ?? $0.scheduledDate)! < ($1.dueDate ?? $1.scheduledDate)! }
        case .overdue: return store.overdue(today: today)
        case .done: return open.filter { $0.status == "done" }
        case .all: return store.tasksSorted(open.filter { $0.status == "open" }, today: today)
        }
    }

    private func inboxRow(_ i: TDItem, today: TLocalDate) -> some View {
        HStack(spacing: 10) {
            Button { i.status == "done" ? store.reopen(i) : store.complete(i) } label: {
                Image(systemName: i.status == "done" ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17))
                    .foregroundStyle(i.status == "done" ? TDC.positive : TDC.plan)
            }
            .buttonStyle(.plain)
            Button { openForm(ItemFormRequest(editing: i)) } label: {
                HStack {
                    Text(i.title).font(.system(size: 14, weight: .medium))
                        .foregroundStyle(i.status == "done" ? TDC.text3 : TDC.text)
                        .strikethrough(i.status == "done")
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    if let d = i.dueDate ?? i.scheduledDate {
                        Text(d < today ? "overdue" : d.shortLabel())
                            .font(.system(size: 11)).foregroundStyle(d < today ? TDC.q1 : TDC.text3)
                    }
                    if i.important { Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(TDC.warning) }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(TDC.surfaceFill)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func addQuick() {
        let title = quickAdd.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        store.save(TDItem(id: UUID().uuidString, kind: .task, title: title, sortOrder: 100))
        quickAdd = ""
    }
}

// MARK: - Calendar (04-planner §4.4)

struct PlanCalendarView: View {
    @Environment(PlanStore.self) private var store
    var openForm: (ItemFormRequest) -> Void
    @State private var month = TYearMonth.current()
    @State private var selected = TLocalDate.today()
    @State private var mode: Mode = .month

    enum Mode: String, CaseIterable { case day = "Day", week = "Week", month = "Month", agenda = "Agenda" }

    var body: some View {
        VStack(spacing: 10) {
            TDSeg(options: Mode.allCases, label: { $0.rawValue }, selection: $mode, activeColor: TDC.plan)
                .padding(.horizontal, 20).padding(.top, 4)
            switch mode {
            case .month: monthBody
            case .agenda: agendaBody(from: TLocalDate.today(), days: 30)
            case .week: agendaBody(from: weekStart(selected), days: 7)
            case .day: agendaBody(from: selected, days: 1)
            }
        }
    }

    private func weekStart(_ d: TLocalDate) -> TLocalDate { d.addDays(-(d.weekdayMon() - 1)) }

    // month grid + day agenda below — grid flexes to fill ~55% of vertical space
    private var monthBody: some View {
        GeometryReader { geo in
            let first = month.firstWeekdayMondayStart() // 1=Mon
            let dim = month.daysInMonth()
            let rows = (first - 1 + dim + 6) / 7
            let cellH = max(72, (geo.size.height * 0.58 - 20 - CGFloat(rows - 1) * 5) / CGFloat(rows))
            VStack(spacing: 8) {
                HStack(spacing: 24) {
                    Button { month = month.previous } label: {
                        Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold))
                            .foregroundStyle(TDC.plan).padding(10)
                    }
                    .buttonStyle(.plain)
                    Text(month.label).font(.system(size: 20, weight: .bold)).foregroundStyle(TDC.text)
                    Button { month = month.next } label: {
                        Image(systemName: "chevron.right").font(.system(size: 15, weight: .bold))
                            .foregroundStyle(TDC.plan).padding(10)
                    }
                    .buttonStyle(.plain)
                    Button { openForm(ItemFormRequest(date: selected)) } label: {
                        Image(systemName: "plus").font(.system(size: 15, weight: .bold))
                            .foregroundStyle(TDC.plan).padding(10)
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 5) {
                    ForEach(["M", "T", "W", "T", "F", "S", "S"], id: \.self) {
                        Text($0).font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                            .frame(height: 14)
                    }
                    ForEach(0..<(rows * 7), id: \.self) { c in
                        if c < first - 1 || c >= first - 1 + dim {
                            Color.clear.frame(height: cellH)
                        } else {
                            let d = TLocalDate(year: month.year, month: month.month, day: c - first + 2)
                            dayCell(d, height: cellH)
                        }
                    }
                }
                .padding(.horizontal, 14)

                Divider().overlay(TDC.hairline).padding(.vertical, 2)
                agendaBody(from: selected, days: 1)
            }
        }
    }

    /// Day cell: number + as many item chips as fit the (dynamic) cell height + "+N more".
    private func dayCell(_ d: TLocalDate, height: CGFloat) -> some View {
        let items = store.items(on: d) + store.due(on: d).filter { $0.scheduledDate != d }
        let isToday = d == TLocalDate.today()
        let maxItems = max(2, Int((height - 28) / 12))
        return Button { selected = d } label: {
            VStack(spacing: 2) {
                Text("\(d.day)").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(d == selected ? .white : isToday ? TDC.plan : TDC.text)
                    .frame(width: 24, height: 24)
                    .background(d == selected ? TDC.plan : .clear, in: Circle())
                ForEach(items.prefix(maxItems)) { i in
                    Text(i.title)
                        .font(.system(size: 7.5, weight: .medium))
                        .foregroundStyle(i.kind == .event ? TDC.violet : i.kind == .block ? TDC.plan : TDC.q2)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 3).padding(.vertical, 1)
                        .background((i.kind == .event ? TDC.violet : i.kind == .block ? TDC.plan : TDC.q2).opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                }
                if items.count > maxItems {
                    Text("+\(items.count - maxItems) more").font(.system(size: 8, weight: .semibold)).foregroundStyle(TDC.text3)
                }
                Spacer(minLength: 0)
            }
            .frame(height: height, alignment: .top)
            .padding(.horizontal, 2)
        }
        .buttonStyle(.plain)
    }

    private func agendaBody(from: TLocalDate, days: Int) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(0..<days, id: \.self) { k in
                    let d = from.addDays(k)
                    let rows = (store.items(on: d) + store.due(on: d).filter { $0.scheduledDate != d })
                    if !rows.isEmpty {
                        dayHeader(d)
                        ForEach(rows) { i in calRow(i) }
                    } else if days == 1 {
                        Text("Nothing scheduled").font(.system(size: 13)).foregroundStyle(TDC.text3)
                            .frame(maxWidth: .infinity).padding(.top, 30)
                    }
                }
            }
            .padding(.bottom, 130)
        }
    }

    private func dayHeader(_ d: TLocalDate) -> some View {
        HStack {
            Text(d == TLocalDate.today() ? "Today" : "\(d.weekdayLabel()) \(d.day) \(d.yearMonth.label.prefix(3))")
                .font(.system(size: 12, weight: .bold)).foregroundStyle(TDC.text2)
            Spacer()
        }
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 4)
    }

    private func calRow(_ i: TDItem) -> some View {
        Button { openForm(ItemFormRequest(editing: i)) } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2).fill(i.kind == .event ? TDC.violet : i.kind == .block ? TDC.plan : TDC.q2)
                    .frame(width: 3, height: 26)
                Text(i.title).font(.system(size: 13, weight: .medium)).foregroundStyle(TDC.text).lineLimit(1)
                Spacer(minLength: 0)
                Text(i.startTime ?? (i.dueDate != nil ? "due" : ""))
                    .font(.system(size: 11)).foregroundStyle(TDC.text3)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(TDC.surfaceFill)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 20).padding(.vertical, 2)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Projects (04-planner §4.5)

struct PlanProjectsView: View {
    @Environment(PlanStore.self) private var store
    var openForm: (ItemFormRequest) -> Void
    @State private var selected: TDProject?

    var body: some View {
        if let p = selected {
            ProjectDetailView(project: p, openForm: openForm, back: { selected = nil })
        } else {
            projectList
        }
    }

    private var projectList: some View {
        ScrollView {
            VStack(spacing: 10) {
                ForEach(store.projects) { p in
                    let open = store.items.filter { $0.projectID == p.id && $0.status == "open" }
                    Button { selected = p } label: {
                        HStack(spacing: 12) {
                            Circle().fill(color(p.color)).frame(width: 12, height: 12)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(TDC.text)
                                Text("\(open.count) open task\(open.count == 1 ? "" : "s")")
                                    .font(.system(size: 12)).foregroundStyle(TDC.text2)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(TDC.text3)
                        }
                        .padding(14)
                    }
                    .buttonStyle(.plain)
                    .tdCard()
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 140)
        }
    }

    private func color(_ key: String) -> Color {
        switch key {
        case "money": TDC.money; case "warning": TDC.warning
        case "focus": TDC.focus; case "train": TDC.train
        default: TDC.info
        }
    }
}

struct ProjectDetailView: View {
    @Environment(PlanStore.self) private var store
    let project: TDProject
    var openForm: (ItemFormRequest) -> Void
    var back: () -> Void

    var body: some View {
        let today = TLocalDate.today()
        let tasks = store.tasksSorted(
            store.items.filter { $0.projectID == project.id && $0.status == "open" && $0.kind == .task },
            today: today)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button(action: back) {
                    Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold)).foregroundStyle(TDC.plan)
                        .padding(8)
                }
                .buttonStyle(.plain)
                Text(project.name).font(.system(size: 18, weight: .bold)).foregroundStyle(TDC.text)
                Spacer()
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            ScrollView {
            VStack(spacing: 8) {
                ForEach(tasks) { i in
                    HStack(spacing: 10) {
                        Button { store.complete(i) } label: {
                            Image(systemName: "circle").font(.system(size: 16)).foregroundStyle(TDC.plan)
                        }
                        .buttonStyle(.plain)
                        Button { openForm(ItemFormRequest(editing: i)) } label: {
                            Text(i.title).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text).lineLimit(2)
                            Spacer()
                        }
                        .buttonStyle(.plain)
                        if let d = i.dueDate { Text(d.shortLabel()).font(.system(size: 11)).foregroundStyle(TDC.text3) }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(TDC.surfaceFill).clipShape(RoundedRectangle(cornerRadius: 10))
                }
                Button { openForm(ItemFormRequest(kind: .task)) } label: {
                    Label("New task in \(project.name)", systemImage: "plus")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.plan)
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                }
                .buttonStyle(.plain)
                .background(TDC.plan.opacity(0.1)).clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 40)
            }
        }
        .background(TDAmbient(module: .plan))
    }
}
