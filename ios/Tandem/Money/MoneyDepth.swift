import SwiftUI
import TandemCore

// MARK: - Insights (money-insights.html)

struct MoneyInsightsView: View {
    @Environment(MoneyStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let today = TLocalDate.today()
        let summary = store.summary
        ScrollView {
            if sizeClass == .regular {
                // mosaic columns — cards pack tight without row-height gaps
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 14) {
                        paydayCard(today: today)
                        forecastCard(summary: summary, today: today)
                        deltasCard(today: today)
                    }
                    VStack(spacing: 14) {
                        dayBars(summary: summary, today: today)
                        largestCard
                        upcomingCard
                    }
                }
            } else {
                VStack(spacing: 14) {
                    paydayCard(today: today)
                    forecastCard(summary: summary, today: today)
                    dayBars(summary: summary, today: today)
                    deltasCard(today: today)
                    largestCard
                    upcomingCard
                }
            }
        }
        .padding(.horizontal, sizeClass == .regular ? 28 : 20).padding(.top, 4).padding(.bottom, 150)
    }

    /// Salary lands on the 25th — countdown ring to next payday.
    private func paydayCard(today: TLocalDate) -> some View {
        let payday = today.day <= 25
            ? TLocalDate(year: today.year, month: today.month, day: 25)
            : TLocalDate(year: today.month == 12 ? today.year + 1 : today.year,
                         month: today.month == 12 ? 1 : today.month + 1, day: 25)
        let days = Int(payday.toDate().timeIntervalSince(today.toDate()) / 86400)
        return HStack(spacing: 16) {
            TDRing(progress: 1 - Double(days) / 31, color: TDC.money, lineWidth: 10, size: 76)
                .overlay(Text("\(days)").font(.system(size: 22, weight: .bold)).foregroundStyle(TDC.text))
            VStack(alignment: .leading, spacing: 3) {
                Text("PAYDAY").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                Text("\(days) days").font(.system(size: 18, weight: .bold)).foregroundStyle(TDC.text)
                Text("Next salary \(payday.shortLabel()) — salary carries December")
                    .font(.system(size: 12)).foregroundStyle(TDC.text2)
            }
            Spacer()
        }
        .padding(16).tdCard()
    }

    private func forecastCard(summary: FinanceCalc.MonthSummary, today: TLocalDate) -> some View {
        let daysIn = store.month.daysInMonth()
        let elapsed = today.yearMonth == store.month ? max(1, today.day) : daysIn
        let projected = daysIn > 0 ? summary.spent * Int64(daysIn) / Int64(elapsed) : summary.spent
        let endNet = store.budgetedIncome - projected
        return VStack(alignment: .leading, spacing: 6) {
            Text("FORECAST").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
            Text("On track to end \(store.month.label)")
                .font(.system(size: 16, weight: .bold)).foregroundStyle(TDC.text)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(TDMoney.zarSigned(endNet, positivePrefix: "+"))
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(endNet >= 0 ? TDC.positive : TDC.negative)
                Text("at this pace").font(.system(size: 12)).foregroundStyle(TDC.text2)
            }
            Text("Projected spend \(TDMoney.zar(projected)) · income \(TDMoney.zar(store.budgetedIncome))")
                .font(.system(size: 11)).foregroundStyle(TDC.text3)
        }
        .padding(16).tdCard()
    }

    private func dayBars(summary: FinanceCalc.MonthSummary, today: TLocalDate) -> some View {
        let days = store.month.daysInMonth()
        let maxV = max(1, summary.spentByDay.values.max() ?? 1)
        return VStack(alignment: .leading, spacing: 8) {
            Text("SPEND BY DAY").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(1...days, id: \.self) { d in
                    let v = summary.spentByDay[d] ?? 0
                    RoundedRectangle(cornerRadius: 2)
                        .fill(summary.incomeDays.contains(d) ? TDC.positive
                              : d <= (today.yearMonth == store.month ? today.day : days) ? TDC.money : TDC.track)
                        .frame(height: max(3, CGFloat(v) / CGFloat(maxV) * 52))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 56, alignment: .bottom)
            HStack {
                Text("Income days in green").font(.system(size: 10)).foregroundStyle(TDC.text3)
                Spacer()
                Text("Total \(TDMoney.zarCompactWhole(summary.spent))").font(.system(size: 10)).foregroundStyle(TDC.text2)
            }
        }
        .padding(16).tdCard()
    }

    private func deltasCard(today: TLocalDate) -> some View {
        let diff = store.vsLastMonth
        return VStack(alignment: .leading, spacing: 8) {
            Text("VS LAST MONTH").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(diff == 0 ? "same spend" : diff < 0 ? "\(TDMoney.zarCompactWhole(-diff)) less" : "\(TDMoney.zarCompactWhole(diff)) more")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(diff <= 0 ? TDC.positive : TDC.negative)
                Text("to date").font(.system(size: 12)).foregroundStyle(TDC.text2)
            }
        }
        .padding(16).tdCard()
    }

    private var largestCard: some View {
        let tops = store.transactions
            .filter { $0.type == .expense && $0.date.yearMonth == store.month }
            .sorted { $0.amountMinor > $1.amountMinor }.prefix(5)
        return VStack(alignment: .leading, spacing: 8) {
            Text("LARGEST THIS MONTH").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
            ForEach(tops) { t in
                HStack {
                    Text(t.payee.isEmpty ? (store.category(t.categoryID)?.name ?? "Expense") : t.payee)
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(TDC.text).lineLimit(1)
                    Spacer()
                    Text(t.date.shortLabel()).font(.system(size: 11)).foregroundStyle(TDC.text3)
                    Text(TDMoney.zar(t.amountMinor)).font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text)
                }
            }
        }
        .padding(16).tdCard()
    }

    private var upcomingCard: some View {
        let total = store.upcomingSoon.reduce(0) { $0 + $1.amountMinor }
        return HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("UPCOMING RECURRING").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                Text("\(store.upcomingSoon.count) bills due").font(.system(size: 13)).foregroundStyle(TDC.text2)
            }
            Spacer()
            Text(TDMoney.zarCompactWhole(total)).font(.system(size: 18, weight: .bold)).foregroundStyle(TDC.money)
        }
        .padding(16).tdCard()
    }
}

