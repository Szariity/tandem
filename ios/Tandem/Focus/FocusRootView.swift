import SwiftUI
import TandemCore

/// Focus module home. A running session lives in the store, so it keeps counting
/// wherever you go; this screen shows it live and never starts a second one.
struct FocusRootView: View {
    @Environment(FocusStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var budget = 60

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if store.running { liveCard } else { startCard }
                if sizeClass == .regular {
                    HStack(alignment: .top, spacing: 14) { todayStats; recentCard }
                } else {
                    todayStats
                    recentCard
                }
            }
            .padding(.horizontal, sizeClass == .regular ? 28 : 20)
            .padding(.top, 12).padding(.bottom, 140)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: running — live countdown + controls, right on the home screen

    private var liveCard: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let isBreak = store.currentSegment?.kind != .focus
            let color = isBreak ? TDC.positive : TDC.focus
            VStack(spacing: 16) {
                HStack {
                    MicroLabel(text: isBreak ? "Break" : store.paused ? "Paused" : "Focusing")
                    Spacer()
                    Text(store.session?.title ?? "").font(.system(size: 12)).foregroundStyle(TDC.text2).lineLimit(1)
                }
                HStack(spacing: 22) {
                    ZStack {
                        TDRing(progress: FocusFmt.progress(store, at: ctx.date), color: color, lineWidth: 10, size: 132, thresholds: false)
                        Text(FocusFmt.mmss(store.remaining(at: ctx.date)))
                            .font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(TDC.text)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        FocusSegmentStrip()
                        HStack(spacing: 8) {
                            if isBreak {
                                FocusControl(title: "Skip break") { store.skip() }
                                FocusControl(title: "+2 min") { store.extendBreak() }
                            } else {
                                FocusControl(title: store.paused ? "Resume" : "Pause", primary: true) {
                                    store.paused ? store.resume() : store.pause()
                                }
                                FocusControl(title: "Skip") { store.skip() }
                            }
                            FocusControl(title: "Stop") { store.stop() }
                        }
                        Button { store.showTimer = true } label: {
                            Label("Full screen", systemImage: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 13, weight: .semibold)).foregroundStyle(color)
                        }
                        .buttonStyle(.tdPressable)
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .tdCard(tint: color.opacity(0.22))
        }
    }

    // MARK: idle — one tap to start, engine plan preview, budget chips

    private var startCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            MicroLabel(text: "Focus")
            Text(store.preview(budgetMin: budget))
                .font(.system(size: 20, weight: .bold)).foregroundStyle(TDC.text)
            HStack(spacing: 8) {
                ForEach([25, 60, 90, 120], id: \.self) { b in
                    Button { budget = b } label: {
                        TDChip(title: TDTime.span(b), selected: budget == b, accent: TDC.focus)
                    }
                    .buttonStyle(.tdPressable)
                }
                Spacer(minLength: 0)
            }
            Button {
                store.start(budgetMin: budget, title: "Focus session")
                store.showTimer = true
            } label: {
                Label("Start focus", systemImage: "play.fill")
                    .font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 15)
                    .background(LinearGradient(colors: [TDModule.focus.gradient.0, TDModule.focus.gradient.1],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: TDC.focus.opacity(0.4), radius: 12, y: 5)
            }
            .buttonStyle(.tdPressable)
            Text("Learned rhythm: \(store.profile.focusMin)-minute stretches, \(Int(store.profile.breakRatio * Double(store.profile.focusMin)))-minute breaks")
                .font(.system(size: 12)).foregroundStyle(TDC.text3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }

    // MARK: stats — today + week bars (no streaks per spec)

    private var todayStats: some View {
        let stats = store.dayStats(7)
        let today = TLocalDate.today()
        let todaySec = stats.first(where: { $0.date == today })?.focusSec ?? 0
        let maxSec = max(1, stats.map(\.focusSec).max() ?? 1)
        let days = (0..<7).reversed().map { today.addDays(-$0) }
        let weekSec = stats.reduce(0) { $0 + $1.focusSec }
        let sessions = stats.reduce(0) { $0 + $1.sessions }
        let avg = sessions > 0 ? weekSec / sessions : 0
        let best = stats.map(\.focusSec).max() ?? 0
        return VStack(alignment: .leading, spacing: 12) {
            MicroLabel(text: "Today")
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                NumText(text: FocusFmt.duration(todaySec), size: 30)
                Text("focused").font(.system(size: 13)).foregroundStyle(TDC.text2)
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(days, id: \.self) { d in
                    let s = stats.first(where: { $0.date == d })?.focusSec ?? 0
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(d == today ? TDC.focus : TDC.focus.opacity(0.35))
                            .frame(height: max(4, CGFloat(s) / CGFloat(maxSec) * 56))
                        Text(String(d.weekdayLabel(short: true).prefix(1)))
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(TDC.text3)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 76, alignment: .bottom)
            // the week's shape at a glance
            HStack(spacing: 10) {
                focusStat(FocusFmt.duration(weekSec), "this week")
                focusStat("\(sessions)", "sessions")
                focusStat(FocusFmt.duration(avg), "avg session")
                focusStat(FocusFmt.duration(best), "best day")
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }

    private func focusStat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            NumText(text: value, size: 15)
            Text(label).font(.system(size: 10)).foregroundStyle(TDC.text3)
        }
        .frame(maxWidth: .infinity)
    }

