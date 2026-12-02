import SwiftUI
import TandemCore

/// Plan → Matrix: 2×2 Eisenhower grid (04-planner §3.3).
/// Rebuilt as a plain stack: fixed-height header rows, then two rows that split
/// ALL remaining height. (The old header contained a height-greedy spacer that
/// swallowed half the screen.)
struct PlanMatrixView: View {
    @Environment(PlanStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    var openForm: (ItemFormRequest) -> Void
    @State private var scope: PlanStore.PlanScope = .all
    @State private var dropTarget: TDDQuadrant? = nil
    private let axisW: CGFloat = 20

    var body: some View {
        let today = TLocalDate.today()
        let list = store.scope(scope, today: today)
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                TDMenuChip(options: PlanStore.PlanScope.allCases, label: { $0.rawValue },
                           selection: $scope, accent: TDC.plan)
                Text("Hold and drag a task to move it")
                    .font(.system(size: 12)).foregroundStyle(TDC.text3)
                Spacer(minLength: 0)
            }
            .frame(height: 38)

            if sizeClass != .compact {
                HStack(spacing: 10) {
                    Spacer().frame(width: axisW, height: 1)
                    Text("URGENT").frame(maxWidth: .infinity)
                    Text("NOT URGENT").frame(maxWidth: .infinity)
                }
                .font(.system(size: 11, weight: .bold)).tracking(0.6).foregroundStyle(TDC.text3)
                .frame(height: 16)
            }

            row("IMPORTANT", [.q1, .q2], list, today)
            row("NOT IMPORTANT", [.q3, .q4], list, today)
        }
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .padding(.bottom, sizeClass == .compact ? 96 : 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func row(_ label: String, _ quads: [TDDQuadrant], _ items: [TDItem], _ today: TLocalDate) -> some View {
        HStack(spacing: sizeClass == .compact ? 8 : 10) {
            if sizeClass != .compact {
                Text(label).font(.system(size: 10, weight: .bold)).tracking(0.6).foregroundStyle(TDC.text3)
                    .fixedSize()
                    .rotationEffect(.degrees(-90))
                    .frame(width: axisW)
            }
            ForEach(quads, id: \.self) { q in
                cell(q, items.filter { store.quadrant($0, today: today) == q })
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func cell(_ q: TDDQuadrant, _ mine: [TDItem]) -> some View {
        let compact = sizeClass == .compact
        let color = qColor(q)
        let hot = dropTarget == q
        return VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack(alignment: .firstTextBaseline, spacing: compact ? 6 : 8) {
                Text(qName(q)).font(.system(size: compact ? 15 : 17, weight: .bold)).foregroundStyle(color)
                Text("\(mine.count)").font(.system(size: compact ? 11 : 12, weight: .bold)).foregroundStyle(TDC.text2)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(TDC.surface2, in: Capsule())
                if !compact {
                    Text(qHint(q)).font(.system(size: 11)).foregroundStyle(TDC.text3).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button { openForm(ItemFormRequest(quadrant: q)) } label: {
                    Image(systemName: "plus").font(.system(size: 12, weight: .bold)).foregroundStyle(color)
                        .frame(width: compact ? 26 : 30, height: compact ? 26 : 30)
                        .background(color.opacity(0.16), in: Circle())
                }
                .buttonStyle(.tdPressable)
            }
            if compact {
                Text(qAxes(q)).font(.system(size: 8, weight: .bold)).tracking(0.5).foregroundStyle(TDC.text3)
            }
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(mine) { chip($0, color) }
                    if mine.isEmpty {
                        Text("Drop a task here").font(.system(size: 12)).foregroundStyle(TDC.text3)
                            .frame(maxWidth: .infinity).padding(.top, 18)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(compact ? 10 : 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: compact ? 18 : 22, style: .continuous))
        .tdGlass(radius: compact ? 18 : 22, tint: color.opacity(hot ? 0.42 : 0.16))
        .overlay(RoundedRectangle(cornerRadius: compact ? 18 : 22, style: .continuous)
            .stroke(color.opacity(hot ? 0.9 : 0), lineWidth: 2))
        .animation(.spring(duration: 0.2), value: dropTarget)
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first, let item = store.items.first(where: { $0.id == id }) else { return false }
            store.moveToQuadrant(item, q, today: TLocalDate.today())
            return true
        } isTargeted: { dropTarget = $0 ? q : (dropTarget == q ? nil : dropTarget) }
    }

    private func chip(_ i: TDItem, _ color: Color) -> some View {
        let compact = sizeClass == .compact
        let today = TLocalDate.today()
        return HStack(spacing: compact ? 7 : 9) {
            Button { store.complete(i) } label: {
                Image(systemName: "circle").font(.system(size: compact ? 16 : 18)).foregroundStyle(color)
            }
            .buttonStyle(.plain)
            Button { openForm(ItemFormRequest(editing: i)) } label: {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(i.title).font(.system(size: compact ? 13 : 14, weight: .medium)).foregroundStyle(TDC.text)
                            .lineLimit(2).multilineTextAlignment(.leading)
                        if let d = i.dueDate ?? i.scheduledDate {
                            let late = d < today
                            let days = Calendar.current.dateComponents([.day], from: d.toDate(), to: today.toDate()).day ?? 0
                            Text(late ? "overdue \(days)d" : d == today ? "today" : d.shortLabel())
                                .font(.system(size: compact ? 10 : 11, weight: late ? .semibold : .regular))
                                .foregroundStyle(late ? TDC.q1 : TDC.text3)
                        }
                    }
                    Spacer(minLength: 0)
                    if !compact, let p = store.project(i.projectID) {
                        Text(p.name).font(.system(size: 10, weight: .semibold)).foregroundStyle(TDC.text3)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, compact ? 8 : 10).padding(.vertical, compact ? 7 : 9)
        .background(TDC.surface2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contextMenu {
            ForEach([TDDQuadrant.q1, .q2, .q3, .q4], id: \.self) { q in
                Button("Move to \(qName(q))") { store.moveToQuadrant(i, q, today: today) }
            }
            Button("Edit…") { openForm(ItemFormRequest(editing: i)) }
            Button("Delete", role: .destructive) { store.delete(i) }
        }
        .draggable(i.id)
    }

    private func qName(_ q: TDDQuadrant) -> String {
        switch q { case .q1: "Do"; case .q2: "Schedule"; case .q3: "Quick"; case .q4: "Later" }
    }
    /// Compact cells have no outer axis labels — carry the urgency inline instead.
    private func qAxes(_ q: TDDQuadrant) -> String {
        switch q {
        case .q1: "IMPORTANT · URGENT"
        case .q2: "IMPORTANT · NOT URGENT"
        case .q3: "NOT IMPORTANT · URGENT"
        case .q4: "NOT IMPORTANT · NOT URGENT"
        }
    }
    private func qHint(_ q: TDDQuadrant) -> String {
        switch q {
        case .q1: "Do it today"
        case .q2: "Give it a time"
        case .q3: "Batch or delegate"
        case .q4: "If there's spare time"
        }
    }
    private func qColor(_ q: TDDQuadrant) -> Color {
        switch q { case .q1: TDC.q1; case .q2: TDC.q2; case .q3: TDC.q3; case .q4: TDC.q4 }
    }
}
