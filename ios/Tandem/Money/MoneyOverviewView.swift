import SwiftUI
import TandemCore

struct MoneyOverviewView: View {
    @Environment(MoneyStore.self) private var store
    /// Phone drill-down: push a MoneySub destination (nil on iPad → rows hidden).
    var onDrill: ((MoneySub) -> Void)? = nil
    /// Phone parity for the removed "+ Income" pill — summary card button.
    var onIncome: (() -> Void)? = nil
    var goToTransactions: (Int?) -> Void
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(SyncEngine.self) private var sync
    @Environment(ToastBus.self) private var toast

    var body: some View {
        @Bindable var store = store
        ScrollView {
            VStack(spacing: 12) {
                MonthSelector(month: $store.month)

                if sizeClass == .regular {
                    // mosaic: two independent columns pack tight — no row-height gaps
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 12) { summaryCard; dailyCalendar; upcomingCard }
                        VStack(spacing: 12) { budgetCard; topCategoriesCard; statsCard }
                    }
                } else {
                    VStack(spacing: 12) {
                        summaryCard; upcomingCard; dailyCalendar
                        statsCard; budgetCard; topCategoriesCard; drillSection
                    }
                }
            }
            .padding(.horizontal, sizeClass == .regular ? 28 : 20)
            .padding(.bottom, 110)
        }
        .scrollIndicators(.hidden)
        .refreshable {
            let ok = await sync.cycleAndWait()
            if sync.enabled { toast.show(ok ? "Synced" : "Sync failed — retrying") }
        }
    }

    // MARK: drill rows (compact only — replaces the Money chip strip)

    @ViewBuilder private var drillSection: some View {
        if let onDrill {
            let txnCount = store.transactions.filter { $0.date.yearMonth == store.month }.count
            TDGroup("Money") {
                Button { onDrill(.transactions) } label: {
                    TDDrillRow(icon: "list.bullet", color: TDC.money, title: "Transactions",
                               detail: "\(txnCount)", top: false)
                }
                .buttonStyle(.plain)
                Button { onDrill(.budgets) } label: {
                    TDDrillRow(icon: "chart.bar.fill", color: TDC.money, title: "Budgets",
                               detail: "\(store.budgetLines.count) set")
                }
                .buttonStyle(.plain)
                Button { onDrill(.insights) } label: {
                    TDDrillRow(icon: "lightbulb.fill", color: TDC.money, title: "Insights")
                }
                .buttonStyle(.plain)
                Button { onDrill(.accounts) } label: {
                    TDDrillRow(icon: "creditcard.fill", color: TDC.money, title: "Accounts",
                               detail: "\(store.accounts.count)")
                }
                .buttonStyle(.plain)
                Button { onDrill(.more) } label: {
                    TDDrillRow(icon: "repeat", color: TDC.money, title: "Recurring & categories")
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: summary card

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                MicroLabel(text: "Spent in \(store.month.label)")
                Spacer()
                if let onIncome, sizeClass == .compact {
                    Button("+ Income", action: onIncome)
                        .font(.system(size: 12, weight: .bold)).foregroundStyle(TDC.positive)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(TDC.positive.opacity(0.15)).clipShape(Capsule())
                }
                if let p = store.pace {
                    Text(p == .under ? "Under pace" : p == .onTrack ? "On track" : "Over pace")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(p == .over ? TDC.negative : p == .onTrack ? TDC.warning : TDC.positive)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background((p == .over ? TDC.negative : p == .onTrack ? TDC.warning : TDC.positive).opacity(0.15))
                        .clipShape(Capsule())
                }
            }
            NumText(text: TDMoney.zar(store.summary.spent), size: 34)

            HStack(alignment: .top, spacing: 14) {
                summaryStat(TDMoney.zarSigned(store.summary.income), "income", TDC.positive)
                summaryStat(TDMoney.zarSigned(store.summary.net, positivePrefix: "+"), "net", TDC.text)
                let diff = store.vsLastMonth
                summaryStat(
                    diff == 0 ? "same" : diff < 0 ? "\(TDMoney.zar(-diff)) less" : "\(TDMoney.zar(diff)) more",
                    "vs \(store.month.previous.label.components(separatedBy: " ").first ?? "last month")",
                    diff <= 0 ? TDC.positive : TDC.negative)
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }

    private func summaryStat(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 3) {
            NumText(text: value, size: sizeClass == .compact ? 14 : 16, color: color)
            Text(label).font(.system(size: 10)).foregroundStyle(TDC.text3)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: by the numbers — month at a glance

    private var statsCard: some View {
        let today = TLocalDate.today()
        let isCurrent = store.month == today.yearMonth
        let elapsed = isCurrent ? today.day : store.month.daysInMonth()
        let spent = store.summary.spent
        let txns = store.transactions.filter { $0.date.yearMonth == store.month && $0.type == .expense }
        let largest = txns.map(\.amountMinor).max() ?? 0
        let top = store.categorySpends.first
        let dim = store.month.daysInMonth()
        let projected = elapsed > 0 ? spent * Int64(dim) / Int64(elapsed) : 0
        let savings = store.summary.income > 0
            ? Double(store.summary.income - spent) / Double(store.summary.income) : 0
        return VStack(alignment: .leading, spacing: 10) {
            MicroLabel(text: "By the numbers")
            HStack(alignment: .top, spacing: 10) {
                summaryStat(elapsed > 0 ? TDMoney.zarCompactWhole(spent / Int64(elapsed)) : "—", "avg / day", TDC.text)
                summaryStat("\(txns.count)", "transactions", TDC.text)
                summaryStat(largest > 0 ? TDMoney.zarCompactWhole(largest) : "—", "biggest spend", TDC.text)
            }
            HStack(alignment: .top, spacing: 10) {
                summaryStat(top.map { "\(Int(($0.share * 100).rounded()))% \($0.category.name)" } ?? "—", "top category", TDC.money)
                summaryStat(TDMoney.zarCompactWhole(projected), "projected \(store.month.label.components(separatedBy: " ").first ?? "")", TDC.text2)
                summaryStat("\(Int((savings * 100).rounded()))%", "of income kept", savings >= 0 ? TDC.positive : TDC.negative)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }

    // MARK: budget card

    private var budgetCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                MicroLabel(text: "Budgets")
                Spacer()
                if let a = store.allowance {
                    Text("\(a.daysLeft) days left").font(.system(size: 13)).foregroundStyle(TDC.text2)
                }
            }
            let total = store.totalBudget
            let spentB = store.totalSpentBudgeted
            TDBar(progress: total > 0 ? Double(spentB) / Double(total) : 0, height: 12)
            HStack {
                HStack(spacing: 4) {
                    NumText(text: TDMoney.zar(max(0, total - spentB)), size: 20)
                    Text("left").font(.system(size: 13)).foregroundStyle(TDC.text3)
                }
                Spacer()
                if let a = store.allowance {
                    HStack(spacing: 4) {
                        NumText(text: TDMoney.zarCompactWhole(a.minor), size: 15)
                        Text("/day").font(.system(size: 13)).foregroundStyle(TDC.text3)
                    }
                }
            }
            Text("of \(TDMoney.zarCompactWhole(total)) across \(store.budgetLines.count) categories")
                .font(.system(size: 13)).foregroundStyle(TDC.text2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }

    // MARK: daily spending calendar

    private var dailyCalendar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                MicroLabel(text: "Daily spend")
                Spacer()
                Text("tap a day → transactions").font(.system(size: 12)).foregroundStyle(TDC.text3)
            }
            CalendarGrid(
                month: store.month,
                spentByDay: store.summary.spentByDay,
                incomeDays: store.summary.incomeDays,
                onTap: { day in TDHaptics.tick(); goToTransactions(day) }
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }

    // MARK: top categories

    private var topCategoriesCard: some View {
        let top = Array(store.categorySpends.prefix(5))
        return VStack(alignment: .leading, spacing: 4) {
            MicroLabel(text: "Top categories")
            if top.isEmpty {
                TDEmptyState(icon: "chart.pie", title: "No spending yet", message: "Add an expense and it will rank here.", tint: TDC.money)
            }
            ForEach(top, id: \.category.id) { cs in
                HStack(spacing: 10) {
                    TDIconBadge(systemName: cs.category.icon, color: TDC.key(cs.category.colorKey), size: 30)
                    Text(cs.category.name).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text("\(TDMoney.zar(cs.amount)) · \(Int((cs.share * 100).rounded()))%")
                        .font(.system(size: 12.5)).foregroundStyle(TDC.text2)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .padding(.vertical, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }

    // MARK: upcoming

    private var upcomingCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            MicroLabel(text: "Upcoming")
            ForEach(store.upcomingSoon.prefix(3)) { up in
                HStack(spacing: 10) {
                    Text(up.name).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text("\(up.date.shortLabel()) · \(TDMoney.zarCompactWhole(up.amountMinor))")
                        .font(.system(size: 12.5)).foregroundStyle(TDC.text2)
                        .lineLimit(1).fixedSize()
                    Button("Mark paid") {
                        TDHaptics.tick()
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) { store.markPaid(up) }
                    }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(TDC.money)
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .background(TDC.money.opacity(0.15))
                        .clipShape(Capsule())
                        .contentShape(Rectangle())
                }
                .padding(.vertical, 6)
                .transition(.asymmetric(insertion: .opacity,
                                        removal: .opacity.combined(with: .scale(scale: 0.92, anchor: .trailing))))
            }
            if store.upcomingSoon.isEmpty {
                TDEmptyState(icon: "arrow.triangle.2.circlepath", title: "No bills coming", message: "Say “netflix R199 monthly” to track one.", tint: TDC.money)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tdCard()
    }
}

// MARK: - Calendar grid (mockup .mcal)

struct CalendarGrid: View {
    let month: TYearMonth
    let spentByDay: [Int: Int64]
    let incomeDays: Set<Int>
    var onTap: (Int) -> Void

    private let heads = ["M", "T", "W", "T", "F", "S", "S"]
    private let cellH: CGFloat = 46

    /// Explicit week rows with fixed-height cells. (The previous lazy grid sized its
    /// cells by aspect ratio, mis-measured its own height and got cropped to two weeks.)
    var body: some View {
        let dim = month.daysInMonth()
        let lead = month.firstWeekdayMondayStart() - 1
        let today = TLocalDate.today()
        let maxDay = spentByDay.values.max() ?? 0
        let weeks = (lead + dim + 6) / 7

        VStack(spacing: 5) {
            HStack(spacing: 5) {
                ForEach(heads.indices, id: \.self) { i in
                    Text(heads[i]).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(TDC.text3)
                        .frame(maxWidth: .infinity)
                }
            }
            ForEach(0..<weeks, id: \.self) { w in
                HStack(spacing: 5) {
                    ForEach(0..<7, id: \.self) { c in
                        let d = w * 7 + c - lead + 1
                        if d >= 1 && d <= dim {
                            let isFuture = month == today.yearMonth ? d > today.day : month > today.yearMonth
                            let isPast = month == today.yearMonth ? d < today.day : month < today.yearMonth
                            Button { onTap(d) } label: {
                                cell(day: d, max: maxDay, past: isPast, today: month == today.yearMonth && d == today.day)
                            }
                            .buttonStyle(.plain)
                            .disabled(isFuture)
                        } else {
                            Color.clear.frame(maxWidth: .infinity).frame(height: cellH)
                        }
                    }
                }
            }
        }
    }

    private func cell(day: Int, max: Int64, past: Bool, today: Bool) -> some View {
        let spent = spentByDay[day] ?? 0
        let hasIncome = incomeDays.contains(day)
        // 4-step intensity vs month max
        let level: Double = spent == 0 ? 0 : spent <= max / 4 ? 0.12 : spent <= max / 2 ? 0.22 : 0.34

        return ZStack {
            RoundedRectangle(cornerRadius: 9)
                .fill(spent > 0 ? TDC.money.opacity(level) : .clear)
            RoundedRectangle(cornerRadius: 9)
                .stroke(today ? TDC.money : .clear, lineWidth: 1.5)
            VStack(spacing: 0) {
                HStack(spacing: 2) {
                    Text("\(day)").font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(past ? TDC.text3 : TDC.text2)
                    if hasIncome {
                        Image(systemName: "arrow.up").font(.system(size: 6, weight: .black))
                            .foregroundStyle(TDC.positive)
                    }
                }
                if spent > 0 {
                    Text(TDMoney.compact(spent))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(TDC.money)
                }
            }
        }
        .frame(maxWidth: .infinity).frame(height: cellH)
    }
}
