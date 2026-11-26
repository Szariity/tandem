import SwiftUI
import TandemCore

/// Money → Insights: what the month is telling you — runway, pace, where it changed
/// versus last month, when you spend, and which budgets are under pressure.
struct MoneyInsightsView: View {
    @Environment(MoneyStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let today = TLocalDate.today()
        let summary = store.summary
        ScrollView {
            Group {
                if sizeClass == .regular {
                    HStack(alignment: .top, spacing: 14) {
                        VStack(spacing: 14) {
                            paydayCard(today)
                            safeCard(today)
                            forecastCard(summary, today)
                            moversCard(today)
                            factsCard(summary, today)
                        }
                        VStack(spacing: 14) {
                            dayBars(summary, today)
                            weekdayCard
                            budgetHealth
                            largestCard
                            upcomingCard
                        }
                    }
                } else {
                    VStack(spacing: 14) {
                        paydayCard(today); safeCard(today); forecastCard(summary, today)
                        dayBars(summary, today); moversCard(today); weekdayCard
                        budgetHealth; factsCard(summary, today); largestCard; upcomingCard
                    }
                }
            }
            .padding(.horizontal, sizeClass == .regular ? 28 : 20).padding(.top, 4).padding(.bottom, 130)
        }
        .scrollIndicators(.hidden)
    }

