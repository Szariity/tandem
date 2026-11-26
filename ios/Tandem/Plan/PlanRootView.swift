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

/// Plan module root: sub-nav (with the one "+ New" button) + the active sub-view.
struct PlanRootView: View {
    @Environment(PlanStore.self) private var store
    @Environment(NavBus.self) private var navBus
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var sub: PlanSub = .today
    @State private var form: ItemFormRequest?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(PlanSub.allCases, id: \.self) { s in
                            Button { withAnimation(.easeOut(duration: 0.18)) { sub = s } } label: {
                                TDChip(title: s.rawValue, selected: sub == s, accent: TDC.plan)
                            }
                            .buttonStyle(.tdPressable)
                        }
                    }
                    .padding(.leading, 16).padding(.vertical, 10)
                }
                Button { form = ItemFormRequest() } label: {
                    if sizeClass == .compact {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .tdGlass(Circle(), tint: TDC.plan.opacity(0.8), interactive: true)
                    } else {
                        Label("New", systemImage: "plus")
                            .font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .tdGlass(Capsule(), tint: TDC.plan.opacity(0.8), interactive: true)
                    }
                }
                .buttonStyle(.tdPressable)
                .padding(.trailing, 16)
            }

            Group {
                switch sub {
                case .today:    PlanTodayView(openForm: openForm)
                case .matrix:   PlanMatrixView(openForm: openForm)
                case .inbox:    PlanInboxView(openForm: openForm)
                case .calendar: PlanCalendarView(openForm: openForm)
                case .projects: PlanProjectsView(openForm: openForm)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .sheet(item: $form) { req in
            ItemFormView(request: req) { item in
                store.save(item)
            }
        }
        .onAppear { consumeLink() }
        .onChange(of: navBus.links[.plan] ?? "") { consumeLink() }
    }

    private func openForm(_ req: ItemFormRequest) { form = req }

    private func consumeLink() {
        guard let link = navBus.consume(.plan), let s = PlanSub(rawValue: link) else { return }
        sub = s
    }
}
