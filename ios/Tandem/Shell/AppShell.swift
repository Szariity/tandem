import SwiftUI
import TandemCore

/// Deep-link bus — sidebar sub-items push a named sub-view into a module root.
@Observable
final class NavBus {
    var links: [TDModule: String] = [:]
    /// Bumps when the active tab is re-tapped — compact module roots pop to root.
    var popTick = 0
    /// Currently-open sub-view per module (raw value) — sidebar highlights it.
    var currentSub: [TDModule: String] = [:]
    func go(_ m: TDModule, _ sub: String) { links[m] = sub }
    func consume(_ m: TDModule) -> String? { links.removeValue(forKey: m) }
    func setSub(_ m: TDModule, _ raw: String) { currentSub[m] = raw }
}

/// Root: compact → floating tab bar; regular → floating glass sidebar (D18).
struct RootView: View {
    @Environment(MoneyStore.self) private var money
    @Environment(PlanStore.self) private var plan
    @Environment(TrainStore.self) private var train
    @Environment(FocusStore.self) private var focus
    @Environment(NavBus.self) private var navBus
    @Environment(ToastBus.self) private var toast
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var module: TDModule = .home
    @State private var form: FormRequest? = nil
    @State private var itemForm: ItemFormRequest? = nil
    @State private var showCapture = false
    @State private var showVoice = false
    @State private var showScan = false
    @State private var voiceArmed = false   // long-press fired — swallow this press's tap
    @State private var pressing = false     // a finger is currently down on the capture button
    @State private var movedFar = false     // this press turned into a drag — cancel the hold

    // sidebar: committed state + live width while a finger is on it
    @AppStorage("td_sidebar_open") private var sidebarOpen = false
    @State private var dragW: CGFloat? = nil
    @State private var dragStartW: CGFloat = 0
    private let railW: CGFloat = 76
    private let fullW: CGFloat = 264
    private let iconW: CGFloat = 46
    private let sidePad: CGFloat = 15

