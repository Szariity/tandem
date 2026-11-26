import SwiftUI
import TandemCore

/// Deep-link bus — sidebar sub-items push a named sub-view into a module root.
@Observable
final class NavBus {
    var links: [TDModule: String] = [:]
    func go(_ m: TDModule, _ sub: String) { links[m] = sub }
    func consume(_ m: TDModule) -> String? { links.removeValue(forKey: m) }
}

/// Root: compact → floating tab bar; regular → sidebar layout (D18).
struct RootView: View {
    @Environment(MoneyStore.self) private var money
    @Environment(PlanStore.self) private var plan
    @Environment(TrainStore.self) private var train
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(NavBus.self) private var navBus

    @State private var module: TDModule = .home
    @State private var form: FormRequest? = nil
    @State private var itemForm: ItemFormRequest? = nil
    @State private var showCapture = false
    @State private var railMode = false          // iPad: sidebar collapsed to icon rail
    @State private var dragWidth: CGFloat? = nil // live sidebar width while dragging
    private let railW: CGFloat = 84
    private let fullW: CGFloat = 258
    @Environment(ToastBus.self) private var toast

    var body: some View {
        ZStack(alignment: .bottom) {
            if sizeClass == .regular {
                padLayout
            } else {
                phoneLayout
            }

            // toast overlay
            VStack {
                Spacer()
                ToastView()
                    .padding(.bottom, sizeClass == .compact ? 100 : 28)
            }
            .animation(.spring(duration: 0.3), value: toast.message != nil)
        }
        .sheet(item: $form) { req in
            TransactionFormView(request: req)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $itemForm) { req in
            ItemFormView(request: req) { plan.save($0) }
        }
        .confirmationDialog("Quick add", isPresented: $showCapture, titleVisibility: .visible) {
            Button("Task") { itemForm = ItemFormRequest(kind: .task) }
            Button("Event") { itemForm = ItemFormRequest(kind: .event) }
            Button("Expense") { form = FormRequest(type: .expense) }
            Button("Income") { form = FormRequest(type: .income) }
            Button("Transfer") { form = FormRequest(type: .transfer) }
            Button("Cancel", role: .cancel) {}
        }
        .onAppear {
            TDNotify.requestAuth()
            TDNotify.reschedule(plan: plan, train: train)
        }
    }

    // MARK: phone (compact) — floating capsule tab bar

