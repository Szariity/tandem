import SwiftUI
import TandemCore

enum PlanSub: String, CaseIterable {
    case today = "Today", matrix = "Matrix", inbox = "Inbox",
         calendar = "Calendar", projects = "Projects"
}

struct ItemFormRequest: Identifiable {
    let id = UUID()
    var editing: TDItem? = nil
    var quadrant: TDDQuadrant? = nil
    var date: TLocalDate? = nil
    var time: String? = nil
    var kind: TDItemKind = .task
}

/// Plan module root: sub-nav + active sub-view + floating "+ New" pill.
struct PlanRootView: View {
    @Environment(PlanStore.self) private var store
    @Environment(NavBus.self) private var navBus
    @State private var sub: PlanSub = .today
    @State private var form: ItemFormRequest?
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(PlanSub.allCases, id: \.self) { s in
                            Button { sub = s } label: {
                                TDChip(title: s.rawValue, selected: sub == s, accent: TDC.plan)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20).padding(.vertical, 10)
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
            }

            if sub != .today {   // Today has its own agenda panel at the bottom
                Button { form = ItemFormRequest() } label: {
                    Text("+ New").font(.system(size: 14, weight: .bold))
                        .foregroundStyle(TDC.plan)
                        .padding(.horizontal, 26).padding(.vertical, 13)
                }
                .buttonStyle(.plain)
                .background(.regularMaterial)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(TDC.hairline, lineWidth: 1))
                .shadow(radius: 14, y: 5)
                .padding(.bottom, sizeClass == .compact ? 96 : 24)
            }
        }
        .background(TDAmbient(module: .plan))
        .sheet(item: $form) { req in
            ItemFormView(request: req) { item in
                store.save(item)
            }
        }
        .onAppear { consumeLink() }
        .onChange(of: navBus.links[.plan] ?? "") { consumeLink() }
    }

    private func consumeLink() {
        guard let link = navBus.consume(.plan), let s = PlanSub(rawValue: link) else { return }
        sub = s
    }

    private func openForm(_ req: ItemFormRequest) { form = req }
}