    var body: some View {
        ZStack {
            // one ambient for the whole app — every glass surface refracts this
            TDAmbient(module: module)
                .animation(.easeInOut(duration: 0.45), value: module)

            if sizeClass == .regular { padLayout } else { phoneLayout }

            VStack {
                Spacer()
                ToastView().padding(.bottom, sizeClass == .compact ? 100 : 28)
            }
            .animation(.spring(duration: 0.3), value: toast.message != nil)
        }
        .overlay(alignment: .topTrailing) {
            if sizeClass == .regular && focus.running && !focus.showTimer {
                FocusMiniPill().padding(.trailing, 16).padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: focus.running)
        .sheet(item: $form) { req in
            TransactionFormView(request: req)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $itemForm) { req in
            ItemFormView(request: req) { plan.save($0) }
        }
        .fullScreenCover(isPresented: Binding(get: { focus.showTimer }, set: { focus.showTimer = $0 })) {
            FocusTimerView()
        }
        .sheet(isPresented: $showCapture) {
            CaptureSheet(context: module) { p in
                showCapture = false
                openFullForm(p)
            }
        }
        // Voice mode is an in-app overlay, not a .sheet — sheets defer during an
        // active gesture, which is why hold used to "fire" only on finger release.
        .overlay(alignment: .bottom) {
            Group {
                // phone: the + itself expands into the voice bubble (phoneLayout)
                if showVoice && sizeClass == .regular {
                    ZStack(alignment: .bottom) {
                        Color.black.opacity(0.32).ignoresSafeArea()
                            .onTapGesture { showVoice = false; voiceArmed = false }
                        VoiceCaptureView(context: module,
                                         onClose: { showVoice = false; voiceArmed = false }) { p in
                            showVoice = false
                            voiceArmed = false
                            openFullForm(p)
                        }
                        // glass bubble in brand tint — reads as "the + grew into this"
                        .tdGlass(radius: 28, tint: TDC.brand2.opacity(0.3))
                        .shadow(color: .black.opacity(0.28), radius: 24, y: 10)
                        .padding(.horizontal, sizeClass == .regular ? 0 : 16)
                        // phone: sits just above the +, which stays visible below as the mic
                        .padding(.bottom, sizeClass == .regular ? 40 : 112)
                        .frame(maxWidth: sizeClass == .regular ? 480 : 340)
                        .transition(.scale(scale: 0.15, anchor: .bottom)
                            .combined(with: .opacity))
                    }
                }
            }
            .animation(.spring(response: 0.38, dampingFraction: 0.82), value: showVoice)
        }
        .sheet(isPresented: $showScan, onDismiss: { voiceArmed = false }) {
            if ReceiptScanner.supported {
                ReceiptScanner { imgs in finishScan(imgs) }.ignoresSafeArea()
            } else {
                CameraPicker { img in finishScan([img]) }.ignoresSafeArea()
            }
        }
        .onAppear {
            TDNotify.requestAuth()
            TDNotify.reschedule(plan: plan, train: train)
        }
    }

    /// "Full form" escape hatch — slight delay so the capture sheet is gone first.
    private func openFullForm(_ p: TDCaptureParse) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            switch p.kind {
            case .expense, .income, .transfer:
                form = FormRequest(type: p.kind == .income ? .income
                                   : p.kind == .transfer ? .transfer : .expense,
                                   amountMinor: p.amountMinor, payee: p.title,
                                   date: p.date)
            default:
                itemForm = ItemFormRequest(date: p.minutes != nil ? p.date : nil,
                                           dueDate: p.minutes == nil ? p.date : nil,
                                           time: p.timeString,
                                           kind: p.kind == .event ? .event
                                               : p.kind == .block ? .block : .task,
                                           title: p.title.isEmpty ? nil : p.title)
            }
        }
    }

    // MARK: phone (compact) — floating glass tab bar

    private var phoneLayout: some View {
        ZStack(alignment: .bottom) {
            moduleContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showVoice {
                Color.black.opacity(0.32).ignoresSafeArea()
                    .onTapGesture { showVoice = false; voiceArmed = false }
                    .transition(.opacity)
            }

            VStack(spacing: 8) {
                nowBar
                HStack(spacing: 0) {
                    tabButton(.home)
                    tabButton(.plan)
                    Color.clear.frame(width: 58, height: 1)
                    tabButton(.money)
                    tabButton(.train)
                }
                .padding(.horizontal, 8)
                .frame(height: 62)
                .tdGlass(Capsule())
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 20)

            // the + expands into the voice bubble — same bottom-center anchor
            if showVoice {
                VoiceCaptureView(context: module,
                                 onClose: { showVoice = false; voiceArmed = false }) { p in
                    showVoice = false
                    voiceArmed = false
                    openFullForm(p)
                }
                .tdGlass(radius: 28, tint: TDC.brand2.opacity(0.3))
                .shadow(color: .black.opacity(0.28), radius: 24, y: 10)
                .frame(maxWidth: 340)
                .padding(.bottom, 24)
                .transition(.scale(scale: 0.15, anchor: .bottom).combined(with: .opacity))
            } else {
                // floats above the pill's glass — must render after it or the material covers it
                captureButton
                    .padding(.bottom, 32)
            }
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: showVoice)
    }

    /// One "now playing" bar above the tab bar — running workout and/or focus session.
    @ViewBuilder private var nowBar: some View {
        VStack(spacing: 6) {
            if let s = train.session {
                Button { TDHaptics.tick(); module = .train; train.wantsPlayer = true } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "dumbbell.fill").font(.system(size: 12, weight: .bold))
                        Text(s.title).font(.system(size: 13, weight: .bold)).lineLimit(1)
                        Spacer(minLength: 4)
                        Text("ex \(min(s.idx + 1, s.exercises.count)) of \(s.exercises.count)")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(TDC.text2)
                        Image(systemName: "chevron.up").font(.system(size: 9, weight: .bold))
                            .foregroundStyle(TDC.text3)
                    }
                    .foregroundStyle(TDC.text)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .tdGlass(Capsule(), tint: TDC.train.opacity(0.4), interactive: true)
                }
                .buttonStyle(.tdPressable)
            }
            if focus.running && !focus.showTimer {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let isBreak = focus.currentSegment?.kind != .focus
                    let rem = focus.remaining(at: ctx.date)
                    Button { focus.showTimer = true } label: {
                        HStack(spacing: 10) {
                            Image(systemName: focus.paused ? "pause.fill" : isBreak ? "cup.and.saucer.fill" : "timer")
                                .font(.system(size: 12, weight: .bold))
                            Text(isBreak ? "Break" : "Focus").font(.system(size: 13, weight: .bold))
                            Spacer(minLength: 4)
                            Text(String(format: "%02d:%02d", rem / 60, rem % 60))
                                .font(.system(size: 13, weight: .bold, design: .rounded)).monospacedDigit()
                            Image(systemName: "chevron.up").font(.system(size: 9, weight: .bold))
                                .foregroundStyle(TDC.text3)
                        }
                        .foregroundStyle(TDC.text)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .tdGlass(Capsule(), tint: (isBreak ? TDC.positive : TDC.focus).opacity(0.4),
                                 interactive: true)
                    }
                    .buttonStyle(.tdPressable)
                }
            }
        }
    }

    private func tabButton(_ m: TDModule) -> some View {
        Button {
            TDHaptics.thunk()
            if module == m { navBus.popTick += 1 } else { module = m }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: m.icon).font(.system(size: 18))
                Text(m.label).font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(module == m ? m.accent : TDC.text2)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.tdPressable)
    }

    private var captureButton: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [TDC.brand1, TDC.brand2],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 54, height: 54)
                .shadow(color: TDC.brand2.opacity(0.55), radius: 12, y: 4)
            Image(systemName: showVoice ? "mic.fill" : "plus")
                .font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
        }
        .offset(y: -14)
        .scaleEffect(pressing ? 0.9 : 1)
        .animation(.spring(response: 0.22, dampingFraction: 0.6), value: pressing)
        .contentShape(Circle())
        .gesture(tapOrHold)
    }

    /// One deterministic recognizer instead of fighting Button's internal gestures:
    /// touch-down arms a 0.25s timer — release early = tap, timer fires while held = hold.
    private var tapOrHold: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if abs(v.translation.width) > 24 || abs(v.translation.height) > 24 { movedFar = true }
                guard !pressing else { return }
                pressing = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    if pressing && !movedFar { voiceArmed = true; holdCapture() }
                }
            }
            .onEnded { v in
                pressing = false
                movedFar = false
                let wasHold = voiceArmed
                voiceArmed = false
                if !wasHold, abs(v.translation.width) < 24, abs(v.translation.height) < 24 {
                    showCapture = true
                }
            }
    }

    /// Long-press "+": on Money it's the receipt camera; everywhere else, voice.
    private func holdCapture() {
        TDHaptics.thunk()   // confirm the hold fired
        if module == .money { showScan = true } else { showVoice = true }
    }

    /// After the camera sheet closes, OCR -> prefill an expense form.
    private func finishScan(_ images: [UIImage]) {
        toast.show("Reading receipt…")
        ReceiptScan.readBest(images) { r in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                form = FormRequest(type: .expense, amountMinor: r.amountMinor,
                                   payee: r.payee, date: r.date.map { TLocalDate($0) })
            }
        }
    }

    // MARK: iPad (regular) — floating glass sidebar, width follows the finger

    /// Sub-items shown under the selected module once the sidebar is open.
    private let sidebarSubs: [TDModule: [String]] = [
        .plan: ["Today", "Matrix", "To Sort", "Calendar", "Projects"],
        .money: ["Overview", "Transactions", "Budgets", "Insights", "Accounts", "More"],
        .train: ["Today", "Library", "Program", "Body", "History"],
    ]

    private var sidebarWidth: CGFloat { dragW ?? (sidebarOpen ? fullW : railW) }
    /// 0 = icon rail, 1 = fully open. Everything in the sidebar is a function of this.
    private var openness: CGFloat { (sidebarWidth - railW) / (fullW - railW) }
    private var innerW: CGFloat { sidebarWidth - sidePad * 2 }

    private var padLayout: some View {
        HStack(spacing: 0) {
            sidebar
            moduleContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var sidebar: some View {
        let p = openness
        return VStack(alignment: .leading, spacing: 8) {
            // brand
            HStack(spacing: 12) {
                TDBrandMark(size: 40).frame(width: iconW)
                Text("Tandem").font(.system(size: 20, weight: .bold)).foregroundStyle(TDC.text)
                    .fixedSize().opacity(Double(p))
            }
            .frame(width: innerW, height: 48, alignment: .leading)
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .padding(.bottom, 6)

            // capture — circle on the rail, grows into a pill as the bar opens
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(colors: [TDC.brand1, TDC.brand2],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: iconW + (innerW - iconW) * p, height: iconW)
                    .shadow(color: TDC.brand2.opacity(0.45), radius: 10, y: 4)
                HStack(spacing: 6) {
                    Image(systemName: "plus").font(.system(size: 18, weight: .bold))
                        .frame(width: iconW, height: iconW)
                    Text("Capture").font(.system(size: 15, weight: .semibold)).fixedSize().opacity(Double(p))
                }
                .foregroundStyle(.white)
            }
            .frame(width: innerW, height: iconW, alignment: .leading)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .scaleEffect(pressing ? 0.96 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.6), value: pressing)
            .contentShape(Rectangle())
            .gesture(tapOrHold)
            .padding(.bottom, 10)

            ForEach(TDModule.allCases) { m in
                if m != .settings {
                    sidebarRow(m, p: p)
                    if module == m, let subs = sidebarSubs[m] {
                        subItems(m, subs, p: p)
                    }
                }
            }

            Spacer(minLength: 0)
            sidebarRow(.settings, p: p)
        }
        .padding(.horizontal, sidePad)
        .padding(.vertical, 16)
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: module)
        .frame(width: sidebarWidth, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .tdGlass(radius: 28)
        .overlay(alignment: .trailing) {
            // visible grabber + a generous invisible grab strip straddling the edge
            ZStack {
                Capsule().fill(TDC.text3.opacity(0.55)).frame(width: 4, height: 44)
                Color.clear.frame(width: 34).contentShape(Rectangle())
            }
            .frame(maxHeight: .infinity)
            .offset(x: 12)
            .gesture(sidebarDrag)
        }
        .padding(.leading, 10).padding(.vertical, 10)
        .simultaneousGesture(sidebarDrag)   // the whole bar is draggable, not just the edge
    }

    private func sidebarRow(_ m: TDModule, p: CGFloat) -> some View {
        let on = module == m
        return Button { TDHaptics.thunk(); module = m } label: {
            HStack(spacing: 12) {
                Image(systemName: m.icon)
                    .font(.system(size: 19))
                    .foregroundStyle(on ? .white : TDC.text2)
                    .frame(width: iconW, height: iconW)
                    .background(
                        LinearGradient(colors: on ? [m.gradient.0, m.gradient.1] : [.clear, .clear],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .shadow(color: on ? m.accent.opacity(0.45) : .clear, radius: 8, y: 3)
                Text(m.label)
                    .font(.system(size: 15, weight: on ? .semibold : .medium))
                    .foregroundStyle(on ? TDC.text : TDC.text2)
                    .fixedSize().opacity(Double(p))
            }
            .frame(width: innerW, height: iconW, alignment: .leading)
            .background(m.accent.opacity(on ? 0.13 * Double(p) : 0),
                        in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.tdPressable)
        .hoverEffect(.highlight)
    }

    /// Sub-items unfold in step with the drag — height and opacity are both driven by `p`.
    private func subItems(_ m: TDModule, _ subs: [String], p: CGFloat) -> some View {
        let rowH: CGFloat = 34
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(subs, id: \.self) { s in
                let on = navBus.currentSub[m] == s
                Button { navBus.go(m, s) } label: {
                    HStack(spacing: 10) {
                        Circle().fill((on ? m.accent : TDC.text3).opacity(0.9)).frame(width: on ? 7 : 5, height: on ? 7 : 5)
                        Text(s).font(.system(size: 14, weight: on ? .semibold : .medium))
                            .foregroundStyle(on ? TDC.text : TDC.text2).fixedSize()
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 20)
                    .frame(width: max(0, innerW), height: rowH, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.tdPressable)
                .hoverEffect(.highlight)
            }
        }
        .frame(width: max(0, innerW), height: CGFloat(subs.count) * rowH * p, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .opacity(Double(p))
        .allowsHitTesting(p > 0.9)
    }

    /// Global coordinates: the bar resizes under the finger, so local translation would feed back on itself.
    private var sidebarDrag: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { v in
                if dragW == nil {
                    guard abs(v.translation.width) > abs(v.translation.height) else { return }
                    dragStartW = sidebarOpen ? fullW : railW
                }
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) {
                    dragW = min(fullW, max(railW, dragStartW + v.translation.width))
                }
            }
            .onEnded { v in
                guard dragW != nil else { return }
                let projected = dragStartW + v.predictedEndTranslation.width
                let open = projected > (railW + fullW) / 2
                withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                    sidebarOpen = open
                    dragW = nil
                }
            }
    }

    /// Crossfade on module switch — the outgoing page fades to reveal the shell
    /// ambient (which eases to the new module's hues), the incoming fades in over it.
    /// Symmetric in both directions; without it only the →Home leg visibly blended.
    private var moduleContent: some View {
        moduleSwitch
            .id(module)
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.35), value: module)
    }

    @ViewBuilder
    private var moduleSwitch: some View {
        switch module {
        case .home:
            HomeView(goTo: { module = $0 },
                     openItem: { itemForm = $0 },
                     openMoney: { form = FormRequest(type: $0) })
        case .money:
            TDLockGate { MoneyRootView(form: $form) }
        case .plan:
            PlanRootView()
        case .focus:
            FocusRootView()
        case .train:
            TrainRootView()
        case .settings:
            SettingsView()
        }
    }
}

/// App-wide running-session pill — the timer follows you around the app.
struct FocusMiniPill: View {
    @Environment(FocusStore.self) private var focus

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let isBreak = focus.currentSegment?.kind != .focus
            let rem = focus.remaining(at: ctx.date)
            Button { focus.showTimer = true } label: {
                HStack(spacing: 7) {
                    Image(systemName: focus.paused ? "pause.fill" : isBreak ? "cup.and.saucer.fill" : "timer")
                        .font(.system(size: 12, weight: .bold))
                    Text(String(format: "%02d:%02d", rem / 60, rem % 60))
                        .font(.system(size: 14, weight: .bold, design: .rounded)).monospacedDigit()
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .tdGlass(Capsule(), tint: (isBreak ? TDC.positive : TDC.focus).opacity(0.75), interactive: true)
            }
            .buttonStyle(.tdPressable)
        }
    }
}
