import SwiftUI
import TandemCore

/// One timed item placed on a day: overlapping items share the width in columns.
struct TLSlot: Identifiable {
    let item: TDItem
    let start: Int      // minutes since midnight
    let end: Int
    var col = 0
    var cols = 1
    var id: String { item.id }
}

enum PlanLayout {
    static func slots(_ items: [TDItem]) -> [TLSlot] {
        var out: [TLSlot] = items.compactMap { i in
            guard let s = TDTime.minutes(i.startTime) else { return nil }
            return TLSlot(item: i, start: s, end: s + max(i.durationMin ?? 30, 20))
        }.sorted { $0.start < $1.start }
        var clusterStart = 0, clusterEnd = -1
        var colEnds: [Int] = []
        for idx in out.indices {
            if out[idx].start >= clusterEnd {
                for k in clusterStart..<idx { out[k].cols = max(1, colEnds.count) }
                clusterStart = idx
                colEnds = []
            }
            if let c = colEnds.firstIndex(where: { $0 <= out[idx].start }) {
                out[idx].col = c
                colEnds[c] = out[idx].end
            } else {
                out[idx].col = colEnds.count
                colEnds.append(out[idx].end)
            }
            clusterEnd = max(clusterEnd, out[idx].end)
        }
        for k in clusterStart..<out.count { out[k].cols = max(1, colEnds.count) }
        return out
    }

    static func color(_ i: TDItem, store: PlanStore) -> Color {
        if i.kind == .event { return TDC.violet }
        if i.kind == .block { return TDC.plan }
        switch store.quadrant(i, today: TLocalDate.today()) {
        case .q1: return TDC.q1
        case .q2: return TDC.q2
        case .q3: return TDC.q3
        case .q4: return TDC.q4
        }
    }
}

/// A full day on a vertical 12-hour timeline. Tap empty space to add at that time,
/// drop a task on it to schedule (15-minute snap).
struct PlanTimeline: View {
    @Environment(PlanStore.self) private var store
    @Environment(SyncEngine.self) private var sync
    @Environment(ToastBus.self) private var toast
    @Environment(\.horizontalSizeClass) private var sizeClass
    let date: TLocalDate
    var openForm: (ItemFormRequest) -> Void
    var hourH: CGFloat = 58
    var bottomInset: CGFloat = 24
    /// Optional section rendered at the end of the scroll (phone: ORGANISE group).
    var footer: AnyView? = nil
    @State private var targeted = false
    private var gutter: CGFloat { sizeClass == .compact ? 44 : 58 }

