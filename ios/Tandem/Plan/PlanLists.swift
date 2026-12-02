import SwiftUI
import TandemCore

// MARK: - Inbox (04-planner §4.3)

struct PlanInboxView: View {
    @Environment(PlanStore.self) private var store
    @Environment(ToastBus.self) private var toast
    var openForm: (ItemFormRequest) -> Void
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var quickAdd = ""
    @State private var smart: Smart = .inbox

    enum Smart: String, CaseIterable {
        case inbox = "To Sort", today = "Today", upcoming = "Upcoming",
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

            if smart == .inbox && !rows(today: today).isEmpty {
                Text("Everything you capture lands here unsorted — swipe right to finish, left to schedule or bin. Tap to give it a date, quadrant or project.")
                    .font(.system(size: 11.5)).foregroundStyle(TDC.text3)
                    .padding(.horizontal, 22).padding(.bottom, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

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
                            Button(role: .destructive) {
                                if !store.delete(i) { toast.show("Couldn't delete") }
                            } label: { Label("Delete", systemImage: "trash") }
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
            .tdGlass(radius: 14)
            .padding(.horizontal, 14).padding(.bottom, sizeClass == .compact ? 100 : 14)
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
                        let late = d < today
                        let days = Calendar.current.dateComponents([.day], from: d.toDate(), to: today.toDate()).day ?? 0
                        Text(late ? "overdue \(days)d" : d.shortLabel())
                            .font(.system(size: 11)).foregroundStyle(late ? TDC.q1 : TDC.text3)
                    }
                    if i.important { Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(TDC.warning) }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(TDC.surfaceFill)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func addQuick() {
        let title = quickAdd.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        store.save(TDItem(id: UUID().uuidString, kind: .task, title: title, sortOrder: 100))
        quickAdd = ""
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
                    .background(TDC.surfaceFill).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                Button { openForm(ItemFormRequest(kind: .task)) } label: {
                    Label("New task in \(project.name)", systemImage: "plus")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.plan)
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                }
                .buttonStyle(.plain)
                .background(TDC.plan.opacity(0.1)).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 40)
            }
        }
    }
}
