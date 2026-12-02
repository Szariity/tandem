import SwiftUI
import TandemCore

/// Home — the day at a glance (mockup home.html): what's on now and next, what's
/// overdue and due today (by name), money, today's workout, and anything needing attention.
struct HomeView: View {
    @Environment(MoneyStore.self) private var money
    @Environment(PlanStore.self) private var plan
    @Environment(FocusStore.self) private var focus
    @Environment(TrainStore.self) private var train
    @Environment(SyncEngine.self) private var sync
    @Environment(ToastBus.self) private var toast
    @Environment(\.horizontalSizeClass) private var sizeClass
    var goTo: (TDModule) -> Void
    var openItem: (ItemFormRequest) -> Void
    var openMoney: (TDTxType) -> Void
    @State private var showTriage = false
    @State private var showCustom = false
    /// persisted card order + hidden set (reorder/hide Home cards)
    @AppStorage("td_home_order") private var homeOrder = "todos,schedule,money,train,attention"
    @AppStorage("td_home_hidden") private var homeHidden = ""

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        return h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : "Good evening"
    }

    var body: some View {
        // re-evaluate "now / next" every 30 seconds
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            let today = TLocalDate.today()
            let now = TDTime.nowMinutes()
            ScrollView {
                VStack(spacing: 14) {
                    header(today)
                    // glance chips live on iPad only — on the phone their data moved
                    // into the hero ("min focused"), to-do header ("N left · overdue")
                    // and the money card ("spent today").
                    if sizeClass == .regular { glanceStrip(today) }
                    hero(today: today, now: now)
                    let vis = visibleCards
                    if sizeClass == .regular {
                        let cols = balancedColumns(vis)
                        HStack(alignment: .top, spacing: 14) {
                            VStack(spacing: 14) {
                                ForEach(cols.0, id: \.self) {
                                    cardShell($0, today: today, now: now)
                                }
                            }
                            VStack(spacing: 14) {
                                ForEach(cols.1, id: \.self) {
                                    cardShell($0, today: today, now: now)
                                }
                            }
                        }
                    } else {
                        ForEach(vis, id: \.self) { cardShell($0, today: today, now: now) }
                    }
                    if !hiddenSet.isEmpty {
                        Button { showCustom = true } label: {
                            Text("\(hiddenSet.count) hidden card\(hiddenSet.count == 1 ? "" : "s") — manage")
                                .font(.system(size: 12, weight: .semibold)).foregroundStyle(TDC.text3)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, sizeClass == .regular ? 28 : 20)
                .padding(.top, 10).padding(.bottom, 120)
                .coordinateSpace(name: "homeCards")
                .onPreferenceChange(CardFrameKey.self) { frames = $0 }
            }
            .scrollIndicators(.hidden)
            .refreshable {
                let ok = await sync.cycleAndWait()
                if sync.enabled { toast.show(ok ? "Synced" : "Sync failed — retrying") }
            }
            .overlay(alignment: .bottom) {
                if arranging {
                    Button { arranging = false } label: {
                        Text("Done").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 26).padding(.vertical, 12)
                            .background(LinearGradient(colors: [TDC.brand1, TDC.brand2],
                                                       startPoint: .leading, endPoint: .trailing),
                                        in: Capsule())
                            .shadow(color: TDC.brand2.opacity(0.45), radius: 12, y: 5)
                    }
                    .buttonStyle(.tdPressable)
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.3), value: arranging)
            .onChange(of: arranging) { _, on in
                if !on { dragging = nil; dragLift = .zero; dropIndex = nil }
            }
        }
        .sheet(isPresented: $showTriage) { LaterTriageView() }
        .sheet(isPresented: $showCustom) { HomeCustomizeSheet(order: $homeOrder, hidden: $homeHidden) }
    }

    // MARK: card layout — persisted order/hide

    static let allCardIDs = ["todos", "schedule", "money", "train", "attention"]
    static let cardLabels: [String: String] = [
        "todos": "Today's to-dos", "schedule": "Today's schedule", "money": "Money",
        "train": "Train", "attention": "Needs attention",
    ]

    private var cardIDs: [String] {
        let kept = homeOrder.split(separator: ",").map(String.init).filter { Self.allCardIDs.contains($0) }
        return kept + Self.allCardIDs.filter { !kept.contains($0) }
    }
    private var hiddenSet: Set<String> { Set(homeHidden.split(separator: ",").map(String.init)) }
    private var visibleCards: [String] { cardIDs.filter { !hiddenSet.contains($0) } }

    /// Greedy two-column split by rough card height — keeps column bottoms level
    /// on iPad instead of strict index parity (which stacked tall cards together).
    private func balancedColumns(_ ids: [String]) -> ([String], [String]) {
        let est: [String: Double] = ["todos": 320, "schedule": 190, "money": 210, "train": 240, "attention": 260]
        var a: [String] = [], b: [String] = [], ha = 0.0, hb = 0.0
        for id in ids {
            let h = est[id] ?? 210
            if ha <= hb { a.append(id); ha += h } else { b.append(id); hb += h }
        }
        return (a, b)
    }

    @ViewBuilder private func card(_ id: String, today: TLocalDate, now: Int) -> some View {
        switch id {
        case "todos": todosCard(today)
        case "schedule": scheduleCard(today: today, now: now)
        case "money": moneyCard
        case "train": trainCard(today)
        default: attentionCard(today)
        }
    }

    // MARK: arrange mode — hold a card → "Arrange cards" → everything drags (iOS-home feel)

    @State private var arranging = false
    @State private var dragging: String? = nil
    @State private var dragLift: CGSize = .zero
    @State private var dropIndex: Int? = nil
    @State private var frames: [String: CGRect] = [:]

    private struct CardFrameKey: PreferenceKey {
        static var defaultValue: [String: CGRect] { [:] }
        static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
            value.merge(nextValue()) { $1 }
        }
    }

    /// Card + reorder + hide. Reorder only lives in arrange mode — always-on drag
    /// gestures fight the ScrollView's pan and kill scrolling.
    private func cardShell(_ id: String, today: TLocalDate, now: Int) -> some View {
        card(id, today: today, now: now)
            .background(
                GeometryReader { g in
                    Color.clear.preference(key: CardFrameKey.self,
                                           value: [id: g.frame(in: .named("homeCards"))])
                })
            .overlay(
                // iPad 2-col: no slide-aside, so outline the slot it'll land in
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(TDC.brand1, lineWidth: 2)
                    .opacity(sizeClass == .regular && dragging != nil && dragging != id
                             && dropIndex == visibleCards.firstIndex(of: id) ? 1 : 0))
            .offset(cardOffset(id))
            .scaleEffect(dragging == id ? 1.035 : 1)
            .shadow(color: .black.opacity(dragging == id ? 0.22 : 0), radius: 18, y: 8)
            .zIndex(dragging == id ? 2 : 0)
            .animation(.spring(duration: 0.25), value: dragging == id)
            .highPriorityGesture(cardGesture(id), including: arranging ? .all : .none)
            .contextMenu {
                Button { arranging = true } label: {
                    Label("Arrange cards", systemImage: "square.grid.2x2")
                }
                Button {
                    var h = hiddenSet; h.insert(id)
                    homeHidden = h.joined(separator: ",")
                } label: {
                    Label("Hide card", systemImage: "eye.slash")
                }
            }
    }

    /// The real order never changes mid-drag (that fed back into the hit-test and
    /// made cards ping-pong). Dragged card = pure finger translation; the others
    /// slide aside by offsets to open the gap; order commits once, on release.
    private func cardGesture(_ id: String) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("homeCards"))
            .onChanged { d in
                if dragging != id {
                    dragging = id; dropIndex = visibleCards.firstIndex(of: id); TDHaptics.thunk()
                }
                dragLift = d.translation
                if let t = targetIndex(for: id), t != dropIndex {
                    withAnimation(.spring(duration: 0.25)) { dropIndex = t }
                    TDHaptics.tick()
                }
            }
            .onEnded { _ in commitDrop(id) }
    }

    /// Where the dragged card would land. Frames are stable during the drag
    /// (offsets don't affect layout), so this can't oscillate.
    private func targetIndex(for id: String) -> Int? {
        guard let start = frames[id] else { return nil }
        let center = CGPoint(x: start.midX + dragLift.width, y: start.midY + dragLift.height)
        let vis = visibleCards
        if sizeClass == .regular {
            return vis.indices.min { a, b in
                let fa = frames[vis[a]] ?? .zero, fb = frames[vis[b]] ?? .zero
                return hypot(fa.midX - center.x, fa.midY - center.y)
                     < hypot(fb.midX - center.x, fb.midY - center.y)
            }
        }
        // single column: insertion index = how many other cards sit above the center
        return vis.filter { $0 != id && (frames[$0]?.midY ?? 0) < center.y }.count
    }

    private func cardOffset(_ id: String) -> CGSize {
        guard let drag = dragging else { return .zero }
        if id == drag { return dragLift }
        guard sizeClass != .regular, let t = dropIndex else { return .zero }
        let vis = visibleCards
        guard let f = vis.firstIndex(of: drag), let i = vis.firstIndex(of: id) else { return .zero }
        let gap = (frames[drag]?.height ?? 0) + 14
        if f < t && i > f && i <= t { return CGSize(width: 0, height: -gap) }
        if t < f && i >= t && i < f { return CGSize(width: 0, height: gap) }
        return .zero
    }

    /// Commit order + clear offsets in one animated transaction: the dragged card
    /// springs from under the finger into its slot, the others stay visually put.
    private func commitDrop(_ id: String) {
        var vis = visibleCards
        if let f = vis.firstIndex(of: id), let t = dropIndex, f != t {
            let el = vis.remove(at: f)
            vis.insert(el, at: min(t, vis.count))
        }
        let hidden = cardIDs.filter { !vis.contains($0) }
        withAnimation(.spring(duration: 0.3)) {
            homeOrder = (vis + hidden).joined(separator: ",")
            dragging = nil; dragLift = .zero; dropIndex = nil
        }
    }

    // MARK: glance strip — the whole day in one line of chips

    private func glanceStrip(_ today: TLocalDate) -> some View {
        let openToday = plan.items.filter { $0.kind == .task && $0.status == "open" && ($0.scheduledDate == today || $0.dueDate == today) }.count
        let late = plan.overdue(today: today).count
        let focusSec = focus.dayStats(1).first(where: { $0.date == today })?.focusSec ?? 0
        let spentToday = money.transactions.filter { $0.date == today && $0.type == .expense }.reduce(Int64(0)) { $0 + $1.amountMinor }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                glanceChip("\(openToday + late) to-do left", TDC.plan)
                if late > 0 { glanceChip("\(late) overdue", TDC.q1) }
                glanceChip(focusSec > 0 ? "\(focusSec / 60)m focused" : "no focus yet",
                           focus.running || focusSec > 0 ? TDC.focus : TDC.text3)
                glanceChip(spentToday > 0 ? "\(TDMoney.zarCompactWhole(spentToday)) spent" : "no spend today",
                           TDC.money)
            }
        }
    }

    private func glanceChip(_ text: String, _ color: Color) -> some View {
        Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(color)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(color.opacity(0.14), in: Capsule())
    }

    private func header(_ today: TLocalDate) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(greeting), Bjorn").font(.system(size: 28, weight: .bold)).foregroundStyle(TDC.text)
                Text("\(today.weekdayLabel()) \(today.day) \(today.yearMonth.label.components(separatedBy: " ").first ?? "")")
                    .font(.system(size: 14)).foregroundStyle(TDC.text2)
            }
            Spacer()
            if sizeClass == .compact {
                Button { goTo(.settings) } label: {
                    Image(systemName: "gearshape.fill").font(.system(size: 17)).foregroundStyle(TDC.text2)
                        .frame(width: 40, height: 40).tdGlass(Circle(), interactive: true)
                }
                .buttonStyle(.tdPressable)
            }
        }
    }

    // MARK: hero — now / up next + focus

    private struct Timed { let item: TDItem; let start: Int; let end: Int }

    private func timed(_ today: TLocalDate) -> [Timed] {
        plan.items(on: today).compactMap { i in
            guard let s = TDTime.minutes(i.startTime) else { return nil }
            return Timed(item: i, start: s, end: s + (i.durationMin ?? 30))
        }.sorted { $0.start < $1.start }
    }

    private func kindLabel(_ i: TDItem) -> String {
        i.kind == .event ? "Event" : i.kind == .block ? "Time block" : "Task"
    }

    private func hero(today: TLocalDate, now: Int) -> some View {
        let all = timed(today)
        let live = all.filter { $0.start <= now && now < $0.end }
        let current = live.last(where: { $0.item.kind != .block }) ?? live.last
        let next = all.first(where: { $0.start > now && $0.item.kind != .block }) ?? all.first(where: { $0.start > now })
        let focusSec = focus.dayStats(1).first(where: { $0.date == today })?.focusSec ?? 0
        return VStack(alignment: .leading, spacing: 6) {
            if let c = current {
                MicroLabel(text: "Now · \(kindLabel(c.item))")
                Text(c.item.title).font(.system(size: 24, weight: .bold)).foregroundStyle(TDC.text).lineLimit(2)
                Text("until \(TDTime.h12(mins: c.end))" + (next.map { " · next: \($0.item.title) at \(TDTime.h12(mins: $0.start))" } ?? ""))
                    .font(.system(size: 14)).foregroundStyle(TDC.text2).lineLimit(2)
            } else if let n = next {
                MicroLabel(text: "Up next · \(kindLabel(n.item))")
                Text(n.item.title).font(.system(size: 24, weight: .bold)).foregroundStyle(TDC.text).lineLimit(2)
                Text("\(TDTime.range(n.item.startTime, durationMin: n.item.durationMin)) · in \(TDTime.span(n.start - now))")
                    .font(.system(size: 14)).foregroundStyle(TDC.text2)
            } else {
                MicroLabel(text: "Today")
                Text("Nothing else scheduled").font(.system(size: 24, weight: .bold)).foregroundStyle(TDC.text)
                Text("The rest of your day is open.").font(.system(size: 14)).foregroundStyle(TDC.text2)
            }
            HStack(spacing: 12) {
                if let c = current {
                    Text("\(TDTime.span(c.end - now)) left").font(.system(size: 15, weight: .bold)).foregroundStyle(TDC.focus)
                }
                if focusSec > 0 {
                    Text("\(focusSec / 60) min focused today").font(.system(size: 13)).foregroundStyle(TDC.text3)
                }
                Spacer(minLength: 0)
                if focus.running {
                    Button { focus.showTimer = true } label: { heroButton("Focus running — open", "timer") }
                        .buttonStyle(.tdPressable)
                } else if current?.item.kind != .event, let cta = heroCTA(today: today, now: now, current: current) {
                    // meetings get no CTA; open time surfaces the most pressing thing
                    Button { cta.action() } label: { heroButton(cta.title, cta.icon, colors: cta.colors) }
                        .buttonStyle(.tdPressable)
                }
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(4)
        .tdCard(tint: TDC.focus.opacity(0.28))
    }

    /// The hero's one action adapts to the moment: a live work block/task → focus;
    /// open time → whatever needs attention first (overdue to-dos, then a bill due
    /// soon, then focus as the default for a genuinely open day).
    private func heroCTA(today: TLocalDate, now: Int, current: Timed?) -> (title: String, icon: String, colors: [Color], action: () -> Void)? {
        if let c = current {
            return ("Start focus", "play.fill", [TDModule.focus.gradient.0, TDModule.focus.gradient.1]) {
                let budget = min(120, max(15, c.end - now))
                focus.start(budgetMin: budget, title: c.item.title)
                focus.showTimer = true
            }
        }
        let overdue = plan.overdue(today: today)
        if !overdue.isEmpty {
            return ("\(overdue.count) overdue — sort", "checklist", [TDModule.plan.gradient.0, TDModule.plan.gradient.1]) {
                showTriage = true
            }
        }
        if let bill = money.upcomingSoon.first(where: { $0.date <= today.addDays(3) }) {
            return ("\(bill.name) due — money", "creditcard", [TDModule.money.gradient.0, TDModule.money.gradient.1]) {
                goTo(.money)
            }
        }
        return ("Start focus", "play.fill", [TDModule.focus.gradient.0, TDModule.focus.gradient.1]) {
            focus.start(budgetMin: 60, title: "Focus session")
            focus.showTimer = true
        }
    }

    private func heroButton(_ title: String, _ icon: String, colors: [Color]? = nil) -> some View {
        Label(title, systemImage: icon)
            .font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 11)
            .background(LinearGradient(colors: colors ?? [TDModule.focus.gradient.0, TDModule.focus.gradient.1],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: Capsule())
            .shadow(color: (colors?.first ?? TDC.focus).opacity(0.4), radius: 10, y: 4)
    }

    // MARK: to-dos — overdue first (named, with the date), then today's

    private func todosCard(_ today: TLocalDate) -> some View {
        // Order: longest-overdue first, then due today, then upcoming dates.
        let far = TLocalDate(year: 9999, month: 12, day: 31)
        let overdue = plan.overdue(today: today)
            .sorted { ($0.dueDate ?? $0.scheduledDate ?? today) < ($1.dueDate ?? $1.scheduledDate ?? today) }
        let seen = Set(overdue.map(\.id))
        let todays = plan.tasksSorted(
            plan.items.filter {
                $0.status == "open" && $0.kind == .task && !seen.contains($0.id)
                    && ($0.scheduledDate == today || $0.dueDate == today)
            }, today: today)
        let upcoming = plan.items.filter {
            $0.status == "open" && $0.kind == .task && !seen.contains($0.id)
                && ($0.scheduledDate != today && $0.dueDate != today)
                && (($0.dueDate ?? $0.scheduledDate).map { $0 > today } ?? false)
        }.sorted { ($0.dueDate ?? $0.scheduledDate ?? far) < ($1.dueDate ?? $1.scheduledDate ?? far) }
        let all = overdue + todays + upcoming
        let rows = Array(all.prefix(8))
        let total = all.count
        let header = "To-do · \(total) left" + (overdue.isEmpty ? "" : " · \(overdue.count) overdue")

        if sizeClass == .compact {
            return AnyView(TDGroup(header) {
                if rows.isEmpty {
                    Text("Nothing due.").font(.system(size: 14)).foregroundStyle(TDC.text2)
                        .padding(.vertical, 8)
                }
                ForEach(Array(rows.enumerated()), id: \.element.id) { idx, i in
                    TDGroupRow(top: idx > 0) { todoRow(i, today: today) }
                }
                HStack {
                    Button { openItem(ItemFormRequest(date: today)) } label: {
                        Label("Add task", systemImage: "plus").font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(TDC.plan)
                    }
                    .buttonStyle(.tdPressable)
                    Spacer()
                    Button { goTo(.plan) } label: {
                        Text(total > rows.count ? "See all \(total)" : "Open Plan")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text2)
                    }
                    .buttonStyle(.tdPressable)
                }
                .padding(.top, 8)
            })
        }

        return AnyView(VStack(alignment: .leading, spacing: 4) {
            HStack {
                MicroLabel(text: header)
                Spacer()
            }
            .padding(.bottom, 4)
            if rows.isEmpty {
                Text("Nothing due today.").font(.system(size: 14)).foregroundStyle(TDC.text2).padding(.vertical, 8)
            }
            ForEach(rows) { i in
                todoRow(i, today: today)
                TDC.hairline.frame(height: 1)
            }
            HStack {
                Button { openItem(ItemFormRequest(date: today)) } label: {
                    Label("Add task", systemImage: "plus").font(.system(size: 14, weight: .semibold)).foregroundStyle(TDC.plan)
                }
                .buttonStyle(.tdPressable)
                Spacer()
                Button { goTo(.plan) } label: {
                    Text(total > rows.count ? "See all \(total)" : "Open Plan")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text2)
                }
                .buttonStyle(.tdPressable)
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard())
    }

    private func todoRow(_ i: TDItem, today: TLocalDate) -> some View {
        let color = PlanLayout.color(i, store: plan)
        let date = i.dueDate ?? i.scheduledDate
        let late = date.map { $0 < today } ?? false
        let lateDays = date.map {
            Calendar.current.dateComponents([.day], from: $0.toDate(), to: today.toDate()).day ?? 0
        } ?? 0
        let meta: String = late ? "overdue \(lateDays)d"
            : (i.scheduledDate == today && i.startTime != nil) ? TDTime.h12(i.startTime) : "today"
        return HStack(spacing: 12) {
            Button { TDHaptics.tick(); plan.complete(i) } label: {
                Image(systemName: "circle").font(.system(size: 21)).foregroundStyle(color)
            }
            .buttonStyle(.plain)
            Button { openItem(ItemFormRequest(editing: i)) } label: {
                HStack(spacing: 8) {
                    Text(i.title).font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Text(meta).font(.system(size: 12, weight: late ? .bold : .regular))
                        .foregroundStyle(late ? TDC.q1 : TDC.text3)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 9)
    }

    // MARK: schedule — today's timed items in 12-hour time

    private func scheduleCard(today: TLocalDate, now: Int) -> some View {
        let all = timed(today)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                MicroLabel(text: "Today's schedule")
                Spacer()
                Button { goTo(.plan) } label: {
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(TDC.text3)
                }
                .buttonStyle(.plain)
            }
            if all.isEmpty {
                Text("No events or time blocks today.").font(.system(size: 14)).foregroundStyle(TDC.text2)
                    .padding(.vertical, 6)
            }
            ForEach(all, id: \.item.id) { t in
                let isNow = t.start <= now && now < t.end
                let color = PlanLayout.color(t.item, store: plan)
                Button { openItem(ItemFormRequest(editing: t.item)) } label: {
                    HStack(spacing: 12) {
                        Text(TDTime.h12(mins: t.start)).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(isNow ? TDC.text : TDC.text2)
                            .frame(width: 74, alignment: .trailing)
                        Capsule().fill(color).frame(width: 4, height: 32)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.item.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(TDC.text).lineLimit(1)
                            Text("\(kindLabel(t.item)) · \(TDTime.span(t.end - t.start))")
                                .font(.system(size: 11)).foregroundStyle(TDC.text3)
                        }
                        Spacer(minLength: 0)
                        if isNow {
                            Text("NOW").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 7).padding(.vertical, 3).background(TDC.q1, in: Capsule())
                        }
                    }
                    .opacity(t.end <= now ? 0.45 : 1)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }

    // MARK: money

    private var moneyCard: some View {
        let total = money.totalBudget
        let spentB = money.totalSpentBudgeted
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                MicroLabel(text: "Money · \(money.month.label.components(separatedBy: " ").first ?? "")")
                Spacer()
                if let p = money.pace {
                    let c = p == .over ? TDC.negative : p == .onTrack ? TDC.warning : TDC.positive
                    Text(p == .under ? "Under pace" : p == .onTrack ? "On track" : "Over pace")
                        .font(.system(size: 12, weight: .bold)).foregroundStyle(c)
                        .padding(.horizontal, 10).padding(.vertical, 4).background(c.opacity(0.16), in: Capsule())
                }
            }
            if total > 0 { TDBar(progress: Double(spentB) / Double(total), height: 9) }
            if sizeClass == .compact {
                let spentToday = money.transactions
                    .filter { $0.date == TLocalDate.today() && $0.type == .expense }
                    .reduce(Int64(0)) { $0 + $1.amountMinor }
                Text(spentToday > 0 ? "\(TDMoney.zarCompactWhole(spentToday)) spent today" : "no spend today")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(TDC.money)
            }
            HStack(alignment: .top, spacing: 10) {
                stat(TDMoney.zar(money.summary.spent), "spent", TDC.text)
                stat(TDMoney.zar(max(0, total - spentB)), "left", TDC.positive)
                stat(money.allowance.map { TDMoney.zarCompactWhole($0.minor) } ?? "—", "per day", TDC.text)
            }
            HStack(spacing: 8) {
                quick("− Expense", TDC.negative) { openMoney(.expense) }
                quick("+ Income", TDC.positive) { openMoney(.income) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
        .contentShape(Rectangle())
        .onTapGesture { goTo(.money) }
    }

    private func stat(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            NumText(text: value, size: 17, color: color)
            Text(label).font(.system(size: 11)).foregroundStyle(TDC.text3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func quick(_ title: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 14, weight: .bold)).foregroundStyle(color)
                .frame(maxWidth: .infinity).frame(height: 44)
                .background(TDC.surface2, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.tdPressable)
    }

    // MARK: train

    private func nextWorkout(after today: TLocalDate) -> String? {
        for k in 1...7 {
            let d = today.addDays(k)
            if let pd = train.programDays.first(where: { $0.weekday == d.weekdayMon() }),
               let tid = pd.templateID, let t = train.templates.first(where: { $0.id == tid }) {
                return "\(t.name) · \(k == 1 ? "tomorrow" : d.weekdayLabel())" + (pd.startTime.map { " \(TDTime.h12($0))" } ?? "")
            }
        }
        return nil
    }

    private func trainCard(_ today: TLocalDate) -> some View {
        let t = train.todayProgram()
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                MicroLabel(text: "Train · today")
                Spacer()
                if let time = t.time { Text(TDTime.h12(time)).font(.system(size: 12)).foregroundStyle(TDC.text2) }
            }
            if let tid = t.templateID {
                let slots = train.slots(for: tid)
                HStack(spacing: 12) {
                    TDIconBadge(systemName: "dumbbell.fill", color: TDC.train, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.name).font(.system(size: 17, weight: .bold)).foregroundStyle(TDC.text)
                        Text("~\(TrainStore.estMinutes(slots)) min · \(slots.count) exercises")
                            .font(.system(size: 12)).foregroundStyle(TDC.text2)
                    }
                    Spacer(minLength: 0)
                    Button {
                        if train.session == nil {
                            train.start(title: t.name, source: "program", templateID: tid, slots: slots)
                        }
                        train.wantsPlayer = true
                        goTo(.train)
                    } label: {
                        Text(train.session == nil ? "Start" : "Resume").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 18).padding(.vertical, 10).background(TDC.train, in: Capsule())
                    }
                    .buttonStyle(.tdPressable)
                }
                Text(slots.map { $0.exercise.name }.joined(separator: " · "))
                    .font(.system(size: 12)).foregroundStyle(TDC.text3).lineLimit(2)
            } else {
                Text("Rest day").font(.system(size: 17, weight: .bold)).foregroundStyle(TDC.text)
                Text(nextWorkout(after: today).map { "Next: \($0)" } ?? "No workouts in your program yet.")
                    .font(.system(size: 13)).foregroundStyle(TDC.text2)
                Button { goTo(.train) } label: {
                    Text("Pick a quick session").font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.train)
                }
                .buttonStyle(.tdPressable)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }

    // MARK: needs attention

    private func attentionCard(_ today: TLocalDate) -> some View {
        let over = money.budgetLines.filter { $0.isOver }
        let bills = money.upcomingSoon.filter { $0.date <= today.addDays(7) }
        let late = plan.overdue(today: today)
        let parked = plan.items.filter { $0.kind == .task && $0.status == "open" && plan.quadrant($0, today: today) == .q4 }
        return VStack(alignment: .leading, spacing: 8) {
            MicroLabel(text: "Needs attention")
            ForEach(late.prefix(3)) { i in
                notice("\(i.title) — overdue since \((i.dueDate ?? i.scheduledDate)?.shortLabel() ?? "")", TDC.q1) {
                    openItem(ItemFormRequest(editing: i))
                }
            }
            ForEach(over, id: \.category.id) { l in
                notice("\(l.category.name) is \(TDMoney.zarCompactWhole(l.spent - l.limit)) over budget", TDC.negative) { goTo(.money) }
            }
            ForEach(bills.prefix(3)) { b in
                notice("\(b.name) \(TDMoney.zarCompactWhole(b.amountMinor)) due \(b.date.shortLabel())", TDC.warning) { goTo(.money) }
            }
            if !parked.isEmpty {
                notice("\(parked.count) task\(parked.count == 1 ? "" : "s") parked in Later — triage", TDC.q4) { showTriage = true }
            }
            if late.isEmpty && over.isEmpty && bills.isEmpty && parked.isEmpty {
                Text("All good — nothing needs you right now.").font(.system(size: 14)).foregroundStyle(TDC.text2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }

    private func notice(_ text: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(text).font(.system(size: 13, weight: .medium)).foregroundStyle(TDC.text)
                    .lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.tdPressable)
    }
}

// MARK: - Later triage — re-file parked tasks straight from Home

struct LaterTriageView: View {
    @Environment(PlanStore.self) private var plan
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastBus.self) private var toast

    private let quads: [(String, TDDQuadrant, Color)] = [
        ("Do", .q1, TDC.q1), ("Schedule", .q2, TDC.q2),
        ("Quick", .q3, TDC.q3), ("Stay in Later", .q4, TDC.q4)]

    var body: some View {
        let today = TLocalDate.today()
        let later = plan.items.filter {
            $0.kind == .task && $0.status == "open" && plan.quadrant($0, today: today) == .q4
        }
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    Text("\(later.count) task\(later.count == 1 ? "" : "s") parked in Later. Give each a quadrant — or keep it parked.")
                        .font(.system(size: 13)).foregroundStyle(TDC.text3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(later) { i in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(i.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(TDC.text)
                            HStack(spacing: 6) {
                                ForEach(quads, id: \.0) { name, q, c in
                                    Button {
                                        plan.moveToQuadrant(i, q, today: today)
                                        if q != .q4 { toast.show("Moved to \(name)") }
                                    } label: {
                                        Text(name).font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(q == .q4 ? TDC.text2 : c)
                                            .padding(.horizontal, 10).padding(.vertical, 8)
                                            .background((q == .q4 ? TDC.surface2 : c).opacity(q == .q4 ? 1 : 0.16), in: Capsule())
                                    }
                                    .buttonStyle(.tdPressable)
                                }
                            }
                        }
                        .padding(14)
                        .tdCard()
                    }
                    if later.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "tray").font(.system(size: 34)).foregroundStyle(TDC.text3)
                            Text("Later is empty — every task has a quadrant.").font(.system(size: 14)).foregroundStyle(TDC.text2)
                        }
                        .frame(maxWidth: .infinity).padding(.top, 60)
                    }
                }
                .padding(20)
            }
            .navigationTitle("Later — triage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

// MARK: - Home customize — drag to reorder cards, eye to hide, persists to AppStorage

struct HomeCustomizeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var order: String
    @Binding var hidden: String
    @State private var ids: [String] = []
    @State private var off: Set<String> = []

    private static let icons: [String: String] = [
        "todos": "checkmark.circle", "schedule": "calendar", "money": "banknote",
        "train": "dumbbell.fill", "attention": "exclamationmark.triangle",
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(ids, id: \.self) { id in
                        HStack(spacing: 12) {
                            Image(systemName: Self.icons[id] ?? "square").font(.system(size: 15))
                                .foregroundStyle(TDC.brand1).frame(width: 24)
                            Text(HomeView.cardLabels[id] ?? id)
                                .font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text)
                            Spacer()
                            Button {
                                if off.contains(id) { off.remove(id) } else { off.insert(id) }
                            } label: {
                                Image(systemName: off.contains(id) ? "eye.slash" : "eye")
                                    .font(.system(size: 15))
                                    .foregroundStyle(off.contains(id) ? TDC.text3 : TDC.brand1)
                            }
                            .buttonStyle(.plain)
                        }
                        .opacity(off.contains(id) ? 0.45 : 1)
                    }
                    .onMove { from, to in ids.move(fromOffsets: from, toOffset: to) }
                } header: {
                    Text("Drag to reorder · tap the eye to hide a card").font(.system(size: 11))
                }
                Section {
                    Button("Reset to default") {
                        ids = HomeView.allCardIDs
                        off = []
                    }
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(TDC.brand1)
                }
            }
            .listStyle(.insetGrouped)
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Customize Home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        order = ids.joined(separator: ",")
                        hidden = off.joined(separator: ",")
                        dismiss()
                    }
                }
            }
            .onAppear {
                let kept = order.split(separator: ",").map(String.init).filter { HomeView.allCardIDs.contains($0) }
                ids = kept + HomeView.allCardIDs.filter { !kept.contains($0) }
                off = Set(hidden.split(separator: ",").map(String.init))
            }
        }
        .presentationDetents([.medium])
    }
}
