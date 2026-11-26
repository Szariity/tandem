import SwiftUI
import TandemCore

/// Plan → Today: week strip + vertical timeline + agenda panel (04-planner §4.1).
/// Overhauled: now-line inside grid, roomy agenda panel (swipe to dismiss), no pill overlap.
struct PlanTodayView: View {
    @Environment(PlanStore.self) private var store
    var openForm: (ItemFormRequest) -> Void
    @State private var selected = TLocalDate.today()
    @State private var agendaExpanded = false
    @State private var dragOffset: CGFloat = 0
    @State private var timelineTargeted = false
    private let startHour = 5, endHour = 24, hourH: CGFloat = 60

    var body: some View {
        let today = TLocalDate.today()
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: 0) {
                    weekStrip(today: today)
                    allDayStrip
                    timeline(today: today)
                        .padding(.bottom, 120)
                }
            }
            agendaPanel(today: today)
        }
    }

    // MARK: week strip (Mon–Sun, dots under days with items)

    private func weekStrip(today: TLocalDate) -> some View {
        let monday = selected.addDays(-(selected.weekdayMon() - 1))
        return VStack(spacing: 8) {
            HStack {
                Text(selected.yearMonth.label).font(.system(size: 17, weight: .bold)).foregroundStyle(TDC.text)
                Spacer()
                if selected != today {
                    Button("Today") { selected = today }
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.plan)
                }
            }
            .padding(.horizontal, 20)
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    let d = monday.addDays(i)
                    let has = !store.items(on: d).isEmpty || !store.due(on: d).isEmpty
                    Button { selected = d } label: {
                        VStack(spacing: 5) {
                            Text(d.weekdayLabel(short: true)).font(.system(size: 11, weight: .medium)).foregroundStyle(TDC.text3)
                            Text("\(d.day)").font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(d == selected ? Color.white : TDC.text)
                                .frame(width: 32, height: 32)
                                .background(d == selected ? TDC.plan : Color.clear, in: Circle())
                                .overlay(Circle().stroke(d == today && d != selected ? TDC.plan.opacity(0.5) : .clear, lineWidth: 1))
                            Circle().fill(has ? TDC.plan : .clear).frame(width: 4, height: 4)
                        }
                        .frame(maxWidth: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
        }
        .padding(.vertical, 8)
    }

    // MARK: all-day strip — due-today items

    @ViewBuilder private var allDayStrip: some View {
        let dues = store.due(on: selected).filter { $0.startTime == nil }
        if !dues.isEmpty {
            HStack(spacing: 8) {
                Text("DUE").font(.system(size: 9, weight: .bold)).foregroundStyle(TDC.warning)
                    .padding(.leading, 4)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(dues) { i in
                            Button { openForm(ItemFormRequest(editing: i)) } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "flag.fill").font(.system(size: 8)).foregroundStyle(TDC.warning)
                                    Text(i.title).font(.system(size: 12, weight: .medium)).foregroundStyle(TDC.text).lineLimit(1)
                                }
                                .padding(.horizontal, 10).padding(.vertical, 7)
                                .background(TDC.warning.opacity(0.12), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
        }
    }

    // MARK: timeline

    private func timeline(today: TLocalDate) -> some View {
        let dayItems = store.items(on: selected)
        let blocks = dayItems.filter { $0.kind == .block }
        let mains = dayItems.filter { $0.kind != .block }
        return ZStack(alignment: .topLeading) {
            // hour grid
            VStack(spacing: 0) {
                ForEach(startHour..<endHour, id: \.self) { h in
                    HStack(alignment: .top, spacing: 8) {
                        Text(String(format: "%02d:00", h))
                            .font(.system(size: 10)).foregroundStyle(TDC.text3)
                            .frame(width: 38, alignment: .trailing)
                        TDC.hairline.frame(height: 1)
                    }
                    .frame(height: hourH, alignment: .top)
                }
            }
            .padding(.horizontal, 14)

            // blocks, items and the now-line — all inside the item layer so offsets line up
            GeometryReader { geo in
                let w = geo.size.width - 66
                if selected == today, nowInsideGrid {
                    nowLine(geo: geo).id("now")
                }
                ForEach(blocks) { b in
                    if let t = b.startTime {
                        band(b, width: w).offset(x: 58, y: offset(t))
                    }
                }
                ForEach(mains) { i in
                    if let t = i.startTime {
                        itemBlock(i, width: w).offset(x: 58, y: offset(t))
                    }
                }
            }
            .padding(.horizontal, 14)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .fill(TDC.plan.opacity(timelineTargeted ? 0.08 : 0))
                .animation(.easeOut(duration: 0.15), value: timelineTargeted)
        )
        .dropDestination(for: String.self) { ids, loc in
            guard let id = ids.first,
                  let item = store.items.first(where: { $0.id == id }) else { return false }
            let clamped = min(max(0, Int(loc.y / hourH * 60)), (endHour - startHour) * 60 - 15)
            let mins = startHour * 60 + clamped / 15 * 15
            var i = item
            i.scheduledDate = selected
            i.startTime = String(format: "%02d:%02d", mins / 60, mins % 60)
            if i.durationMin == nil { i.durationMin = i.estimateMin ?? 30 }
            store.save(i)
            return true
        } isTargeted: { timelineTargeted = $0 }
    }

    private func offset(_ hhmm: String) -> CGFloat {
        let p = hhmm.split(separator: ":").compactMap { Double($0) }
        guard p.count == 2 else { return 0 }
        return CGFloat((p[0] + p[1] / 60 - Double(startHour)) * Double(hourH))
    }

    private func height(_ i: TDItem) -> CGFloat {
        max(CGFloat(i.durationMin ?? 30) / 60 * hourH, 32)
    }

    private func band(_ b: TDItem, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(b.title).font(.system(size: 11, weight: .semibold)).foregroundStyle(TDC.plan.opacity(0.9))
            if let fp = b.focusProjectID, let p = store.project(fp) {
                Text("→ \(p.name)").font(.system(size: 10)).foregroundStyle(TDC.text3)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 4)
        .frame(width: width, height: height(b), alignment: .topLeading)
        .background(TDC.plan.opacity(0.09))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(TDC.plan.opacity(0.18), style: StrokeStyle(dash: [4, 3])))
    }

    private func itemBlock(_ i: TDItem, width: CGFloat) -> some View {
        let color = i.kind == .event ? TDC.violet : quadrantColor(i)
        return Button { openForm(ItemFormRequest(editing: i)) } label: {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 3)
                if i.kind == .task {
                    Button { store.complete(i) } label: {
                        Image(systemName: "circle").font(.system(size: 16)).foregroundStyle(color)
                    }
                    .buttonStyle(.plain)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(i.title).font(.system(size: 12, weight: .medium)).foregroundStyle(TDC.text).lineLimit(2)
                    Text((i.startTime ?? "") + (i.durationMin.map { " · \($0)m" } ?? ""))
                        .font(.system(size: 10)).foregroundStyle(TDC.text3)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .frame(width: width, height: height(i), alignment: .topLeading)
            .background(TDC.surfaceFill)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(TDC.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .draggable(i.id)
    }

    private func quadrantColor(_ i: TDItem) -> Color {
        switch store.quadrant(i, today: TLocalDate.today()) {
        case .q1: return TDC.q1
        case .q2: return TDC.q2
        case .q3: return TDC.q3
        case .q4: return TDC.q4
        }
    }

    /// Only show the now-line when the current time is actually inside the grid's hours.
    private var nowInsideGrid: Bool {
        let mins = Calendar.current.component(.hour, from: Date()) * 60
            + Calendar.current.component(.minute, from: Date())
        return mins >= startHour * 60 && mins < endHour * 60
    }

    /// Red now-line — drawn behind items so it marks time without slicing through cards.
    private func nowLine(geo: GeometryProxy) -> some View {
        let now = Date()
        let cal = Calendar.current
        let mins = Double(cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now))
        let y = CGFloat(mins / 60 - Double(startHour)) * hourH
        return HStack(spacing: 0) {
            Spacer().frame(width: 46)
            Circle().fill(TDC.q1).frame(width: 7, height: 7)
            TDC.q1.opacity(0.55).frame(height: 1.5)
        }
        .frame(width: geo.size.width - 14)
        .offset(x: 14, y: y - 3.5)
    }

    // MARK: agenda panel — big tap target, swipe-to-dismiss, sits clear of the +New pill

    private func agendaPanel(today: TLocalDate) -> some View {
        let tasks = store.tasksSorted(
            store.items.filter { $0.status == "open" && $0.kind == .task &&
                ($0.scheduledDate == selected || $0.dueDate == selected || (($0.dueDate ?? selected.addDays(1)) < selected && $0.scheduledDate != selected)) },
            today: today)
        return VStack(spacing: 0) {
            // whole header is the tap target; dragging the grabber opens/closes too
            Button {
                withAnimation(.spring(duration: 0.3)) { agendaExpanded.toggle() }
            } label: {
                VStack(spacing: 5) {
                    Capsule().fill(TDC.text3.opacity(0.4)).frame(width: 40, height: 5)
                    HStack {
                        Text("\(tasks.count) task\(tasks.count == 1 ? "" : "s") \(selected == today ? "left today" : "on \(selected.weekdayLabel())")")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(TDC.text)
                        Spacer()
                        Button { openForm(ItemFormRequest(date: selected)) } label: {
                            Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundStyle(TDC.plan)
                                .padding(8)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.top, 9).padding(.bottom, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if agendaExpanded {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(tasks) { i in agendaRow(i) }
                        if !store.inbox.isEmpty {
                            Text("INBOX").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                            ForEach(store.inbox.prefix(4)) { i in agendaRow(i, inboxStyle: true) }
                        }
                    }
                    .padding(.horizontal, 14).padding(.bottom, 14)
                }
                .frame(maxHeight: 300)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(TDC.hairline, lineWidth: 1))
        .padding(.horizontal, 10).padding(.bottom, 10)
        .offset(y: dragOffset)
        .gesture(DragGesture(minimumDistance: 10)
            .onChanged { v in
                // live-follow the finger: collapsed → allow pulling up; expanded → pulling down
                dragOffset = agendaExpanded ? max(0, v.translation.height) : min(0, v.translation.height)
            }
            .onEnded { v in
                if !agendaExpanded && (v.translation.height < -50 || v.velocity.height < -300) {
                    withAnimation(.spring(duration: 0.28)) { agendaExpanded = true }
                } else if agendaExpanded && (v.translation.height > 60 || v.velocity.height > 300) {
                    withAnimation(.spring(duration: 0.28)) { agendaExpanded = false }
                }
                withAnimation(.spring(duration: 0.25)) { dragOffset = 0 }
            })
        .shadow(radius: 14, y: -4)
    }

    private func agendaRow(_ i: TDItem, inboxStyle: Bool = false) -> some View {
        HStack(spacing: 11) {
            Button { store.complete(i) } label: {
                Image(systemName: "circle").font(.system(size: 17)).foregroundStyle(quadrantColor(i))
            }
            .buttonStyle(.plain)
            Button { openForm(ItemFormRequest(editing: i)) } label: {
                Text(i.title).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text).lineLimit(1)
                Spacer(minLength: 0)
            }
            .buttonStyle(.plain)
            if let d = i.dueDate, d < TLocalDate.today() {
                Text("overdue").font(.system(size: 10, weight: .semibold)).foregroundStyle(TDC.q1)
            } else if let t = i.startTime {
                Text(t).font(.system(size: 11)).foregroundStyle(TDC.text3)
            }
            if let p = store.project(i.projectID) {
                Circle().fill(projectColor(p)).frame(width: 7, height: 7)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(inboxStyle ? TDC.surface2 : TDC.surfaceFill)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .draggable(i.id)
    }

    private func projectColor(_ p: TDProject) -> Color {
        switch p.color {
        case "money": return TDC.money
        case "warning": return TDC.warning
        case "focus": return TDC.focus
        case "train": return TDC.train
        default: return TDC.info
        }
    }
}
