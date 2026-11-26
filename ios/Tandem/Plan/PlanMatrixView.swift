import SwiftUI
import TandemCore

/// Plan → Matrix: 2×2 Eisenhower grid (04-planner §3.3).
/// Overhauled: scope lives in the header row, cells fill the space cleanly.
struct PlanMatrixView: View {
    @Environment(PlanStore.self) private var store
    var openForm: (ItemFormRequest) -> Void
    @State private var scope: PlanStore.PlanScope = .all
    @State private var dropTarget: TDDQuadrant? = nil

    var body: some View {
        let today = TLocalDate.today()
        let list = store.scope(scope, today: today)
        VStack(spacing: 6) {
            // scope — compact dropdown, less chrome than a chip row
            HStack {
                TDMenuChip(options: PlanStore.PlanScope.allCases, label: { $0.rawValue },
                           selection: $scope, accent: TDC.plan)
                Spacer()
            }
            .padding(.horizontal, 20)

            // column headers tight to the grid
            HStack(spacing: 10) {
                Color.clear.frame(width: 16)
                Text("URGENT").font(.system(size: 11, weight: .bold)).foregroundStyle(TDC.text3)
                    .frame(maxWidth: .infinity)
                Text("NOT URGENT").font(.system(size: 11, weight: .bold)).foregroundStyle(TDC.text3)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 16).padding(.top, 4)

            GeometryReader { geo in
                let h = max(160, (geo.size.height - 10) / 2)
                VStack(spacing: 10) {
                    matrixRow(label: "IMPORTANT", quads: [.q1, .q2], items: list, today: today, height: h)
                    matrixRow(label: "NOT\nIMPORTANT", quads: [.q3, .q4], items: list, today: today, height: h)
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.bottom, 96)
    }

    private func matrixRow(label: String, quads: [TDDQuadrant], items: [TDItem], today: TLocalDate, height: CGFloat) -> some View {
        HStack(spacing: 10) {
            Text(label).font(.system(size: 9, weight: .bold)).foregroundStyle(TDC.text3)
                .multilineTextAlignment(.center)
                .rotationEffect(.degrees(-90)).fixedSize()
                .frame(width: 16, height: 16)
            ForEach(quads, id: \.self) { q in
                quadrantCell(q, items: items, today: today)
                    .frame(maxWidth: .infinity).frame(height: height)
            }
        }
    }

    private func quadrantCell(_ q: TDDQuadrant, items: [TDItem], today: TLocalDate) -> some View {
        let color = qColor(q)
        let mine = items.filter { store.quadrant($0, today: today) == q }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(qName(q)).font(.system(size: 13, weight: .bold)).foregroundStyle(color)
                Text("\(mine.count)").font(.system(size: 11, weight: .semibold)).foregroundStyle(TDC.text3)
                Spacer(minLength: 0)
                Button { openForm(ItemFormRequest(quadrant: q)) } label: {
                    Image(systemName: "plus").font(.system(size: 12, weight: .bold)).foregroundStyle(color)
                        .padding(6)
                }
                .buttonStyle(.plain)
            }
            Text(qHint(q)).font(.system(size: 9)).foregroundStyle(TDC.text3)

            ScrollView {
                VStack(spacing: 5) {
                    ForEach(mine) { i in taskChip(i, color: color) }
                }
            }
        }
        .padding(12)
        .background(color.opacity(dropTarget == q ? 0.20 : 0.10))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14)
            .stroke(color.opacity(dropTarget == q ? 0.6 : 0.22), lineWidth: dropTarget == q ? 2 : 1))
        .scaleEffect(dropTarget == q ? 1.02 : 1)
        .animation(.spring(duration: 0.2), value: dropTarget)
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first, let item = store.items.first(where: { $0.id == id }) else { return false }
            store.moveToQuadrant(item, q, today: TLocalDate.today())
            return true
        } isTargeted: { targeted in
            dropTarget = targeted ? q : nil
        }
    }

    private func taskChip(_ i: TDItem, color: Color) -> some View {
        HStack(spacing: 7) {
            Button { store.complete(i) } label: {
                Image(systemName: "circle").font(.system(size: 14)).foregroundStyle(color)
                    .padding(4)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 1) {
                Text(i.title).font(.system(size: 12, weight: .medium)).foregroundStyle(TDC.text).lineLimit(2)
                if let d = i.dueDate {
                    Text(d < TLocalDate.today() ? "overdue" : d.shortLabel())
                        .font(.system(size: 9)).foregroundStyle(d < TLocalDate.today() ? TDC.q1 : TDC.text3)
                }
            }
            Spacer(minLength: 0)
            if let p = store.project(i.projectID) {
                Circle().fill(projColor(p)).frame(width: 6, height: 6)
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 8)
        .background(TDC.surfaceFill)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 8))
        .contextMenu {
            ForEach([TDDQuadrant.q1, .q2, .q3, .q4], id: \.self) { q in
                Button("Move to \(qName(q))") { store.moveToQuadrant(i, q, today: TLocalDate.today()) }
            }
            Button("Edit…") { openForm(ItemFormRequest(editing: i)) }
            Button("Delete", role: .destructive) { store.delete(i) }
        }
        .draggable(i.id)
    }

    private func qName(_ q: TDDQuadrant) -> String {
        switch q { case .q1: "Do"; case .q2: "Schedule"; case .q3: "Quick"; case .q4: "Later" }
    }
    private func qHint(_ q: TDDQuadrant) -> String {
        switch q {
        case .q1: "Do it today"
        case .q2: "Give it a time"
        case .q3: "Fast — batch or delegate"
        case .q4: "If there's spare time"
        }
    }
    private func qColor(_ q: TDDQuadrant) -> Color {
        switch q { case .q1: TDC.q1; case .q2: TDC.q2; case .q3: TDC.q3; case .q4: TDC.q4 }
    }
    private func projColor(_ p: TDProject) -> Color {
        switch p.color {
        case "money": TDC.money; case "warning": TDC.warning
        case "focus": TDC.focus; case "train": TDC.train
        default: TDC.info
        }
    }
}