// MARK: - Accounts

struct MoneyAccountsView: View {
    @Environment(MoneyStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                ForEach(store.accounts) { a in
                    let bal = store.balance(of: a.id)
                    HStack(spacing: 12) {
                        TDIconBadge(systemName: a.icon, color: a.colorKey == "money" ? TDC.money : a.colorKey == "warning" ? TDC.warning : TDC.info)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(TDC.text)
                            Text(a.type.capitalized + (a.includeInNet ? "" : " · excluded from net"))
                                .font(.system(size: 12)).foregroundStyle(TDC.text2)
                        }
                        Spacer()
                        Text(TDMoney.zarSigned(bal, positivePrefix: ""))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(bal >= 0 ? TDC.text : TDC.negative)
                    }
                    .padding(14)
                }
                .tdCard()
                let net = store.accounts.filter(\.includeInNet).reduce(0 as Int64) { $0 + store.balance(of: $1.id) }
                HStack {
                    Text("NET ACROSS ACCOUNTS").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                    Spacer()
                    Text(TDMoney.zarSigned(net, positivePrefix: "+"))
                        .font(.system(size: 16, weight: .bold)).foregroundStyle(net >= 0 ? TDC.positive : TDC.negative)
                }
                .padding(.horizontal, 6)
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 150)
        }
    }
}

// MARK: - More (categories · recurring · export)

struct MoneyMoreView: View {
    @Environment(MoneyStore.self) private var store
    @State private var exported = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("CATEGORIES").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                    ForEach(store.categories.sorted { $0.sortOrder < $1.sortOrder }) { c in
                        HStack(spacing: 10) {
                            TDIconBadge(systemName: c.icon, color: c.kind == .income ? TDC.positive : TDC.money, size: 30)
                            Text(c.name).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text)
                            Spacer()
                            Text(c.kind == .income ? "Income" : "Expense")
                                .font(.system(size: 11)).foregroundStyle(TDC.text3)
                        }
                    }
                    Text("Add/edit categories lands with the settings pass — system categories are fixed.")
                        .font(.system(size: 11)).foregroundStyle(TDC.text3).padding(.top, 4)
                }
                .padding(16).tdCard()

                VStack(alignment: .leading, spacing: 8) {
                    Text("RECURRING").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                    ForEach(store.upcomingSoon) { u in
                        HStack {
                            Text(u.name).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text)
                            Spacer()
                            Text(u.date.shortLabel()).font(.system(size: 11)).foregroundStyle(TDC.text3)
                            Text(TDMoney.zarCompactWhole(u.amountMinor)).font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text)
                        }
                    }
                    Text("Recurring rules auto-post on their due date; Mark paid posts early.")
                        .font(.system(size: 11)).foregroundStyle(TDC.text3).padding(.top, 4)
                }
                .padding(16).tdCard()

                Button {
                    exported = true
                } label: {
                    HStack {
                        Image(systemName: "square.and.arrow.up")
                        Text(exported ? "Exported ✓" : "Export data (JSON)")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(TDC.money)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(TDC.money.opacity(0.1)).clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 150)
        }
    }
}
