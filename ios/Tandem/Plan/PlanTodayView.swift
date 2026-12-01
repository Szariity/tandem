import SwiftUI
import TandemCore

/// Plan → Today: week strip + 12-hour timeline + the day's task tray.
/// Wide (iPad landscape): tray is a side panel, as in the mockup.
/// Narrow: tray is a bottom sheet whose height follows the finger.
struct PlanTodayView: View {
    @Environment(PlanStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    var openForm: (ItemFormRequest) -> Void
    /// Phone drill-down: push a PlanSub destination (nil on iPad → section hidden).
    var onDrill: ((PlanSub) -> Void)? = nil
    @State private var selected = TLocalDate.today()

    // bottom sheet: committed state + live height while dragging
    @State private var sheetOpen = false
    @State private var dragH: CGFloat? = nil
    @State private var dragStartH: CGFloat = 0
    private let minH: CGFloat = 74

    var body: some View {
        GeometryReader { geo in
            let bottomPad: CGFloat = sizeClass == .compact ? 92 : 10
            if geo.size.width >= 820 {
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 0) {
                        weekStrip
                        dueStrip
                        PlanTimeline(date: selected, openForm: openForm)
                    }
                    VStack(spacing: 0) {
                        trayHeader
                        trayList
                    }
                    .frame(width: 330)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .tdGlass(radius: 24)
                    .padding(.trailing, 14).padding(.bottom, 12)
                }
            } else {
                let maxH = max(minH + 120, geo.size.height * 0.62)
                ZStack(alignment: .bottom) {
                    VStack(spacing: 0) {
                        weekStrip
                        dueStrip
                        PlanTimeline(date: selected, openForm: openForm, bottomInset: minH + bottomPad + 24)
                    }
                    traySheet(maxH: maxH)
                        .padding(.horizontal, 10).padding(.bottom, bottomPad)
                }
            }
        }
    }

    // MARK: bottom sheet — height is driven directly by the drag

    private func traySheet(maxH: CGFloat) -> some View {
        let h = dragH ?? (sheetOpen ? maxH : minH)
        return VStack(spacing: 0) {
            trayHeader
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) { sheetOpen.toggle() }
                }
                .gesture(sheetDrag(maxH: maxH))
            trayList
        }
        .frame(height: h, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .tdGlass(radius: 24)
    }

    private func sheetDrag(maxH: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { v in
                if dragH == nil { dragStartH = sheetOpen ? maxH : minH }
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) {
                    dragH = min(maxH + 16, max(minH - 8, dragStartH - v.translation.height))
                }
            }
            .onEnded { v in
                let projected = dragStartH - v.predictedEndTranslation.height
                withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                    sheetOpen = projected > (minH + maxH) / 2
                    dragH = nil
                }
            }
    }

    // MARK: tray content

    private var overdue: [TDItem] {
        let today = TLocalDate.today()
        return selected == today ? store.tasksSorted(store.overdue(today: today), today: today) : []
    }
    private var dayTasks: [TDItem] {
        let today = TLocalDate.today()
        let skip = Set(overdue.map(\.id))
        return store.tasksSorted(
            store.items.filter {
                $0.status == "open" && $0.kind == .task && !skip.contains($0.id)
                    && ($0.scheduledDate == selected || $0.dueDate == selected)
            }, today: today)
    }

    private var trayHeader: some View {
        let n = overdue.count + dayTasks.count
        let isToday = selected == TLocalDate.today()
        return VStack(spacing: 8) {
            Capsule().fill(TDC.text3.opacity(0.5)).frame(width: 44, height: 5)
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(n == 0 ? "Nothing to do" : "\(n) task\(n == 1 ? "" : "s") \(isToday ? "left today" : "on \(selected.weekdayLabel())")")
                        .font(.system(size: 16, weight: .bold)).foregroundStyle(TDC.text)
                    if !overdue.isEmpty {
                        Text("\(overdue.count) overdue").font(.system(size: 12, weight: .semibold)).foregroundStyle(TDC.q1)
                    }
                }
                Spacer()
                Button { openForm(ItemFormRequest(date: selected)) } label: {
                    Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(TDC.plan, in: Circle())
                }
                .buttonStyle(.tdPressable)
            }
            .padding(.horizontal, 16)
        }
        .padding(.top, 9)
        .frame(height: minH, alignment: .top)
    }

    private var trayList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 7) {
                if !overdue.isEmpty {
                    sectionLabel("Overdue", TDC.q1)
                    ForEach(overdue) { trayRow($0) }
                }
                if !dayTasks.isEmpty {
                    sectionLabel(selected == TLocalDate.today() ? "Today" : selected.shortLabel(), TDC.text3)
                    ForEach(dayTasks) { trayRow($0) }
                }
                if !store.inbox.isEmpty {
                    sectionLabel("To sort — drag onto the timeline to schedule", TDC.text3)
                    ForEach(store.inbox.prefix(8)) { trayRow($0) }
                }
                if overdue.isEmpty && dayTasks.isEmpty && store.inbox.isEmpty {
                    Text("All clear.").font(.system(size: 14)).foregroundStyle(TDC.text2).padding(.top, 8)
                }
                if let onDrill {
                    TDGroup("Organise") {
                        Button { onDrill(.matrix) } label: {
                            TDDrillRow(icon: "square.grid.2x2", color: TDC.plan, title: "Matrix",
                                       detail: "\(store.items.filter { $0.status == "open" }.count) open",
                                       top: false)
                        }
                        .buttonStyle(.plain)
                        Button { onDrill(.inbox) } label: {
                            TDDrillRow(icon: "tray.fill", color: TDC.plan, title: "To Sort",
                                       detail: "\(store.inbox.count)")
                        }
                        .buttonStyle(.plain)
                        Button { onDrill(.projects) } label: {
                            TDDrillRow(icon: "folder.fill", color: TDC.plan, title: "Projects",
                                       detail: "\(store.projects.count)")
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 10)
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
    }

    private func sectionLabel(_ t: String, _ c: Color) -> some View {
        Text(t.uppercased()).font(.system(size: 10, weight: .bold)).tracking(0.5).foregroundStyle(c)
            .padding(.top, 6)
    }

    private func trayRow(_ i: TDItem) -> some View {
        let today = TLocalDate.today()
        let color = PlanLayout.color(i, store: store)
        let late = (i.dueDate ?? i.scheduledDate).map { $0 < today } ?? false
        return HStack(spacing: 11) {
            Button { store.complete(i) } label: {
                Image(systemName: "circle").font(.system(size: 19)).foregroundStyle(color)
            }
            .buttonStyle(.plain)
            Button { openForm(ItemFormRequest(editing: i)) } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(i.title).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text)
                            .lineLimit(2).multilineTextAlignment(.leading)
                        if late, let d = i.dueDate ?? i.scheduledDate {
                            Text("was due \(d.shortLabel())").font(.system(size: 11, weight: .semibold)).foregroundStyle(TDC.q1)
                        } else if i.scheduledDate == selected, i.startTime != nil {
                            Text(TDTime.range(i.startTime, durationMin: i.durationMin))
                                .font(.system(size: 11)).foregroundStyle(TDC.text3)
                        } else if let p = store.project(i.projectID) {
                            Text(p.name).font(.system(size: 11)).foregroundStyle(TDC.text3)
                        }
                    }
                    Spacer(minLength: 0)
                    if i.important {
                        Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(TDC.warning)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(TDC.surface2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 12, style: .continuous))
        .draggable(i.id)
    }

    // MARK: week strip (Mon–Sun) with week paging

    private var weekStrip: some View {
        let today = TLocalDate.today()
        let monday = selected.addDays(-(selected.weekdayMon() - 1))
        return VStack(spacing: 8) {
            HStack(spacing: 14) {
                Text(selected.yearMonth.label).font(.system(size: 20, weight: .bold)).foregroundStyle(TDC.text)
                Spacer()
                if selected != today {
                    Button("Today") { selected = today }
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.plan)
                }
                Button { selected = selected.addDays(-7) } label: {
                    Image(systemName: "chevron.left").font(.system(size: 14, weight: .bold)).foregroundStyle(TDC.text2)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.tdPressable)
                Button { selected = selected.addDays(7) } label: {
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(TDC.text2)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.tdPressable)
            }
            .padding(.horizontal, 20)
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { k in
                    let d = monday.addDays(k)
                    let has = !store.items(on: d).isEmpty || !store.due(on: d).isEmpty
                    Button { selected = d } label: {
                        VStack(spacing: 5) {
                            Text(d.weekdayLabel(short: true).uppercased())
                                .font(.system(size: 10, weight: .semibold)).foregroundStyle(TDC.text3)
                            Text("\(d.day)").font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(d == selected ? Color.white : d == today ? TDC.plan : TDC.text)
                                .frame(width: 36, height: 36)
                                .background(d == selected ? TDC.plan : Color.clear, in: Circle())
                            Circle().fill(has ? TDC.plan : Color.clear).frame(width: 4, height: 4)
                        }
                        .frame(maxWidth: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 8)
            .tdGlass(radius: 18)
            .padding(.horizontal, 14)
        }
        .padding(.top, 4).padding(.bottom, 6)
    }

    // MARK: due strip — things due this day that have no time slot

    @ViewBuilder private var dueStrip: some View {
        let dues = store.due(on: selected).filter { $0.startTime == nil || $0.scheduledDate != selected }
        if !dues.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Text("DUE").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.warning)
                    ForEach(dues) { i in
                        Button { openForm(ItemFormRequest(editing: i)) } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "flag.fill").font(.system(size: 9)).foregroundStyle(TDC.warning)
                                Text(i.title).font(.system(size: 12, weight: .medium)).foregroundStyle(TDC.text).lineLimit(1)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 7)
                            .background(TDC.warning.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .draggable(i.id)
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.vertical, 4)
        }
    }
}