    private var phoneLayout: some View {
        ZStack(alignment: .bottom) {
            moduleContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 0) {
                tabButton(.home)
                tabButton(.plan)
                captureButton
                tabButton(.money)
                tabButton(.train)
            }
            .padding(.horizontal, 8)
            .frame(height: 62)
            .background(.regularMaterial)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(TDC.hairline, lineWidth: 1))
            .shadow(color: .black.opacity(0.28), radius: 16, y: 6)
            .padding(.horizontal, 12)
            .padding(.bottom, 14)
        }
    }

    private func tabButton(_ m: TDModule) -> some View {
        Button { module = m } label: {
            VStack(spacing: 3) {
                Image(systemName: m.icon).font(.system(size: 18))
                Text(m.label).font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(module == m ? m.accent : TDC.text3)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.tdPressable)
    }

    private var captureButton: some View {
        Button { showCapture = true } label: {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [TDC.brand1, TDC.brand2],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 54, height: 54)
                    .shadow(color: TDC.brand2.opacity(0.55), radius: 12, y: 4)
                Image(systemName: "plus").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
            }
            .offset(y: -14)
        }
        .buttonStyle(.tdPressable)
    }

    // MARK: iPad (regular) — collapsible sidebar (icon rail ⇆ expanded)

    /// Sub-items shown in the expanded sidebar under the selected module.
    private let sidebarSubs: [TDModule: [String]] = [
        .plan: ["Today", "Matrix", "Inbox", "Calendar", "Projects"],
        .money: ["Overview", "Transactions", "Budgets", "Insights", "Accounts", "More"],
        .train: ["Today", "Library", "Program", "History"],
    ]

    private var effectiveWidth: CGFloat { dragWidth ?? (railMode ? railW : fullW) }

    private var padLayout: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: effectiveWidth)
                .clipped()
                .animation(.spring(duration: 0.32), value: railMode)
                .animation(.spring(duration: 0.32), value: dragWidth == nil)
            moduleContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var sidebar: some View {
        ZStack(alignment: .trailing) {
            if effectiveWidth < 160 { railSidebar } else { fullSidebar }
            // wide invisible drag handle on the trailing edge — drag is the only collapse affordance
            Rectangle().fill(.clear).frame(width: 30)
                .contentShape(Rectangle())
                .gesture(sidebarDrag)
        }
        .background {
            Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
            LinearGradient(colors: [TDC.brand2.opacity(0.14), TDC.brand1.opacity(0.05), Color.clear],
                           startPoint: .top, endPoint: .bottom)
        }
        .overlay(alignment: .trailing) { TDC.hairline.frame(width: 1) }
    }

    private var sidebarDrag: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { v in
                let base = railMode ? railW : fullW
                dragWidth = min(fullW, max(railW, base + v.translation.width))
            }
            .onEnded { v in
                let base = railMode ? railW : fullW
                // velocity-aware fling: fast left → collapse, fast right → expand
                let projected = base + v.translation.width + v.velocity.width * 0.35
                railMode = projected < (railW + fullW) / 2
                dragWidth = nil
            }
    }

    // MARK: rail (icons only)

    private var railSidebar: some View {
        VStack(spacing: 14) {
            TDBrandMark(size: 34)
                .padding(.top, 18).padding(.bottom, 4)

            Button { showCapture = true } label: {
                Image(systemName: "plus").font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(LinearGradient(colors: [TDC.brand1, TDC.brand2],
                                               startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(Circle())
                    .shadow(color: TDC.brand2.opacity(0.45), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .padding(.bottom, 6)

            ForEach(TDModule.allCases) { m in
                if m != .settings {
                    railIcon(m)
                }
            }

            Spacer()
            railIcon(.settings)
                .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity)
    }

    private func railIcon(_ m: TDModule) -> some View {
        Button {
            if module == m && m != .settings { railMode.toggle() } else { module = m }
        } label: {
            Image(systemName: m.icon)
                .font(.system(size: 19))
                .foregroundStyle(module == m ? .white : TDC.text2)
                .frame(width: 46, height: 46)
                .background(
                    module == m
                        ? LinearGradient(colors: [m.gradient.0, m.gradient.1],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
                        : LinearGradient(colors: [Color.clear, Color.clear],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .shadow(color: module == m ? m.accent.opacity(0.4) : .clear, radius: 8, y: 3)
        }
        .buttonStyle(.tdPressable)
    }

    // MARK: expanded (labels + sub-items)

    private var fullSidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                TDBrandMark(size: 30)
                Text("Tandem").font(.system(size: 19, weight: .bold)).foregroundStyle(TDC.text)
                Spacer()
            }
            .padding(.horizontal, 10).padding(.bottom, 12)

            Button { showCapture = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus").font(.system(size: 15, weight: .bold))
                    Text("Capture").font(.system(size: 15, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 46)
                .background(LinearGradient(colors: [TDC.brand1, TDC.brand2],
                                           startPoint: .leading, endPoint: .trailing))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .shadow(color: TDC.brand2.opacity(0.4), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .padding(.bottom, 10)

            ForEach(TDModule.allCases) { m in
                if m != .settings {
                    sidebarRow(m)
                    if module == m, let subs = sidebarSubs[m] {
                        ForEach(subs, id: \.self) { s in
                            Button { navBus.go(m, s) } label: {
                                HStack(spacing: 10) {
                                    Circle().fill(m.accent.opacity(0.7)).frame(width: 5, height: 5)
                                        .padding(.leading, 22)
                                    Text(s).font(.system(size: 13.5, weight: .medium))
                                        .foregroundStyle(TDC.text2)
                                    Spacer()
                                }
                                .padding(.vertical, 7).padding(.horizontal, 10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Spacer()
            sidebarRow(.settings)
        }
        .padding(.horizontal, 14)
        .padding(.top, 52).padding(.bottom, 20)
        .frame(maxWidth: .infinity)
    }

    private func sidebarRow(_ m: TDModule) -> some View {
        Button { module = m } label: {
            HStack(spacing: 12) {
                // icon rides in a gradient badge when selected — same language as the rail/iPhone pills
                Image(systemName: m.icon)
                    .font(.system(size: 15))
                    .foregroundStyle(module == m ? .white : TDC.text2)
                    .frame(width: 32, height: 32)
                    .background(
                        module == m
                            ? LinearGradient(colors: [m.gradient.0, m.gradient.1],
                                             startPoint: .topLeading, endPoint: .bottomTrailing)
                            : LinearGradient(colors: [TDC.surface2, TDC.surface2],
                                             startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                Text(m.label)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(module == m ? TDC.text : TDC.text2)
                Spacer()
                if module == m && sidebarSubs[m] != nil {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                        .foregroundStyle(m.accent)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(module == m ? m.accent.opacity(0.14) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.tdPressable)
    }

    @ViewBuilder
    private var moduleContent: some View {
        switch module {
        case .home:
            HomeView(goTo: { module = $0 }, openSettings: { module = .settings })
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

/// Module stub card — keeps the shell feeling real while slices land.
struct ModulePlaceholder: View {
    let module: TDModule
    let title: String
    let detail: String

    var body: some View {
        ZStack {
            TDAmbient(module: module)
            VStack(spacing: 14) {
                Spacer()
                ZStack {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(module.accent.opacity(0.15))
                        .frame(width: 84, height: 84)
                    Image(systemName: module.icon)
                        .font(.system(size: 36)).foregroundStyle(module.accent)
                }
                Text(title).font(.system(size: 26, weight: .bold)).foregroundStyle(TDC.text)
                Text(detail).font(.system(size: 14)).foregroundStyle(TDC.text2)
                    .multilineTextAlignment(.center).frame(maxWidth: 340)
                Spacer()
            }
            .padding(24)
        }
    }
}
