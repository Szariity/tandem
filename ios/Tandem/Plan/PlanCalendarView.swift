import SwiftUI
import TandemCore

/// Plan → Calendar (04-planner §4.4): Day and Week are real time grids, Month is a
/// chip grid, Agenda is a grouped list. One header drives all four.
struct PlanCalendarView: View {
    @Environment(PlanStore.self) private var store
    @Environment(SyncEngine.self) private var sync
    @Environment(ToastBus.self) private var toast
    @Environment(\.horizontalSizeClass) private var sizeClass
    var openForm: (ItemFormRequest) -> Void
    /// Optional section at the end of the agenda scroll (phone: ORGANISE group).
    var footer: AnyView? = nil
    @State private var selected = TLocalDate.today()
    @State private var mode: Mode = .month
    /// month grid's share of the body height — finger-driven like the Today tray
    @State private var gridShare: CGFloat = 0.58
    @State private var splitDragStart: CGFloat? = nil

    enum Mode: String, CaseIterable { case day = "Day", week = "Week", month = "Month", agenda = "Agenda" }

    private var month: TYearMonth { selected.yearMonth }
    private var monday: TLocalDate { selected.addDays(-(selected.weekdayMon() - 1)) }
    private var bottomPad: CGFloat { sizeClass == .compact ? 100 : 16 }

    var body: some View {
        VStack(spacing: 10) {
            header
            switch mode {
            case .day:
                PlanTimeline(date: selected, openForm: openForm, bottomInset: bottomPad)
            case .week:
                PlanWeekGrid(monday: monday, selected: $selected, openForm: openForm,
                             bottomInset: bottomPad, pickDay: { selected = $0; mode = .day })
            case .month:
                monthBody
            case .agenda:
                agendaList(from: TLocalDate.today(), days: 30).padding(.bottom, 0)
            }
        }
    }

    // MARK: header — title, paging, mode switch

    private var title: String {
        switch mode {
        case .day: return "\(selected.weekdayLabel()) \(selected.day) \(month.label.components(separatedBy: " ").first ?? "")"
        case .week:
            let end = monday.addDays(6)
            return "\(monday.day) – \(end.shortLabel().components(separatedBy: " ").dropFirst().joined(separator: " ")) \(end.year)"
        case .month: return month.label
        case .agenda: return "Next 30 days"
        }
    }

