import SwiftUI
import TandemCore

struct MoneyTransactionsView: View {
    @Environment(MoneyStore.self) private var store
    @Environment(ToastBus.self) private var toast
    var onEdit: (TDTransaction) -> Void

    @State private var search = ""
    @State private var typeFilter: TDTxType? = nil
    @State private var categoryFilter: String? = nil
    @State private var accountFilter: String? = nil
    @State private var sort: TxnSort = .date

    enum TxnSort: String, CaseIterable { case date = "Date", amount = "Amount", payee = "Payee" }

    private var filtered: [TDTransaction] {
        store.transactions
            .filter { $0.date.yearMonth == store.month }
            .filter { store.dayFilter == nil || $0.date.day == store.dayFilter }
            .filter { typeFilter == nil || $0.type == typeFilter }
            .filter { categoryFilter == nil || $0.categoryID == categoryFilter }
            .filter { accountFilter == nil || $0.accountID == accountFilter || $0.toAccountID == accountFilter }
            .filter { t in
                guard !search.isEmpty else { return true }
                let q = search.lowercased()
                if t.payee.lowercased().contains(q) || t.notes.lowercased().contains(q) { return true }
                if store.category(t.categoryID)?.name.lowercased().contains(q) == true { return true }
                if let cents = TDMoney.parseMinor(q), cents == t.amountMinor { return true }
                if let cents = TDMoney.parseMinor(q.replacingOccurrences(of: ",", with: "")), cents == t.amountMinor { return true }
                return false
            }
            .sorted {
                switch sort {
                case .date: return $0.date > $1.date
                case .amount: return $0.amountMinor > $1.amountMinor
                case .payee: return $0.payee.lowercased() < $1.payee.lowercased()
                }
            }
    }

    private struct TxnDayGroup: Identifiable {
        var id: String { day.iso }
        let day: TLocalDate
        let items: [TDTransaction]
    }

    private var grouped: [TxnDayGroup] {
        var map: [TLocalDate: [TDTransaction]] = [:]
        for t in filtered { map[t.date, default: []].append(t) }
        return map.sorted { $0.key > $1.key }.map { TxnDayGroup(day: $0.key, items: $0.value) }
    }

    private func dayTotal(_ items: [TDTransaction]) -> Int64 {
        items.reduce(0) { acc, t in
            switch t.type {
            case .expense: return acc - t.amountMinor
            case .income: return acc + t.amountMinor
            case .transfer: return acc
            }
        }
    }

    private func dayLabel(_ d: TLocalDate) -> String {
        let today = TLocalDate.today()
        if d == today { return "Today · \(d.shortLabel())" }
        var c = DateComponents(); c.day = -1
        if let y = Calendar.current.date(byAdding: c, to: today.toDate()), TLocalDate(y) == d {
            return "Yesterday · \(d.shortLabel())"
        }
        return d.shortLabel()
    }

    var body: some View {
        @Bindable var store = store
        ScrollView {
            VStack(spacing: 10) {
                MonthSelector(month: $store.month)

                // search
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(TDC.text3)
                    TextField("Search payee, notes, category…", text: $search)
                        .font(.system(size: 14)).foregroundStyle(TDC.text)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 14).padding(.vertical, 11)
                .background(TDC.surfaceFill)
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(TDC.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))

                // filter chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Menu {
                            Button("All types") { typeFilter = nil }
                            ForEach([TDTxType.expense, .income, .transfer], id: \.self) { t in
                                Button(t.rawValue.capitalized) { typeFilter = t }
                            }
                        } label: { TDChip(title: typeFilter.map { $0.rawValue.capitalized } ?? "Type ▾", selected: typeFilter != nil, accent: TDC.money) }

                        Menu {
                            Button("All categories") { categoryFilter = nil }
                            ForEach(store.expenseCategories() + store.incomeCategories()) { c in
                                Button(c.name) { categoryFilter = c.id }
                            }
                        } label: { TDChip(title: categoryFilter.flatMap { store.category($0)?.name } ?? "Category ▾", selected: categoryFilter != nil, accent: TDC.money) }

                        Menu {
                            Button("All accounts") { accountFilter = nil }
                            ForEach(store.accounts) { a in
                                Button(a.name) { accountFilter = a.id }
                            }
                        } label: { TDChip(title: accountFilter.flatMap { store.account($0)?.name } ?? "Account ▾", selected: accountFilter != nil, accent: TDC.money) }

                        Menu {
                            ForEach(TxnSort.allCases, id: \.self) { s in
                                Button(s.rawValue) { sort = s }
                            }
                        } label: { TDChip(title: "⇅ \(sort.rawValue)", selected: sort != .date, accent: TDC.money) }

