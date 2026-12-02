import SwiftUI
import TandemCore

enum TrainSub: String, CaseIterable {
    case today = "Today", library = "Library", program = "Program", body = "Body", history = "History"
}

struct TrainRootView: View {
    @Environment(TrainStore.self) private var store
    @Environment(MeasureStore.self) private var measure
    @Environment(NavBus.self) private var navBus
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var sub: TrainSub = .today
    @State private var showPlayer = false
    @State private var path: [TrainSub] = []

    var body: some View {
        Group {
            if sizeClass == .regular { regularBody } else { compactBody }
        }
        .fullScreenCover(isPresented: $showPlayer) { TrainPlayerView() }
        .onAppear {
            consumeLink()
            navBus.setSub(.train, sub.rawValue)
            if store.wantsPlayer { store.wantsPlayer = false; showPlayer = store.session != nil }
        }
        .onChange(of: store.wantsPlayer) {
            if store.wantsPlayer { store.wantsPlayer = false; showPlayer = store.session != nil }
        }
        .onChange(of: navBus.links[.train] ?? "") { consumeLink() }
        .onChange(of: sub) { navBus.setSub(.train, sub.rawValue) }
        .onChange(of: navBus.popTick) { if sizeClass == .compact { path = [] } }
    }

    // MARK: iPad — unchanged chip sub-nav + return pill

