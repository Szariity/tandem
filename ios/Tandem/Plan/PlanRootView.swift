import SwiftUI
import TandemCore

enum PlanSub: String, CaseIterable {
    case today = "Today", matrix = "Matrix", inbox = "To Sort",
         calendar = "Calendar", projects = "Projects"
}

struct ItemFormRequest: Identifiable {
    let id = UUID()
    var editing: TDItem? = nil
    var quadrant: TDDQuadrant? = nil
    var date: TLocalDate? = nil       // scheduled date
    var dueDate: TLocalDate? = nil    // due date (capture prefill)
    var time: String? = nil
    var kind: TDItemKind = .task
    var title: String? = nil          // capture prefill
}

/// Plan module root: iPad keeps the chip sub-nav; phone drills down from a
/// Today root (Day/Month toggle inline, Matrix/To Sort/Projects as rows).
struct PlanRootView: View {
    @Environment(PlanStore.self) private var store
    @Environment(NavBus.self) private var navBus
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var sub: PlanSub = .today
    @State private var form: ItemFormRequest?
    @State private var monthMode = false
    @State private var path: [PlanSub] = []

    var body: some View {
        Group {
            if sizeClass == .regular { regularBody } else { compactBody }
        }
        .sheet(item: $form) { req in
            ItemFormView(request: req) { item in
                store.save(item)
            }
        }
        .onAppear { consumeLink(); navBus.setSub(.plan, sub.rawValue) }
        .onChange(of: navBus.links[.plan] ?? "") { consumeLink() }
        .onChange(of: sub) { navBus.setSub(.plan, sub.rawValue) }
        .onChange(of: navBus.popTick) { if sizeClass == .compact { path = [] } }
    }

    // MARK: iPad — unchanged chip sub-nav

    private var regularBody: some View {
        VStack(spacing: 0) {
            // Chips get the whole row — adding lives in the nav-bar + and each view's
            // own contextual + (tray, quadrant cells, month divider).
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PlanSub.allCases, id: \.self) { s in
                        Button { withAnimation(.easeOut(duration: 0.18)) { sub = s } } label: {
                            TDChip(title: s.rawValue, selected: sub == s, accent: TDC.plan)
                        }
                        .buttonStyle(.tdPressable)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
            }

            dest(sub)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: phone — Today root + drill rows

    private var monthSeg: Binding<String> {
        Binding(get: { monthMode ? "Month" : "Day" }, set: { monthMode = $0 == "Month" })
    }

    /// ORGANISE lives at the end of each page's own scroll — scroll past the
    /// day / month content to reach it (same pattern as Train / Money).
    private var organiseFooter: AnyView {
        AnyView(TDGroup("Organise") {
            NavigationLink(value: PlanSub.matrix) {
                TDDrillRow(icon: "square.grid.2x2", color: TDC.plan, title: "Matrix",
                           detail: "\(store.items.filter { $0.status == "open" }.count) open",
                           top: false)
            }
            NavigationLink(value: PlanSub.inbox) {
                TDDrillRow(icon: "tray.fill", color: TDC.plan, title: "To Sort",
                           detail: "\(store.inbox.count)")
            }
            NavigationLink(value: PlanSub.projects) {
                TDDrillRow(icon: "folder.fill", color: TDC.plan, title: "Projects",
                           detail: "\(store.projects.count)")
            }
        })
    }

    private var compactBody: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(monthMode ? "Calendar" : "Today")
                        .font(.system(size: 28, weight: .bold)).foregroundStyle(TDC.text)
                    Spacer()
                    TDSeg(options: ["Day", "Month"], label: { $0 },
                          selection: monthSeg, activeColor: TDC.plan)
                        .frame(width: 150)
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 6)
                if monthMode {
                    PlanCalendarView(openForm: openForm, footer: organiseFooter)
                } else {
                    PlanTodayView(openForm: openForm, organiseFooter: organiseFooter)
                }
            }
            // NavigationStack paints an opaque container — re-add the ambient
            // inside it or the module hue is covered (root + pushed pages).
            .background(TDAmbient(module: .plan))
            .navigationDestination(for: PlanSub.self) { s in
                dest(s)
                    .background(TDAmbient(module: .plan))
                    .navigationTitle(s.rawValue)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    @ViewBuilder private func dest(_ s: PlanSub) -> some View {
        switch s {
        case .today:    PlanTodayView(openForm: openForm)
        case .matrix:   PlanMatrixView(openForm: openForm)
        case .inbox:    PlanInboxView(openForm: openForm)
        case .calendar: PlanCalendarView(openForm: openForm)
        case .projects: PlanProjectsView(openForm: openForm)
        }
    }

    private func openForm(_ req: ItemFormRequest) { form = req }

    private func consumeLink() {
        guard let link = navBus.consume(.plan), let s = PlanSub(rawValue: link) else { return }
        if sizeClass == .compact {
            switch s {
            case .today:    path = []; monthMode = false
            case .calendar: path = []; monthMode = true
            default:        monthMode = false; path = [s]
            }
        } else {
            sub = s
        }
    }
}