                        if store.dayFilter != nil {
                            Button { store.dayFilter = nil } label: {
                                TDChip(title: "Day \(store.dayFilter!) ✕", selected: true, accent: TDC.money)
                            }
                            .buttonStyle(.plain)
                        }

                        if typeFilter != nil || categoryFilter != nil || accountFilter != nil || !search.isEmpty {
                            Button { typeFilter = nil; categoryFilter = nil; accountFilter = nil; search = "" } label: {
                                TDChip(title: "Clear", selected: false, accent: TDC.money)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // summary strip
                let fs = FinanceCalc.summary(of: filtered, month: store.month)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("+\(TDMoney.zar(fs.income)) income").font(.system(size: 12, weight: .semibold)).foregroundStyle(TDC.positive)
                        Text("·").foregroundStyle(TDC.text3)
                        Text("\u{2212}\(TDMoney.zar(fs.spent)) spent").font(.system(size: 12, weight: .semibold)).foregroundStyle(TDC.text)
                        Text("·").foregroundStyle(TDC.text3)
                        Text("\(fs.net >= 0 ? "+" : "")\(TDMoney.zar(fs.net)) net").font(.system(size: 12, weight: .semibold)).foregroundStyle(fs.net >= 0 ? TDC.positive : TDC.negative)
                    }
                }
                .frame(maxWidth: .infinity)

                // grouped list
                ForEach(grouped, id: \.day) { group in
                    HStack {
                        Text(dayLabel(group.day)).font(.system(size: 12.5, weight: .bold)).foregroundStyle(TDC.text2)
                        Spacer()
                        Text(TDMoney.zarSigned(dayTotal(group.items)))
                            .font(.system(size: 12.5)).foregroundStyle(TDC.text3)
                    }
                    .padding(.horizontal, 4).padding(.top, 8)

                    VStack(spacing: 0) {
                        ForEach(group.items) { t in
                            txnRow(t)
                        }
                    }
                    .tdCard()
                }

                if grouped.isEmpty {
                    TDComingSoon(title: "Nothing here", detail: "No transactions match — clear filters or add an expense.")
                        .frame(height: 260)
                }
            }
            .padding(.horizontal, sizeClass == .regular ? 28 : 20)
            .padding(.bottom, 110)
        }
        .scrollIndicators(.hidden)
    }

    @Environment(\.horizontalSizeClass) private var sizeClass

    private func txnRow(_ t: TDTransaction) -> some View {
        let cat = store.category(t.categoryID)
        let isIncome = t.type == .income
        let isTransfer = t.type == .transfer
        return Button { onEdit(t) } label: {
            HStack(spacing: 12) {
                TDIconBadge(systemName: isTransfer ? "arrow.left.arrow.right" : (cat?.icon ?? "questionmark.circle"),
                            color: isTransfer ? TDC.text3 : isIncome ? TDC.positive : TDC.key(cat?.colorKey ?? "q4"))
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.payee.isEmpty ? (cat?.name ?? "Transfer") : t.payee)
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(TDC.text)
                        .lineLimit(1)
                    Text(subtitle(t, cat))
                        .font(.system(size: 12.5)).foregroundStyle(TDC.text3).lineLimit(1)
                }
                Spacer(minLength: 6)
                Text(amountText(t))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .foregroundStyle(isIncome ? TDC.positive : isTransfer ? TDC.text3 : TDC.text)
            }
            .padding(.vertical, 9)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { TDC.hairline.frame(height: 1).padding(.leading, 50) }
        .contextMenu {
            Button { onEdit(t) } label: { Label("Edit", systemImage: "pencil") }
            Button {
                var copy = t; copy.id = UUID().uuidString
                _ = store.add(copy)
            } label: { Label("Duplicate", systemImage: "doc.on.doc") }
            Button(role: .destructive) {
                if let removed = store.delete(id: t.id) {
                    toast.show("Deleted", undo: { store.restore(removed) })
                } else {
                    toast.show("Couldn't delete")
                }
            } label: { Label("Delete", systemImage: "trash") }
        }
    }

    private func subtitle(_ t: TDTransaction, _ cat: TDCategory?) -> String {
        if t.type == .transfer {
            let from = store.account(t.accountID)?.name ?? "?"
            let to = store.account(t.toAccountID ?? "")?.name ?? "?"
            return "\(from) → \(to)"
        }
        var parts = [cat?.name ?? "Uncategorised", store.account(t.accountID)?.name ?? ""]
        if t.carryNext { parts.append("counts for \(store.month.next.label.components(separatedBy: " ").first ?? "next month")") }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func amountText(_ t: TDTransaction) -> String {
        switch t.type {
        case .expense: return "\u{2212}\(TDMoney.zar(t.amountMinor))"
        case .income: return "+\(TDMoney.zar(t.amountMinor))"
        case .transfer: return TDMoney.zar(t.amountMinor)
        }
    }
}