    private func step(_ dir: Int) {
        switch mode {
        case .day: selected = selected.addDays(dir)
        case .week: selected = selected.addDays(7 * dir)
        case .month, .agenda:
            let m = month.adding(months: dir)
            selected = TLocalDate(year: m.year, month: m.month, day: min(selected.day, m.daysInMonth()))
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Text(title).font(.system(size: 24, weight: .bold)).foregroundStyle(TDC.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if selected != TLocalDate.today() {
                    Button("Today") { selected = TLocalDate.today() }
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.plan)
                }
                if mode != .agenda {
                    navButton("chevron.left") { step(-1) }
                    navButton("chevron.right") { step(1) }
                }
            }
            TDSeg(options: Mode.allCases, label: { $0.rawValue }, selection: $mode, activeColor: TDC.plan)
        }
        .padding(.horizontal, 20).padding(.top, 2)
    }

    private func navButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 14, weight: .bold)).foregroundStyle(TDC.text)
                .frame(width: 38, height: 38)
                .tdGlass(Circle(), interactive: true)
        }
        .buttonStyle(.tdPressable)
    }

    private func dayItems(_ d: TLocalDate) -> [TDItem] {
        store.items(on: d) + store.due(on: d).filter { $0.scheduledDate != d }
    }

    // MARK: month — grid flexes to ~58% of the height, selected day's agenda below

    private var monthBody: some View {
        GeometryReader { geo in
            let first = month.firstWeekdayMondayStart()
            let dim = month.daysInMonth()
            let rows = (first - 1 + dim + 6) / 7
            // cap the drag so the divider can never slide under the floating tab bar —
            // the agenda strip must keep ~1 row of room above it to stay grabbable
            let maxShare = min(0.85, max(0.35, 1 - (bottomPad + 34) / geo.size.height))
            let share = min(gridShare, maxShare)
            let cellH = max(sizeClass == .compact ? 44 : 60,
                            (geo.size.height * share - 22 - CGFloat(rows - 1) * 5) / CGFloat(rows))
            VStack(spacing: 8) {
                VStack(spacing: 5) {
                    HStack(spacing: 4) {
                        ForEach(Array(["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"].enumerated()), id: \.offset) { _, n in
                            Text(n).font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 14)
                    ForEach(0..<rows, id: \.self) { r in
                        HStack(spacing: 4) {
                            ForEach(0..<7, id: \.self) { c in
                                let n = r * 7 + c - (first - 1) + 1
                                if n >= 1 && n <= dim {
                                    dayCell(TLocalDate(year: month.year, month: month.month, day: n), height: cellH)
                                } else {
                                    Color.clear.frame(maxWidth: .infinity).frame(height: cellH)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, sizeClass == .compact ? 10 : 14)

                // drag divider — grid vs agenda share follows the finger
                HStack {
                    Text(selected == TLocalDate.today() ? "Today" : selected.shortLabel())
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(TDC.text2)
                    Spacer()
                    Capsule().fill(TDC.text3.opacity(0.5)).frame(width: 36, height: 4)
                    Spacer()
                    Button { openForm(ItemFormRequest(date: selected)) } label: {
                        Label("Add", systemImage: "plus").font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.plan)
                    }
                    .buttonStyle(.tdPressable)
                }
                .padding(.horizontal, 20).padding(.vertical, 6)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 4, coordinateSpace: .global)
                        .onChanged { v in
                            if splitDragStart == nil { splitDragStart = gridShare }
                            var t = Transaction(); t.disablesAnimations = true
                            withTransaction(t) {
                                gridShare = min(maxShare, max(0.3,
                                    (splitDragStart ?? gridShare) + v.translation.height / max(1, geo.size.height)))
                            }
                        }
                        .onEnded { _ in splitDragStart = nil }
                )
                agendaList(from: selected, days: 1)
            }
        }
    }

    private func dayCell(_ d: TLocalDate, height: CGFloat) -> some View {
        let items = dayItems(d)
        let isToday = d == TLocalDate.today()
        let maxItems = max(1, Int((height - 34) / 15))
        return Button { selected = d } label: {
            VStack(spacing: 2) {
                Text("\(d.day)").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isToday ? Color.white : TDC.text)
                    .frame(width: 24, height: 24)
                    .background(isToday ? TDC.plan : Color.clear, in: Circle())
                ForEach(items.prefix(items.count > maxItems ? maxItems - 1 : maxItems)) { i in
                    let c = PlanLayout.color(i, store: store)
                    Text(i.title).font(.system(size: 9, weight: .semibold)).foregroundStyle(TDC.text)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4).frame(height: 13)
                        .background(c.opacity(0.30), in: RoundedRectangle(cornerRadius: 4))
                }
                if items.count > maxItems {
                    Text("\(items.count - maxItems + 1) more").font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(TDC.text2).frame(height: 13)
                }
                Spacer(minLength: 0)
            }
            .padding(3)
            .frame(maxWidth: .infinity).frame(height: height, alignment: .top)
            .background(d == selected ? TDC.plan.opacity(0.16) : TDC.surfaceFill,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(d == selected ? TDC.plan.opacity(0.7) : Color.clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: agenda — grouped by day, 12-hour time ranges

    private func agendaList(from: TLocalDate, days: Int) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(0..<days, id: \.self) { k in
                    let d = from.addDays(k)
                    let rows = dayItems(d)
                    if !rows.isEmpty {
                        if days > 1 {
                            Text(d == TLocalDate.today() ? "TODAY" : d.shortLabel().uppercased())
                                .font(.system(size: 11, weight: .bold)).tracking(0.5)
                                .foregroundStyle(d == TLocalDate.today() ? TDC.plan : TDC.text3)
                                .padding(.top, 12)
                        }
                        ForEach(rows) { calRow($0, on: d) }
                    } else if days == 1 {
                        Text("Nothing scheduled").font(.system(size: 14)).foregroundStyle(TDC.text3)
                            .frame(maxWidth: .infinity).padding(.top, 24)
                    }
                }
                if let footer { footer.padding(.top, 14) }
            }
            .padding(.horizontal, 20).padding(.bottom, bottomPad)
        }
        .scrollIndicators(.hidden)
        .refreshable {
            let ok = await sync.cycleAndWait()
            if sync.enabled { toast.show(ok ? "Synced" : "Sync failed — retrying") }
        }
    }

    private func calRow(_ i: TDItem, on d: TLocalDate) -> some View {
        let color = PlanLayout.color(i, store: store)
        let timed = i.scheduledDate != nil && i.startTime != nil
        return Button { openForm(ItemFormRequest(editing: i)) } label: {
            HStack(spacing: 12) {
                Text(timed ? TDTime.h12(i.startTime) : (i.dueDate == d ? "Due" : "All day"))
                    .font(.system(size: 12, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(timed ? TDC.text2 : TDC.warning)
                    .frame(width: 70, alignment: .trailing)
                Capsule().fill(color).frame(width: 4, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(i.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(TDC.text).lineLimit(1)
                    Text(subtitle(i, timed: timed)).font(.system(size: 11)).foregroundStyle(TDC.text3).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(TDC.surface2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func subtitle(_ i: TDItem, timed: Bool) -> String {
        let kind = i.kind == .event ? "Event" : i.kind == .block ? "Time block" : "Task"
        var parts = [kind]
        if timed, let dur = i.durationMin { parts.append(TDTime.span(dur)) }
        if let p = store.project(i.projectID) { parts.append(p.name) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Week grid — seven day columns on a shared 12-hour time axis

struct PlanWeekGrid: View {
    @Environment(PlanStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    let monday: TLocalDate
    @Binding var selected: TLocalDate
    var openForm: (ItemFormRequest) -> Void
    var bottomInset: CGFloat = 16
    var pickDay: (TLocalDate) -> Void
    private let hourH: CGFloat = 50
    private var compact: Bool { sizeClass == .compact }
    private var gutter: CGFloat { compact ? 40 : 50 }
    /// Compact: columns get a fixed width and scroll sideways (~3.5 days visible).
    private let colW: CGFloat = 88
    private let headH: CGFloat = 78

    var body: some View {
        let today = TLocalDate.today()
        let days = (0..<7).map { monday.addDays($0) }
        VStack(spacing: 6) {
            if !compact {
                HStack(spacing: 0) {
                    Spacer().frame(width: gutter, height: 1)
                    ForEach(days, id: \.self) { d in dayHeader(d, today: today) }
                }
                .padding(.vertical, 6)
                .tdGlass(radius: 16)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    if compact { compactGrid(days: days, today: today) }
                    else { regularGrid(days: days, today: today) }
                }
                .scrollIndicators(.hidden)
                .onAppear { proxy.scrollTo(max(0, TDTime.nowMinutes() / 60 - 2), anchor: .top) }
            }
        }
        .padding(.horizontal, compact ? 10 : 14)
    }

    private func dayHeader(_ d: TLocalDate, today: TLocalDate) -> some View {
        let due = store.due(on: d).count
        return Button { pickDay(d) } label: {
            VStack(spacing: 3) {
                Text(d.weekdayLabel(short: true).uppercased())
                    .font(.system(size: compact ? 9 : 10, weight: .bold)).foregroundStyle(TDC.text3)
                Text("\(d.day)").font(.system(size: compact ? 15 : 16, weight: .bold))
                    .foregroundStyle(d == today ? Color.white : TDC.text)
                    .frame(width: compact ? 28 : 32, height: compact ? 28 : 32)
                    .background(d == today ? TDC.plan : Color.clear, in: Circle())
                Text(due > 0 ? "\(due) due" : " ").font(.system(size: 9, weight: .bold))
                    .foregroundStyle(TDC.warning)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 4)
            .background(d == selected && d != today ? TDC.plan.opacity(0.16) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(d == selected && d != today ? TDC.plan.opacity(0.7) : Color.clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func regularGrid(days: [TLocalDate], today: TLocalDate) -> some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(0..<24, id: \.self) { h in
                    HStack(alignment: .top, spacing: 6) {
                        Text(TDTime.hourLabel(h)).font(.system(size: 10, weight: .medium))
                            .foregroundStyle(TDC.text3)
                            .frame(width: gutter - 8, alignment: .trailing).offset(y: -6)
                        TDC.hairline.frame(height: 1)
                    }
                    .frame(height: hourH, alignment: .top)
                    .id(h)
                }
            }
            HStack(spacing: 0) {
                Spacer().frame(width: gutter, height: 1)
                ForEach(days, id: \.self) { d in column(d, isToday: d == today) }
            }
        }
        .frame(height: 24 * hourH)
        .padding(.top, 10).padding(.bottom, bottomInset)
    }

    /// Compact: hour gutter pinned on the left, day columns scroll horizontally.
    private func compactGrid(days: [TLocalDate], today: TLocalDate) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 0) {
                Color.clear.frame(width: 1, height: headH + 6)   // header block + the VStack gap
                ForEach(0..<24, id: \.self) { h in
                    Text(TDTime.hourLabel(h)).font(.system(size: 9, weight: .medium)).monospacedDigit()
                        .foregroundStyle(TDC.text3)
                        .frame(width: gutter - 6, height: hourH, alignment: .topTrailing)
                        .offset(y: -6)
                        .id(h)
                }
            }
            .frame(width: gutter)

            ScrollView(.horizontal, showsIndicators: false) {
                VStack(spacing: 6) {
                    HStack(spacing: 0) {
                        ForEach(days, id: \.self) { d in dayHeader(d, today: today).frame(width: colW) }
                    }
                    .padding(.vertical, 6)
                    .tdGlass(radius: 16)

                    ZStack(alignment: .topLeading) {
                        VStack(spacing: 0) {
                            ForEach(0..<24, id: \.self) { _ in
                                TDC.hairline.frame(height: 1).frame(height: hourH, alignment: .top)
                            }
                        }
                        HStack(spacing: 0) {
                            ForEach(days, id: \.self) { d in
                                column(d, isToday: d == today).frame(width: colW)
                            }
                        }
                    }
                    .frame(height: 24 * hourH)
                }
                .padding(.trailing, 4)
            }
        }
        .padding(.top, 10).padding(.bottom, bottomInset)
    }

    private func y(_ mins: Int) -> CGFloat { CGFloat(mins) / 60 * hourH }

    private func column(_ d: TLocalDate, isToday: Bool) -> some View {
        let items = store.items(on: d)
        let bands = items.filter { $0.kind == .block && $0.startTime != nil }
        let slots = PlanLayout.slots(items.filter { $0.kind != .block })
        return GeometryReader { geo in
            let w = geo.size.width - 3
            Color.clear.contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { v in
                    let m = min(max(0, Int(v.location.y / hourH * 60) / 30 * 30), 23 * 60 + 30)
                    openForm(ItemFormRequest(date: d, time: String(format: "%02d:%02d", m / 60, m % 60)))
                })
            TDC.hairline.frame(width: 1)
            if isToday { TDC.plan.opacity(0.06).allowsHitTesting(false) }
            ForEach(bands) { b in
                RoundedRectangle(cornerRadius: 6).fill(TDC.plan.opacity(0.10))
                    .frame(width: w, height: max(12, y(b.durationMin ?? 60)))
                    .offset(x: 2, y: y(TDTime.minutes(b.startTime) ?? 0))
                    .allowsHitTesting(false)
            }
            if isToday {
                TDC.q1.frame(width: w + 2, height: 2).offset(x: 1, y: y(TDTime.nowMinutes()) - 1)
                    .allowsHitTesting(false)
            }
            ForEach(slots) { s in
                let bw = (w - CGFloat(s.cols - 1) * 2) / CGFloat(s.cols)
                weekBlock(s, width: bw)
                    .offset(x: 2 + CGFloat(s.col) * (bw + 2), y: y(s.start))
            }
        }
        .frame(maxWidth: .infinity)
        .dropDestination(for: String.self) { ids, loc in
            guard let id = ids.first, var i = store.items.first(where: { $0.id == id }) else { return false }
            let m = min(max(0, Int(loc.y / hourH * 60) / 15 * 15), 24 * 60 - 15)
            i.scheduledDate = d
            i.startTime = String(format: "%02d:%02d", m / 60, m % 60)
            if i.durationMin == nil { i.durationMin = i.estimateMin ?? 30 }
            store.save(i)
            return true
        }
    }

    private func weekBlock(_ s: TLSlot, width: CGFloat) -> some View {
        let color = PlanLayout.color(s.item, store: store)
        let h = max(y(s.end - s.start) - 2, 22)
        return Button { openForm(ItemFormRequest(editing: s.item)) } label: {
            HStack(spacing: 0) {
                Capsule().fill(color).frame(width: 3).padding(.vertical, 3).padding(.leading, 3)
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.item.title).font(.system(size: 10, weight: .semibold)).foregroundStyle(TDC.text)
                        .lineLimit(h > 44 ? 3 : 1).multilineTextAlignment(.leading)
                    if h > 34 {
                        Text(TDTime.h12(s.item.startTime)).font(.system(size: 9))
                            .foregroundStyle(TDC.text3).lineLimit(1)
                    }
                }
                .padding(.horizontal, 5).padding(.vertical, 4)
                Spacer(minLength: 0)
            }
            .frame(width: max(8, width), height: h, alignment: .topLeading)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .background(TDC.surface2.opacity(0.85), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(TDC.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .draggable(s.item.id)
    }
}
