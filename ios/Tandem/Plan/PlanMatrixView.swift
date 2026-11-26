import SwiftUI
import TandemCore

/// Plan → Matrix: 2×2 Eisenhower grid (04-planner §3.3). Drag deferred; long-press "Move to…".
struct PlanMatrixView: View {
    @Environment(PlanStore.self) private var store
    var openForm: (ItemFormRequest) -> Void
    @State private var scope: PlanStore.PlanScope = .all

    var body: some View {
        let today = TLocalDate.today()
        let list = store.scope(scope, today: today)
        VStack(spacing: 0) {
            // scope filter
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PlanStore.PlanScope.allCases, id: \.self) { s in
                        Button { scope = s } label: {
                            TDChip(title: s.rawValue, selected: scope == s, accent: TDC.plan)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 4)
            }

            // column headers
            HStack(spacing: 8) {
                Color.clear.frame(width: 14)
                Text("URGENT").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3).frame(maxWidth: .infinity)
                Text("NOT URGENT").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3).frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 14)

            GeometryReader { geo in
                let h = (geo.size.height - 8) / 2
                VStack(spacing: 8) {
                    matrixRow(label: "IMPORTANT", quads: [.q1, .q2], items: list, today: today, height: h)
                    matrixRow(label: "NOT IMPORTANT", quads: [.q3, .q4], items: list, today: today, height: h)
                }
                .padding(.horizontal, 14)
            }
        }
        .padding(.bottom, 130)
    }

    private func matrixRow(label: String, quads: [TDDQuadrant], items: [TDItem], today: TLocalDate, height: CGFloat) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 9, weight: .bold)).foregroundStyle(TDC.text3)
                .rotationEffect(.degrees(-90)).fixedSize()
                .frame(width: 14, height: 14)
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
                Text(qName(q)).font(.system(size: 12, weight: .bold)).foregroundStyle(color)
                Text("\(mine.count)").font(.system(size: 11, weight: .semibold)).foregroundStyle(TDC.text3)
                Spacer(minLength: 0)
                Button { openForm(ItemFormRequest(quadrant: q)) } label: {
                    Image(systemName: "plus").font(.system(size: 12, weight: .bold)).foregroundStyle(color)
                }
                .buttonStyle(.plain)
            }
            Text(qHint(q)).font(.system(size: 9)).foregroundStyle(TDC.text3)

            ScrollView {
                VStack(spacing: 5) {
                    ForEach(mine) { i in
                        taskChip(i, color: color)
                    }
                }
            }
        }
        .padding(10)
        .background(color.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(color.opacity(0.22), lineWidth: 1))
    }

    private func taskChip(_ i: TDItem, color: Color) -> some View {
        HStack(spacing: 7) {
            Button { store.complete(i) } label: {
                Image(systemName: "circle").font(.system(size: 13)).foregroundStyle(color)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 1) {
                Text(i.title).font(.system(size: 11, weight: .medium)).foregroundStyle(TDC.text).lineLimit(2)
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
        .padding(.horizontal, 8).padding(.vertical, 7)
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