    /// Every insight card is full-width with the same header treatment.
    private func card<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            MicroLabel(text: title)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }

    private func elapsedDays(_ today: TLocalDate) -> Int {
        today.yearMonth == store.month ? max(1, today.day) : store.month.daysInMonth()
    }

    // MARK: runway

    private func paydayCard(_ today: TLocalDate) -> some View {
        let payday = today.day <= 25
            ? TLocalDate(year: today.year, month: today.month, day: 25)
            : TLocalDate(year: today.month == 12 ? today.year + 1 : today.year,
                         month: today.month == 12 ? 1 : today.month + 1, day: 25)
        let days = Int((payday.toDate().timeIntervalSince(today.toDate()) / 86400).rounded())
        return card("Payday") {
            HStack(spacing: 16) {
                TDRing(progress: 1 - Double(days) / 31, color: TDC.money, lineWidth: 10, size: 76, thresholds: false)
                    .overlay(NumText(text: "\(days)", size: 24))
                VStack(alignment: .leading, spacing: 3) {
                    Text(days == 0 ? "Today" : "\(days) day\(days == 1 ? "" : "s") to go")
                        .font(.system(size: 20, weight: .bold)).foregroundStyle(TDC.text)
                    Text("Next salary \(payday.shortLabel())").font(.system(size: 13)).foregroundStyle(TDC.text2)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func safeCard(_ today: TLocalDate) -> some View {
        let left = max(0, store.totalBudget - store.totalSpentBudgeted)
        return card("Safe to spend") {
            if let a = store.allowance, store.totalBudget > 0 {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    NumText(text: TDMoney.zar(a.minor), size: 30, color: TDC.money)
                    Text("per day").font(.system(size: 13)).foregroundStyle(TDC.text2)
                }
                Text("\(TDMoney.zar(left)) of budget left across \(a.daysLeft) day\(a.daysLeft == 1 ? "" : "s")")
                    .font(.system(size: 13)).foregroundStyle(TDC.text2)
            } else {
                Text("Set budgets to see a daily allowance.").font(.system(size: 14)).foregroundStyle(TDC.text2)
            }
        }
    }

    private func forecastCard(_ summary: FinanceCalc.MonthSummary, _ today: TLocalDate) -> some View {
        let daysIn = store.month.daysInMonth()
        let projected = summary.spent * Int64(daysIn) / Int64(elapsedDays(today))
        let endNet = store.budgetedIncome - projected
        return card("Month-end forecast") {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                NumText(text: TDMoney.zarSigned(endNet, positivePrefix: "+"), size: 30,
                        color: endNet >= 0 ? TDC.positive : TDC.negative)
                Text("at this pace").font(.system(size: 13)).foregroundStyle(TDC.text2)
            }
            Text("Projected spend \(TDMoney.zar(projected)) against income \(TDMoney.zar(store.budgetedIncome))")
                .font(.system(size: 13)).foregroundStyle(TDC.text2)
        }
    }

    // MARK: change vs last month

    private func movers(_ today: TLocalDate) -> [(cat: TDCategory, delta: Int64)] {
        let m = store.month, pm = m.previous
        let cutoff = today.yearMonth == m ? today.day : 31
        var cur: [String: Int64] = [:], prev: [String: Int64] = [:]
        for t in store.transactions where t.type == .expense {
            guard let cid = t.categoryID else { continue }
            if t.date.yearMonth == m { cur[cid, default: 0] += t.amountMinor }
            else if t.date.yearMonth == pm && t.date.day <= cutoff { prev[cid, default: 0] += t.amountMinor }
        }
        var out: [(cat: TDCategory, delta: Int64)] = []
        for id in Set(cur.keys).union(prev.keys) {
            let delta = (cur[id] ?? 0) - (prev[id] ?? 0)
            if delta != 0, let c = store.category(id) { out.append((cat: c, delta: delta)) }
        }
        return Array(out.sorted { abs($0.delta) > abs($1.delta) }.prefix(4))
    }

    private func moversCard(_ today: TLocalDate) -> some View {
        let diff = store.vsLastMonth
        let list = movers(today)
        let prevName = store.month.previous.label.components(separatedBy: " ").first ?? "last month"
        return card("Versus \(prevName) to date") {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                NumText(text: diff == 0 ? "Same" : TDMoney.zar(abs(diff)), size: 26,
                        color: diff <= 0 ? TDC.positive : TDC.negative)
                Text(diff == 0 ? "spend as last month" : diff < 0 ? "less spent" : "more spent")
                    .font(.system(size: 13)).foregroundStyle(TDC.text2)
            }
            ForEach(list, id: \.cat.id) { row in
                HStack(spacing: 10) {
                    TDIconBadge(systemName: row.cat.icon, color: TDC.key(row.cat.colorKey), size: 30)
                    Text(row.cat.name).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text)
                    Spacer()
                    Image(systemName: row.delta > 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.system(size: 11, weight: .bold))
                    NumText(text: TDMoney.zarCompactWhole(abs(row.delta)), size: 14, color: row.delta > 0 ? TDC.negative : TDC.positive)
                }
                .foregroundStyle(row.delta > 0 ? TDC.negative : TDC.positive)
            }
            if list.isEmpty {
                Text("No category changes yet.").font(.system(size: 13)).foregroundStyle(TDC.text3)
            }
        }
    }

    // MARK: when you spend

    private func dayBars(_ summary: FinanceCalc.MonthSummary, _ today: TLocalDate) -> some View {
        let days = store.month.daysInMonth()
        let maxV = max(1, summary.spentByDay.values.max() ?? 1)
        let upTo = today.yearMonth == store.month ? today.day : days
        return card("Spend by day") {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(1...days, id: \.self) { d in
                    let v = summary.spentByDay[d] ?? 0
                    RoundedRectangle(cornerRadius: 2)
                        .fill(summary.incomeDays.contains(d) ? TDC.positive : d <= upTo ? TDC.money : TDC.track)
                        .frame(height: max(3, CGFloat(v) / CGFloat(maxV) * 70))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 74, alignment: .bottom)
            HStack {
                Text("Income days in green").font(.system(size: 11)).foregroundStyle(TDC.text3)
                Spacer()
                Text("Average \(TDMoney.zarCompactWhole(summary.spent / Int64(elapsedDays(today)))) a day")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(TDC.text2)
            }
        }
    }

    private var weekdayCard: some View {
        var totals = [Int64](repeating: 0, count: 7)
        for t in store.transactions where t.type == .expense && t.date.yearMonth == store.month {
            totals[t.date.weekdayMon() - 1] += t.amountMinor
        }
        let maxV = max(1, totals.max() ?? 1)
        let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        let full = ["Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays", "Sundays"]
        let top = totals.firstIndex(of: totals.max() ?? 0) ?? 0
        return card("Spend by weekday") {
            if totals.allSatisfy({ $0 == 0 }) {
                Text("No spending yet this month.").font(.system(size: 13)).foregroundStyle(TDC.text3)
            } else {
                Text("Most of your money goes out on \(full[top])")
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(TDC.text)
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(0..<7, id: \.self) { i in
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 5)
                                .fill(i == top ? TDC.money : TDC.money.opacity(0.4))
                                .frame(height: max(4, CGFloat(totals[i]) / CGFloat(maxV) * 60))
                            Text(names[i]).font(.system(size: 10, weight: .semibold)).foregroundStyle(TDC.text3)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 80, alignment: .bottom)
            }
        }
    }

    // MARK: budgets + facts

    private var budgetHealth: some View {
        let lines = store.budgetLines.sorted { $0.pctUsed > $1.pctUsed }.prefix(5)
        return card("Budgets under pressure") {
            if lines.isEmpty {
                Text("No budgets set for this month.").font(.system(size: 13)).foregroundStyle(TDC.text3)
            }
            ForEach(Array(lines), id: \.category.id) { l in
                let c = l.isOver ? TDC.negative : l.pctUsed >= 0.85 ? TDC.warning : TDC.money
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(l.category.name).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text)
                        Spacer()
                        Text(l.isOver ? "\(TDMoney.zarCompactWhole(l.spent - l.limit)) over"
                                      : "\(TDMoney.zarCompactWhole(l.remaining)) left")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(c)
                    }
                    TDBar(progress: l.pctUsed, colors: (c, c), height: 7)
                }
            }
        }
    }

    private func factsCard(_ summary: FinanceCalc.MonthSummary, _ today: TLocalDate) -> some View {
        let elapsed = elapsedDays(today)
        let noSpend = (1...elapsed).filter { (summary.spentByDay[$0] ?? 0) == 0 }.count
        let big = summary.spentByDay.max { $0.value < $1.value }
        let expenses = store.transactions.filter { $0.type == .expense && $0.date.yearMonth == store.month }
        let avg = expenses.isEmpty ? 0 : summary.spent / Int64(expenses.count)
        return card("This month in numbers") {
            HStack(alignment: .top, spacing: 10) {
                fact("\(noSpend)", "no-spend days")
                fact("\(expenses.count)", "purchases")
                fact(TDMoney.zarCompactWhole(avg), "average each")
            }
            if let b = big, b.value > 0 {
                Text("Biggest day: \(TDMoney.zar(b.value)) on the \(b.key)\(ordinal(b.key))")
                    .font(.system(size: 13)).foregroundStyle(TDC.text2)
            }
        }
    }

    private func fact(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            NumText(text: value, size: 22)
            Text(label).font(.system(size: 11)).foregroundStyle(TDC.text3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func ordinal(_ n: Int) -> String {
        if (11...13).contains(n % 100) { return "th" }
        switch n % 10 { case 1: return "st"; case 2: return "nd"; case 3: return "rd"; default: return "th" }
    }

    private var largestCard: some View {
        let tops = store.transactions
            .filter { $0.type == .expense && $0.date.yearMonth == store.month }
            .sorted { $0.amountMinor > $1.amountMinor }.prefix(5)
        return card("Largest this month") {
            ForEach(Array(tops)) { t in
                HStack(spacing: 10) {
                    Text(t.payee.isEmpty ? (store.category(t.categoryID)?.name ?? "Expense") : t.payee)
                        .font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text).lineLimit(1)
                    Spacer()
                    Text(t.date.shortLabel()).font(.system(size: 12)).foregroundStyle(TDC.text3)
                    NumText(text: TDMoney.zar(t.amountMinor), size: 14)
                }
            }
            if tops.isEmpty {
                Text("Nothing spent yet.").font(.system(size: 13)).foregroundStyle(TDC.text3)
            }
        }
    }

    private var upcomingCard: some View {
        let soon = store.upcomingSoon
        let total = soon.reduce(Int64(0)) { $0 + $1.amountMinor }
        return card("Upcoming bills") {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                NumText(text: TDMoney.zar(total), size: 24, color: TDC.money)
                Text("across \(soon.count) bill\(soon.count == 1 ? "" : "s")").font(.system(size: 13)).foregroundStyle(TDC.text2)
            }
            ForEach(soon.prefix(4)) { u in
                HStack {
                    Text(u.name).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text)
                    Spacer()
                    Text(u.date.shortLabel()).font(.system(size: 12)).foregroundStyle(TDC.text3)
                    NumText(text: TDMoney.zarCompactWhole(u.amountMinor), size: 14)
                }
            }
        }
    }
}