    private var recentCard: some View {
        let rows = store.recent()
        return VStack(alignment: .leading, spacing: 10) {
            MicroLabel(text: "Recent sessions")
            if rows.isEmpty {
                Text("No sessions yet — start one above.").font(.system(size: 13)).foregroundStyle(TDC.text2)
            }
            ForEach(rows, id: \.id) { r in
                HStack(spacing: 10) {
                    TDIconBadge(systemName: "timer", color: TDC.focus, size: 30)
                    Text(r.title).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text).lineLimit(1)
                    Spacer()
                    Text(FocusFmt.duration(r.sec)).font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }
}

// MARK: - Shared focus pieces

enum FocusFmt {
    static func mmss(_ sec: Int) -> String { String(format: "%02d:%02d", sec / 60, sec % 60) }
    static func duration(_ sec: Int) -> String {
        sec >= 3600 ? "\(sec / 3600)h \((sec % 3600) / 60)m" : "\(sec / 60) min"
    }
    static func progress(_ store: FocusStore, at now: Date) -> Double {
        guard let seg = store.currentSegment else { return 0 }
        return 1 - Double(store.remaining(at: now)) / max(1, Double(seg.seconds))
    }
}

struct FocusSegmentStrip: View {
    @Environment(FocusStore.self) private var store
    var body: some View {
        HStack(spacing: 4) {
            if let s = store.session {
                ForEach(Array(s.plan.enumerated()), id: \.offset) { idx, seg in
                    Capsule()
                        .fill(idx < s.segmentIndex ? TDC.focus.opacity(0.55)
                              : idx == s.segmentIndex ? (seg.kind == .focus ? TDC.focus : TDC.positive)
                              : TDC.track)
                        .frame(width: seg.kind == .focus ? 24 : 12, height: 6)
                }
            }
        }
    }
}

struct FocusControl: View {
    let title: String
    var primary = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 14, weight: .bold))
                .foregroundStyle(primary ? .white : TDC.text)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .tdGlass(Capsule(), tint: primary ? TDC.focus.opacity(0.8) : nil, interactive: true)
        }
        .buttonStyle(.tdPressable)
    }
}

// MARK: - Full-screen timer (05 §6.2) — swipe down or tap the chevron to keep using the app

struct FocusTimerView: View {
    @Environment(FocusStore.self) private var store
    @State private var dragDown: CGFloat = 0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let isBreak = store.currentSegment?.kind != .focus
            ZStack {
                TDAmbient(module: .focus)
                VStack(spacing: 22) {
                    HStack {
                        Button { store.showTimer = false } label: {
                            Image(systemName: "chevron.down").font(.system(size: 16, weight: .bold))
                                .foregroundStyle(TDC.text).frame(width: 44, height: 44)
                                .tdGlass(Circle(), interactive: true)
                        }
                        .buttonStyle(.tdPressable)
                        Spacer()
                        Text(store.session?.title ?? "Focus")
                            .font(.system(size: 15, weight: .semibold)).foregroundStyle(TDC.text2)
                        Spacer()
                        Color.clear.frame(width: 44, height: 44)
                    }
                    Spacer()
                    ZStack {
                        TDRing(progress: FocusFmt.progress(store, at: ctx.date),
                               color: isBreak ? TDC.positive : TDC.focus, lineWidth: 14, size: 260, thresholds: false)
                        VStack(spacing: 4) {
                            Text(FocusFmt.mmss(store.remaining(at: ctx.date)))
                                .font(.system(size: 56, weight: .bold, design: .rounded)).monospacedDigit()
                                .foregroundStyle(TDC.text)
                            Text(isBreak ? "Break — look away" : (store.paused ? "Paused" : "Focus"))
                                .font(.system(size: 14)).foregroundStyle(TDC.text2)
                        }
                    }
                    FocusSegmentStrip()
                    Spacer()
                    HStack(spacing: 10) {
                        if isBreak {
                            FocusControl(title: "Skip break") { store.skip() }
                            FocusControl(title: "+2 min") { store.extendBreak() }
                        } else {
                            FocusControl(title: store.paused ? "Resume" : "Pause", primary: true) {
                                store.paused ? store.resume() : store.pause()
                            }
                            FocusControl(title: "Skip") { store.skip() }
                        }
                        FocusControl(title: "Stop") { store.stop() }
                    }
                    .padding(.bottom, 20)
                }
                .padding(24)
            }
        }
        .offset(y: dragDown)
        .gesture(DragGesture(minimumDistance: 12)
            .onChanged { v in dragDown = max(0, v.translation.height) }
            .onEnded { v in
                if v.translation.height > 90 || v.predictedEndTranslation.height > 260 {
                    store.showTimer = false     // session keeps running; the pill brings it back
                } else {
                    withAnimation(.spring(duration: 0.25)) { dragDown = 0 }
                }
            })
        .onChange(of: store.running) { _, r in if !r { store.showTimer = false } }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}