    private var regularBody: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(TrainSub.allCases, id: \.self) { s in
                            Button { sub = s } label: {
                                TDChip(title: s.rawValue, selected: sub == s, accent: TDC.train)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20).padding(.vertical, 10)
                }
                dest(sub)
            }
            if store.session != nil && !showPlayer {
                Button { showPlayer = true } label: {
                    Text("Return to workout").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 22).padding(.vertical, 13)
                        .background(TDC.train, in: Capsule()).shadow(radius: 12, y: 4)
                }
                .buttonStyle(.plain).padding(.bottom, 100)
            }
        }
    }

    // MARK: phone — Today root + drill rows (workout return lives in the shell's now-bar)

    private var compactBody: some View {
        NavigationStack(path: $path) {
            TrainTodayView(startPlayer: { showPlayer = true }, onDrill: { path.append($0) })
            .background(TDAmbient(module: .train))
            .navigationDestination(for: TrainSub.self) { s in
                dest(s)
                    .background(TDAmbient(module: .train))
                    .navigationTitle(s.rawValue)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    @ViewBuilder private func dest(_ s: TrainSub) -> some View {
        switch s {
        case .today:    TrainTodayView(startPlayer: { showPlayer = true })
        case .library:  TrainLibraryView()
        case .program:  TrainProgramView()
        case .body:     TrainBodyView()
        case .history:  TrainHistoryView()
        }
    }

    private func consumeLink() {
        guard let link = navBus.consume(.train), let s = TrainSub(rawValue: link) else { return }
        if sizeClass == .compact { path = s == .today ? [] : [s] } else { sub = s }
    }
}

// MARK: - Today (06 §4.1)

struct TrainTodayView: View {
    @Environment(TrainStore.self) private var store
    @Environment(SyncEngine.self) private var sync
    @Environment(ToastBus.self) private var toast
    @Environment(\.horizontalSizeClass) private var sizeClass
    var startPlayer: () -> Void
    /// Phone drill-down: push a TrainSub destination (nil on iPad → section hidden).
    var onDrill: ((TrainSub) -> Void)? = nil
    @State private var tilePreview: TileReq? = nil

    struct TileReq: Identifiable { let id = UUID(); let name: String; let area: TDArea?; let minutes: Int }

    /// area nil = full body (one ladder per muscle group).
    private let tiles: [(String, TDArea?, String)] = [
        ("Chest", .chest, "figure.arms.open"), ("Back", .back, "figure.rower"),
        ("Shoulders", .shoulders, "figure.boxing"), ("Arms", .arms, "dumbbell.fill"),
        ("Legs", .legs, "figure.strengthtraining.traditional"), ("Glutes", .glutes, "figure.highintensity.intervaltraining"),
        ("Core", .core, "figure.core.training"), ("Full body", nil, "figure.mixed.cardio"),
        ("Cardio", .cardio, "heart.fill"), ("Stretch", .mobility, "figure.cooldown"),
    ]

    var body: some View {
        let today = store.todayProgram()
        ScrollView {
            VStack(spacing: 14) {
                weekDots
                todayCard(today)
                tilesGrid
                recentCard
                if let onDrill {
                    TDGroup("Your training") {
                        Button { onDrill(.library) } label: {
                            TDDrillRow(icon: "square.stack.3d.up.fill", color: TDC.train, title: "Library",
                                       detail: "\(store.ladders.count) ladders", top: false)
                        }
                        .buttonStyle(.plain)
                        Button { onDrill(.program) } label: {
                            TDDrillRow(icon: "calendar", color: TDC.train, title: "Program",
                                       detail: store.programDays.isEmpty ? "—" : "\(store.programDays.count) days/wk")
                        }
                        .buttonStyle(.plain)
                        Button { onDrill(.body) } label: {
                            TDDrillRow(icon: "figure.stand", color: TDC.train, title: "Body")
                        }
                        .buttonStyle(.plain)
                        Button { onDrill(.history) } label: {
                            TDDrillRow(icon: "clock.arrow.circlepath", color: TDC.train, title: "History",
                                       detail: "\(store.recent().count) sessions")
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 150)
        }
        .refreshable {
            let ok = await sync.cycleAndWait()
            if sync.enabled { toast.show(ok ? "Synced" : "Sync failed — retrying") }
        }
        .sheet(item: $tilePreview) { p in TilePreviewSheet(name: p.name, area: p.area, minutes: p.minutes, startPlayer: startPlayer) }
    }

    private var weekDots: some View {
        let wd = TLocalDate.today().weekdayMon()
        return HStack(spacing: 0) {
            ForEach(1...7, id: \.self) { d in
                let has = store.programDays.contains { $0.weekday == d && $0.templateID != nil }
                VStack(spacing: 3) {
                    Text(["M", "T", "W", "T", "F", "S", "S"][d - 1])
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(TDC.text3)
                    Circle().fill(d < wd ? TDC.train.opacity(0.5) : d == wd ? TDC.train : has ? TDC.train.opacity(0.3) : TDC.track)
                        .frame(width: 9, height: 9)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 8).tdCard()
    }

    private func todayCard(_ t: (templateID: String?, name: String, time: String?)) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("TODAY").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
            if let tid = t.templateID {
                let slots = store.slots(for: tid)
                Text(t.name).font(.system(size: 20, weight: .bold)).foregroundStyle(TDC.text)
                Text("\(slots.count) exercises · ~\(TrainStore.estMinutes(slots)) min\(t.time.map { " · \(TDTime.h12($0))" } ?? "")")
                    .font(.system(size: 13)).foregroundStyle(TDC.text2)
                Button {
                    store.start(title: t.name, source: "program", templateID: tid, slots: slots)
                    startPlayer()
                } label: {
                    Text("Start workout").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(TDC.train, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                Text("Rest day").font(.system(size: 20, weight: .bold)).foregroundStyle(TDC.text)
                TDEmptyState(icon: "figure.strengthtraining.traditional", title: "Rest day", message: "Nothing scheduled — or grab a tile below.", tint: TDC.train)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }

    private var tilesGrid: some View {
        let cols = sizeClass == .regular ? 5 : 2
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: cols), spacing: 10) {
            ForEach(tiles, id: \.0) { name, area, icon in
                Button { tilePreview = TileReq(name: name, area: area, minutes: 20) } label: {
                    VStack(spacing: 8) {
                        Image(systemName: icon).font(.system(size: 24)).foregroundStyle(TDC.train)
                        Text(name).font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text)
                    }
                    .frame(maxWidth: .infinity).frame(height: 84)
                }
                .buttonStyle(.plain).tdCard()
            }
        }
    }

    private var recentCard: some View {
        let rows = store.recent()
        return VStack(alignment: .leading, spacing: 8) {
            Text("RECENT").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
            if rows.isEmpty { Text("No workouts yet.").font(.system(size: 13)).foregroundStyle(TDC.text2) }
            ForEach(rows, id: \.id) { r in
                HStack {
                    Text(r.title).font(.system(size: 13, weight: .medium)).foregroundStyle(TDC.text)
                    Spacer()
                    Text("\(r.minutes) min · \(r.date.shortLabel())")
                        .font(.system(size: 11)).foregroundStyle(TDC.text3)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }

}

// MARK: - Tile preview sheet (§3.3)

struct TilePreviewSheet: View {
    @Environment(TrainStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let name: String
    let area: TDArea?
    @State var minutes: Int
    @State private var shuffle = 0
    @State private var expanded = Set<String>()
    var startPlayer: () -> Void

    var body: some View {
        let slots = store.generate(area: area, minutes: minutes + shuffle * 0)
        let est = TrainStore.estMinutes(slots)
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        ForEach([("Quick", 10), ("Standard", 20), ("Long", 35)], id: \.0) { name, m in
                            Button { minutes = m } label: {
                                TDChip(title: "\(name) \(m)m", selected: minutes == m, accent: TDC.train)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    // live estimate — makes the duration change obvious even when the list is similar
                    Text("\(slots.count) exercise\(slots.count == 1 ? "" : "s") · ~\(est) min")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    // "what do you have" — hotel-room filtering (equipment plumbing
                    // already lives in the engine; this just toggles the set)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(["wall", "chair", "table", "door_towel"], id: \.self) { e in
                                let on = store.equipment.contains(e)
                                Button {
                                    var set = store.equipment
                                    if on { set.remove(e) } else { set.insert(e) }
                                    store.setEquipment(set)
                                } label: {
                                    TDChip(title: e.replacingOccurrences(of: "_", with: " "),
                                           selected: on, accent: TDC.train)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    ForEach(slots, id: \.exercise.id) { s in
                        Button { withAnimation(.spring(duration: 0.25)) { if expanded.contains(s.exercise.id) { expanded.remove(s.exercise.id) } else { expanded.insert(s.exercise.id) } } } label: {
                            HStack(spacing: 12) {
                                TDBodyMap(area: s.ladder.area, size: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.exercise.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(TDC.text)
                                    Text("\(s.sets) sets × \(s.exercise.isHold || s.exercise.mode == .interval ? "\(s.target)s" : "\(s.target) reps")\(s.exercise.eachSide ? " each side" : "") · \(s.restSec)s rest")
                                        .font(.system(size: 12)).foregroundStyle(TDC.text2)
                                    if expanded.contains(s.exercise.id) {
                                        ForEach(s.exercise.cues.prefix(4), id: \.self) { c in
                                            Text("· \(c)").font(.system(size: 11)).foregroundStyle(TDC.text3)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                    }
                                }
                                Spacer()
                                if !s.exercise.cues.isEmpty {
                                    Image(systemName: expanded.contains(s.exercise.id) ? "chevron.up" : "info.circle")
                                        .font(.system(size: 12)).foregroundStyle(TDC.text3)
                                }
                            }
                            .padding(.horizontal, 12).padding(.vertical, 10)
                            .background(TDC.surfaceFill).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if slots.isEmpty {
                        Text("No ladders for this area with your equipment.").foregroundStyle(TDC.text2)
                    }
                }
                .padding(20)
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.foregroundStyle(TDC.text2) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        store.start(title: name + " workout", source: "tile",
                                    templateID: nil, slots: slots)
                        dismiss(); startPlayer()
                    }
                    .font(.system(size: 15, weight: .bold)).foregroundStyle(TDC.train)
                    .disabled(slots.isEmpty)
                }
            }
        }
    }
}

// MARK: - Player (§4.2)

struct TrainPlayerView: View {
    @Environment(TrainStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var stepper = 8
    @State private var restUntil: Date? = nil
    @State private var restingFor = 0
    @State private var showFinish = false
    @State private var showQuitConfirm = false
    @State private var declined = Set<String>()
    @State private var prFlash = false

    var body: some View {
        ZStack {
            TDAmbient(module: .train).ignoresSafeArea()
            if let s = store.session, s.idx < s.exercises.count {
                let ex = s.exercises[s.idx]
                exerciseView(ex, s: s)
            } else {
                finishView
            }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func exerciseView(_ ex: TrainStore.LiveExercise, s: TrainStore.LiveSession) -> some View {
        VStack(spacing: 14) {
            // header stays fixed — on short screens the scrollable body must never push it off
            HStack {
                Text("Exercise \(s.idx + 1) of \(s.exercises.count)")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(TDC.text2)
                Spacer()
                Button { showQuitConfirm = true } label: { Image(systemName: "xmark").foregroundStyle(TDC.text3) }
                    .buttonStyle(.plain)
                    .confirmationDialog("Workout in progress", isPresented: $showQuitConfirm) {
                        Button("Minimize — keep it running") { dismiss() }
                        Button("End workout — discard", role: .destructive) {
                            store.discardSession()
                            dismiss()
                        }
                    }
            }

            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 8) {
                        TDBodyMap(area: ex.ladder.area, size: 62)
                        Text(ex.exercise.name).font(.system(size: 22, weight: .bold)).foregroundStyle(TDC.text)
                            .multilineTextAlignment(.center)
                        Text("\(ex.ladder.name) · Level \(ex.exercise.rung + 1) of \(store.rungs(of: ex.ladder.id).count)")
                            .font(.system(size: 12)).foregroundStyle(TDC.text2)
                        Text(targetLine(ex)).font(.system(size: 14, weight: .semibold)).foregroundStyle(TDC.train)
                        if let w = ex.warmupTarget {
                            Text("Warm-up ~\(w) light reps first").font(.system(size: 11, weight: .semibold)).foregroundStyle(TDC.warning)
                        }
                        if let h = ex.lastHint {
                            Text(h).font(.system(size: 11)).foregroundStyle(TDC.text3)
                        }
                        ForEach(ex.exercise.cues.prefix(3), id: \.self) { c in
                            Text("· \(c)").font(.system(size: 11)).foregroundStyle(TDC.text3)
                        }
                    }
                    .tdCard()

                    // set pills
                    HStack(spacing: 8) {
                        ForEach(0..<ex.setsPlanned, id: \.self) { i in
                            Capsule()
                                .fill(i < ex.actuals.count ? TDC.train : i == ex.actuals.count ? TDC.train.opacity(0.4) : TDC.track)
                                .frame(width: 34, height: 8)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    if restUntil != nil { restTimer } else { setControls(ex) }

                    HStack(spacing: 10) {
                        Button { store.swap(harder: false) } label: { Text("Easier") }.buttonStyle(.plain)
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text2)
                            .padding(.horizontal, 16).padding(.vertical, 9)
                            .background(TDC.surfaceFill).clipShape(Capsule())
                        Button { store.swap(harder: true) } label: { Text("Harder") }.buttonStyle(.plain)
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text2)
                            .padding(.horizontal, 16).padding(.vertical, 9)
                            .background(TDC.surfaceFill).clipShape(Capsule())
                    }
                    if ex.manualSwap != "none" {
                        Text("Swapped \(ex.manualSwap == "harder" ? "up" : "down") — engine will notice")
                            .font(.system(size: 11)).foregroundStyle(TDC.warning)
                    }

                    if s.idx + 1 < s.exercises.count {
                        Text("Next: \(s.exercises[s.idx + 1].exercise.name)")
                            .font(.system(size: 12)).foregroundStyle(TDC.text3)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .padding(20)
        .padding(.top, 10)
    }

    private func setControls(_ ex: TrainStore.LiveExercise) -> some View {
        VStack(spacing: 10) {
            if ex.actuals.count >= ex.setsPlanned {
                // all sets done → difficulty chips
                VStack(spacing: 8) {
                    Text("How was it?").font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text2)
                    HStack(spacing: 8) {
                        ForEach([("Easy", "easy"), ("Good", "good"), ("Hard", "hard"), ("Failed", "failed")], id: \.1) { label, key in
                            let sug = store.suggested(ex) == key
                            Button { TDHaptics.tick(); store.rateExercise(key); store.nextExercise(); restUntil = nil; stepper = ex.target; prFlash = false } label: {
                                Text(label).font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(sug ? .white : TDC.text)
                                    .padding(.horizontal, 14).padding(.vertical, 10)
                                    .background(sug ? TDC.train : TDC.surfaceFill, in: Capsule())
                                    .overlay(Capsule().stroke(TDC.hairline, lineWidth: sug ? 0 : 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } else {
                HStack(spacing: 18) {
                    Button { stepper = max(0, stepper - 1) } label: {
                        Image(systemName: "minus").font(.system(size: 18, weight: .bold))
                    }
                    Text("\(stepper)").font(.system(size: 40, weight: .bold, design: .monospaced))
                        .foregroundStyle(TDC.text).frame(minWidth: 70)
                    Button { stepper += 1 } label: {
                        Image(systemName: "plus").font(.system(size: 18, weight: .bold))
                    }
                }
                .foregroundStyle(TDC.train).buttonStyle(.plain)
                .onAppear { stepper = ex.target }
                if prFlash {
                    Text("New PR").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(TDC.positive, in: Capsule())
                }
                Button {
                    TDHaptics.thunk()
                    if store.logSet(stepper) {
                        prFlash = true
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                    if ex.actuals.count + 1 <= ex.setsPlanned {
                        restingFor = ex.restSec; restUntil = Date().addingTimeInterval(TimeInterval(ex.restSec))
                    }
                } label: {
                    Text("Done — set \(ex.actuals.count + 1)").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(TDC.train, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14).tdCard()
    }

    private var restTimer: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let left = max(0, Int(restUntil!.timeIntervalSince(ctx.date)))
            VStack(spacing: 8) {
                Text("REST").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                Text(String(format: "%d:%02d", left / 60, left % 60))
                    .font(.system(size: 34, weight: .bold, design: .monospaced)).foregroundStyle(TDC.text)
                HStack(spacing: 10) {
                    Button("+15s") { restUntil = restUntil!.addingTimeInterval(15); restingFor += 15 }
                    Button("Skip") { restUntil = nil }
                }
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.train).buttonStyle(.plain)
            }
            .padding(14).tdCard()
            .onChange(of: left) { if left <= 0 { restUntil = nil } }
        }
    }

    private var finishView: some View {
        ScrollView {
            VStack(spacing: 14) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 52)).foregroundStyle(TDC.positive)
                Text("Workout done").font(.system(size: 24, weight: .bold)).foregroundStyle(TDC.text)
                if let s = store.session {
                    Text("\(s.exercises.count) exercises · \(Int(Date().timeIntervalSince(s.startedAt) / 60)) min")
                        .foregroundStyle(TDC.text2)
                    decisionsList(s)
                }
                Button { store.applyDecisions(declined: declined); store.finishSession(rating: nil, notes: nil); dismiss() } label: {
                    Text("Save").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(TDC.train, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(20)
        }
    }

    private func decisionsList(_ s: TrainStore.LiveSession) -> some View {
        let decs = s.exercises.filter { $0.decision != nil && $0.decision!.kind != .hold }
        return VStack(alignment: .leading, spacing: 8) {
            if !decs.isEmpty { Text("NEXT TIME").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3) }
            ForEach(decs) { ex in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ex.decision!.reason).font(.system(size: 12)).foregroundStyle(TDC.text)
                        Text(ex.ladder.name).font(.system(size: 10)).foregroundStyle(TDC.text3)
                    }
                    Spacer()
                    Button {
                        if declined.contains(ex.id) { declined.remove(ex.id) } else { declined.insert(ex.id) }
                    } label: {
                        Text("Not yet").font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(declined.contains(ex.id) ? .white : TDC.text2)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(declined.contains(ex.id) ? TDC.text3 : TDC.surface2, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(TDC.surfaceFill).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(14).tdCard()
    }

    private func targetLine(_ ex: TrainStore.LiveExercise) -> String {
        let unit = ex.exercise.isHold ? "s" : ex.exercise.eachSide ? " each side" : " reps"
        let t = ex.exercise.isHold ? "\(ex.target)s" : "\(ex.target)"
        return "\(ex.setsPlanned) sets × \(t)\(ex.exercise.isHold ? "" : unit)"
    }
}

// MARK: - Library / Program / History (compact)

struct TrainLibraryView: View {
    @Environment(TrainStore.self) private var store
    @State private var expanded = Set<String>()
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(store.ladders) { l in
                    let rungs = store.rungs(of: l.id)
                    let st = store.state(l.id)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 12) {
                            TDBodyMap(area: l.area, size: 30)
                            Text(l.name).font(.system(size: 15, weight: .bold)).foregroundStyle(TDC.text)
                            Spacer()
                            Text(l.area.rawValue.capitalized).font(.system(size: 10, weight: .semibold)).foregroundStyle(TDC.train)
                        }
                        ForEach(rungs) { e in
                            Button { withAnimation(.spring(duration: 0.25)) { if expanded.contains(e.id) { expanded.remove(e.id) } else { expanded.insert(e.id) } } } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 8) {
                                        Image(systemName: e.rung == (st?.rung ?? 0) ? "circle.fill" : "circle")
                                            .font(.system(size: 9)).foregroundStyle(e.rung == (st?.rung ?? 0) ? TDC.train : TDC.text3)
                                        Text(e.name).font(.system(size: 12))
                                            .foregroundStyle(e.rung == (st?.rung ?? 0) ? TDC.text : TDC.text3)
                                        Spacer()
                                        if e.rung == (st?.rung ?? 0), let s = st {
                                            Text("\(s.sets) × \(s.target)\(e.isHold ? "s" : "")")
                                                .font(.system(size: 11, weight: .bold)).foregroundStyle(TDC.train)
                                        }
                                    }
                                    if expanded.contains(e.id) {
                                        ForEach(e.cues.prefix(4), id: \.self) { c in
                                            Text("· \(c)").font(.system(size: 11)).foregroundStyle(TDC.text3)
                                        }
                                        .padding(.leading, 17)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(14).tdCard()
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 140)
        }
    }
}

struct TrainProgramView: View {
    @Environment(TrainStore.self) private var store
    private let days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(1...7, id: \.self) { wd in
                    let d = store.programDays.first { $0.weekday == wd }
                    let name = d?.templateID.flatMap { tid in store.templates.first { $0.id == tid }?.name }
                    HStack {
                        Text(days[wd - 1]).font(.system(size: 13, weight: .bold)).foregroundStyle(TDC.text2).frame(width: 40)
                        Text(name ?? "Rest").font(.system(size: 14, weight: name == nil ? .regular : .semibold))
                            .foregroundStyle(name == nil ? TDC.text3 : TDC.text)
                        Spacer()
                        if let t = d?.startTime { Text(TDTime.h12(t)).font(.system(size: 12)).foregroundStyle(TDC.text3) }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(TDC.surfaceFill).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                Text("Templates and day assignments become editable in the next pass — import/export JSON follows spec §8.")
                    .font(.system(size: 11)).foregroundStyle(TDC.text3).padding(.top, 8)
            }
            .padding(.horizontal, 20).padding(.bottom, 140)
        }
    }
}

struct TrainHistoryView: View {
    @Environment(TrainStore.self) private var store
    var body: some View {
        let rows = store.recent()
        ScrollView {
            VStack(spacing: 10) {
                if rows.isEmpty { Text("No sessions yet.").foregroundStyle(TDC.text2).padding(.top, 40) }
                ForEach(rows, id: \.id) { r in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(TDC.text)
                            Text("\(r.date.shortLabel()) · \(r.source)").font(.system(size: 11)).foregroundStyle(TDC.text3)
                        }
                        Spacer()
                        Text("\(r.minutes) min").font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.train)
                    }
                    .padding(14).tdCard()
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 140)
        }
    }
}