    var body: some View {
        let dayItems = store.items(on: date)
        let ext = store.ext(on: date)
        let bands = dayItems.filter { $0.kind == .block && $0.startTime != nil }
        let slots = PlanLayout.slots(dayItems.filter { $0.kind != .block })
        ScrollViewReader { proxy in
            ScrollView {
                let allDay = ext.filter { $0.allDay }
                let allDayItems = dayItems.filter { $0.allDay }
                if !allDay.isEmpty || !allDayItems.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(allDay) { e in
                                Label(e.title, systemImage: "calendar")
                                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(TDC.text2)
                                    .lineLimit(1)
                                    .padding(.horizontal, 9).padding(.vertical, 5)
                                    .background(TDC.surfaceFill, in: Capsule())
                                    .overlay(Capsule().stroke(TDC.hairline, lineWidth: 1))
                            }
                            ForEach(allDayItems) { i in
                                Button { openForm(ItemFormRequest(editing: i)) } label: {
                                    Label(i.title, systemImage: "star.fill")
                                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(TDC.violet)
                                        .lineLimit(1)
                                        .padding(.horizontal, 9).padding(.vertical, 5)
                                        .background(TDC.violet.opacity(0.14), in: Capsule())
                                        .overlay(Capsule().stroke(TDC.violet.opacity(0.4), lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.leading, gutter + 10).padding(.bottom, 4)
                }
                ZStack(alignment: .topLeading) {
                    hourGrid
                    GeometryReader { geo in
                        let w = max(40, geo.size.width - gutter - 6)
                        // empty-space tap → new item at that time
                        Color.clear.contentShape(Rectangle())
                            .gesture(SpatialTapGesture().onEnded { v in
                                openForm(ItemFormRequest(date: date, time: hhmm(snap(v.location.y))))
                            })
                        ForEach(bands) { b in
                            band(b, width: w).offset(x: gutter, y: y(TDTime.minutes(b.startTime) ?? 0))
                        }
                        ForEach(ext.filter { !$0.allDay }) { e in
                            extBand(e, width: w)
                                .offset(x: gutter, y: y(e.startMinutes))
                        }
                        if date == TLocalDate.today() { nowLine(width: geo.size.width) }
                        ForEach(slots) { s in
                            let bw = (w - CGFloat(s.cols - 1) * 4) / CGFloat(s.cols)
                            block(s, width: bw)
                                .offset(x: gutter + CGFloat(s.col) * (bw + 4), y: y(s.start))
                        }
                    }
                }
                .frame(height: 24 * hourH)
                .background(RoundedRectangle(cornerRadius: 14).fill(TDC.plan.opacity(targeted ? 0.10 : 0)))
                .dropDestination(for: String.self) { ids, loc in
                    guard let id = ids.first,
                          var i = store.items.first(where: { $0.id == id }) else { return false }
                    i.scheduledDate = date
                    i.startTime = hhmm(snap(loc.y))
                    if i.durationMin == nil { i.durationMin = i.estimateMin ?? 30 }
                    store.save(i)
                    return true
                } isTargeted: { targeted = $0 }
                .padding(.top, 12).padding(.bottom, bottomInset)
                .padding(.horizontal, 14)
                if let footer { footer.padding(.horizontal, 14).padding(.bottom, bottomInset) }
            }
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo(anchorHour(slots), anchor: .top) }
            .onChange(of: date) { proxy.scrollTo(anchorHour(slots), anchor: .top) }
            .onReceive(NotificationCenter.default.publisher(for: TDCalSync.didScan)) { _ in
                store.reloadExternal()
            }
            .refreshable {
                let ok = await sync.cycleAndWait()
                if sync.enabled { toast.show(ok ? "Synced" : "Sync failed — retrying") }
            }
        }
    }

    /// Imported calendar events — hatched, non-editable, labelled with the source calendar.
    private func extBand(_ e: TDExtEvent, width: CGFloat) -> some View {
        let h = max(CGFloat(e.endMinutes - e.startMinutes) / 60 * hourH, 22)
        return HStack(alignment: .top, spacing: 6) {
            Image(systemName: "calendar").font(.system(size: 10))
            VStack(alignment: .leading, spacing: 1) {
                Text(e.title).font(.system(size: 11, weight: .semibold)).lineLimit(h > 40 ? 2 : 1)
                Text(e.calendarTitle).font(.system(size: 9)).lineLimit(1)
            }
        }
        .foregroundStyle(TDC.text2)
        .padding(.horizontal, 9).padding(.vertical, 4)
        .frame(width: width - 8, height: h, alignment: .topLeading)
        .background(TDC.violet.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .stroke(TDC.violet.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
        .offset(x: 4)
        .allowsHitTesting(false)
    }

    private func anchorHour(_ slots: [TLSlot]) -> Int {
        if date == TLocalDate.today() { return max(0, TDTime.nowMinutes() / 60 - 1) }
        return max(0, (slots.first?.start ?? 8 * 60) / 60 - 1)
    }
    private func y(_ mins: Int) -> CGFloat { CGFloat(mins) / 60 * hourH }
    private func snap(_ yPos: CGFloat) -> Int {
        let m = Int(yPos / hourH * 60)
        return min(max(0, m / 15 * 15), 24 * 60 - 15)
    }
    private func hhmm(_ mins: Int) -> String { String(format: "%02d:%02d", mins / 60, mins % 60) }

    private var hourGrid: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { h in
                HStack(alignment: .top, spacing: 8) {
                    Text(TDTime.hourLabel(h))
                        .font(.system(size: sizeClass == .compact ? 10 : 11, weight: .medium)).monospacedDigit()
                        .foregroundStyle(TDC.text3)
                        .frame(width: gutter - 10, alignment: .trailing)
                        .offset(y: -7)
                    TDC.hairline.frame(height: 1)
                }
                .frame(height: hourH, alignment: .top)
                .id(h)
            }
        }
    }

    private func band(_ b: TDItem, width: CGFloat) -> some View {
        let h = max(CGFloat(b.durationMin ?? 60) / 60 * hourH, 24)
        return Text(b.title + " · " + TDTime.range(b.startTime, durationMin: b.durationMin))
            .font(.system(size: 11, weight: .semibold)).foregroundStyle(TDC.plan)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .frame(width: width, height: h, alignment: .topTrailing)
            .background(TDC.plan.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12)
                .stroke(TDC.plan.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            .allowsHitTesting(false)
    }

    private func block(_ s: TLSlot, width: CGFloat) -> some View {
        let i = s.item
        let color = PlanLayout.color(i, store: store)
        let h = max(y(s.end - s.start) - 3, 30)
        let time = TDTime.range(i.startTime, durationMin: i.durationMin)
        return Button { openForm(ItemFormRequest(editing: i)) } label: {
            HStack(alignment: .top, spacing: 8) {
                Capsule().fill(color).frame(width: 4)
                if i.kind == .task {
                    Button { TDHaptics.tick(); store.complete(i) } label: {
                        Image(systemName: "circle").font(.system(size: 17)).foregroundStyle(color)
                    }
                    .buttonStyle(.plain)
                }
                if h < 46 {
                    Text(i.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text).lineLimit(1)
                    Text(time).font(.system(size: 11)).foregroundStyle(TDC.text2).lineLimit(1)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(i.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text).lineLimit(2)
                        Text(time).font(.system(size: 11)).foregroundStyle(TDC.text2).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(6)
            .frame(width: width, height: h, alignment: .topLeading)
            .background(color.opacity(0.22), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .background(TDC.bg.opacity(0.78), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(color.opacity(0.4), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
        .draggable(i.id)
    }

    /// Now marker: time chip in the gutter + a line that runs *behind* the item blocks.
    private func nowLine(width: CGFloat) -> some View {
        let m = TDTime.nowMinutes()
        return HStack(spacing: 4) {
            Text(TDTime.h12(mins: m, period: false))
                .font(.system(size: 10, weight: .bold)).monospacedDigit().foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 4).padding(.vertical, 2)
                .background(TDC.q1, in: Capsule())
                .frame(width: gutter - 4, alignment: .trailing)
            TDC.q1.frame(height: 1.5)
        }
        .frame(width: width, height: 16)
        .offset(y: y(m) - 8)
        .allowsHitTesting(false)
    }
}
