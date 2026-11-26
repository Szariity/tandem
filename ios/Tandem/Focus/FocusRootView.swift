import SwiftUI
import TandemCore

/// Focus module: home (one-tap start + stats) and the full-screen running timer.
struct FocusRootView: View {
    @Environment(FocusStore.self) private var store
    @State private var budget = 60
    @State private var showTimer = false

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: 14) {
                    startCard
                    todayStats
                    recentCard
                }
                .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 140)
            }

            if store.running && !showTimer {
                Button { showTimer = true } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "timer")
                        Text("Return to focus").font(.system(size: 14, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20).padding(.vertical, 12)
                    .background(TDC.focus, in: Capsule())
                    .shadow(radius: 12, y: 4)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 100)
            }
        }
        .background(TDAmbient(module: .focus))
        .fullScreenCover(isPresented: $showTimer) { FocusTimerView() }
    }

    // MARK: start card — one tap, engine plan preview + budget override chips

    private var startCard: some View {
        VStack(spacing: 12) {
            Text("FOCUS").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.focus)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { store.start(budgetMin: budget, title: "Focus session"); showTimer = true } label: {
                Label(store.running ? "Resume focus" : "Start focus", systemImage: "timer")
                    .font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 15)
                    .background(TDC.focus, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            Text(store.preview(budgetMin: budget))
                .font(.system(size: 12)).foregroundStyle(TDC.text2)
            HStack(spacing: 8) {
                ForEach([25, 60, 90, 120], id: \.self) { b in
                    Button { budget = b } label: {
                        TDChip(title: "\(b)m", selected: budget == b, accent: TDC.focus)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            Text("Learned: \(store.profile.focusMin)-min stretches · \(Int(store.profile.breakRatio * Double(store.profile.focusMin)))-min breaks")
                .font(.system(size: 11)).foregroundStyle(TDC.text3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16).tdCard()
    }

    // MARK: stats — today + week bars (no streaks per spec)

    private var todayStats: some View {
        let stats = store.dayStats(7)
        let todaySec = stats.first(where: { $0.date == TLocalDate.today() })?.focusSec ?? 0
        let maxSec = max(1, stats.map(\.focusSec).max() ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            Text("TODAY").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(fmtMin(todaySec)).font(.system(size: 28, weight: .bold)).foregroundStyle(TDC.text)
                Text("focused").font(.system(size: 13)).foregroundStyle(TDC.text2)
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(last7(), id: \.self) { d in
                    let s = stats.first(where: { $0.date == d })?.focusSec ?? 0
                    VStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(d == TLocalDate.today() ? TDC.focus : TDC.focus.opacity(0.35))
                            .frame(height: max(4, CGFloat(s) / CGFloat(maxSec) * 44))
                        Text(d.weekdayLabel(short: true).prefix(1))
                            .font(.system(size: 9)).foregroundStyle(TDC.text3)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 56, alignment: .bottom)
        }
        .padding(16).tdCard()
    }

    private func last7() -> [TLocalDate] {
        (0..<7).reversed().map { TLocalDate.today().addDays(-$0) }
    }

    private var recentCard: some View {
        let rows = store.recent()
        return VStack(alignment: .leading, spacing: 8) {
            Text("RECENT SESSIONS").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
            if rows.isEmpty {
                Text("No sessions yet — start one above.").font(.system(size: 13)).foregroundStyle(TDC.text2)
            }
            ForEach(rows, id: \.id) { r in
                HStack {
                    Image(systemName: "timer").foregroundStyle(TDC.focus).font(.system(size: 12))
                    Text(r.title).font(.system(size: 13, weight: .medium)).foregroundStyle(TDC.text).lineLimit(1)
                    Spacer()
                    Text(fmtMin(r.sec)).font(.system(size: 12, weight: .semibold)).foregroundStyle(TDC.text2)
                }
            }
        }
        .padding(16).tdCard()
    }

    private func fmtMin(_ sec: Int) -> String {
        sec >= 3600 ? String(format: "%dh%02d", sec / 3600, (sec % 3600) / 60) : "\(sec / 60) min"
    }
}

// MARK: - Full-screen timer (05 §6.2)

struct FocusTimerView: View {
    @Environment(FocusStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var dragDown: CGFloat = 0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let seg = store.currentSegment
            let isBreak = seg?.kind != .focus
            ZStack {
                TDAmbient(module: .focus).ignoresSafeArea()
                VStack(spacing: 18) {
                    // grabber — swipe down leaves the session running in the background
                    Capsule().fill(TDC.text3.opacity(0.4)).frame(width: 44, height: 5)
                        .padding(.top, 6)
                    Text(store.session?.title ?? "Focus")
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(TDC.text2)

                    ZStack {
                        TDRing(progress: progress(now: ctx.date),
                               color: isBreak ? TDC.positive : TDC.focus, lineWidth: 12, size: 220)
                        VStack(spacing: 2) {
                            Text(mmss(store.remaining(at: ctx.date)))
                                .font(.system(size: 44, weight: .bold, design: .monospaced))
                                .foregroundStyle(TDC.text)
                            Text(isBreak ? "Break — look away" : (store.paused ? "Paused" : "Focus"))
                                .font(.system(size: 13)).foregroundStyle(TDC.text2)
                        }
                    }

                    segmentStrip

                    HStack(spacing: 10) {
                        if isBreak {
                            controlBtn("Skip break") { store.skip() }
                            controlBtn("+2 min") { store.extendBreak() }
                        } else {
                            controlBtn(store.paused ? "Resume" : "Pause", primary: true) {
                                store.paused ? store.resume() : store.pause()
                            }
                            controlBtn("Skip") { store.skip() }
                        }
                        controlBtn("Stop") { store.stop(); dismiss() }
                    }
                }
                .padding(24)
            }
        }
        .offset(y: dragDown)
        .gesture(DragGesture(minimumDistance: 12)
            .onChanged { v in dragDown = max(0, v.translation.height) }
            .onEnded { v in
                if v.translation.height > 90 || v.velocity.height > 400 {
                    dismiss()   // session keeps running — "Return to focus" pill brings it back
                } else {
                    withAnimation(.spring(duration: 0.25)) { dragDown = 0 }
                }
            })
        .onChange(of: store.running) { _, r in if !r { dismiss() } }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var segmentStrip: some View {
        HStack(spacing: 4) {
            if let s = store.session {
                ForEach(Array(s.plan.enumerated()), id: \.offset) { idx, seg in
                    Capsule()
                        .fill(idx < s.segmentIndex ? TDC.focus
                              : idx == s.segmentIndex ? (seg.kind == .focus ? TDC.focus : TDC.positive)
                              : TDC.track)
                        .frame(width: seg.kind == .focus ? 22 : 12, height: 6)
                        .opacity(idx == s.segmentIndex ? 1 : 0.8)
                }
            }
        }
    }

    private func progress(now: Date) -> Double {
        guard let s = store.session, s.segmentIndex < s.plan.count else { return 0 }
        let total = Double(s.plan[s.segmentIndex].seconds)
        return 1 - Double(store.remaining(at: now)) / max(1, total)
    }

    private func controlBtn(_ t: String, primary: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.system(size: 14, weight: .bold))
                .foregroundStyle(primary ? .white : TDC.text)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(primary ? TDC.focus : TDC.surfaceFill, in: Capsule())
                .overlay(Capsule().stroke(TDC.hairline, lineWidth: primary ? 0 : 1))
        }
        .buttonStyle(.plain)
    }

    private func mmss(_ sec: Int) -> String {
        String(format: "%02d:%02d", sec / 60, sec % 60)
    }
}
