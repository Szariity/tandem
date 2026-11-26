import SwiftUI
import TandemCore

struct MoneyBudgetsView: View {
    @Environment(MoneyStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var segment = 0   // 0 Remaining | 1 Allocation
    @State private var attentionSort = true

    private var ringCols: [GridItem] {
        let n = sizeClass == .regular ? 3 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: n)
    }

    private var sortedLines: [FinanceCalc.BudgetLine] {
        attentionSort
            ? store.budgetLines.sorted { ($0.isOver ? 0 : 1, -$0.pctUsed) < ($1.isOver ? 0 : 1, -$1.pctUsed) }
            : store.budgetLines
    }

    var body: some View {
        @Bindable var store = store
        ScrollView {
            VStack(spacing: 12) {
                MonthSelector(month: $store.month)

                TDSeg(options: [0, 1], label: { $0 == 0 ? "Remaining" : "Allocation" }, selection: $segment)
                    .frame(maxWidth: 340)

                if segment == 0 { remaining }
                else { allocation }
            }
            .padding(.horizontal, sizeClass == .regular ? 28 : 20)
            .padding(.bottom, 110)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Remaining — ring cards

    private var remaining: some View {
        VStack(spacing: 12) {
            HStack {
                Spacer()
                Button(attentionSort ? "Sort: attention" : "Sort: order") { attentionSort.toggle() }
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(TDC.money)
            }

            LazyVGrid(columns: ringCols, spacing: 12) {
                ForEach(sortedLines, id: \.category.id) { line in
                    VStack(spacing: 6) {
                        ZStack {
                            TDRing(progress: line.pctUsed, color: TDC.key(line.category.colorKey), size: 86)
                            Image(systemName: line.isOver ? "exclamationmark" : line.category.icon)
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(line.isOver ? TDC.negative
                                                    : line.pctUsed >= 0.8 ? TDC.warning
                                                    : TDC.key(line.category.colorKey))
                        }
                        Text(line.category.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(TDC.text)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Text("\(TDMoney.zarCompactWhole(line.spent)) / \(TDMoney.zarCompactWhole(line.limit))")
                            .font(.system(size: 12)).foregroundStyle(TDC.text2)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        if line.isOver {
                            Text("Over by \(TDMoney.zar(line.spent - line.limit)) · \(Int((line.pctUsed * 100).rounded()))%")
                                .font(.system(size: 12.5, weight: .bold)).foregroundStyle(TDC.negative)
                                .lineLimit(1).minimumScaleFactor(0.6)
                        } else {
                            Text("\(TDMoney.zar(line.remaining)) left · \(Int((line.pctUsed * 100).rounded()))%")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(line.pctUsed >= 0.8 ? TDC.warning : TDC.text)
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .tdCard()
                }

                // Unbudgeted card — always shown, never hidden (§2.7)
                VStack(spacing: 6) {
                    Spacer()
                    Text("Unbudgeted").font(.system(size: 14, weight: .semibold)).foregroundStyle(TDC.text2)
                    Text("spending in unbudgeted categories").font(.system(size: 11))
                        .foregroundStyle(TDC.text3).multilineTextAlignment(.center)
                    NumText(text: TDMoney.zar(store.unbudgetedSpent), size: 17,
                            color: store.unbudgetedSpent > 0 ? TDC.text : TDC.text3)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .tdCard()
            }
        }
    }

    // MARK: Allocation — donut + rows

    private var allocation: some View {
        let lines = store.budgetLines
        let total = store.totalBudget
        let income = store.budgetedIncome
        let carriedIn = store.transactions.filter {
            $0.type == .income && $0.carryNext && $0.date.yearMonth == store.month.previous
        }.reduce(0) { $0 + $1.amountMinor }
        let carriedOut = store.transactions.filter {
            $0.type == .income && $0.carryNext && $0.date.yearMonth == store.month
        }.reduce(0) { $0 + $1.amountMinor }

        return VStack(spacing: 12) {
            VStack(spacing: 14) {
                ZStack {
                    DonutChart(segments: lines.map {
                        (value: Double($0.limit), color: TDC.key($0.category.colorKey))
                    }, holeFraction: 0.68)
                    .frame(width: 190, height: 190)
                    VStack(spacing: 2) {
                        MicroLabel(text: "Budgeted")
                        NumText(text: TDMoney.zarCompactWhole(total), size: 22)
                    }
                }

                HStack(spacing: 8) {
                    allocStat("Income available", income, TDC.positive)
                    allocStat("Budgeted", total, TDC.text)
                    allocStat("Unallocated", income - total, income - total < 0 ? TDC.negative : TDC.text2)
                }

                if carriedIn > 0 {
                    Text("Includes \(TDMoney.zarCompactWhole(carriedIn)) carried from \(store.month.previous.label)")
                        .font(.system(size: 12)).foregroundStyle(TDC.text3)
                }
                if carriedOut > 0 {
                    Text("\(TDMoney.zarCompactWhole(carriedOut)) of this month's income counts for \(store.month.next.label)")
                        .font(.system(size: 12)).foregroundStyle(TDC.text3)
                }
            }
            .frame(maxWidth: .infinity)
            .tdCard()

            VStack(spacing: 0) {
                ForEach(lines, id: \.category.id) { line in
                    HStack(spacing: 12) {
                        Circle().fill(TDC.key(line.category.colorKey)).frame(width: 10, height: 10)
                        Text(line.category.name).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text)
                        Spacer()
                        Text("\(total > 0 ? Int((Double(line.limit) / Double(total) * 100).rounded()) : 0)%")
                            .font(.system(size: 12.5)).foregroundStyle(TDC.text3)
                        NumText(text: TDMoney.zarCompactWhole(line.limit), size: 14)
                    }
                    .padding(.vertical, 9)
                    .overlay(alignment: .bottom) { TDC.hairline.frame(height: 1) }
                }
            }
            .tdCard()
        }
    }

    private func allocStat(_ label: String, _ minor: Int64, _ color: Color) -> some View {
        VStack(spacing: 2) {
            NumText(text: TDMoney.zarCompactWhole(minor), size: 15, color: color)
            Text(label).font(.system(size: 10.5)).foregroundStyle(TDC.text3).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Conic donut from proportional segments.
struct DonutChart: View {
    let segments: [(value: Double, color: Color)]
    var holeFraction: CGFloat = 0.65

    var body: some View {
        let total = segments.reduce(0) { $0 + max(0, $1.value) }
        return GeometryReader { geo in
            ZStack {
                ForEach(segments.indices, id: \.self) { i in
                    let start = segments.prefix(i).reduce(0) { $0 + max(0, $1.value) } / max(total, 1)
                    let end = start + max(0, segments[i].value) / max(total, 1)
                    DonutSlice(startFraction: start, endFraction: end, holeFraction: holeFraction)
                        .fill(segments[i].color)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

struct DonutSlice: Shape {
    let startFraction: Double
    let endFraction: Double
    let holeFraction: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = min(rect.width, rect.height) / 2
        let inner = r * holeFraction
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        p.addArc(center: c, radius: r,
                 startAngle: .degrees(startFraction * 360 - 90),
                 endAngle: .degrees(endFraction * 360 - 90),
                 clockwise: false)
        p.addArc(center: c, radius: inner,
                 startAngle: .degrees(endFraction * 360 - 90),
                 endAngle: .degrees(startFraction * 360 - 90),
                 clockwise: true)
        p.closeSubpath()
        return p
    }
}
